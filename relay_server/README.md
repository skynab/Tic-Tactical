# Tic Tac Toe Relay Server

A small WebSocket relay for online Tic Tac Toe. It seats people in a "room" and forwards JSON game messages between them: one Node.js file, one in-memory `Map`, no database.

The one who opens a room is the **host** (X), the first to join is the **guest** (O), and everyone after that is an **observer**, who receives the game but can't send to it. The relay never inspects game state.

## Local development

You'll need [Node.js 18+](https://nodejs.org).

```
cd relay_server
npm install
npm start
```

The server listens on `ws://localhost:8080`, and `npm test` runs its tests.

- **Web build:** one served from `localhost` uses the local relay by itself. Open it, press **Host**, and open the link it gives you in more tabs. Browsers pause tabs that aren't in front, so bring the host's forward for new people to get in.
- **Desktop or editor:** start the game with the environment variable `TICTACTICAL_RELAY` set to `ws://localhost:8080`, in two windows.

## Deploying for free

For two-friends-on-the-internet play, the relay needs to live on a public host. Three options that have a free tier and zero-config WebSocket support:

### Fly.io (recommended)

1. Install the Fly CLI: <https://fly.io/docs/hands-on/install-flyctl/>
2. From this folder, run `fly launch` and accept the prompts (skip Postgres, skip Redis, accept the Dockerfile). Fly will detect the `Dockerfile` and deploy.
3. After deploy, `fly status` shows your URL. Use the `wss://` form of it (e.g. `wss://my-tictactoe-relay.fly.dev`) as the `RELAY_URL` in Godot.

Fly's free tier easily covers a tic-tac-toe relay; the app idles to zero RAM when nobody's connected.

### Railway

1. Create a new project at <https://railway.com> (formerly railway.app).
2. Connect the GitHub repo containing this folder; Railway will auto-detect Node and deploy.
3. Set the *Root Directory* to `relay_server` in the service settings so it doesn't try to build the Godot project.
4. Railway gives you a public URL — use the `wss://...` form as `RELAY_URL`.

### Render

1. Create a new **Web Service** at <https://render.com> from your GitHub repo.
2. Set *Root Directory* to `relay_server`, *Build Command* to `npm install`, *Start Command* to `node server.js`.
3. Free instances spin down after ~15 minutes of inactivity, so the first connect after a quiet period takes ~30 seconds while the dyno wakes up. Fine for casual play.

Whichever you choose, set `RELAY_URL` in `tictactoe/Multiplayer.gd` to its `wss://` address and push, which redeploys the game.

Run **one instance only**: rooms live in memory, so two people sent to different instances would never meet. (On Fly.io, `fly scale count 1`; it starts two by default.)

`HOST_GRACE_MS` and `GUEST_GRACE_MS` set how long a seat is held for someone whose connection dropped (default five minutes and one).

## Wire format

All messages are single-frame UTF-8 JSON. Client → server envelopes:

| `type`   | Other fields             | Meaning |
| -------- | ------------------------ | ------- |
| `create` | —                        | Open a fresh room, with me as its host. |
| `join`   | `code`, `token`, `watch` | Let me into this room. A `token` from an earlier `joined` takes that seat back; `watch: true` makes me an observer even if the guest's seat is free. |
| `msg`    | `data`, `to`             | Forward `data` to everyone else. From the host, `to` answers a `sync` and goes to that one person. |
| `leave`  | —                        | Give up my place. When the host does, the room closes. |

Server → client envelopes:

| `type`     | Other fields                | Meaning |
| ---------- | --------------------------- | ------- |
| `joined`   | `code`, `role`, `token`     | You're in, as `host`, `guest` or `observer`. |
| `presence` | `host`, `guest`, `watching` | Who's here now: whether the host is, whether the guest's seat is `here`, `away` or `empty`, and how many observers. |
| `sync`     | `id`, `role`                | (Host only) Send this person the whole game. |
| `msg`      | `from`, `data`              | A game message from the `host` or the `guest`. |
| `error`    | `code`, `message`           | Something went wrong: `no_room`, `busy`, `observer` or `bad_message`. |

Until the host answers a `sync`, that person gets nothing else; the guest's moves are kept and follow the snapshot, so nothing is missed or played twice.

The relay closes a connection with code `4000` when the room has ended and `4001` when the same seat was opened somewhere else. After any other close, the client reconnects with its token.
