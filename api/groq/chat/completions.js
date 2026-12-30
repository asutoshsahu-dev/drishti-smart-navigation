'use strict';

const GROQ_ENDPOINT = 'https://api.groq.com/openai/v1/chat/completions';
const DEFAULT_MODEL = 'qwen/qwen3.8-27b';
const MAX_BODY_BYTES = 4 * 1024 * 1024;
const MAX_MESSAGES = 6;
const MAX_CONTENT_PARTS = 8;
const MAX_TOKENS_LIMIT = 1000;
const UPSTREAM_TIMEOUT_MS = 15000;
const RATE_LIMIT_WINDOW_MS = 60 * 1000;
const RATE_LIMIT_MAX_REQUESTS = 30;
const MAX_TRACKED_IPS = 1000;

const ALLOWED_DATA_IMAGE_PREFIX = /^data:image\/(?:jpeg|jpg|png|webp);base64,/i;
const ALLOWED_ROLES = new Set(['system', 'user', 'assistant']);
const FORWARD_HEADERS = [
  'content-type',
  'retry-after',
  'x-ratelimit-remaining-tokens',
  'x-ratelimit-reset-tokens',
  'x-ratelimit-reset-requests',
];

const rateBuckets = new Map();

function getAllowedModels(env) {
  const primary = String(env.GROQ_VISION_MODEL || DEFAULT_MODEL).trim();
  const fallback = String(env.GROQ_FALLBACK_VISION_MODEL || '').trim();
  const allowed = new Set();
  if (primary) allowed.add(primary);
  if (fallback) allowed.add(fallback);
  return allowed;
}

function getRequestHost(req) {
  const raw = req.headers['x-forwarded-host'] || req.headers.host || '';
  return String(raw).split(',')[0].trim().toLowerCase();
}

function isSameOrigin(req) {
  const secFetchSite = String(req.headers['sec-fetch-site'] || '').toLowerCase();
  if (secFetchSite === 'cross-site') {
    return false;
  }
  const origin = req.headers.origin;
  if (!origin) {
    return true;
  }
  const requestHost = getRequestHost(req);
  if (!requestHost) {
    return false;
  }
  try {
    return new URL(String(origin)).host.toLowerCase() === requestHost;
  } catch {
    return false;
  }
}

function getClientIp(req) {
  const forwarded = req.headers['x-forwarded-for'];
  if (forwarded) {
    const first = String(forwarded).split(',')[0].trim();
    if (first) return first;
  }
  return String(req.socket?.remoteAddress || 'unknown');
}

function checkRateLimit(ip, nowMs = Date.now()) {
  if (rateBuckets.size > MAX_TRACKED_IPS) {
    for (const [key, timestamps] of rateBuckets.entries()) {
      const recent = timestamps.filter((t) => nowMs - t < RATE_LIMIT_WINDOW_MS);
      if (recent.length === 0) {
        rateBuckets.delete(key);
      } else {
        rateBuckets.set(key, recent);
      }
    }
  }
  const existing = rateBuckets.get(ip) || [];
  const recent = existing.filter((t) => nowMs - t < RATE_LIMIT_WINDOW_MS);
  if (recent.length >= RATE_LIMIT_MAX_REQUESTS) {
    const oldest = recent[0];
    const retryAfterSec = Math.max(
      1,
      Math.ceil((RATE_LIMIT_WINDOW_MS - (nowMs - oldest)) / 1000),
    );
    rateBuckets.set(ip, recent);
    return { allowed: false, retryAfterSec };
  }
  recent.push(nowMs);
  rateBuckets.set(ip, recent);
  return { allowed: true, retryAfterSec: 0 };
}

function readRawBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let totalBytes = 0;
    let settled = false;

    req.on('data', (chunk) => {
      if (settled) return;
      const buf = Buffer.isBuffer(chunk) ? chunk : Buffer.from(chunk);
      totalBytes += buf.length;
      if (totalBytes > MAX_BODY_BYTES) {
        settled = true;
        const err = new Error('Payload too large');
        err.statusCode = 413;
        reject(err);
        return;
      }
      chunks.push(buf);
    });
    req.on('end', () => {
      if (settled) return;
      settled = true;
      resolve(Buffer.concat(chunks).toString('utf8'));
    });
    req.on('error', (err) => {
      if (settled) return;
      settled = true;
      reject(err);
    });
  });
}

async function parseJsonBody(req) {
  if (req.body !== undefined && req.body !== null) {
    if (typeof req.body === 'string') {
      if (Buffer.byteLength(req.body, 'utf8') > MAX_BODY_BYTES) {
        return { error: 'Request payload is too large.', status: 413 };
      }
      try {
        return { data: JSON.parse(req.body) };
      } catch {
        return { error: 'Invalid JSON request body.', status: 400 };
      }
    }
    if (Buffer.isBuffer(req.body)) {
      if (req.body.length > MAX_BODY_BYTES) {
        return { error: 'Request payload is too large.', status: 413 };
      }
      try {
        return { data: JSON.parse(req.body.toString('utf8')) };
      } catch {
        return { error: 'Invalid JSON request body.', status: 400 };
      }
    }
    if (typeof req.body === 'object') {
      const serialized = JSON.stringify(req.body);
      if (Buffer.byteLength(serialized, 'utf8') > MAX_BODY_BYTES) {
        return { error: 'Request payload is too large.', status: 413 };
      }
      return { data: req.body };
    }
    return { error: 'Invalid JSON request body.', status: 400 };
  }

  try {
    const raw = await readRawBody(req);
    if (!raw) {
      return { error: 'Request body is required.', status: 400 };
    }
    return { data: JSON.parse(raw) };
  } catch (err) {
    if (err && err.statusCode === 413) {
      return { error: 'Request payload is too large.', status: 413 };
    }
    return { error: 'Invalid JSON request body.', status: 400 };
  }
}

function logEvent(level, event, details = {}) {
  const entry = JSON.stringify({
    level,
    service: 'groq-proxy',
    event,
    timestamp: new Date().toISOString(),
    ...details,
  });
  if (level === 'error') {
    console.error(entry);
  } else {
    console.warn(entry);
  }
}

function validateMessageContent(content) {
  if (typeof content === 'string') {
    return { ok: true, value: content };
  }
  if (!Array.isArray(content) || content.length === 0 || content.length > MAX_CONTENT_PARTS) {
    return { ok: false, error: 'Message content must be a string or bounded content array.' };
  }
  const sanitizedParts = [];
  for (const part of content) {
    if (!part || typeof part !== 'object') {
      return { ok: false, error: 'Invalid message content part.' };
    }
    if (part.type === 'text' && typeof part.text === 'string') {
      sanitizedParts.push({ type: 'text', text: part.text });
    } else if (
      part.type === 'image_url' &&
      part.image_url &&
      typeof part.image_url === 'object' &&
      typeof part.image_url.url === 'string' &&
      ALLOWED_DATA_IMAGE_PREFIX.test(part.image_url.url)
    ) {
      sanitizedParts.push({
        type: 'image_url',
        image_url: { url: part.image_url.url },
      });
    } else {
      return { ok: false, error: 'Only text and base64 JPEG/PNG/WebP data URLs are allowed.' };
    }
  }
  return { ok: true, value: sanitizedParts };
}

function validateAndBuildPayload(body, env = process.env) {
  if (!body || typeof body !== 'object' || Array.isArray(body)) {
    return { ok: false, status: 400, error: 'Request body must be a JSON object.' };
  }

  const allowedModels = getAllowedModels(env);
  const requestedModel = typeof body.model === 'string' ? body.model.trim() : '';
  if (!requestedModel || !allowedModels.has(requestedModel)) {
    return { ok: false, status: 400, error: 'Unsupported vision model requested.' };
  }

  if (!Array.isArray(body.messages) || body.messages.length === 0 || body.messages.length > MAX_MESSAGES) {
    return { ok: false, status: 400, error: 'Messages must be a non-empty array (max 6).' };
  }

  const sanitizedMessages = [];
  for (const msg of body.messages) {
    if (!msg || typeof msg !== 'object' || !ALLOWED_ROLES.has(msg.role)) {
      return { ok: false, status: 400, error: 'Invalid message role.' };
    }
    const contentCheck = validateMessageContent(msg.content);
    if (!contentCheck.ok) {
      return { ok: false, status: 400, error: contentCheck.error };
    }
    sanitizedMessages.push({
      role: msg.role,
      content: contentCheck.value,
    });
  }

  const payload = {
    model: requestedModel,
    messages: sanitizedMessages,
  };

  if (typeof body.temperature === 'number' && Number.isFinite(body.temperature)) {
    payload.temperature = Math.min(1, Math.max(0, body.temperature));
  }
  if (typeof body.max_tokens === 'number' && Number.isFinite(body.max_tokens)) {
    payload.max_tokens = Math.min(MAX_TOKENS_LIMIT, Math.max(1, Math.round(body.max_tokens)));
  }
  if (
    body.response_format &&
    typeof body.response_format === 'object' &&
    body.response_format.type === 'json_object'
  ) {
    payload.response_format = { type: 'json_object' };
  }

  return { ok: true, payload };
}

function sendJson(res, status, data) {
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.statusCode = status;
  res.end(JSON.stringify(data));
}

async function handler(req, res) {
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');

  if (req.method !== 'POST') {
    res.setHeader('Allow', 'POST');
    return sendJson(res, 405, { error: { message: 'Method not allowed. Use POST.' } });
  }

  if (!isSameOrigin(req)) {
    logEvent('warn', 'origin_rejected', { status: 403 });
    return sendJson(res, 403, { error: { message: 'Cross-origin requests are not allowed.' } });
  }

  const contentLength = Number(req.headers['content-length']);
  if (Number.isFinite(contentLength) && contentLength > MAX_BODY_BYTES) {
    return sendJson(res, 413, { error: { message: 'Request payload is too large.' } });
  }

  const apiKey = String(process.env.GROQ_API_KEY || '').trim();
  if (!apiKey) {
    logEvent('error', 'missing_api_key', { status: 503 });
    return sendJson(res, 503, {
      error: { message: 'GROQ_API_KEY is not configured on the server.' },
    });
  }

  const limit = checkRateLimit(getClientIp(req));
  if (!limit.allowed) {
    logEvent('warn', 'rate_limited', { status: 429, retryAfterSec: limit.retryAfterSec });
    res.setHeader('Retry-After', String(limit.retryAfterSec));
    return sendJson(res, 429, {
      error: {
        message: `Rate limit exceeded. Please wait ${limit.retryAfterSec}s before scanning again.`,
      },
    });
  }

  const parsed = await parseJsonBody(req);
  if (parsed.error) {
    return sendJson(res, parsed.status, { error: { message: parsed.error } });
  }

  const validated = validateAndBuildPayload(parsed.data, process.env);
  if (!validated.ok) {
    return sendJson(res, validated.status, { error: { message: validated.error } });
  }

  const fetchImpl = typeof globalThis.fetch === 'function' ? globalThis.fetch : null;
  if (!fetchImpl) {
    return sendJson(res, 500, { error: { message: 'Server fetch runtime unavailable.' } });
  }

  try {
    const upstream = await fetchImpl(GROQ_ENDPOINT, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify(validated.payload),
      signal: AbortSignal.timeout(UPSTREAM_TIMEOUT_MS),
    });

    for (const headerName of FORWARD_HEADERS) {
      const value = upstream.headers.get(headerName);
      if (value) {
        res.setHeader(headerName, value);
      }
    }

    const buffer = Buffer.from(await upstream.arrayBuffer());
    res.statusCode = upstream.status;
    res.end(buffer);
  } catch (err) {
    const isTimeout = err && (err.name === 'TimeoutError' || err.name === 'AbortError');
    logEvent('error', isTimeout ? 'upstream_timeout' : 'upstream_unreachable', {
      status: isTimeout ? 504 : 502,
      errorName: err?.name || 'Error',
    });
    return sendJson(res, isTimeout ? 504 : 502, {
      error: {
        message: isTimeout
          ? 'Groq Vision upstream request timed out.'
          : 'Unable to reach Groq Vision service.',
      },
    });
  }
}

module.exports = handler;
module.exports.validateAndBuildPayload = validateAndBuildPayload;
module.exports.isSameOrigin = isSameOrigin;
module.exports.checkRateLimit = checkRateLimit;
module.exports.resetRateLimits = () => rateBuckets.clear();
