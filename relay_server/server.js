// Tic Tac Toe relay server.
//
// A small WebSocket relay that seats people in a "room" and passes opaque
// JSON payloads between them. The one who opens the room is the host, the
// first to join it is the guest, and everyone after that is an observer, who
// receives the game but can't send to it. The relay never inspects game
// state. The messages are listed in README.md.
//
// The host's game is the real one. Whoever arrives late (an observer, or
// anyone coming back) is brought up to date by the host: the relay asks it to
// `sync` them, and holds back what the guest sends meanwhile, so the snapshot
// and the moves after it arrive in order.
//
// A dropped connection doesn't end the room. The host and the guest each get
// a token that takes their seat back, held for a while in case they return.
//
// One process, in-memory state — perfect for a hobby project. If the
// process restarts, in-flight rooms are lost, which is fine for tic-tac-toe.

const crypto = require('crypto');
const { WebSocketServer, WebSocket } = require('ws');

const PORT = process.env.PORT ? parseInt(process.env.PORT, 10) : 8080;

// How long a seat waits for someone whose connection dropped. The host's is
// long: on a phone, going off to send someone the link can drop it.
const HOST_GRACE_MS = parseInt(process.env.HOST_GRACE_MS || '300000', 10);
const GUEST_GRACE_MS = parseInt(process.env.GUEST_GRACE_MS || '60000', 10);

const MAX_PAYLOAD = 256 * 1024;
const MAX_ROOMS = 2000;
const MAX_OBSERVERS = 50;
// More than a guest could send in the moment a snapshot takes.
const MAX_HELD = 200;

// Close codes that tell a client not to try to reconnect.
const CLOSE_ROOM_ENDED = 4000;
const CLOSE_REPLACED = 4001;

// Reject ambiguous characters so codes are easy to read aloud or type.
const CODE_ALPHABET = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
const CODE_LENGTH = 6;

// roomCode -> { code, host: Seat, guest: Seat | null, observers: Set<ws> }
// Seat: { token, ws: WebSocket | null (away), timer }
const rooms = new Map();
let nextId = 1;

function makeCode() {
  let code;
  do {
    code = '';
    for (let i = 0; i < CODE_LENGTH; i++) {
      code += CODE_ALPHABET.charAt(crypto.randomInt(CODE_ALPHABET.length));
    }
  } while (rooms.has(code));
  return code;
}

function send(ws, obj) {
  if (ws && ws.readyState === WebSocket.OPEN) {
    ws.send(JSON.stringify(obj));
  }
}

function fail(ws, code, message) {
  send(ws, { type: 'error', code, message });
}

function others(room) {
  const list = [...room.observers];
  if (room.guest && room.guest.ws) list.unshift(room.guest.ws);
  return list;
}

function everyone(room) {
  return room.host.ws ? [room.host.ws, ...others(room)] : others(room);
}

// Tell everyone who's here. The guest's seat is "empty", "here" or "away".
function announce(room) {
  const guest = !room.guest ? 'empty' : room.guest.ws ? 'here' : 'away';
  for (const ws of everyone(room)) {
    send(ws, { type: 'presence', host: !!room.host.ws, guest, watching: room.observers.size });
  }
}

function newSeat(ws) {
  return { token: crypto.randomBytes(16).toString('hex'), ws, timer: null };
}

function takeSeat(room, role, ws) {
  const seat = room[role];
  clearTimeout(seat.timer);
  const old = seat.ws;
  seat.ws = ws;
  if (old && old !== ws) {
    old.room = null;
    old.close(CLOSE_REPLACED, 'Opened somewhere else.');
  }
}

function enter(room, role, ws) {
  ws.room = room;
  ws.role = role;
}

// Ask the host for a snapshot for `ws`, and hold the guest's messages to it
// until that arrives.
function requestSync(room, ws) {
  ws.held = [];
  send(room.host.ws, { type: 'sync', id: ws.id, role: ws.role });
}

function closeRoom(room, reason) {
  rooms.delete(room.code);
  clearTimeout(room.host.timer);
  if (room.guest) clearTimeout(room.guest.timer);
  for (const ws of everyone(room)) {
    ws.room = null;
    ws.close(CLOSE_ROOM_ENDED, reason);
  }
}

// `ws` is gone from its room, for good (`left`) or perhaps not.
function depart(ws, left) {
  const room = ws.room;
  if (!room) return;
  ws.room = null;
  if (ws.role === 'observer') {
    room.observers.delete(ws);
  } else if (ws.role === 'host') {
    if (left) {
      closeRoom(room, 'The host ended the game.');
      return;
    }
    room.host.ws = null;
    room.host.timer = setTimeout(() => closeRoom(room, "The host didn't come back."), HOST_GRACE_MS);
  } else if (left) {
    room.guest = null;
  } else {
    room.guest.ws = null;
    room.guest.timer = setTimeout(() => {
      room.guest = null;
      announce(room);
    }, GUEST_GRACE_MS);
  }
  announce(room);
}

function create(ws) {
  if (rooms.size >= MAX_ROOMS) {
    fail(ws, 'busy', 'The server is full. Try again later.');
    return;
  }
  const room = { code: makeCode(), host: newSeat(ws), guest: null, observers: new Set() };
  rooms.set(room.code, room);
  enter(room, 'host', ws);
  send(ws, { type: 'joined', code: room.code, role: 'host', token: room.host.token });
  announce(room);
}

function join(ws, envelope) {
  const code = String(envelope.code || '').trim().toUpperCase();
  const room = rooms.get(code);
  if (!room) {
    fail(ws, 'no_room', 'That game has ended, or the link is wrong.');
    return;
  }
  const token = typeof envelope.token === 'string' ? envelope.token : '';

  if (token && token === room.host.token) {
    // Whatever the old connection last did, the others pause until synced.
    if (room.host.ws) {
      send(room.guest && room.guest.ws, { type: 'presence', host: false, guest: 'here', watching: room.observers.size });
    }
    takeSeat(room, 'host', ws);
    enter(room, 'host', ws);
    send(ws, { type: 'joined', code, role: 'host', token });
    announce(room);
    // It may have missed moves while it was away, so its game goes to all.
    for (const other of others(room)) requestSync(room, other);
    return;
  }

  if (token && room.guest && token === room.guest.token) {
    takeSeat(room, 'guest', ws);
    enter(room, 'guest', ws);
  } else if (!room.guest && !envelope.watch) {
    room.guest = newSeat(ws);
    enter(room, 'guest', ws);
  } else {
    if (room.observers.size >= MAX_OBSERVERS) {
      fail(ws, 'busy', 'Too many people are watching this game.');
      return;
    }
    room.observers.add(ws);
    enter(room, 'observer', ws);
  }
  send(ws, {
    type: 'joined', code, role: ws.role,
    token: ws.role === 'guest' ? room.guest.token : '',
  });
  announce(room);
  requestSync(room, ws);
}

function relay(ws, envelope) {
  const room = ws.room;
  if (ws.role === 'observer') {
    fail(ws, 'observer', "Observers can't play.");
    return;
  }
  const message = { type: 'msg', from: ws.role, data: envelope.data };

  if (ws.role === 'guest') {
    // Made on a board that a snapshot is about to replace: the host must not
    // count a move its guest is about to lose.
    if (ws.held) return;
    send(room.host.ws, message);
    for (const observer of room.observers) {
      if (!observer.held) {
        send(observer, message);
      } else if (observer.held.length < MAX_HELD) {
        observer.held.push(message);
      }
    }
    return;
  }

  // A snapshot for one person: then whatever the guest did after it.
  if (envelope.to !== undefined) {
    const target = others(room).find((other) => other.id === envelope.to);
    if (!target || !target.held) return;
    send(target, message);
    const held = target.held;
    target.held = null;
    for (const later of held) send(target, later);
    return;
  }
  // Anyone still waiting for a snapshot will find this move already in it.
  for (const other of others(room)) {
    if (!other.held) send(other, message);
  }
}

const wss = new WebSocketServer({ port: PORT, maxPayload: MAX_PAYLOAD });
wss.on('listening', () => console.log(`Tic Tac Toe relay listening on :${wss.address().port}`));

// Heartbeat — drop sockets that go silent for >60s. Cheap insurance against
// orphaned rooms when a client's network dies without a clean close.
setInterval(() => {
  for (const ws of wss.clients) {
    if (ws.isAlive === false) {
      ws.terminate();
      continue;
    }
    ws.isAlive = false;
    try { ws.ping(); } catch (e) { /* ignore */ }
  }
}, 30000);

wss.on('connection', (ws) => {
  ws.id = nextId++;
  ws.isAlive = true;
  ws.room = null;
  ws.role = null;
  // Messages waiting for this client's snapshot, or null once it has it.
  ws.held = null;

  ws.on('pong', () => { ws.isAlive = true; });

  ws.on('message', (raw) => {
    let envelope;
    try {
      envelope = JSON.parse(raw.toString('utf8'));
    } catch (e) {
      fail(ws, 'bad_message', 'malformed JSON');
      return;
    }
    if (!envelope || typeof envelope !== 'object') {
      fail(ws, 'bad_message', 'envelope must be an object');
      return;
    }

    switch (envelope.type) {
      case 'create':
      case 'join':
        if (ws.room) {
          fail(ws, 'bad_message', 'already in a room');
        } else if (envelope.type === 'create') {
          create(ws);
        } else {
          join(ws, envelope);
        }
        break;
      case 'msg':
        // Without a room, it was sent just as the room closed: drop it.
        if (ws.room) relay(ws, envelope);
        break;
      case 'leave':
        depart(ws, true);
        break;
      default:
        fail(ws, 'bad_message', `unknown type: ${envelope.type}`);
    }
  });

  ws.on('close', () => depart(ws, false));

  ws.on('error', (err) => {
    console.error('socket error:', err.message);
  });
});
