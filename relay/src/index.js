// Public relay for the phone remote: phones anywhere (4G, other Wi-Fi) reach
// the TV through Cloudflare instead of the home network.
//
//   phone ──https──▶ /r/<room>            phone page (assets/remote/index.html)
//   phone ──https──▶ /r/<room>/api/...    forwarded to the TV, answer returned
//   TV    ──wss────▶ /tv/<room>?secret=…  the TV keeps this socket open
//
// One Durable Object per room holds the TV's WebSocket. A request from a
// phone becomes {id, method, path, query, headers, body} on that socket; the
// TV runs it through its own HTTP handler (lib/services/remote_server.dart)
// and sends back {id, status, contentType, body}.
//
// The room id is random (generated on the TV, shown only in its QR code).
// The first TV to connect to a room stores its secret; later connections
// need the same secret, so nobody else can pose as that TV.

import PAGE from '../../assets/remote/index.html';

const ROOM = /^\/(r|tv)\/([A-Za-z0-9]{8,32})(\/.*)?$/;
const TIMEOUT_MS = 10_000;

const text = (status, body) =>
  new Response(body, { status, headers: { 'content-type': 'text/plain; charset=utf-8', 'cache-control': 'no-store' } });

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const m = url.pathname.match(ROOM);
    if (!m) {
      return url.pathname === '/' ? text(200, 'Karaoke Gia Đình: quét mã QR trên TV để chọn bài.') : text(404, 'Không tìm thấy');
    }
    const [, kind, room, rest = ''] = m;
    if (kind === 'r' && (rest === '' || rest === '/')) {
      if (request.method !== 'GET') return text(405, 'Method not allowed');
      return new Response(PAGE, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-cache' } });
    }
    if (kind === 'r' && !rest.startsWith('/api/')) return text(404, 'Không tìm thấy');
    if (kind === 'tv' && rest !== '') return text(404, 'Không tìm thấy');
    const stub = env.ROOMS.get(env.ROOMS.idFromName(room));
    return stub.fetch(request);
  },
};

export class Room {
  constructor(ctx) {
    this.ctx = ctx;
    this.pending = new Map(); // request id -> {resolve, timer}
    this.seq = 0;
    // The TV pings every 30 s; answered without waking the object.
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair('ping', 'pong'));
  }

  async fetch(request) {
    const url = new URL(request.url);
    return url.pathname.startsWith('/tv/') ? this.connectTv(request, url) : this.forward(request, url);
  }

  async connectTv(request, url) {
    if (request.headers.get('Upgrade') !== 'websocket') return text(426, 'Expected WebSocket');
    const secret = url.searchParams.get('secret') || '';
    if (secret.length < 16) return text(403, 'Bad secret');
    const saved = await this.ctx.storage.get('secret');
    if (saved && saved !== secret) return text(403, 'Room belongs to another TV');
    if (!saved) await this.ctx.storage.put('secret', secret);
    // A reconnecting TV replaces its old, possibly dead, socket.
    for (const old of this.ctx.getWebSockets()) {
      try { old.close(4000, 'replaced'); } catch (_) {}
    }
    const [client, server] = Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    return new Response(null, { status: 101, webSocket: client });
  }

  async forward(request, url) {
    const tv = this.ctx.getWebSockets()[0];
    if (!tv) return text(503, 'TV đang tắt hoặc chưa kết nối Internet.');
    const id = ++this.seq;
    const body = request.method === 'GET' || request.method === 'HEAD' ? '' : await request.text();
    const answer = new Promise((resolve) => {
      const timer = setTimeout(() => {
        this.pending.delete(id);
        resolve(text(504, 'TV không trả lời, thử lại sau.'));
      }, TIMEOUT_MS);
      this.pending.set(id, { resolve, timer });
    });
    tv.send(JSON.stringify({
      id,
      method: request.method,
      path: url.pathname.replace(/^\/r\/[^/]+/, ''),
      query: url.search,
      headers: {
        'content-type': request.headers.get('content-type') || '',
        'x-pin': request.headers.get('x-pin') || '',
      },
      body,
    }));
    return answer;
  }

  webSocketMessage(ws, data) {
    let m;
    try { m = JSON.parse(typeof data === 'string' ? data : new TextDecoder().decode(data)); } catch (_) { return; }
    const p = this.pending.get(m.id);
    if (!p) return;
    clearTimeout(p.timer);
    this.pending.delete(m.id);
    p.resolve(new Response(m.body ?? '', {
      status: m.status || 200,
      headers: { 'content-type': m.contentType || 'application/json; charset=utf-8', 'cache-control': 'no-store' },
    }));
  }

  webSocketClose(ws, code, reason) {
    try { ws.close(code, reason); } catch (_) {}
  }
}
