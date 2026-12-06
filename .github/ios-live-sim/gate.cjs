#!/usr/bin/env node
'use strict';

const crypto = require('crypto');
const http = require('http');
const net = require('net');
const querystring = require('querystring');

const GATE_PORT = parseInt(process.env.GATE_PORT || '3201', 10);
const UPSTREAM_PORT = parseInt(process.env.UPSTREAM_PORT || '3200', 10);
const PASSCODE = (process.env.SIM_PASSCODE || '').trim();
const UPSTREAM_AUTH_TOKEN = (process.env.SERVE_SIM_AUTH_TOKEN || '').trim();

if (!PASSCODE) {
  console.error('FATAL: SIM_PASSCODE environment variable is required.');
  process.exit(1);
}

const COOKIE_NAME = 'domchat_sim_auth';
const SESSION_SECRET = crypto.randomBytes(32);
const EXPECTED_PASS_HASH = crypto.createHash('sha256').update(PASSCODE, 'utf8').digest();
const VALID_TOKEN = crypto
  .createHmac('sha256', SESSION_SECRET)
  .update(EXPECTED_PASS_HASH)
  .digest('hex');

// Simple in-memory rate limiter for failed passcode attempts (per client IP)
const failedAttempts = new Map();
const MAX_FAILURES = 10;
const WINDOW_MS = 60_000;

function getClientIp(req) {
  const fwd = req.headers['cf-connecting-ip'] || req.headers['x-forwarded-for'];
  if (typeof fwd === 'string' && fwd.length > 0) {
    return fwd.split(',')[0].trim();
  }
  return req.socket.remoteAddress || 'unknown';
}

function isRateLimited(ip) {
  const entry = failedAttempts.get(ip);
  if (!entry) return false;
  if (Date.now() - entry.firstAt > WINDOW_MS) {
    failedAttempts.delete(ip);
    return false;
  }
  return entry.count >= MAX_FAILURES;
}

function recordFailure(ip) {
  const now = Date.now();
  const entry = failedAttempts.get(ip);
  if (!entry || now - entry.firstAt > WINDOW_MS) {
    failedAttempts.set(ip, { count: 1, firstAt: now });
  } else {
    entry.count += 1;
  }
}

function parseCookies(cookieHeader) {
  const out = {};
  if (!cookieHeader || typeof cookieHeader !== 'string') return out;
  for (const part of cookieHeader.split(';')) {
    const idx = part.indexOf('=');
    if (idx <= 0) continue;
    const k = part.slice(0, idx).trim();
    const v = part.slice(idx + 1).trim();
    out[k] = v;
  }
  return out;
}

function constantTimeStringEqual(a, b) {
  if (typeof a !== 'string' || typeof b !== 'string') return false;
  const bufA = crypto.createHash('sha256').update(a, 'utf8').digest();
  const bufB = crypto.createHash('sha256').update(b, 'utf8').digest();
  return crypto.timingSafeEqual(bufA, bufB);
}

function isAuthorized(req) {
  const cookies = parseCookies(req.headers.cookie);
  const token = cookies[COOKIE_NAME];
  return Boolean(token && constantTimeStringEqual(token, VALID_TOKEN));
}

function renderLoginHtml(errorMessage) {
  const errBanner = errorMessage
    ? `<div class="err">${errorMessage}</div>`
    : '';
  return `<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no" />
  <meta name="theme-color" content="#000000" />
  <title>DomChat iOS Simulator</title>
  <style>
    * { box-sizing: border-box; }
    html, body {
      margin: 0;
      padding: 0;
      height: 100%;
      background: #000000;
      color: #f2f2f7;
      font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Segoe UI", Roboto, sans-serif;
      display: flex;
      align-items: center;
      justify-content: center;
    }
    .card {
      width: min(92vw, 380px);
      background: #0a0a0c;
      border: 1px solid rgba(255, 255, 255, 0.14);
      border-radius: 24px;
      padding: 28px 24px;
      box-shadow: 0 24px 64px rgba(0, 0, 0, 0.75);
    }
    h1 {
      margin: 0 0 6px 0;
      font-size: 20px;
      font-weight: 700;
      letter-spacing: -0.02em;
    }
    p {
      margin: 0 0 20px 0;
      font-size: 13.5px;
      color: rgba(242, 242, 247, 0.62);
      line-height: 1.45;
    }
    .err {
      margin: 0 0 14px 0;
      padding: 10px 12px;
      border-radius: 12px;
      background: rgba(229, 57, 53, 0.16);
      border: 1px solid rgba(229, 57, 53, 0.45);
      color: #ff6b6b;
      font-size: 13px;
      font-weight: 500;
    }
    input[type="password"] {
      width: 100%;
      height: 48px;
      border-radius: 14px;
      border: 1px solid rgba(255, 255, 255, 0.16);
      background: rgba(255, 255, 255, 0.06);
      color: #ffffff;
      font-size: 16px;
      padding: 0 14px;
      outline: none;
      margin-bottom: 14px;
    }
    input[type="password"]:focus {
      border-color: rgba(255, 255, 255, 0.45);
      background: rgba(255, 255, 255, 0.09);
    }
    button {
      width: 100%;
      height: 48px;
      border-radius: 999px;
      border: none;
      background: #ffffff;
      color: #000000;
      font-size: 15px;
      font-weight: 700;
      cursor: pointer;
    }
    button:active {
      opacity: 0.85;
      transform: scale(0.99);
    }
  </style>
</head>
<body>
  <form class="card" method="POST" action="/__domchat_auth">
    <h1>DomChat iOS Simulator</h1>
    <p>Enter your session passcode to connect to the live iOS Simulator stream.</p>
    ${errBanner}
    <input
      type="password"
      name="passcode"
      placeholder="Passcode"
      autocomplete="current-password"
      autofocus
      required
    />
    <button type="submit">Unlock Simulator</button>
  </form>
</body>
</html>`;
}

function handleLoginPost(req, res) {
  const ip = getClientIp(req);
  if (isRateLimited(ip)) {
    res.writeHead(429, { 'Content-Type': 'text/html; charset=utf-8' });
    res.end(renderLoginHtml('Too many attempts. Please wait 60 seconds and try again.'));
    return;
  }

  let body = '';
  req.on('data', (chunk) => {
    body += chunk.toString('utf8');
    if (body.length > 4096) {
      req.destroy();
    }
  });
  req.on('end', () => {
    const parsed = querystring.parse(body);
    const submitted = typeof parsed.passcode === 'string' ? parsed.passcode.trim() : '';
    const submittedHash = crypto.createHash('sha256').update(submitted, 'utf8').digest();
    if (crypto.timingSafeEqual(submittedHash, EXPECTED_PASS_HASH)) {
      failedAttempts.delete(ip);
      const isHttps = req.headers['x-forwarded-proto'] === 'https';
      const cookieFlags = [
        `${COOKIE_NAME}=${VALID_TOKEN}`,
        'Path=/',
        'HttpOnly',
        'SameSite=Lax',
        'Max-Age=7200',
      ];
      if (isHttps) cookieFlags.push('Secure');
      res.writeHead(302, {
        'Set-Cookie': cookieFlags.join('; '),
        Location: '/',
      });
      res.end();
    } else {
      recordFailure(ip);
      res.writeHead(401, { 'Content-Type': 'text/html; charset=utf-8' });
      res.end(renderLoginHtml('Incorrect passcode.'));
    }
  });
}

const STRIPPED_PROXY_HEADERS = new Set([
  'cf-connecting-ip',
  'cf-ipcountry',
  'cf-ray',
  'cf-visitor',
  'cdn-loop',
  'x-forwarded-for',
  'x-forwarded-host',
  'x-forwarded-proto',
  'forwarded',
  'true-client-ip',
]);

function proxyHttp(req, res) {
  const headers = {};
  for (const [k, v] of Object.entries(req.headers)) {
    if (STRIPPED_PROXY_HEADERS.has(k.toLowerCase())) continue;
    headers[k] = v;
  }
  headers.host = `127.0.0.1:${UPSTREAM_PORT}`;
  if (headers.origin) {
    headers.origin = `http://127.0.0.1:${UPSTREAM_PORT}`;
  }
  if (headers.referer) {
    headers.referer = `http://127.0.0.1:${UPSTREAM_PORT}/`;
  }
  if (UPSTREAM_AUTH_TOKEN) {
    headers.authorization = `Bearer ${UPSTREAM_AUTH_TOKEN}`;
  }

  const proxyReq = http.request(
    {
      hostname: '127.0.0.1',
      port: UPSTREAM_PORT,
      path: req.url,
      method: req.method,
      headers,
    },
    (proxyRes) => {
      res.writeHead(proxyRes.statusCode || 502, proxyRes.headers);
      proxyRes.pipe(res, { end: true });
    }
  );

  proxyReq.on('error', (err) => {
    if (!res.headersSent) {
      res.writeHead(502, { 'Content-Type': 'text/plain; charset=utf-8' });
    }
    res.end(`Upstream simulator stream unavailable: ${err.message}`);
  });

  req.pipe(proxyReq, { end: true });
}

const server = http.createServer((req, res) => {
  if (req.url === '/__domchat_health') {
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end('ok');
    return;
  }

  if (req.method === 'POST' && req.url === '/__domchat_auth') {
    handleLoginPost(req, res);
    return;
  }

  if (!isAuthorized(req)) {
    res.writeHead(200, {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store',
    });
    res.end(renderLoginHtml(''));
    return;
  }

  proxyHttp(req, res);
});

server.on('upgrade', (req, clientSocket, head) => {
  if (!isAuthorized(req)) {
    clientSocket.write('HTTP/1.1 401 Unauthorized\r\nConnection: close\r\n\r\n');
    clientSocket.destroy();
    return;
  }

  const upstreamSocket = net.connect(UPSTREAM_PORT, '127.0.0.1', () => {
    upstreamSocket.setNoDelay(true);
    clientSocket.setNoDelay(true);

    let raw = `${req.method} ${req.url} HTTP/${req.httpVersion}\r\n`;
    let hasAuth = false;
    for (let i = 0; i < req.rawHeaders.length; i += 2) {
      const key = req.rawHeaders[i];
      const lower = key.toLowerCase();
      if (STRIPPED_PROXY_HEADERS.has(lower)) continue;
      if (lower === 'authorization') {
        hasAuth = true;
        if (UPSTREAM_AUTH_TOKEN) {
          raw += `Authorization: Bearer ${UPSTREAM_AUTH_TOKEN}\r\n`;
          continue;
        }
      }
      let val = req.rawHeaders[i + 1];
      if (lower === 'host') val = `127.0.0.1:${UPSTREAM_PORT}`;
      if (lower === 'origin') val = `http://127.0.0.1:${UPSTREAM_PORT}`;
      raw += `${key}: ${val}\r\n`;
    }
    if (!hasAuth && UPSTREAM_AUTH_TOKEN) {
      raw += `Authorization: Bearer ${UPSTREAM_AUTH_TOKEN}\r\n`;
    }
    raw += '\r\n';
    upstreamSocket.write(raw);
    if (head && head.length > 0) {
      upstreamSocket.write(head);
    }

    upstreamSocket.pipe(clientSocket);
    clientSocket.pipe(upstreamSocket);
  });

  upstreamSocket.on('error', () => {
    clientSocket.destroy();
  });
  clientSocket.on('error', () => {
    upstreamSocket.destroy();
  });
});

server.listen(GATE_PORT, '127.0.0.1', () => {
  console.log(`DomChat simulator auth gate listening on http://127.0.0.1:${GATE_PORT} -> 127.0.0.1:${UPSTREAM_PORT}`);
});
