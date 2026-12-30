import http from 'node:http';
import crypto from 'node:crypto';
import { AccessToken } from 'livekit-server-sdk';

const {
  LIVEKIT_URL,
  LIVEKIT_API_KEY,
  LIVEKIT_API_SECRET,
  APP_SECRET = '',
  PORT = '3000',
} = process.env;

if (!LIVEKIT_URL || !LIVEKIT_API_KEY || !LIVEKIT_API_SECRET) {
  console.error('Missing LIVEKIT_URL, LIVEKIT_API_KEY, or LIVEKIT_API_SECRET');
  process.exit(1);
}

if (!APP_SECRET) {
  console.warn('[WARN] APP_SECRET is not set. Anyone with this URL can mint room tokens.');
}

// Lightweight per-IP rate limiter: 20 token requests per 60 seconds.
const RATE_WINDOW_MS = 60_000;
const RATE_MAX_REQUESTS = 20;
const ipHits = new Map();

setInterval(() => {
  const cutoff = Date.now() - RATE_WINDOW_MS;
  for (const [ip, timestamps] of ipHits.entries()) {
    const active = timestamps.filter((t) => t > cutoff);
    if (active.length === 0) ipHits.delete(ip);
    else ipHits.set(ip, active);
  }
}, RATE_WINDOW_MS).unref();

function isRateLimited(req) {
  const forwarded = req.headers['x-forwarded-for'];
  const ip = typeof forwarded === 'string' && forwarded.length > 0
    ? forwarded.split(',')[0].trim()
    : req.socket.remoteAddress || 'unknown';
  const now = Date.now();
  const cutoff = now - RATE_WINDOW_MS;
  const recent = (ipHits.get(ip) || []).filter((t) => t > cutoff);
  if (recent.length >= RATE_MAX_REQUESTS) {
    ipHits.set(ip, recent);
    return true;
  }
  recent.push(now);
  ipHits.set(ip, recent);
  return false;
}

function timingSafeMatches(a, b) {
  const hashA = crypto.createHash('sha256').update(String(a)).digest();
  const hashB = crypto.createHash('sha256').update(String(b)).digest();
  return crypto.timingSafeEqual(hashA, hashB);
}

function sendJson(res, status, payload) {
  res.writeHead(status, {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, X-App-Key',
  });
  res.end(JSON.stringify(payload));
}

const MAX_BODY_BYTES = 4096;

const server = http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, X-App-Key',
    });
    res.end();
    return;
  }

  const urlPath = (req.url || '/').split('?')[0];

  if (req.method === 'GET' && urlPath === '/health') {
    sendJson(res, 200, { ok: true, service: 'rider-intercom-token-server' });
    return;
  }

  if (req.method !== 'POST' || urlPath !== '/token') {
    sendJson(res, 404, { error: 'Not found' });
    return;
  }

  if (isRateLimited(req)) {
    sendJson(res, 429, { error: 'Too many requests. Please wait a minute.' });
    return;
  }

  if (APP_SECRET) {
    const provided = req.headers['x-app-key'];
    if (typeof provided !== 'string' || !timingSafeMatches(provided, APP_SECRET)) {
      sendJson(res, 401, { error: 'Invalid or missing X-App-Key header' });
      return;
    }
  }

  let body = '';
  let byteCount = 0;
  try {
    for await (const chunk of req) {
      byteCount += chunk.length;
      if (byteCount > MAX_BODY_BYTES) {
        sendJson(res, 413, { error: 'Payload too large' });
        return;
      }
      body += chunk.toString('utf8');
    }
  } catch {
    sendJson(res, 400, { error: 'Failed to read request body' });
    return;
  }

  let parsed;
  try {
    parsed = JSON.parse(body || '{}');
  } catch {
    sendJson(res, 400, { error: 'Invalid JSON body' });
    return;
  }

  const { rideCode, riderName } = parsed;
  if (typeof rideCode !== 'string' || !/^\d{4}$/.test(rideCode)) {
    sendJson(res, 400, { error: 'rideCode must be a 4-digit string' });
    return;
  }

  const identity = `rider-${crypto.randomBytes(4).toString('hex')}`;
  const cleanName = typeof riderName === 'string' && riderName.trim()
    ? riderName.trim().slice(0, 24)
    : 'Rider';

  try {
    const at = new AccessToken(LIVEKIT_API_KEY, LIVEKIT_API_SECRET, {
      identity,
      name: cleanName,
      ttl: '6h',
    });

    at.addGrant({
      roomJoin: true,
      room: `ride-${rideCode}`,
      canPublish: true,
      canSubscribe: true,
      canPublishData: true,
    });

    const token = await at.toJwt();
    sendJson(res, 200, {
      url: LIVEKIT_URL,
      token,
      room: `ride-${rideCode}`,
      identity,
    });
  } catch (err) {
    console.error('Token minting failed:', err);
    sendJson(res, 500, { error: 'Failed to issue token' });
  }
});

const portNumber = Number.parseInt(PORT, 10) || 3000;
server.listen(portNumber, '0.0.0.0', () => {
  console.log(`Rider Intercom token server listening on http://0.0.0.0:${portNumber}`);
});
