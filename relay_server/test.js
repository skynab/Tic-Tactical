// Runs the relay on a spare port and talks to it as several players.
//   npm test
const test = require('node:test');
const assert = require('node:assert');
const { spawn } = require('node:child_process');
const { WebSocket } = require('ws');

let server;
let url;

test.before(async () => {
  server = spawn(process.execPath, [`${__dirname}/server.js`], {
    env: { ...process.env, PORT: '0', HOST_GRACE_MS: '400', GUEST_GRACE_MS: '200' },
    stdio: ['ignore', 'pipe', 'inherit'],
  });
  const line = await new Promise((resolve) => server.stdout.once('data', (d) => resolve(String(d))));
  url = `ws://localhost:${line.match(/:(\d+)/)[1]}`;
});
test.after(() => server.kill());

// A client that keeps what it's sent; next(type) waits for one of a kind.
async function client(first) {
  const ws = new WebSocket(url);
  const inbox = [];
  let wake = () => {};
  ws.on('message', (raw) => { inbox.push(JSON.parse(raw)); wake(); });
  const closed = new Promise((resolve) => ws.on('close', (code) => resolve(code)));
  await new Promise((resolve) => ws.on('open', resolve));
  const me = {
    ws, inbox, closed,
    send: (obj) => ws.send(JSON.stringify(obj)),
    async next(type, match = () => true) {
      const deadline = Date.now() + 2000;
      for (;;) {
        const i = inbox.findIndex((m) => m.type === type && match(m));
        if (i >= 0) return inbox.splice(i, 1)[0];
        const left = deadline - Date.now();
        if (left <= 0) throw new Error(`no "${type}"; inbox: ${JSON.stringify(inbox)}`);
        await new Promise((resolve) => { wake = resolve; setTimeout(resolve, left); });
      }
    },
  };
  me.send(first);
  return me;
}

async function hostRoom() {
  const host = await client({ type: 'create' });
  const { code, token, role } = await host.next('joined');
  assert.equal(role, 'host');
  return { host, code, token };
}

// Join, and have the host answer the sync.
async function enter(host, code, extra = {}) {
  const who = await client({ type: 'join', code, ...extra });
  who.joined = await who.next('joined');
  const sync = await host.next('sync');
  host.send({ type: 'msg', to: sync.id, data: 'snapshot' });
  assert.equal((await who.next('msg')).data, 'snapshot');
  return who;
}

test('the first to join plays and the rest watch', async () => {
  const { host, code } = await hostRoom();
  const guest = await enter(host, code.toLowerCase());
  const a = await enter(host, code);
  const b = await enter(host, code);
  assert.deepEqual([guest, a, b].map((c) => c.joined.role), ['guest', 'observer', 'observer']);
  await host.next('presence', (m) => m.guest === 'here' && m.watching === 2);

  host.send({ type: 'msg', data: 1 });
  guest.send({ type: 'msg', data: 2 });
  for (const watcher of [a, b]) {
    const got = [await watcher.next('msg'), await watcher.next('msg')];
    assert.deepEqual(got.map((m) => [m.from, m.data]).sort(), [['guest', 2], ['host', 1]]);
  }
  assert.equal((await guest.next('msg')).data, 1);
  assert.equal((await host.next('msg')).data, 2);

  a.send({ type: 'msg', data: 'cheat' });
  assert.equal((await a.next('error')).code, 'observer');
  assert.ok(!host.inbox.some((m) => m.type === 'msg'));
});

test("a move made during a snapshot arrives after it, once", async () => {
  const { host, code } = await hostRoom();
  const guest = await enter(host, code);
  const watcher = await client({ type: 'join', code });
  const sync = await host.next('sync');
  host.send({ type: 'msg', data: 'in the snapshot' });
  guest.send({ type: 'msg', data: 'after it' });
  await host.next('msg');
  host.send({ type: 'msg', to: sync.id, data: 'snapshot' });
  assert.equal((await watcher.next('msg')).data, 'snapshot');
  assert.equal((await watcher.next('msg')).data, 'after it');
  assert.ok(!watcher.inbox.some((m) => m.type === 'msg'));
});

test('a dropped guest gets the seat back, and only with the token', async () => {
  const { host, code } = await hostRoom();
  const guest = await enter(host, code);
  guest.ws.terminate();
  await host.next('presence', (m) => m.guest === 'away');
  const stranger = await enter(host, code);
  assert.equal(stranger.joined.role, 'observer');
  const back = await enter(host, code, { token: guest.joined.token });
  assert.equal(back.joined.role, 'guest');
});

test('a seat left empty goes to the next to join', async () => {
  const { host, code } = await hostRoom();
  const guest = await enter(host, code);
  guest.send({ type: 'leave' });
  await host.next('presence', (m) => m.guest === 'empty' && m.watching === 0 && m.host);
  assert.equal((await enter(host, code, { watch: true })).joined.role, 'observer');
  const second = await enter(host, code);
  assert.equal(second.joined.role, 'guest');
  second.ws.terminate();
  await host.next('presence', (m) => m.guest === 'away');
  await host.next('presence', (m) => m.guest === 'empty');
});

test('a dropped host comes back and syncs everyone', async () => {
  const { host, code, token } = await hostRoom();
  const guest = await enter(host, code);
  await enter(host, code);
  host.ws.terminate();
  await guest.next('presence', (m) => !m.host);
  const back = await client({ type: 'join', code, token });
  assert.equal((await back.next('joined')).role, 'host');
  const roles = [(await back.next('sync')).role, (await back.next('sync')).role];
  assert.deepEqual(roles.sort(), ['guest', 'observer']);
  // The guest's board is about to be replaced, so its move doesn't count.
  guest.send({ type: 'msg', data: 'too early' });
  guest.send({ type: 'nonsense' });
  await guest.next('error');
  assert.ok(!back.inbox.some((m) => m.type === 'msg'));
});

test('taking a seat from another tab closes the old one for good', async () => {
  const { host, code, token } = await hostRoom();
  const second = await client({ type: 'join', code, token });
  await second.next('joined');
  assert.equal(await host.closed, 4001);
});

test('the room ends when the host leaves or never returns', async () => {
  for (const leave of [true, false]) {
    const { host, code } = await hostRoom();
    const guest = await enter(host, code);
    if (leave) host.send({ type: 'leave' }); else host.ws.terminate();
    assert.equal(await guest.closed, 4000);
    const late = await client({ type: 'join', code });
    assert.equal((await late.next('error')).code, 'no_room');
  }
});
