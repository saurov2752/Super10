// CricPulse MVP backend: REST for match CRUD + WebSocket for realtime scoring/fan-out.
// Run: npm start  (PORT env optional, default 8787)

import http from 'node:http';
import { WebSocketServer, WebSocket } from 'ws';
import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import path from 'node:path';
import {
  createMatch,
  getById,
  getByToken,
  getBySlug,
  applyBall,
  applyUndo,
  type MatchRecord,
} from './store.ts';
import type {
  InningsConfig,
  InningsOpen,
  Delivery,
  InningsState,
} from '../../scoring-engine/src/index.ts';

const PORT = Number(process.env.PORT ?? 8787);

// Serve the overlay + scorecard static files from this same service, so the whole
// system is one deploy. Override with STATIC_DIR if the layout differs.
const STATIC_DIR =
  process.env.STATIC_DIR ?? path.resolve(import.meta.dirname, '../../overlay');
const STATIC_FILES: Record<string, string> = {
  '/overlay.html': 'text/html; charset=utf-8',
  '/scorecard.html': 'text/html; charset=utf-8',
  '/render.js': 'text/javascript; charset=utf-8',
  '/demo-states.js': 'text/javascript; charset=utf-8',
};

// --- trivial auth (MVP). Replace with real backend auth in production. ---
const tokens = new Map<string, { email: string; name: string }>();
function issueToken(email: string, name: string): string {
  const t = randomUUID().replace(/-/g, '');
  tokens.set(t, { email, name });
  return t;
}

// --- realtime subscribers per match ---
const subscribers = new Map<string, Set<WebSocket>>();
function subscribe(matchId: string, ws: WebSocket) {
  let set = subscribers.get(matchId);
  if (!set) { set = new Set(); subscribers.set(matchId, set); }
  set.add(ws);
}
function unsubscribe(ws: WebSocket) {
  for (const set of subscribers.values()) set.delete(ws);
}
function broadcast(matchId: string, state: InningsState) {
  const set = subscribers.get(matchId);
  if (!set) return;
  const msg = JSON.stringify({ type: 'state', state });
  for (const ws of set) if (ws.readyState === WebSocket.OPEN) ws.send(msg);
}

// --- helpers ---
function send(res: http.ServerResponse, code: number, body: unknown) {
  res.writeHead(code, {
    'content-type': 'application/json',
    'access-control-allow-origin': '*',
    'access-control-allow-headers': 'content-type, authorization',
    'access-control-allow-methods': 'GET, POST, OPTIONS',
  });
  res.end(JSON.stringify(body));
}
function readJson(req: http.IncomingMessage): Promise<any> {
  return new Promise((resolve, reject) => {
    let data = '';
    req.on('data', (c) => { data += c; if (data.length > 1e6) req.destroy(); });
    req.on('end', () => { try { resolve(data ? JSON.parse(data) : {}); } catch (e) { reject(e); } });
    req.on('error', reject);
  });
}
function authUser(req: http.IncomingMessage) {
  const h = req.headers['authorization'] ?? '';
  const t = h.startsWith('Bearer ') ? h.slice(7) : '';
  return tokens.get(t);
}
function publicView(rec: MatchRecord) {
  return {
    matchId: rec.id,
    overlayToken: rec.overlayToken,
    publicSlug: rec.publicSlug,
    state: rec.state,
  };
}

// --- HTTP ---
const server = http.createServer(async (req, res) => {
  try {
    const url = new URL(req.url ?? '/', `http://localhost:${PORT}`);
    const path = url.pathname;
    if (req.method === 'OPTIONS') return send(res, 204, {});

    // static: overlay + scorecard pages served from this same service
    if (req.method === 'GET' && STATIC_FILES[path]) {
      try {
        const buf = await readFile(STATIC_DIR + path);
        res.writeHead(200, {
          'content-type': STATIC_FILES[path],
          'access-control-allow-origin': '*',
          'cache-control': 'no-cache',
        });
        res.end(buf);
      } catch {
        send(res, 404, { error: 'static file not found' });
      }
      return;
    }
    if (req.method === 'GET' && path === '/') {
      res.writeHead(200, { 'content-type': 'text/html; charset=utf-8' });
      res.end(
        '<h2>CricPulse backend</h2><p>Overlay: <code>/overlay.html?token=&lt;overlayToken&gt;</code><br>' +
          'Scorecard: <code>/scorecard.html?slug=&lt;publicSlug&gt;</code><br>' +
          'Health: <code>/health</code></p>');
      return;
    }

    if (req.method === 'POST' && path === '/auth/login') {
      const body = await readJson(req);
      if (!body.email || !body.name) return send(res, 400, { error: 'email and name required' });
      return send(res, 200, { token: issueToken(body.email, body.name), user: { email: body.email, name: body.name } });
    }

    if (req.method === 'POST' && path === '/matches') {
      if (!authUser(req)) return send(res, 401, { error: 'unauthorized' });
      const body = await readJson(req);
      const config = body.config as InningsConfig;
      const opening = body.opening as InningsOpen;
      if (!config || !opening) return send(res, 400, { error: 'config and opening required' });
      const rec = createMatch(config, opening);
      return send(res, 201, publicView(rec));
    }

    // GET /matches/:id  (scorer)
    let m = path.match(/^\/matches\/([^/]+)$/);
    if (req.method === 'GET' && m) {
      if (!authUser(req)) return send(res, 401, { error: 'unauthorized' });
      const rec = getById(m[1]);
      if (!rec) return send(res, 404, { error: 'not found' });
      return send(res, 200, publicView(rec));
    }

    // GET /overlay/:token  (read-only)
    m = path.match(/^\/overlay\/([^/]+)$/);
    if (req.method === 'GET' && m) {
      const rec = getByToken(m[1]);
      if (!rec) return send(res, 404, { error: 'not found' });
      return send(res, 200, { state: rec.state });
    }

    // GET /public/:slug  (read-only scorecard)
    m = path.match(/^\/public\/([^/]+)$/);
    if (req.method === 'GET' && m) {
      const rec = getBySlug(m[1]);
      if (!rec) return send(res, 404, { error: 'not found' });
      return send(res, 200, { state: rec.state });
    }

    if (path === '/health') return send(res, 200, { ok: true });
    return send(res, 404, { error: 'no route' });
  } catch (e) {
    return send(res, 500, { error: String(e) });
  }
});

// --- WebSocket ---
const wss = new WebSocketServer({ server, path: '/ws' });

wss.on('connection', (ws, req) => {
  const url = new URL(req.url ?? '/', `http://localhost:${PORT}`);
  const role = url.searchParams.get('role') ?? 'viewer';
  const token = url.searchParams.get('token') ?? '';
  const slug = url.searchParams.get('slug') ?? '';
  const matchIdParam = url.searchParams.get('matchId') ?? '';
  const auth = url.searchParams.get('auth') ?? '';

  // resolve the match this socket is watching
  let rec: MatchRecord | undefined;
  if (role === 'scorer') {
    if (!tokens.has(auth)) { ws.close(4001, 'unauthorized'); return; }
    rec = getById(matchIdParam);
  } else {
    rec = token ? getByToken(token) : slug ? getBySlug(slug) : undefined;
  }
  if (!rec) { ws.close(4004, 'match not found'); return; }
  const matchId = rec.id;

  subscribe(matchId, ws);
  ws.send(JSON.stringify({ type: 'state', state: rec.state }));

  ws.on('message', (raw) => {
    if (role !== 'scorer') return; // viewers are read-only
    let msg: any;
    try { msg = JSON.parse(raw.toString()); } catch { return; }
    if (msg.type === 'ball') {
      const r = applyBall(matchId, msg.delivery as Delivery);
      if (!r.ok) { ws.send(JSON.stringify({ type: 'error', error: r.error })); return; }
      broadcast(matchId, r.state!);
    } else if (msg.type === 'undo') {
      const r = applyUndo(matchId);
      if (!r.ok) { ws.send(JSON.stringify({ type: 'error', error: r.error })); return; }
      broadcast(matchId, r.state!);
    }
  });

  ws.on('close', () => unsubscribe(ws));
  ws.on('error', () => unsubscribe(ws));
});

server.listen(PORT, () => {
  console.log(`CricPulse backend on http://localhost:${PORT}  (ws: /ws)`);
});
