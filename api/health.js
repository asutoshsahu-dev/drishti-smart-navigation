'use strict';

function sendJson(res, status, data) {
  res.setHeader('Cache-Control', 'no-store');
  res.setHeader('X-Content-Type-Options', 'nosniff');
  res.setHeader('Content-Type', 'application/json; charset=utf-8');
  res.statusCode = status;
  res.end(JSON.stringify(data));
}

function handler(req, res) {
  if (req.method !== 'GET' && req.method !== 'HEAD') {
    res.setHeader('Allow', 'GET, HEAD');
    return sendJson(res, 405, { error: { message: 'Method not allowed.' } });
  }

  const payload = {
    status: 'ok',
    service: 'drishti-web-proxy',
    groqConfigured: Boolean(String(process.env.GROQ_API_KEY || '').trim()),
    timestamp: new Date().toISOString(),
  };

  if (req.method === 'HEAD') {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Content-Type', 'application/json; charset=utf-8');
    res.statusCode = 200;
    res.end();
    return;
  }

  return sendJson(res, 200, payload);
}

module.exports = handler;
