# Online

How the game reaches a server: the layers of `src/net/`, the one interface in front of any server,
the client the game talks to, the time source, and the in-process fake that stands in for the
server until there is one. The design and the slices still to come are in
`docs/plans/online-seam.md`; the server's rules, which are core code, have their own reference file
(`online-rules.md`).

**Built so far**: the interface's sessions, storage, RPCs and socket; the host's side of the same;
the fake with its latency, faults, limits and file; the client's session and status; the time
source. Nothing shows in the game yet. Groups, chat, leaderboards and notification lists join the
interface and the host with the features that use them.

## The layers

| Folder | Holds | Depends on |
| --- | --- | --- |
| `src/net/` | `Backend` (the interface), `BackendResult`, `OnlineSession`, `OnlineClient`, `TimeSource` | core |
| `src/net/host/` | `OnlineHost` and its stores (`HostStorage`): the server's side, plain logic | core, and the interface's constants and results |
| `src/net/local/` | `LocalBackend`, the in-process fake, and `FaultPlan` | host |

- `src/net/` never reads `src/game/`, and `src/core/` never reads either.
- **The game layer talks to `OnlineClient` only.** Nothing but the client calls a `Backend`, which is
  the swap point beneath it. No screen awaits a call: it can close before the answer comes, and a
  coroutine resuming on a freed node is an engine error. The client awaits, keeps what it learned
  and emits signals.
- **The client changes no base.** `PlacementController` stays the only caller of
  `BaseState.apply()`: a command the server sends goes through `placement.apply_online(command)`,
  and every command of the player's that applied is told by `placement.command_applied(command, at)`,
  which is what a server will hear of.
- **The host is pure**: `RefCounted`, no Node, socket, file or clock; the time comes in with each
  request. It holds no rules of the game. An RPC's handler reads stored objects, asks the rules in
  `src/core/online/`, and writes what they give ("stored objects in, writes out"), so the same rules
  can serve the real server from a process that keeps nothing.

`main.gd` makes the `TimeSource`, then the backend (**Which backend**), then the `OnlineClient`
(`main.online`), a child that lives as long as `main`.

## The interface: `Backend`

A `Node`, because every implementation has a queue or a socket to poll. Every call is a coroutine
giving a `BackendResult`; it can fail, and its answer never comes in the frame of the call, except on
a closed backend. Payloads are JSON: string keys, `[x, y]` for a cell, whole numbers up to 2^53 − 1
(they come back as ints, `Catalog.ints`).

By default each call is one request of the host's shape through the one abstract `_send`, which is all
an implementation in front of an `OnlineHost` writes. An adapter with a protocol of its own overrides
the calls.

The calls, and the Nakama ones that will implement them. The concepts, shapes and limits were checked
against Nakama 3.43.1 on 2026-12-26; an entry marked † is from general knowledge and is to be
checked when the adapter is written.

| Call | Payload of the answer | Nakama | Over |
| --- | --- | --- | --- |
| `authenticate(device_id, create, username)` | the session's fields (`OnlineSession`) | AuthenticateDevice †; user id, name and expiry are claims in the token | HTTP |
| `refresh_session(refresh_token)` | the same, a new pair | SessionRefresh † | HTTP |
| `read_objects(ids)` | `{"objects": [...]}`, the readable ones | ReadStorageObjects † | HTTP |
| `write_objects(objects)` | `{"objects": [{collection, key, user_id, version}]}` | WriteStorageObjects †, a batch written whole or not at all † | HTTP |
| `list_objects(collection, user_id, limit, cursor)` | `{"objects": [...], "cursor"}` | ListStorageObjects † | HTTP |
| `call_rpc(id, body)` | the function's own, with `server_time` | Rpc: an id and a JSON string each way | HTTP |
| `open_socket()` | `{}` | the socket's connect | socket |

| Signal | When | Nakama |
| --- | --- | --- |
| `socket_opened`, `socket_closed(reason)` | the socket opened, or ended for any reason | the socket's open and close |
| `notification_received(notice)` | a live notification: `{id, subject, content, code, sender_id, create_time}` | the socket's notifications |

`token` is the session's token, which every call carries. `close()` answers every call still waiting,
`offline` or, for one the server had run, `timeout`, and every later one at once; leaving the tree or
being freed does it too.

### Errors

`BackendResult` is `{ok, code, message, payload, server_time}`. Nakama's HTTP and socket errors use
different enums, so every backend normalises its own to these codes:

| Code | Means |
| --- | --- |
| `offline` | The server was not reached; the call did nothing. |
| `timeout` | No answer came. **The call may have taken effect**: a changing one is repeated with its `request_id`. |
| `unauthenticated` | No session, or an expired one. |
| `denied`, `not_found`, `exists`, `invalid`, `too_large`, `rate_limited`, `internal` | As they read. |
| `conflict` | A conditional write lost: the object is not at the version named. |
| `rejected` | A rule refused; `message` is the rule's own code. |

Nakama reports a lost version and a refused permission as one kind of error with two messages †, so
the adapter tells `conflict` from `denied` by the message.

### Limits

They are the transport's, not balance, so they are constants in `src/net/` and not data. The fake
holds the game to them, so nothing comes to depend on more.

| Limit | Value | Where |
| --- | --- | --- |
| A request over HTTP | 256 KB of JSON text | `Backend.MAX_HTTP_BYTES` |
| A message on the socket | 4,096 bytes | `Backend.MAX_SOCKET_BYTES` |
| A page of a list | 1 to 100 entries | `Backend.MAX_PAGE` |
| A request's nesting; what a host wrote (an answer, its file) | 32 objects and lists deep; 64 | `Backend.MAX_DEPTH`, `MAX_HOST_DEPTH` |
| A character in a string | no control character but tab, line feed and carriage return | `Backend.holds_controls` |
| A number in either | finite, at most 2^53 − 1 either way of zero: past it two whole numbers read as one | `Backend.MAX_NUMBER` |
| A token, a refresh token | 60 s, 3,600 s | `OnlineHost.TOKEN_SECONDS`, `REFRESH_SECONDS` |
| A device id; any other name, id, version or `request_id` | 10 to 128 characters †; 1 to 128 † | `Backend.DEVICE_ID_MIN`, `TEXT_MAX` |

**Text becomes an object in one place**, `Backend.read_json`, for every transport and the files. It
refuses text nested too deep or with a number out of range before anything walks it, level by level
and never by recursion, and a refused request is `invalid`. The reason is a crash, not tidiness: a
GDScript function that calls itself over a payload (`Catalog.ints`) ends the process with no script
error at about 350 levels on a worker thread, which 700 bytes can hold. The engine's own calls were
tried there on 4.7.2: `JSON.parse` takes 1,024 levels and refuses more as an error,
`JSON.stringify` writes whatever the parser gave, and `duplicate(true)` stops at 100 with an error
logged. So whatever comes after `read_json` may recurse over a request; nothing may before it.

It refuses control characters too, before the engine's parser sees the text: U+0000 to U+001F but tab,
line feed and carriage return, and U+007F, in a key or a value, raw or as an escape. The engine writes
a vertical tab as `\v`, which its own parser does not take, so one in a name made the host's whole file
unreadable; and it logs a line for each `\u0000` it parses.

## The client: `OnlineClient`

`status` is `OFF` (no backend, for good), `CONNECTING`, `ONLINE` or `OFFLINE`, told by
`status_changed`; `session` is who is signed in, kept while offline.

- **Connecting**: it signs in with this device's id, asks for the server's time (`ping`), and opens
  the socket.
- **The beat**: online, it pings every 45 s (`BEAT_SECONDS`), which keeps the time and finds a server
  that has gone. A socket that closes says so at once.
- **Offline**: the game plays on. It tries again after 2 s, then 4, 8, 16, 32 and every 60 s. `wake()`
  makes the next beat or attempt due now; so does the app being resumed.
- **Tokens**: one within 10 s of its end is renewed before a call uses it; one the server no longer
  knows signs in afresh and the call is made once more. A sign-in refused, for whatever reason, ends
  the session.
- **The device's id** is random, made on the first run and kept in `device.json`. Losing the file is a
  new account, and so is one that is unreadable or holds an id no server would take: it is replaced.
- **Cost**: a frame costs one reading of the engine's counter and three comparisons, online or not
  (about 0.15 µs on the development Mac), and allocates nothing. Without a backend, `_process` is off.

## Time: `TimeSource`

The game's one clock (`main.time_source`); `now()` is handed to everything that needs unix seconds,
`PlacementController.clock` included.

| Case | `now()` |
| --- | --- |
| In a session | The last server time heard, plus the time run since by the engine's counter: changing the device's clock does nothing. |
| Out of one | On from where the session's clock stood as it was lost, by the device's clock; the device's own before any session. |
| The server is ahead | Jumps forward; the base takes it as offline progress. |
| The server is behind by 30 s or less (`HOLD_SECONDS`) | Stands still until the server catches up. |
| Behind by more | Stands still too, and emits `rebase_needed(server_time)`: the base's times would have to move back by the difference. Nothing listens yet. |

The correction is taken as the session is lost, not when the server was last heard, so a device's clock
changed while the game runs in a session changes nothing after it either.

**Sleep.** The engine's counter may stand still while a phone sleeps. `main` tells the source when the
app is paused and when it resumes (`paused()`, `resumed()`), and a session's clock is moved on by what
the device's clock ran across the pause beyond the counter, when that is more than a second. A phone
that slept wakes at the right time, with a network or without.

**What a changed device clock can still do.** Set back, nothing: the pause adds nothing, and time never
runs backwards. Set forward while the app is paused, it cannot be told from a sleep, so the game runs
ahead by that much until the server is next heard, at the latest a beat after waking when there is a
network; then it holds and asks for a rebase, and what was started or paid in between has had the time.
Offline the device's clock is trusted, so moving it forward does the same, as it does with no server at
all. Set forward while the game runs in a session, nothing.

It never runs backwards. The server's time comes only with an RPC's answer, since Nakama has no
standard server clock. `override` replaces every clock with a callable: the harness's
(`testing-tools.md`). `device_now()` is the device's own clock, or the override, and is what the fake
runs its server on.

## The host: `OnlineHost`

`answer(text, at)` takes a request as JSON text, `{"token", "call", "args"}`, and gives the answer as
JSON text, `{"ok": true, "payload"}` or `{"ok": false, "code", "message"}`; any transport passes text
through it. Inside, `user_of(token, at)` finds the user and `handle(user_id, request, at)` runs the
request. `take_pushes()` gives what `push(user_id, notice)` queued. One request runs at a time.

**Every argument is checked** for its type and its length before it is used, and anything else is
`invalid`; nothing is turned into text to pass for it.

**Whatever is stored can be loaded.** One set of checks stands before a client's write, before the
server's own (`put`) and before what a file gives back: names and owners of one line and within their
length, values of JSON's own types that read back as they were (`Backend.is_plain`). What the server's
own code gets wrong is refused with an error in the log. A handler's answer is held to the same shape
the file is, and becomes `internal` when it is not.

- **Accounts**: one a device id; names are unique, and one not given is the first free `Colonist0001`
  on from the count of accounts.
- **Tokens**: HMAC-SHA256, keyed by the host's secret, over the user id, the time and a running count,
  all of which others can know; the secret they cannot. The host has no randomness of its own: it is
  given the secret as it is created, without which it answers nothing, and keeps it in its file. An empty
  token is nobody's. The fake makes one of 32 bytes from the
  engine's cryptographic source for a new server. Tokens are looked up, not decoded, and not saved, so
  a client signs in again after a restart. A refresh token stays good until it expires, so a refresh
  whose answer was lost can be repeated.
- **RPCs**: `add_rpc(id, handler)`, the handler taking `(user_id, payload, at)` and giving
  `OnlineHost.success(body)` or `failure(code, message)`. A payload with a `request_id` runs once a user
  and function: the last 32 answers a user are kept, saved with the host, and given again. Only `ping` is built in.
- **Storage** (`HostStorage`), by Nakama's rules: an object is addressed by collection, key and owner,
  the owner `""` for one that is the server's own, as an attack is (Nakama's system user †);
  its value is a JSON object and its `version` a hash of it. Read permission is 0 nobody, 1 the owner
  (default), 2 everyone; write is 0 nobody, 1 the owner (default). A write's `version` is `""` for any,
  `"*"` to create only, or the version it replaces; a batch is written whole or not at all. Missing and
  unreadable objects are left out of a read alike. A list is in key order, its cursor the last
  address given, compared and never decoded. The server's side reads and writes anything (`find`,
  `put`).
- **Reserved collections**: `base`, `player`, `guard`, `attacks` and `battle_log`, the online rules'
  stored objects (`online-rules.md`, **The stored objects**; `HostStorage.RESERVED`, and
  `storage.reserved` takes more). Only the server's side writes them; a
  client's write is `denied`. Whatever the game trusts is kept in one, because permissions do not say
  who made an object: a client may store one of its own with write 0, here as in Nakama. The real
  server holds the rule with a before-hook on storage writes †.
- **The file** (`to_dict`, `from_dict`): `from_dict` gives null for another version or for any part
  that is not of the shape `to_dict` writes.

## The fake: `LocalBackend`

An `OnlineHost` in the game's own process, reached only as JSON text both ways.

- Requests run one at a time, in order, each on a `WorkerThreadPool` task: a server's work (a battle
  run again to verify it) would stall a frame. The main thread touches the host only between tasks. A
  handler added with `add_rpc` runs on that thread, so it reads only what nothing else changes.
- Answers come from `pump()`, which `_process` calls. Processing stops when nothing waits, so an idle
  fake costs nothing a frame.
- Its file is written by a task 10 s after a change, and at once when the app is paused or the node
  goes. A change counts as unsaved until a write has worked; one that fails is tried again every 10 s.
  A file that is unreadable, of another version or of another shape gives a new server, with a
  warning, and is written over. What is about to be written is first read as the next start will read
  it; a text that could not be is not written, with an error, and the file stays as it was.

### Faults

A `FaultPlan` says how long each request takes and which fail, both drawn from one `SeededRng` as the
request is sent, so a seed gives the same faults for the same requests however their answers overlap:

| Field | What |
| --- | --- |
| `latency_min`, `latency_max` | A request's wait before it reaches the host, ms. |
| `fail_per_mille` | Requests in a thousand that never reach the host (`offline`). |
| `lose_per_mille` | Requests in a thousand that take effect and whose answers are lost (`timeout`, given without a further wait). |
| `next` | Outcomes the next requests sent take before any is drawn. |
| `down` | No server at all; `LocalBackend.set_down(true)` closes the socket with it, and the answer to a request the server was at work on is lost. |

Played, the fake takes 80 to 250 ms and fails nothing (`FaultPlan.played`);
`--backend-faults=seed=7,latency=80-250,fail=20,lose=10` sets another plan. The harness gives it no
latency and no faults.

## Which backend

| Run | Backend |
| --- | --- |
| A debug build | the fake |
| A release build | none, until there is a server: no player ever meets the fake as one |
| `--backend=local`, `--backend=off` | what it says, in either |
| `--backend=ws://...` | reserved for the loopback server; a warning, and none |

The fake's file is `backend.json` and the device's `device.json`, both beside the save as
`settings.cfg` is, so a run with `--save-path` has its own. They are not part of the save. Both, and
the save, are written through `AtomicFile` (`src/atomic_file.gd`): a temporary file beside the real
one, read back and compared, that then takes its name. A game killed or a disk filled in the middle of
a write leaves the file as it was. It is no guard against the power failing.

## Tests

`test/net/`: `test_time_source.gd`, `test_online_host.gd`, `test_local_backend.gd` and
`test_online_client.gd`. The runner has no frames, so `test/support/net.gd` pumps a backend's queue
to an answer. The `online_session` harness scenario runs the session in the game, through an outage
and back.
