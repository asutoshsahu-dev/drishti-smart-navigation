'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');

const handler = require('../api/groq/chat/completions');

function createMockReq({
  method = 'POST',
  headers = {},
  body,
  rawBody,
} = {}) {
  const req = new EventEmitter();
  req.method = method;
  req.headers = {
    host: 'drishti-smart-navigation.vercel.app',
    origin: 'https://drishti-smart-navigation.vercel.app',
    ...headers,
  };
  req.socket = { remoteAddress: '203.0.113.10' };
  if (body !== undefined) {
    req.body = body;
  } else if (rawBody !== undefined) {
    process.nextTick(() => {
      req.emit('data', Buffer.from(rawBody, 'utf8'));
      req.emit('end');
    });
  }
  return req;
}

function createMockRes() {
  const headers = new Map();
  let endedData = null;
  return {
    statusCode: 200,
    setHeader(name, value) {
      headers.set(String(name).toLowerCase(), value);
    },
    getHeader(name) {
      return headers.get(String(name).toLowerCase());
    },
    end(data) {
      endedData = data;
    },
    getBodyText() {
      if (endedData === null || endedData === undefined) return '';
      return Buffer.isBuffer(endedData) ? endedData.toString('utf8') : String(endedData);
    },
    getJson() {
      return JSON.parse(this.getBodyText());
    },
  };
}

const VALID_PAYLOAD = {
  model: 'qwen/qwen3.8-27b',
  messages: [
    { role: 'system', content: 'Return JSON.' },
    {
      role: 'user',
      content: [
        { type: 'text', text: 'Describe obstacle' },
        { type: 'image_url', image_url: { url: 'data:image/jpeg;base64,/9j/4AAQ' } },
      ],
    },
  ],
  temperature: 0.1,
  max_tokens: 450,
  response_format: { type: 'json_object' },
};

test.beforeEach(() => {
  handler.resetRateLimits();
  process.env.GROQ_API_KEY = 'test-server-secret';
  delete process.env.GROQ_VISION_MODEL;
  delete process.env.GROQ_FALLBACK_VISION_MODEL;
});

test('rejects non-POST methods with 405 and Allow: POST', async () => {
  const req = createMockReq({ method: 'GET' });
  const res = createMockRes();
  await handler(req, res);
  assert.equal(res.statusCode, 405);
  assert.equal(res.getHeader('allow'), 'POST');
});

test('rejects cross-origin requests with 403', async () => {
  const req = createMockReq({
    headers: { origin: 'https://evil.example' },
    body: VALID_PAYLOAD,
  });
  const res = createMockRes();
  await handler(req, res);
  assert.equal(res.statusCode, 403);
});

test('rejects Sec-Fetch-Site cross-site requests with 403', async () => {
  const req = createMockReq({
    headers: { 'sec-fetch-site': 'cross-site' },
    body: VALID_PAYLOAD,
  });
  const res = createMockRes();
  await handler(req, res);
  assert.equal(res.statusCode, 403);
});

test('returns 503 when GROQ_API_KEY is missing on server', async () => {
  delete process.env.GROQ_API_KEY;
  const req = createMockReq({ body: VALID_PAYLOAD });
  const res = createMockRes();
  await handler(req, res);
  assert.equal(res.statusCode, 503);
});

test('rejects unsupported model names and external image URLs', () => {
  const badModel = handler.validateAndBuildPayload({
    ...VALID_PAYLOAD,
    model: 'openai/gpt-oss-120b',
  }, {});
  assert.equal(badModel.ok, false);
  assert.equal(badModel.status, 400);

  const ssrfUrl = handler.validateAndBuildPayload({
    ...VALID_PAYLOAD,
    messages: [
      {
        role: 'user',
        content: [
          { type: 'image_url', image_url: { url: 'https://internal.local/secret.png' } },
        ],
      },
    ],
  }, {});
  assert.equal(ssrfUrl.ok, false);
  assert.equal(ssrfUrl.status, 400);
});

test('allows configured fallback model and clamps temperature and max_tokens', () => {
  const res = handler.validateAndBuildPayload(
    {
      ...VALID_PAYLOAD,
      model: 'custom-fallback-vlm',
      temperature: 9,
      max_tokens: 99999,
      extra_field: 'stripped',
    },
    { GROQ_FALLBACK_VISION_MODEL: 'custom-fallback-vlm' },
  );
  assert.equal(res.ok, true);
  assert.equal(res.payload.model, 'custom-fallback-vlm');
  assert.equal(res.payload.temperature, 1);
  assert.equal(res.payload.max_tokens, 1000);
  assert.equal('extra_field' in res.payload, false);
});

test('forwards valid request with server Bearer key and rate-limit headers', async () => {
  const originalFetch = globalThis.fetch;
  let capturedUrl = '';
  let capturedHeaders = null;
  let capturedBody = null;
  globalThis.fetch = async (url, init) => {
    capturedUrl = String(url);
    capturedHeaders = init.headers;
    capturedBody = JSON.parse(init.body);
    return new Response(
      JSON.stringify({
        model: 'qwen/qwen3.8-27b',
        choices: [{ message: { content: '{"hazard_detected":false}' } }],
      }),
      {
        status: 200,
        headers: {
          'content-type': 'application/json',
          'x-ratelimit-remaining-tokens': '5000',
          'retry-after': '2',
        },
      },
    );
  };

  try {
    const req = createMockReq({ body: VALID_PAYLOAD });
    const res = createMockRes();
    await handler(req, res);

    assert.equal(res.statusCode, 200);
    assert.equal(capturedUrl, 'https://api.groq.com/openai/v1/chat/completions');
    assert.equal(capturedHeaders.Authorization, 'Bearer test-server-secret');
    assert.equal(capturedBody.model, 'qwen/qwen3.8-27b');
    assert.equal(res.getHeader('x-ratelimit-remaining-tokens'), '5000');
    assert.equal(res.getHeader('retry-after'), '2');
    assert.equal(res.getHeader('cache-control'), 'no-store');
    assert.equal(res.getJson().choices[0].message.content, '{"hazard_detected":false}');
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('enforces per-IP rate limit with 429', () => {
  const now = 1000000;
  for (let i = 0; i < 30; i++) {
    assert.equal(handler.checkRateLimit('198.51.100.7', now + i).allowed, true);
  }
  const blocked = handler.checkRateLimit('198.51.100.7', now + 50);
  assert.equal(blocked.allowed, false);
  assert.ok(blocked.retryAfterSec >= 1);
});

test('returns 504 on upstream timeout without leaking server key', async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () => {
    const err = new Error('aborted');
    err.name = 'TimeoutError';
    throw err;
  };
  try {
    const req = createMockReq({ body: VALID_PAYLOAD });
    const res = createMockRes();
    await handler(req, res);
    assert.equal(res.statusCode, 504);
    assert.equal(res.getBodyText().includes('test-server-secret'), false);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('supports raw streaming JSON body when req.body is undefined', async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async () =>
    new Response(JSON.stringify({ ok: true }), {
      status: 200,
      headers: { 'content-type': 'application/json' },
    });
  try {
    const req = createMockReq({ rawBody: JSON.stringify(VALID_PAYLOAD) });
    const res = createMockRes();
    await handler(req, res);
    assert.equal(res.statusCode, 200);
    assert.deepEqual(res.getJson(), { ok: true });
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('rejects SVG data URLs and oversized content-length before parsing body', async () => {
  const svgCheck = handler.validateAndBuildPayload({
    ...VALID_PAYLOAD,
    messages: [
      {
        role: 'user',
        content: [
          {
            type: 'image_url',
            image_url: { url: 'data:image/svg+xml;base64,PHN2Zz4=' },
          },
        ],
      },
    ],
  });
  assert.equal(svgCheck.ok, false);
  assert.equal(svgCheck.status, 400);

  const req = createMockReq({
    headers: { 'content-length': String(5 * 1024 * 1024) },
    body: VALID_PAYLOAD,
  });
  const res = createMockRes();
  await handler(req, res);
  assert.equal(res.statusCode, 413);
});

test('health endpoint returns ok JSON on GET and 405 on POST', () => {
  const healthHandler = require('../api/health');
  const getReq = createMockReq({ method: 'GET' });
  const getRes = createMockRes();
  healthHandler(getReq, getRes);
  assert.equal(getRes.statusCode, 200);
  assert.equal(getRes.getHeader('cache-control'), 'no-store');
  assert.equal(getRes.getJson().status, 'ok');
  assert.equal(getRes.getJson().groqConfigured, true);

  const headReq = createMockReq({ method: 'HEAD' });
  const headRes = createMockRes();
  healthHandler(headReq, headRes);
  assert.equal(headRes.statusCode, 200);

  const postReq = createMockReq({ method: 'POST' });
  const postRes = createMockRes();
  healthHandler(postReq, postRes);
  assert.equal(postRes.statusCode, 405);
});
