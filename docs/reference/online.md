# Online

How the game reaches a server: the layers of `src/net/`, the one interface in front of any server,
the client the game talks to, the time source, and the in-process fake that stands in for the
server until there is one. The design and the slices still to come are in
`docs/plans/online-seam.md`; the server's rules, which are core code, have their own reference file
(`online-rules.md`).

**Built so far**: the interface's sessions, storage, RPCs and socket; the host's side of the same; the fake
with its latency, faults, limits and file; the client's session and status; the time source; an attack on
another player's base in the host and the client, among the fake's simulated players; the loopback server,
the same host in a process of its own, on which two games meet; that attack in the game (**In the game**);
the simulated players' raids on a player who is away; and alliances and their chat, revenge, the league's board, units
given and wars between alliances in the host, the client and the game.

## The layers

| Folder | Holds | Depends on |
| --- | --- | --- |
| `src/net/` | `Backend` (the interface), `BackendResult`, `OnlineSession`, `OnlineClient` and its parts for the chat, units given and wars, `OnlineChat`, `OnlineDonations` and `OnlineWars`, `TimeSource`, `OnlineApi`, the words the client and the server's functions share, `OnlineShapes`, the shape of every answer the client reads, and what the fake and the loopback server share: `FaultPlan`, what goes wrong, and `HostWork`, one request run on a worker and written to the host's file, the one thing here that knows that file | core; `HostWork` the host |
| `src/net/host/` | `OnlineHost` and its stores (`HostStorage`), and the online game's functions on it (`OnlineRpcs`): the server's side, plain logic; and `SimulatedWorld`, the players a stand-in may be filled with | core, and the interface's constants and results |
| `src/net/local/` | `LocalBackend`, the in-process fake | host, core |
| `src/net/loopback/` | `LoopbackServer`, the host behind a socket; `LoopbackBackend`, its client; `LoopbackWire`, what the two agree on | host, core |

- `src/net/` never reads `src/game/`, and `src/core/` never reads either.
- **The game layer talks to `OnlineClient` only.** Nothing but the client calls a `Backend`, which is
  the swap point beneath it. No screen awaits a call: it can close before the answer comes, and a
  coroutine resuming on a freed node is an engine error. The client awaits, keeps what it learned
  and emits signals.
- **The client changes no base.** `PlacementController` stays the only caller of
  `BaseState.apply()`: the server's commands go out through `online.base_events`, and `main` applies
  each with `placement.apply_online(command)`. Every command of the player's that applied is told by
  `placement.command_applied(command, at)`, which the client listens to (`note_command`).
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
| `list_notifications(limit, cursor)`, `delete_notifications(ids)` | `{"notifications": [...], "cursor"}`, the kept ones, oldest first; `{}` | ListNotifications, DeleteNotifications | HTTP |
| `open_socket()` | `{}` | the socket's connect | socket |
| `join_channel(room)` | `{"channel_id"}` | ChannelJoin, a room (type 1), `persistence` true, `hidden` false | socket |
| `send_message(channel_id, content)` | `{"channel_id", "message_id", "create_usec"}` | ChannelMessageSend, the content as JSON text | socket |
| `list_messages(channel_id, limit)` | `{"messages": [...]}`, the newest first | ListChannelMessages, with `forward` false and the limit always sent: left out they are true and 1 (`api_channel.go:60`) | HTTP |

| Signal | When | Nakama |
| --- | --- | --- |
| `socket_opened`, `socket_closed(reason)` | the socket opened, or ended for any reason, told before the calls it takes with it are answered | the socket's open and close |
| `notification_received(notice)` | a live notification: `{id, subject, content, code, sender_id, create_time}` | the socket's notifications |

| `message_received(message)` | a line of a channel this socket has joined, its own too, before or after the answer to its sending: `{channel_id, message_id, sender_id, username, content, create_usec}` | the socket's ChannelMessage; the sender `""` stands for the nil user id |

**A channel's lines** are in the order of `create_usec`, unix time in microseconds, then `message_id`. Nakama sends a
live line with its clock's full time and stores it in microseconds (`core_channel.go:302`, the column a
`TIMESTAMPTZ`), so the adapter cuts both to those. The list takes no cursor: nothing goes further back than one
page. Nakama's own can be added to the call later without changing whoever makes it now.

**No call leaves a channel, edits a line or removes one.** The server takes a player out of a room. An edit or a
removal on Nakama goes by the line's id and its sender alone (`core_channel.go:386`, `:441`), whatever channel it is
asked for through, so a player put out could still change what they said: both stay shut there.

`token` is the session's token, which every call carries. `close()` answers every call still waiting,
`offline` or, for one the server had run, `timeout`, and every later one at once; leaving the tree or
being freed does it too.

### Errors

`BackendResult` is `{ok, code, message, payload, server_time}`. Nakama's HTTP and socket errors use
different enums, so every backend normalizes its own to these codes:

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
| A request over HTTP | 256 KB of JSON text | `Backend.MAX_HTTP_BYTES`, held by the host's door |
| A message on the socket | 4,096 bytes | `Backend.MAX_SOCKET_BYTES`, the same |
| An answer | 511 KB of JSON text; a longer one is `internal` in its place | `Backend.MAX_ANSWER_BYTES`, held by the host |
| A page of a list, the ids of a read | 1 to 100 entries, 100 at most | `Backend.MAX_PAGE` |
| A room's name | 1 to 64 bytes, one line | `HostChannels.NAME_BYTES` |
| A room's lines held and kept | the newest 100 | `OnlineApi.CHAT_KEPT` |
| A request's nesting; what a host wrote (an answer, its file) | 32 objects and lists deep; 64 | `Backend.MAX_DEPTH`, `MAX_HOST_DEPTH` |
| A character in a string | no control character but tab, line feed and carriage return | `Backend.holds_controls` |
| A number's text | an exponent of two digits at most, 24 digits in a row | `Backend.holds_long_numbers` |
| A number in either | finite, at most 2^53 − 1 either way of zero: past it two whole numbers read as one | `Backend.MAX_NUMBER` |
| A token, a refresh token | 60 s, 3,600 s | `OnlineHost.TOKEN_SECONDS`, `REFRESH_SECONDS` |
| A device id; any other name, id, version or `request_id` | 10 to 128 characters †; 1 to 128 † | `Backend.DEVICE_ID_MIN`, `TEXT_MAX` |

**An answer's limit is ours**, not Nakama's: a client reads answers on its main thread, where the worst text of
that length, all tiny values, takes about 0.2 s on the development Mac. The largest the game asks for, between two
maxed bases on the shipped data: a replay 37 KB (273 commands), a beginning 22 KB, a scouted base 20 KB, a page
of the log 11 KB. An event is 0.1 to 0.2 KB, so a sync's page of 500 (`OnlineApi.EVENTS_SENT`) is about 100 KB.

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

And it refuses, unread too, a number outside a string with an exponent of three digits or more, or a run of
digits longer than 24 (`Backend.MAX_DIGITS`; 2^53 − 1 has 16). The parser logs six lines for every number it
cannot hold, so a request of 258 KB full of `1e999` wrote 26 MB of log and held everybody up for more than a
second. Refused, it costs another client well under the 100 ms its test allows.

Both looks take a time that goes with the text's length, whatever is in it: the one at numbers is one walk
from end to end that steps over each string whole, at most 0.1 µs a byte on the development Mac (26 ms for a
request of 256 KB, 52 ms for a server's frame of 512 KB). Nothing in `src/net/` matches untrusted text with a
pattern that can look again at what it has seen.

## The client: `OnlineClient`

`status` is `OFF` (no backend, for good), `CONNECTING`, `ONLINE` or `OFFLINE`, told by
`status_changed`; `session` is who is signed in, kept while offline.

- **Connecting**: it signs in with this device's id, asks for the server's time (`ping`), and opens
  the socket.
- **The beat**: online, it asks the server every 45 s (`BEAT_SECONDS`), which keeps the time, finds a
  server that has gone and keeps the base in step (**The base in step**); a client with no base to
  keep, or one stopped, only pings. A socket that closes between requests ends the session at once.
- **Offline**: the game plays on. It tries again after 2 s, then 4, 8, 16, 32 and every 60 s. `wake()`
  makes the next beat or attempt due now; so does the app being resumed.
- **One request lost is not a server gone.** A call that may be repeated is made up to three
  times (`TRIES`) before the session is given up, one that changes something always with its one
  `request_id`; only a client with no base to keep gives up at one lost beat. When the socket closes under a request, as it does where one connection carries
  everything, the session stands while that request is made again, and the socket is opened again once it
  is through; the game is told `OFFLINE` only when that fails.
- **Whatever finds the server gone, the next attempt is the back-off's**, 2 s away, never the next beat's.
  It starts at 2 s again only once a session has begun whole, its first sync answered, so a server that signs
  in and answers nothing after it is asked less and less.
- **A server that takes requests and never answers** is waited for longest: 30 s a try on the loopback server's
  client, so 90 s before the game is told `OFFLINE`.
- **No answer is believed.** Each is held to the shape its function gives (`OnlineShapes`) before anything
  of it is read; one that lacks a part, or has one of another type, is that call failing with `internal`,
  and nothing of it is taken. What the values mean is refused where they are applied: `BaseState` an event,
  `BattleSim` a setup.
- **One request at a time**, in the order asked for. Every method returns at once; the answers are kept
  (`targets`, `scouted_base`, `battle_log`, `player`) and told by signals.
- **Tokens**: one within 10 s of its end is renewed before a call uses it; one the server no longer
  knows signs in afresh and the call is made once more. A sign-in refused, for whatever reason, ends
  the session.
- **The device's id** is random, made on the first run and kept in `device.json`. Losing the file is a
  new account, and so is one that is unreadable or holds an id no server would take: it is replaced.
- **Cost**: a frame costs one reading of the engine's counter and three comparisons, online or not
  (about 0.2 µs on the development Mac), and allocates nothing. Without a backend, `_process` is off.

## Time: `TimeSource`

The game's one clock (`main.time_source`); `now()` is handed to everything that needs unix seconds,
`PlacementController.clock` included.

| Case | `now()` |
| --- | --- |
| In a session | The last server time heard, plus the time run since by the engine's counter: changing the device's clock does nothing. |
| Out of one | On from where the session's clock stood as it was lost, by the device's clock; the device's own before any session. |
| The server is ahead | Jumps forward; the base takes it as offline progress. |
| The server is behind by 30 s or less (`HOLD_SECONDS`) | Stands still until the server catches up. |
| Behind by more | Stands still too, and emits `rebase_needed(server_time)`: `main` sets the base's clock back with the `rebase_clock` op (`core-economy.md`), so every timer keeps what it had left, and tells the source (`rebased`), which goes on from there. |
| The server's time is over two days from the device's clock (`BELIEVED_SECONDS`), or none | Goes on as it was: the server is not believed (below). |
| The save was made on a clock ahead of this one | `main` starts the source from the save's `now` (`start_from`): it stands there, and the first server heard is measured against it by the rows above. |

**A server's time is believed within two days of the device's clock**, either way. The base is advanced to the
time and saved so, and one far ahead, from a server that is broken or not what it seems, would finish every
timer there is and leave the base standing still for years. Honest clocks differ by a time zone or a date
set wrong. The comparison is with the device's clock as it is now, so how long a player was away does not come
into it. Past the bound `heard` refuses the time and changes nothing; the call fails, the
client is `OFFLINE` with `offline_reason` `clocks_disagree` (`OnlineApi.ERR_CLOCK`) for the game to show, and it
tries again by its back-off. A device whose own clock is further off than that plays offline until it is
set right. The harness's `override` is not held to it.

The call fails with `internal`, but one that changes something with `timeout`: the server has answered it, and
may well have done it. An attack submitted so is kept and submitted again by the next session. One begun so has
failed, as when every answer was lost: `attack_failed` with `timeout` at once, and nothing waits for a later
session. What the server began stands there until its time is up, no other attack of this player's can begin
meanwhile, and it costs the points of a defeat.

The correction is taken as the session is lost, not when the server was last heard, so a device's clock
changed while the game runs in a session changes nothing after it either.

**Sleep.** The engine's counter may stand still while a phone sleeps. `main` tells the source when the
app is paused and when it resumes (`paused()`, `resumed()`), and a session's clock is moved on by what
the device's clock ran across the pause beyond the counter, when that is more than a second. A phone
that slept wakes at the right time, with a network or without.

**What a changed device clock can still do.** Set back, nothing: the pause adds nothing, and time never
runs backward. Set forward while the app is paused, it cannot be told from a sleep, so the game runs
ahead by that much until the server is next heard, at the latest a beat after waking when there is a
network; then the base's clock is set back, and what was finished or paid in between stays.
Offline the device's clock is trusted, so moving it forward does the same, as it does with no server at
all. Set forward while the game runs in a session, nothing, but that the session ends at the next answer when
it is moved more than two days.

It never runs backward but by `rebased`. The server's time comes only with an RPC's answer, since Nakama has no
standard server clock. `override` replaces every clock with a callable: the harness's
(`testing-tools.md`). `device_now()` is the device's own clock, or the override, and is what the fake
runs its server on.

## The host: `OnlineHost`

`answer(text, at, session)` takes a request as JSON text, `{"token", "call", "args"}`, and gives the answer as
JSON text, `{"ok": true, "payload"}` or `{"ok": false, "code", "message"}`; any transport passes text
through it. Inside, `user_of(token, at)` finds the user and `handle(user_id, request, at, session)` runs the
request. `take_pushes()` gives what `push(user_id, notice)` and the channels queued. One request runs at a time.

**A connection** is `session`, a text of the transport's that the host only compares, never given to two: the loopback
server numbers its links, the fake each opening of its socket. `open_socket` ties it to a user, whose it is until the
transport says it is over (`end_session`, between requests), however it ended; then its presences are gone. A
channel's calls go by that user and not by the token, as on Nakama, and are `offline` with no socket.

**Hooks** stand in front of a call or behind it, one each (`add_before`, `add_after`), as Nakama's do. A
before-hook is given the arguments as the client sent them and gives those to go on with, or the refusal. An
after-hook hears only of what was done and changes nothing of the answer.

**Around every call** (`around`), whatever it is and whoever makes it, and around every work of the server's own (`run_own`), stands one hook,
called before anything is read and again when the call is done. The wars use it (**Wars**): it is where what falls due by the
clock is done before anything can change. On a real server it is what every function begins and ends with.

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
- **Reserved collections**: `base`, `player`, `guard`, `attacks`, `battle_log` and `inbox`, the online
  rules' stored objects (`online-rules.md`, **The stored objects**), `offers` and `away`, and those of alliances, units given and wars
  (`HostStorage.RESERVED`, and `storage.reserved` takes more). Only the server's side writes them; a
  client's write is `denied`. Whatever the game trusts is kept in one, because permissions do not say
  who made an object: a client may store one of its own with write 0, here as in Nakama. The real
  server holds the rule with a before-hook on storage writes †.
- **Channels** (`HostChannels`), by Nakama's rules for a room, and as unguarded: anybody signed in may join any
  room by its name, `hidden` and with a `persistence` of their own choosing, send to one they have joined, and list
  one they have not. Who a room is for is a hook's business (**The chat's guards**), and one forgotten fails open
  here as it would there. The newest 100 lines a room are kept, in the file; who is in a room is not. A line's
  time always rises, whatever the clock does. **Nobody is told that they were taken out**: Nakama deletes the
  presence first and sends the event of it to the sessions still in the stream (`tracker.go:400`, `:432`, `:1057`).
- **The file** (`to_text`, `from_dict`): `to_text` is everything kept, as JSON text, `""` when something in
  it could not be read back; `from_dict` takes that read back (`Backend.read_json`) and gives null for
  another version or for any part that is not of the shape `to_text` writes. The version is 2
  (`OnlineHost.SAVE_VERSION`), since the emblems, the battle log's rows and the events took American
  spellings. There is no converter from version 1: it is the development server's world, not a player's
  progress, and a converter would keep the old names in the code for good.

- **The server's own writes** go in one batch, all or none (`put_all`), each against the version it was
  read at.

## The RPCs

`OnlineRpcs` adds the online game to a host. Each function reads stored objects, asks a rule in
`src/core/online/`, and stores what it gives in one batch; it decides nothing a rule decides. A rule's
refusal is `rejected` with the rule's code (`online-rules.md`), an argument of the wrong type
`invalid`, and one a call does not take is not read. All but `target_scout`, `replay_get`, `league_board`,
`alliance_search`, `alliance_get`, `units_requests` and `war_get` take a `request_id`.

| RPC | Takes | Gives |
| --- | --- | --- |
| `base_sync` | `battle_rules`, `device`, `account`, `seq`, `rev`, `starting`, `take_over`, `known` (with a take-over of an earlier run), `base` (when it changed) | `status`: `ok` with `rev`, `player` (the card), `shield_until`, `alliance`, `alliance_requests` and `notices` (whether any wait), and in an alliance `war`, the mark of how it stands with wars (**Wars**); `events` with `events` and `more`; `conflict`; `superseded` |
| `targets_find` | `refresh` | `targets`, cards with a `seed` each; `refresh_at` |
| `target_scout` | `user_id`; `revenge`, the id of an attack to avenge, when it is one, or `war`, a war's id, for a base of it | `card`, `defender` (the setup's shape, without hidden types) |
| `attack_begin` | `battle_rules`, `user_id`; `revenge` or `war`, the same | `attack_id`, `user_id`, `setup`, `expires_at`, `battle_rules` |
| `attack_submit` | `attack_id`, `commands`, `claimed` | `outcome`, `corrected`, `events` |
| `replay_get` | `attack_id` | `attack_id`, `attacker`, `defender`, `setup` with its commands, `result`, `battle_rules` |
| `league_board` | | `top`, `around`, `me` (**The league's board**) |
| `alliance_search` | `name` (a part of it, `""` for all), `cursor` | `alliances`, 20 summaries at most in the order of their names; `cursor`, `""` on the last page |
| `alliance_get` | `alliance_id` | `view`: the summary, `roster` (each member with their card's name, Command Center, points and tier), `asking`, and once it has fought a war `wars` (`won`, `lost`, `drawn`) |
| `alliance_found` | `name`, `description`, `open`, `emblem`, `seq`, the number of the base's last event | a standing, and `events`, the charge among them |
| `alliance_join`, `alliance_cancel` | `alliance_id` | a standing |
| `alliance_leave` | | a standing |
| `alliance_accept`, `alliance_decline`, `alliance_kick` | `user_id` | a standing |
| `alliance_set_role` | `user_id`, `role` | a standing |
| `alliance_settings` | `description`, `open` | a standing |
| `units_ask` | | `request`, `ask_at` (**Units given**) |
| `units_give` | `user_id`, `asked_at`, which request of theirs; `units`, `{unit: count}`; `rev`, the stored base's as the last sync gave it | `request`, `events` |
| `units_requests` | | `requests`, `ask_at` |
| `war_get`, `war_cancel` | | how the alliance stands with wars (**Wars**) |
| `war_start` | `size` | the same |

- **The rules' stamp.** `battle_rules` (`main.battle_rules`, `BattleSim.rules_stamp`) other than the host's is
  `update_required`: the two would fight different battles.
- **What is stored** is readable by: `base` and `battle_log` their owner, `player` everyone, `guard`,
  `attacks`, `inbox`, `offers`, `away`, `alliance`, `alliance_name`, `member`, `unit_request`, `unit_bots`, `notices`, `alliance_bots`,
  `league_bots`, `alliance_war`, `war`, `war_base` and `war_member` nobody. No client writes any of them.
- **One request's objects** (`OnlineObjects`): each is read with its version, and what a rule gives goes in one
  batch, every write against the version the request read **first**, however often it read the object since, so of two requests that read the same object only one is stored
  and the other is a `conflict`. What was not read is only created (the version `*`, which Nakama takes for "if there
  is none"), so an id made from what a client sent never writes over what has it already. One host runs one request at a time and never meets it; two servers would, and
  a real server's function then begins again. With the version of the last read a change between two reads would go
  unseen: a sync that had looked at the base, then met a gift and read the base again, would store its upload over the
  gift. `test_donations.gd` runs another server's gift behind every read of an attack's beginning and its end, of both sides'
  syncs and of a raid. On Nakama a function keeps the versions of its first `storageRead` of each object and writes with those; and
  since a write is all that is checked, whatever a decision rests on and does not write has to be read after something it
  does: `attack_begin` reads the guard, which it writes, before the base.
- **Nothing is built on what a refused batch left undone.** A take-over whose attack could not be ended takes nothing; a sync
  that stores no base says how things stand only once its device is noted as the active one; and an attack does not begin over one past
  its time that is still open, whose place in the guards is the only way to it. Each is a `conflict`. A late closing refused
  otherwise leaves the attack to the next call.
- **Closing late attacks.** Nothing runs by itself. An attack past its `expires_at` is closed (`expire`)
  when either player is next touched by any of these calls, before the call goes on, and so is every
  late attack of whoever that touches in turn, the first to end first: closing one moves points.
- **Only the offered.** `target_scout` and `attack_begin` ask `Matchmaking.check_offered` first: a target
  outside the player's set is `target_not_offered`.
- **Or a revenge** (`online-rules.md`, **Revenge**). With `revenge` both ask `RevengeRules.check` in its place, on the
  row of that id in the caller's own log: the row says who may be attacked, and a `user_id` that is not its attacker
  is `no_such_defense`. The row is read again once late attacks are closed, which may put it out of the log.
  `attack_begin` writes it as avenged in its batch, against the version read. A scout for a revenge is refused for all that the
  attack would be (`AttackRules.check_begin`) but an army that is missing: while the target is shielded, online, under attack or
  out of the Command Center range, or the player has an attack open. The revenge is left. The set of
  players offered is neither asked nor used up, and a revenge fought earns no other.
- **A player's planet.** `OnlineRpcs.planet_seed(user_id)` is the `seed` of a card and of every battle
  against that player, so the planet shown is the ground fought on.
- **Offers.** A set stands until an attack begins from it, which uses all of it up, or until it is
  `offer_seconds` old (`Matchmaking.is_offer_over`); then nothing in it can be scouted or attacked.
  Another is due `refresh_seconds` after it was offered, or as soon as an attack from it was fought, one
  unit deployed at least (`refresh_seconds_left`): an attack given up at once earns nothing. Asking gives
  the set that stands; a new one when one is due and the old is over or `refresh` is asked; and nobody,
  with the time in `refresh_at`, when the old is over and none is due. The last set is passed over in the
  next while there is anybody else. An empty set uses nothing up. When a target is refused as
  `target_not_offered`, the client tells the game (`scout_failed`, `attack_failed`) and asks for the set
  that stands (`targets_changed`).
- **What is the fake's way here.** `targets_find` reads every card, and every guard to close late attacks
  before it picks. A real server asks an index for a few candidates instead, and closes late attacks with
  a job of its own or for those candidates alone.
- **The verification** runs in `attack_submit`, on the setup frozen at the beginning: a client sends the
  accepted commands of its battle's result and its claim, and `corrected` says the claim did not stand.
- **Battles kept**: the newest 20 a player (`LOG_KEPT`); one neither side keeps is forgotten. Attack ids
  count down with time, so the log's first page is the newest.
- **Its own refusals**: `update_required`, `bad_base`, `bad_clock`, `no_base` (nothing synced yet),
  `no_battle` (a replay of an attack never fought).

### The league's board

`league_board` (`LeagueRpcs`) gives `LeagueRules.board` (`online-rules.md`, **League points**): `top`, the first 50
(`OnlineApi.BOARD_TOP`); `around`, up to 10 before the player and 10 after (`BOARD_AROUND`); `me`, their own row, `{}` below the
Command Center players meet from. A row is a public card with its `rank`. It takes no argument, no page and no cursor,
so an answer has 71 rows and its own at most: 6 KB, 9 KB with half of them in an alliance.

- **The player's own row is right** the moment an attack is settled, since the cards are the board and a settlement
  writes both cards in its batch. The attacks of theirs past their time are closed first.
- **Raids that are due come first**, as for whatever else reads what they would change: the call is refused as
  `base_under_attack`. They are not fought inside it: one takes up to half a second, which every other player would
  wait for, and the host already fights them between requests. The client does the waiting (**The league, as the client
  carries it**).
- **Going through every card is the fake's way.** The work goes with the players on the server.

**On Nakama** the function reads an authoritative leaderboard, descending, its operator `set` and its ranks on
(`leaderboardCreate`), with `leaderboardRecordsList` for the top and `leaderboardRecordsHaystack` for the player's part,
and joins the cards (`storageRead`). Read on 2026-12-27 in the server's source at v3.43.1 and the runtime's types: records of one score
and subscore are ordered by owner id, descending in a descending board (`server/core_leaderboard.go:153`, and the ranks
alike, `server/leaderboard_rank_cache.go:82`), which is the order kept here; the haystack fills up with records of one side
where the other runs out (`server/core_leaderboard.go:726`). `multiUpdate` writes accounts, storage and wallets
(`index.d.ts` of `nakama-common`) and **no leaderboard record, so a record is written after the batch of a settlement and can
be lost** when the server stops in between. The card is the truth: `base_sync` writes the player's record again from it
at every sync, and players below the least Command Center have none.

### Alliances

An alliance is stored objects changed by RPCs (`AllianceRpcs`), like everything else here, and the rules are
`AllianceRules` (`online-rules.md`, **Alliances**, which says why it is not a group of Nakama's). A **standing**
is how the player stands after the call: `alliance`, their own with their `role`, `{}` for none;
`alliance_requests`, the ids of those they have asked to join; `view`, their alliance as `alliance_get` gives it.

- `asking`, the players who have asked, is empty for everybody but the alliance's officers and leader.
- **Raids come first.** Founding and joining read the player's stored base as it is now, and founding moves it on,
  so both are refused as `base_under_attack` while raids of a time away are due (**Raids while a player is
  away**), like a scout or an attack. The other calls touch no base.
- **Founded once, and only ever created.** An alliance's id is made from the founder's and the `request_id`, in a
  space of its own beside the simulated ones'. The answers kept (32) end some day, the request may still come again:
  founding is an event of the base, so one whose `seq` is not the stored base's number is `base_moved_on`, and an id
  that is there is `alliance_exists`. A raid that ends between the sync and the founding is `base_moved_on` too: the
  client syncs and asks once more by itself, and tells the player of a second one.
- **Points.** Closing an attack, a raid included, writes the alliance of each side in the same batch, with that
  member's points. Nothing is ever counted again.
- **Searching** goes through every name, which is the fake's way; a real server asks an index.

**Notices.** What others did is told by a notification (`OnlineHost.notify`): kept for the player, the newest 100,
until their client deletes it, and pushed to their socket. `subject` is the rule's kind, `code` its number
(`OnlineApi.ALLIANCE_NOTICES`), `content` `{"alliance_id", "name"}` with `player` for a request. Ids rise, so a list
is in order. One with the same subject and content as one that waits takes its place, and a request that is over, taken
back, answered or ended by joining another, takes the news of it back from every member (`withdraw`): so nobody pushes the
news of others out by doing one thing over and over. On Nakama that is a matter of listing and deleting a user's own
notifications from the function, to be checked (`docs/plans/online-seam.md`, §14).

**The nudge.** Whoever an alliance's change is for but the one who made it is pushed that it changed
(`OnlineApi.NOTICE_ALLIANCE`, subject `alliance_changed`, `content` `{"alliance_id"}` and no more), so that a game showing
it looks again. Whom is the rule's (`AllianceRules.nudged`); the host leaves out simulated players. It is never kept,
goes out once the file has the change like every push, and is not queued while one of the same alliance waits for the
player (`OnlineHost.push_once`). One is 0.2 KB on the wire. A change nudges the alliance's other members at the most, 29
of them; one that lets a player in who had asked elsewhere too changes those alliances as well, and nudges the leader
and the officers of each: of the four others a player may have asked, or of five when the one joined is open or is founded. The rule
is asked of each alliance by itself, so nobody else hears anything. On Nakama it is one
`notificationsSend` that is not persistent: nothing is written, and only those connected are sent anything
(`core_notification.go:57`).

**What the kept answers weigh.** An answer with a full view, 30 members and 50 who ask, is 9.8 KB, so a leader who has
just made 32 changes there has 313 KB of them in the host's file, which the fake writes whole at each change. They could
be kept as their code and events alone, the standing and the view made again from the stored objects when one is
repeated: a repeat would then tell how things stand now and not then, which each client call has to be read for first.

### The chat's guards

An alliance's chat is the room `alliance:<its id>`, its channel `2...alliance:<id>`. `AllianceChat` puts a hook in
front of each of the three calls, and what a hook decides is a rule's (`online-rules.md`, **Chat**):

| Hook | Does | Without it |
| --- | --- | --- |
| before `channel_join` | refuses every room but that of the player's own alliance as it is stored now; sets the type, `persistence` true and `hidden` false, whatever was asked | anybody listens, unseen if they like, and a member sends lines that are never kept |
| after `channel_join` | reads the membership anew and takes the connection out again if it is no member's | one put out while their join was on its way stays in the room |
| before `channel_message_send` | the membership again, since a presence says only who somebody was as they came; the line's shape, text, repeat and pace; the content goes on as the rules made it | one put out and still present talks, and any member says anything, however long and often |
| before `channel_messages_list` | the membership: a list needs no join | anybody signed in reads any alliance's talk |

A refusal is `rejected` with the rule's code. Nakama's socket gives a hook's refusal as a text alone, always under
one code (`pipeline.go:203`), which it is too when a hook breaks; so the adapter takes the text for a rule's code only
when it is one the game knows, and for `internal` otherwise.

**When an alliance changes** (`AllianceRpcs.changed`, called for whatever `store` has stored, with the alliance as it was
and as it is): everybody in the room who is no member by what is stored is taken out, on every connection they
have; then the server says there what happened (`ChatRules.told`); then come the notices. A member put out does not
hear even that. They learn it from their notice, which has the client ask at once. A join on its way at that
moment is let in before and arrives after, or the other way round, and either the sweep finds it or the hook behind
the join does.

**On the real server** the room's lines cannot be in the batch that stores the membership: a server's line may be
missing after a crash, never wrong. Nakama keeps every line for good. Letting go of a dissolved alliance's, and of
old ones, is housekeeping (`sqlExec`; the table's key begins with the room), and no client can tell, since none
asks for more than the newest hundred.
### Units given

`DonationRpcs` asks `DonationRules` (`online-rules.md`, **Donations**) and stores a request or a gift, then has the
alliance's room told of it (`asks`, `gave`).

- **A request** as it is shown: `user_id`, `name`, `asked_at`, `until`, `room`, `given`, and `mine`, what the caller gave. The
  asker's own has `gifts` more, each `user_id`, `name`, `at`, `units`. `ask_at` is when the caller may ask again, 0 for at once.
- **`units_requests`** gives the open ones of the caller's alliance, their own among them, the oldest first. **The stored request is
  the truth and a line only news of it**: a room keeps a hundred lines, and on the real server a line is sent after
  the batch and can be lost. Whoever hears of one reads the requests.
- **The giver's raids come first** (`base_under_attack`), and an attack of theirs past its time is closed. **The
  receiver's do not**: a gift is written into their stored base at the time that stands at, so it puts off no raid of their time
  away, and the units given defend in every one.
- **Both hear of it by their events**: the giver with the answer, the receiver with their next sync, which the line in the
  room brings forward.

An answer with 30 open requests is 8 KB with names as players have them, 22 KB with the longest there can be; a stored request
with 29 gifts 2.7 KB. On the development Mac a gift out of a maxed base takes the host 19 to 23 ms, reading the requests 0.9 ms, and
the simulated members 0.04 ms at a sync when nothing of theirs is due, 36 ms for two hours of it at once.

**On Nakama** each is a function that reads with `storageRead` and writes both bases, both inboxes, the request and **the giver's guard** in
one `storageWrite`, every object with the version it was read at, and begins again when that is refused. The guard has to be
among them: an attack begun at the same moment writes the guard and only reads the base, and without it both would be
stored and the units fight and be given. The line is sent afterward.

### Wars

`WarRpcs` asks `WarRules` (`online-rules.md`, **Wars**). `war_get`, `war_start` and `war_cancel` answer how the caller's alliance
stands (`OnlineShapes.WAR_STATE`): `phase` (`none`, `searching`, `prep`, `battle`, `counting`, `ended`), `mark`, `record`
(`won`, `lost`, `drawn`), `size` and `since`, the search's, and `war`, `{}` for none and during a search: both sides with their
scores and rosters, what the caller has left, the attacks on them that are in, and the result and their bonus once it is over.
Refused with the rule's code, `not_in_alliance` and `no_base`.

- **Nothing runs by itself, and once a search has begun nothing that comes of it depends on who looks, or when**: whom it meets, the time, the rosters, the
  frozen bases, what is done in the battle and the result. An opponent is met, a simulated leader begins a search and a war is over at
  times of their own, and each has to find the members, their points and the bases as they were then. Stored things change only
  through calls. So **every call the server takes stands between two passes over all wars and searches** (`WarRpcs.around`, on
  `OnlineHost.around`). The one before it does whatever has fallen due since the last call, in the order of its times and dated so,
  before the call has read or changed anything. The one after it does what the call has made possible, a search with too few members,
  an alliance free for the next war, and dates nothing before the call. No function looks at a war first, and a new one cannot forget to.
  `test_simulated_wars.gd` drives every function in the host's table, and what else changes the store, against a world that looked in time.
  Which searches a simulated leader begins is another matter (**The simulated world**).
- **Between two servers** a pass that meets a conflict does the same again from what is stored, three times at most, before the call goes on: only
  the pass after a call knows not to date anything before it. What is left is a server that stops between a call and the pass after it, or loses to
  others four times running. The next pass then does what was left, and may date a simulated answer or search a little before
  the call that made it possible. The stand-ins serve one request at a time and meet neither.
- **What a pass costs**, on the development Mac, twice a call: 0.06 ms with nobody in an alliance, 0.13 ms in one, 0.4 ms while it searches or a war of 5 is on, 1 ms
  on a server with ten accounts, 1.5 ms with a war of 30 as well. It goes through the objects there are to find the searches, the players
  in alliances and the wars that are not over, which is the stand-in's way. What it then does is bounded: a search is met once, and simulated leaders
  begin few (**The simulated world**).
- **`mark`** is another text whenever there is something new to read. A sync brings it, which is how a score that moves by
  the clock is noticed by whoever is watching.
- **A frozen base.** A war is fought on the bases as they stood when its battle began, and a stored base is still that until somebody writes
  it. So one has to be frozen before it is next written, whoever writes it and why: an upload, a base that takes over, an
  attack settled for either player, a raid, a founding, a gift given, received or made by a simulated member, a bonus. **All
  of them go through `OnlineObjects.commit`, which has `WarRpcs.freeze` called for every base in its batch**, with the time of the request, since
  a raid is stored under the earlier time it fell at. A new function cannot forget it. A base nobody writes is frozen as it is first
  scouted or attacked. Between two servers the frozen copy is looked for before the base is read and is only ever
  created, so one written meanwhile is never taken for the one of then.
- **An attack in a war** is `target_scout`, `attack_begin` and `attack_submit` with the war's id, and an `attacks` object like any,
  with `war`. The set of players offered is neither asked nor used up. A scout shows the base as it stands until the battle
  begins and then as it was frozen, its stores empty. The defender's card, guard, base and log are not touched, and no
  `attacked` notice is sent. `outcome` has `war` more: `war_id`, `name`, whose base it was, and `gained`, the stars it added. The
  battle is in no log, so the war's list of attacks is what leads to it; `replay_get` gives it to its two players.
- **A conflict is made again here.** The war is one object that everybody in it writes. A beginning or a submission that is a
  `conflict` is begun again from what is stored, three times at most (`WarRpcs.AGAIN`), the battle not run again: the client lets go of an
  attack whose submission is one.
- **The bonus** is paid by the player's own sync, once the base it speaks of is known to lead to the stored one: the event, the base with it and
  `war_member` without the war are one batch. A base in conflict and one that takes over are paid nothing, since the bonus
  would go with the base that goes; the next sync brings it.
- **An alliance that ends** loses a war in preparation or battle in the batch that ends it.
- **The nudge** (`OnlineApi.NOTICE_WAR`, subject `war_changed`, `content` `{"alliance_id"}`): the players of both alliances but the caller, after a
  start, a cancel, a match, an attack begun or settled, a battle the server fought and the end. Pushed and never kept.
- **What is let go.** A war's frozen bases and battles go once neither alliance is in it or was in it last, and the war with them once it
  owes nobody anything. Not before its result stands, nor while an attack in it is open, since closing either needs both. An alliance that
  ends after a war's `ends_at` leaves the war to be closed by its score, and an attack may outlast a war that a disbanded alliance ended.

The shipped rules' war of 5 a side on the fake, between a maxed base and simulated ones, adds 0.1 MB to its file: the war 5 KB, a frozen base 15 to
22 KB, a battle 32 KB. On the development Mac all of its battle entered at once takes 1.3 ms, and the 0.4 s of an attack on that base
is the server's own work, one at a time between requests.

**On Nakama** each is a function that reads the war with its version and writes it in one `storageWrite` with the rest. Going through every
alliance's record for one that is looking is the stand-in's way; there it is an index on the size of the search. Frozen bases need
every function that writes a base to go through one, as here.

### The base in step

The client's base is the one played on; the server keeps a copy that attacks are fought on, and changes
it only by events (`core-economy.md`, **Events from a server**), each with the account's next number.

1. The client sends the account and the number its base is at, with the base when it changed.
2. A base behind the copy gets `events`, those in its `inbox` after that number, the oldest first and 500
   at most (`OnlineApi.EVENTS_SENT`). It applies them, is saved at once, and sends itself again. After a full
   page that moved the base on the client goes on asking, so thousands of events come in one sync and not
   over as many beats, twenty pages of them at most (`OnlineClient.PAGES`); any other sync ends after five
   exchanges.
3. A base at the copy's number is checked (`BaseSnapshot.check_save`, and `check_lent`, that the units it says others
   gave it are those they gave; `bad_base`, the sentence logged and not sent), refused as `bad_clock` when its time is more than 30 s ahead of the server's, and
   stored as `BaseSnapshot.stored` with the next `rev`. What it shows is dropped from the inbox. A
   player's refusals are logged once, until an upload of theirs is taken. A base of this account that the server has
   nothing of anymore is stored as it is, or tied anew when it holds units others gave, which nothing here can vouch for.

A player's first base is linked to the account (`link`) as it is stored, and the same `link` comes back
as an event. If that answer is lost, or the game is killed before the base is saved with it, no event
leads from the base to the copy. So the host keeps, with the inbox, what the base said of itself before
it was tied (`tied`: its account and number). While that stands, the same base (its sector's seed says
so) from the same device, still saying just that, is told its `link` again; the events since follow once
it shows the link. A tie leaves a base none of the units others gave it, so one that is tied at the number it had already,
by a `take_over()`, shows that it has not heard by holding some still, and is told again too. The first sync that shows the link ends this, for good. After that a base with old numbers is
an old base: a save put back from before a raid, as a phone's backup may do, is a `conflict`, and nothing
the server did is undone by it.

`conflict` is a base that does not lead to the copy: another account's, a new one in the place of a base
stored, one from before events it had already shown, one ahead of the server, or another device's that has
not the last `rev`. `superseded` is a
device that is not the active one; the first sync of a run is `starting` and makes its device that.
After either, and after a refusal, the client stops syncing and says so once (`sync_stopped`,
`stopped`). An attack open then ends for it with `attack_failed`; at the server it expires. Nothing online
can be asked for, and the base plays on.

**The way out is `take_over()`**: the base there is becomes the account's in the place of whatever the
server holds, tied to it at the number the server has reached (a `link` event), and this device the
active one. The debug buttons' new bases take over at once, so no file ever has to be deleted. Asked for
while another sync is on its way, it stands whatever that one answers.

**It stands until the server has answered it**, taken or refused, whatever becomes of the game: `device.json` keeps that it was asked for
(`taking_over`), with the seed of the base's sector, which says for which base. A game closed first goes on taking over at its
next start. An ordinary sync would not do: the new base stands at the last one's number and holds none of the units others gave
that one, which reads as a claim (`bad_base`), and an attack of the last one's would go on. When the base there is another by
then, the game having been closed before the new one was saved, the note is dropped and the last one goes on. (Two bases made
within one second share a seed, so there the last one is taken for the new one.) An answer is one that speaks of the base: `conflict`,
`bad_base`, `no_base`. A game that is too old (`update_required`) and a server without the online rules (`no_online_rules`) stop
the sync before the server has looked at the base, so the next start asks again; `bad_clock` stops nothing.

**One of an earlier run undoes nothing newer.** The account may have gone on from another device since, and nobody is asked
again. So it says what this device last knew: `known`, how often a device had put a base at the server when this one was last in
step. That is the stored base's `rev` less its `seq`, since whatever the server itself does to a base is one event and moves both by
one; the device's file keeps it from every sync that is `ok`. Has one been put there since, the answer is `conflict`: the
note is dropped, the newer base stays, and the player may ask again. A forged number gains nothing: it gives what a take-over asked for
now gives anybody. One is refused as well when the base put there since was this device's
own, stored with its answer never heard: then too it is asked for once more. A take-over asked for in this run sends no `known` and
replaces whatever there is. A server that had lost its copy stores the base again at `rev` 1 with the number it has, so the count
starts anew there, below 0 for a base with events; what a device knew from before the loss is of the old count and says nothing of what came after.

**Asked again it is not done again.** The server may have stored the base, its answer lost, and done something to it before the
next try. It knows the base by `tied`, by its numbers alone, those of a base that takes over at the number it had
included, and tells the `link` again: the events since follow, and none is undone or done twice.

An attack this account has open ends with the other base: `attack_failed` (`taken_over`) on the device, and
at the host closed as one never fought (`AttackRules.abandon`), so nothing of it comes to the new base and
its target is held no longer. An attack on this account goes on, and what it takes, it takes from the new
base.

What the server did to the other base stays with that one, and events pending are dropped: a base that
takes over while behind undoes them, a raid's loss as well as spoils (250 metal lost and back to 500, in
one run). The screen that will offer the choice to a player has to say what is lost either way.

**What an upload proves.** A base is checked for being possible, not for how it came to be. Its `seq` says
only that the client knows the number, not that it applied the events: a forged upload made after a
settlement can keep the army it spent, or undo a loss. Exactly once holds for an honest client. Uploads
are trusted so until a server checks the economy command by command, which is open
(`docs/project_overview.md` §3.2). The units others gave are not trusted: only events change them, so no upload can add
to them, bring back what an attack spent, or spend any outside one.

**What that gains with units given.** The receiving side gains nothing, since what a base was given is not believed of
it. On the giving side a forged upload made after a gift, or a `take_over()` with a base from before it, brings the units back
while the receiver keeps them; the second needs nothing forged, only another device left behind. It is what keeps an army after
an attack, with this added: the units can go to somebody else, at most `giver_housing` a member for each request, and to one
receiver at most their Beacon's room every `wait_seconds`. Nothing short of checking the economy stops it.

**What that gains with alliances.** A forged upload can show a Beacon that was never built and stores that
were never filled, so its player founds or joins without the days a Beacon takes. A `take_over()` with a
base from before a founding undoes the charge and keeps the alliance: founding is free to whoever does that.
Neither gains anything else, since who is in an alliance, with what role, is never read from a base.

### Raids while a player is away

Simulated players raid whoever is away, by the rules of any attack (`online-rules.md`, **Raids by
simulated players**). A host has them when it is told who they are (`OnlineRpcs.is_raider`); without, as
on a real server, there are none.

1. **The first call after an absence finds them**, whichever it is. Every call that counts the player as back,
   or would move their stored base on (a sync, players asked for, a scout, an attack begun or submitted), first
   asks the rules whether a raid fell since they were last seen (`_has_raids_due`). The time away is then
   kept as an `away` object while any is still to be fought, and the player counts as seen. Every such call
   asks, so a host started anew finds them again, and none goes past raids that are due.
2. **It answers at once**: a sync `events` with those there are, none at first, and `more`; the others are
   refused (`base_under_attack`), but for a submission of an attack that is closed, which only gives its first
   answer again. While there is more a sync takes no base, one that takes over included, since the raids are
   fought on the stored one, as it stood while the player was away.
3. **The host works them out between requests**, one at a time (`has_raids`, `work_raid`), on whatever
   thread requests run on. Each is stored in one batch as it ends: the attack closed, both bases, the
   shield, the points, the log's rows, the event, and the `away` object moved on or gone. Requests go before
   a raid, but no more than four (`HostWork.REQUESTS_BEFORE_RAID`), so nobody's asking keeps one waiting.
   A raid that the rules refuse, or that closes as one never fought, does not count and ends the time away. Simulated players' attacks on a
   player in a war are fought the same way, once no raid is left (**The simulated world**).
4. **The client asks again** every 0.5 s (`RAIDS_MSEC`), or as soon as the push of a settled attack
   comes, without its base; the events come in order, and once there is no more the base goes up and is in step.
   A full page of events (`EVENTS_SENT`) has the next asked for at once, `more` or not.
   `is_raided()` is true from the first answer to the last. The log is read again after a defense, and once
   the last raid is over, since a base that takes the raided one's place gets no event of them.

**Exactly once.** A raid's id, time, raider, army and battle follow from the player, when they left and how
many came before it. A host stopped before a raid is stored has none of it and works out the same one; stopped
after, it has all of it. A lost answer is given again, and the events by their numbers.

**What is given up.** The base is not taken for as long as the raids last; it plays on meanwhile. A
request waits for the raid under way. The base there applies a loss as it stands when it hears of it,
and what the raider took was reckoned on the stored one. So a store that filled up meanwhile ends lower than
if the loss had come at its time; and what was spent offline before the return cannot be taken anymore. While
uploads are trusted (**The base in step**), that is a way to dodge a loss.

**When to be back.** The draw of a raid's time uses only what a client could know: the player's id, when they left
and the raids before it. So nobody can time their return, as far as clients are honest; a real server would mix in
its secret.

**Asked for.** `raid_me()` brings one raid at once, whatever the shield (`Backend.raid_now`,
`RaidRules.raid_now`), told by `raided(reason)` when it is in the base or refused. `LocalBackend` alone
does it: it is no RPC, so nothing that crosses a wire leads to it. The debug row's "Raid me" asks for it.

**What a player has been told of.** `untold_defenses()` gives the log's defenses not told of yet, each with `lost`,
what this base lost to it; `told_defenses(rows)` keeps in `device.json` that those shown are told, and no other,
since the log may hold more by then. `main` measures the loss as it applies the event, the stores before and
after, and the client keeps it in `device.json` until it is told (`note_losses`), before the base is saved, so a game
killed in between measures again. A base that never had the event, another in the place of the one raided,
lost nothing.

**Costs** on the development Mac (the `defenses` scenario), on the template base: a raid takes the worker
0.2 to 0.4 s, its battle run twice, so three about 0.9 s; the sync that finds them 3 ms. The main thread's
slowest frame while they come and are told is 30 ms against 6 with nothing going on, rendered. After a week of
daily absences and 21 raids the server's file is 0.8 MB, holding the 20 battles the log keeps.

### An attack, as the client carries it

1. `find_targets(refresh)` → `targets_changed`; `scout(user_id)` → `scouted` or `scout_failed`.
2. `begin_attack(user_id)` sends the base, then asks → `attack_ready(ticket)` or
   `attack_failed(reason)`. `is_attacking()` is true from here until it is settled: the army is in it.
3. The battle is fought on `ticket.setup`. `note_attack_command(command)` for each command it accepts,
   which goes to `device.json` at most once a second and when the app is paused.
4. `submit_attack(result)` with `BattleSim.result()` → `base_events` with the spoils, then
   `attack_settled(outcome)`: the rule's outcome with `corrected`, and `cut_short`.
5. `log_changed`, and a new set of targets.

An attack with no session to submit it to waits for one. Until the event that settles it is applied, the base
still shows the units it deployed; `committed()` counts them, and the abilities used, by the commands
noted, for whatever begins another battle meanwhile. The event may come before the submission is
answered, when that answer was lost and the next session's sync brings it. Its number, and what it takes,
are therefore noted with the attack in `device.json` before the base has it (`_note_charge`), and
`committed()` is empty once the base is at that number: a game killed anywhere in between never counts a
unit both taken and out. `attack_settled` tells what was charged as `deployed` and `abilities_used`.

A battle that cannot be opened is `give_up_attack()`: submitted with nobody in it, it is closed rather than left
open, which would refuse every later attack. A game killed in mid-battle finds the attack in
`device.json` at the next start and submits what was noted: the server fights it on to its end with the
units deployed (`cut_short`). One never submitted, or after its `expires_at`, costs the points of a
defeat and no units; whether it should cost more is an open rule. So does a beginning whose answers were
all lost: the attack is open and nobody fights it.

A ticket is checked against the clock before the game hears of it: one whose `expires_at` has passed is
`attack_failed` with `timeout`, never a battle that could not count.

`fetch_replay(attack_id)` → `replay_ready(replay)` or `replay_failed`; `refresh_log()`.

### Revenge, as the client carries it

`scout(user_id, revenge)` and `begin_attack(user_id, revenge)` take the id of the defense to avenge, a row of
`battle_log`, and are told by the same signals as any scout and any attack; from `attack_ready` on it is one. The log is read
again after a revenge began or was refused, so its row says `revenged` at once, and one used up by a beginning whose
answers were lost shows so by the next session. `RevengeRules.check(catalog, row, row["opponent"], now)` says which rows
can be avenged; the server asks it again.

### The league, as the client carries it

`refresh_board()` → `board_changed`, with `board` as the server gave it, or `board_failed(reason)`. The player's own points
and tier are in `player` too, brought by every sync.

A board refused because raids of a time away are due is no failure to be told of: the client syncs, which is how
it hears of the raids, goes on asking until there are no more (**Raids while a player is away**), and then asks for the
board again by itself, three times at most (`BOARD_WAITS`). `board_failed` comes only when the server is gone or the sync
has stopped meanwhile, or after the last of these.

An answer that is no board is no answer: at most 50 and 21 rows, each number whole and from 0 up, each text at most
128 characters (`OnlineShapes.BOARD`).

### Alliances, as the client carries them

`alliance`, the player's own with their `role` (`{}` for none), and `alliance_requests` are kept, brought by every sync
and by every call that changes them, and `alliance_changed` says when they are not what they were, whoever did it.

**`alliance_changed` also means that somebody else changed something of it** that neither shows: a member's role, who
asks to join. The view last seen is then behind. **A listener does nothing that costs unless it is showing the
alliance**, or a count of those who ask; then it calls `show_alliance` again. The client cannot tell which it is, as it
hears when a view is asked for and never when it is closed. It is told with the next frame, but
no sooner than 2 s after it last came for whatever reason (`LOOK_MSEC`), with all that has come meanwhile: twenty
changes in a row are two looks. A change that shows in the standing too, the settings, somebody joining or leaving, is told once more when
the next beat brings that, since `alliance` itself is another then. The wait ends with the
session. A session that comes back tells of one, unless its standing did already, and so does a socket opened again
under a session that goes on, since a push that found no socket is lost. The standing itself, with its count of
members, follows at the next beat as before. A push of another alliance, or that is none, is passed over.

| Asked for | Told by |
| --- | --- |
| `search_alliances(name)`, `search_more()` while `has_more_alliances()` | `alliances_searched`; `alliances_found` |
| `show_alliance(id)` | `alliance_shown(id)`; `alliance_seen(id)`, the last view of it |
| `found_alliance(name, description, open, emblem)`, `join_alliance(id)` (both send the base first), `cancel_request(id)`, `leave_alliance()`, `accept_member(user)`, `decline_member(user)`, `kick_member(user)`, `set_member_role(user, role)`, `change_alliance(description, open)` | `alliance_done(action)` |
| any of them not done | `alliance_failed(action, reason)`; after a rule's refusal the next beat comes at once and the player's alliance is looked at again (`alliance_shown`), since what is shown may be why |

What founding costs goes out through `base_events`, as an attack's spoils do; not when `take_over()` was asked for
while the founding was on its way: the cost stays with the base it was asked for, and the alliance is the account's.

**News.** The push of a notice makes the next beat due at once; the sync says that notices wait, they are listed,
and one more exchange with the server, once a sync, says how the player stands after all of them; then they are told by
`noticed(notices)`, each once and in order, and deleted. So `alliance` shows whatever they tell of. If that exchange
fails, they are told after the next that does not. Those told of are noted
in `device.json` until the server has let go of them, so a deletion that was lost tells nothing twice. A client
that hears no push learns all of it at the next beat.

### The chat, as the client carries it

`online.chat` (`OnlineChat`) holds the room of the player's alliance for as long as there is a session, whether or not
anything shows it.

| Asked for | Told by |
| --- | --- |
| `lines()`, oldest first: the room's, then the player's not said yet. Each `{"key", "kind", "sender_id", "name", "mine", "at", "state", "reason"}` with `text`, or `user_id`, `by` and `by_name` | `changed` |
| `send(text)` → the line's `key`, `""` with no alliance; `send_again(key)`, `drop(key)` for one that failed | `changed`; `line_failed(key, reason)` |
| `unread()`, `mark_read()`; `is_open()`, whether lines arrive as they are said | `changed`, as soon as the room opens or shuts, whatever did it |

- **Into the room.** Whenever a socket has opened or the alliance is another, the client joins and then asks for the
  newest lines, in that order: a line is either among them or comes live. It holds each once, by its sender and
  their id for it. It asks for 25 when it held any before the room was last left, and when none of those is among the
  25, for the newest 100, which then take the place of all: once the room is open, what is held has no hole in it, only a
  beginning. A line heard live between the join and the lines does not count as held before: it is among the
  newest however much was missed. Three tries in a row that nobody answers end the session.
- **A room not given.** Until the lines have come `is_open()` is false. A join or a list that the server answers with
  anything else, a hook that broke or a page that is none, is tried once more at the next beat, which is brought
  forward to 2 s, then 4, 8, 16, 32 and 45. A line of the player's asks for the room once itself, and fails with
  `chat_not_open` when it is still not given; it can be sent again.
- **One bad line in a page** is passed over, as a bad one is live, and the others are taken: the same check stands
  before both (`_line`), the room's id and a time above 0 among it. A page with nothing of the room in it is no page.
- **A line of the player's** is `sending` at once, tried three times with one id, and then said or `failed` with the
  reason. The server refuses one it has as `already_sent`, which is as good as sent. One that failed with
  `timeout` may have been said; when it turns up in the room it takes the failed one's place. None is sent
  again by itself. A game that is closed loses the lines that were not said.
- **Whose line it is** decides everything: a line takes the place of the player's own only when it is theirs, so
  another's with the same id is another line; a server's kind from a player is no line, nor is a player's kind
  from the server (`ChatRules.is_line`).
- **Out of an alliance** the lines are gone at once. One who was put out and let in again between two beats has the
  same alliance as before, and is in no room: the notice `accepted`, or their own join, has the client come in anew.
- **Unread** counts other members' lines after the last one read, which `device.json` keeps (`chat_read`), so a
  second device counts for itself. What the server says does not count, nor does what was said before the player came.
- **It waits its turn** like every request of the client's: behind a battle being verified, a line takes that long.
### Units given, as the client carries them

`online.donations` (`OnlineDonations`) holds what the player's alliance asks for.

| Asked for | Told by |
| --- | --- |
| `requests()`, the open ones, the oldest first; `ask_at()`, when the player may ask again; `refresh()` | `changed` |
| `ask()`; `give(user_id, asked_at, units)`, `asked_at` the request's own (both send the base first) | `done("ask")`, `done("give")`; `failed(action, reason)` |

- **The requests are read** as a session starts, with another alliance, after a refusal, and whenever the room tells of a
  request or a gift, once for however many lines came. What a line says is shown in the chat and is never taken for what is so.
- **A receiver hears at once**: the line in the room makes their next beat due, and the sync brings the event.
- **Units on their way.** From `give()` on the units are the receiver's or may be, and the base here still shows them. They
  are counted in `committed()`, so no battle takes them, and noted in `device.json` before the gift is sent. An answer ends
  it once the base has the event. When none comes, the next sync that ends in step does: by then the base has the
  event, or there was no gift, and will be none: the sync sends the base, which raises the stored one's `rev`, and a gift
  that turns up later names the last. A game killed in between finds the note and waits for that sync. A sync that stops, or a
  `take_over()`, ends it too, since no answer will come. One gift is on its way at a time (`gift_on_its_way`), each with the units
  it was asked for with, and none while an attack of the player's is open.
- **Units in an expedition's battle** may be spent as it ends, and the server knows nothing of it, so the game says which they
  are (`in_battle`) and they are not given (`units_in_battle`). The raid could not make it good: spending what is no longer
  there would leave units both given and fought with.
- **Refused as `base_moved_on`**, something having reached the stored base since the sync, a gift is asked for once more after another.
- **An attack's units.** The ticket's `reinforcements` are kept with the attack in `device.json`, and `committed()` counts the
  units deployed past those: the first of each type were never in the army.

### Wars, as the client carries them

`online.wars` (`OnlineWars`) holds how the player's alliance stands with wars.

| Asked for | Told by |
| --- | --- |
| `state()`, as last read, `{}` in no alliance and before it was; `refresh()` | `changed`; `failed("get", reason)`, and the state held stands |
| `start(size)`, `cancel()` | `changed`, then `done(action)`; `failed(action, reason)`, and it is read again |
| `skip()`, for building the game: an opponent, the battle or the end at once (`Backend.skip_war`); the base is sent first | `done("skip")`, `failed("skip", reason)` |

- **It is read** as a session starts, with another alliance, on the nudge, after an attack in it began or was settled or
  anything was refused, and whenever a sync's `war` is not the mark held. So a match, a phase that began and what simulated players do are heard of
  within a beat.
- **A base of a war** is scouted and attacked by `scout(user_id, "", war_id)` and `begin_attack(user_id, "", war_id)`, told by the signals of any.
  The ticket has `war`, put there by the client, and the outcome has the server's.
- **Kept like any attack** in `device.json`: a game killed in mid-battle submits it at the next start, and it counts if the
  war still takes it. A beginning whose answers were all lost has used one of the player's attacks.
- **The bonus** comes as the event `war_reward`, through `base_events`, with the first sync after the war is over.
- **Skipping** is the in-process fake's alone and a debug build's: anywhere else it is `not_found`, and with no war and no search `no_war`.

### In the game

`main.gd`, with `AllianceLink` for the alliances, is the one place the client meets the screens. It calls the client and hands what it keeps to
them when a signal says so; no screen knows the client, and nothing waits.

**The players on the system map** (`main._show_players`): the client's `targets`, while there is a
session and the sync has not stopped; none otherwise, when none could be scouted or attacked, and the
map then shows the outposts alone, as it does with no backend. The set is asked for as the map opens and
handed over whenever `targets_changed`, `status_changed` or `sync_stopped` says it may differ. While
there are none, a chip on the map says why (`hud.md`, **System map**), and the next set is asked for when
it is due if the map is open; a request that brought nobody and named no time is made again after 30 s.

**Scouting.** `scout_requested` asks the client; `scouted` and `scout_failed` answer the map, which takes an
answer for the player whose sheet waits and passes over any other. A base is scouted anew each time its
sheet opens, since what it holds changes.

**Beginning.** Attack on a player's sheet with no unit in the Hangars is refused at once, as an
expedition's is. Else the client is asked (`begin_attack`), and until it answers the sheet's Attack reads
"STARTING..." and no other battle opens (`_is_setting_off`: the server may freeze the army any moment);
the player may close the sheet or the map meanwhile. `attack_ready` opens the battle wherever they are, on
the ticket's setup (`battle-view.md`, **Attacks on players**). `attack_failed` closes the sheet, says why in
a toast and asks for the players again, since something about them has changed.

**The battle.** Every command the sim takes is noted (`BattleView.commanded` → `note_attack_command`) and
the result submitted as the battle ends (`ended` → `submit_attack`), so leaving before the answer loses
nothing. The base changes by the events alone, before `attack_settled` comes. A setup the sim refuses is given up
(`give_up_attack`), and a toast says so.

**The units out on it.** Until its event comes the base still shows the units the attack deployed, so an
expedition takes the army without them (`committed()`, `main._left`): only those deployed and the
abilities used, never the rest of the army brought, which raids outposts in every state. They are out
until the server answers, however long that takes. A time limit would not be safe: a submission whose
answer was lost may have been settled, and the units it spent would fight again before the base heard of
it. They keep their room in the Hangars too, so new units are trained meanwhile only into what room is left.
A player who sent in every unit and then lost the server can therefore raid only with units trained since,
and with the Hangars full before the attack trains none until it is back; the outpost's Attack says so
("All units are busy / Still confirming your last attack"). With units on their way to another member and no attack out it says
that instead.

**The result** shows at once from the battle fought here, marked as being confirmed; `attack_settled` then
puts the server's figures in the same places, with the points and the league's bonus, and says so when it
corrected them (`BattleHud.settle`; `hud.md`, **Battle HUD**). `attack_failed` in mid-battle, when the
sync stops, ends the battle there; then, or under a result still waiting, the card says that the attack
did not count and why (`call_off`), and nothing is applied. With no result in view that is a toast.

**An attack nobody was looking at** when it was settled, its result left early or the game closed in
mid-battle and the attack submitted at the next start, is told in a toast that names the player and says
what came of it (`_tell_outcome`, `OnlineText.outcome`), once the log has its row, no battle is on and no other toast is up (`Hud.queue_message`). Several are
told in their order, each when its row has come. It gives what
the stores really gained, which a full one keeps below the loot, measured as the event is applied
(`main._on_base_events`); for an event applied in an earlier run that is not known, and the toast gives
the points alone. The battle is not opened again.

**The Battle log** shows the battles of `battle_log`, attacks and defenses, among the base's own raids
(`hud.md`, **Battle log**). A defense is played again on the player's own base, in its own colors.
A row says by its `battle_rules` whether the battle can still be replayed. A replay is fetched as it is
asked for, and its own stamp decides. One the server does not have (`not_found`) says "Replay unavailable", as
`OnlineText`'s words for that code are a player's.

**Revenge** (`main._revenge`; `hud.md`, **Battle log**). Revenge on a defense's card scouts its raider for it; once that
is answered the system map opens on them, and every scout of them there and the attack carry the defense's id
(`main._defense_of`), until the map closes or the attack has begun or failed.

**The league** (`hud.md`, **League**): the button and the standing show the client's `player`, the board `board`, asked for
as the panel opens and on Retry, and again by itself when a session begins with the panel open on a failure.

**Alliances** (`AllianceLink`; `hud.md`, **Alliance**): the one part of the game beside `main` that knows the client, made with it and
freed with it. It turns the client's signals into what the alliance's panel shows and the panel's wants into calls. After anything
that came to nothing it wakes the client, since an answer that was lost may have been to something done.

**Defenses** (`main._tell_defenses`): once the server has no more raids to tell of, those untold go to the HUD,
which shows its report when the base is in view with nothing over it (`hud.md`, **Defense report**);
as it shows, they are told. **The shield** (`main._shield`) is the client's `shield_until`, on the HUD's chip, and
on the target sheet as what attacking takes off it; while the sync has stopped there is none, as the base
there is not the one it covers.

**Costs** on the development Mac with two maxed bases (363 buildings; the `pvp_core` scenario), the
host's part on the fake's worker: `base_sync` 18 to 25 ms for 34 KB sent, `attack_begin` 14 to 22 ms for
22 KB back, `attack_submit` 20 to 45 ms over the battle's own run for 10 KB sent, against the 256 KB
limit. On the main thread, the client's part of a sync is about 1 ms and a pause 2.4 ms, the save
included.

In an alliance a sync brings 0.3 KB more, and takes the host 0.1 ms more, with a base or without; founding
14 ms on a maxed base; the first search 11 ms, making the simulated alliances, and later ones 0.4 ms. Those
alliances add 31 KB to the fake's file, 71 KB for a maxed base alone.

A line of chat of 35 characters is 0.3 KB on the wire and in the file; a page of 25 is 7.5 KB, read in 0.6 ms on the
main thread, one of 100 is 30 KB and 2.1 ms. On the fake, with a maxed base and a full room (145 KB of file, 30 of
them the room's), a line costs the worker 0.7 ms in all, 0.5 of them the file's writing. Coming into the room is
two requests a session; an idle chat makes none and costs nothing a frame.

**After a submission with 500 or more events waiting**, the attack's own event is not in the page that comes with
the result but in the next request's, so for that moment the units still show as home and the outcome says none
was spent. The base is right once the sync that follows is over.

## The fake: `LocalBackend`

An `OnlineHost` in the game's own process, reached only as JSON text both ways.

- Requests run one at a time, in order, each on a `WorkerThreadPool` task: a server's work (a battle
  run again to verify it) would stall a frame. The main thread touches the host only between tasks. A
  handler added with `add_rpc` runs on that thread, so it reads only what nothing else changes.
- Answers come from `pump()`, which `_process` calls. Processing stops when nothing waits, so an idle
  fake costs nothing a frame.
- **Raids** a sync found due are fought when no request is at work (**Raids while a player is away**), a task each,
  written to the file as a request's changes are; none while the server is down.
- **What a request changed is in its file before the answer is given**, as with any server, so a game
  killed at any moment finds the server at or ahead of its own base, never behind it. The request writes
  the file itself, on the worker. When that fails nothing is pushed and no answer comes (`timeout`), nor any other while the
  file is behind, and the next request or a pause tries again.
- **A pause waits for nothing** and has nothing to write but after a failure. A request under way writes
  what it did as it ends; its answer was not given yet, so asking again with the same `request_id`, or
  a submission made anew from `device.json`, gives the one answer. Leaving the tree does wait.
- **The file is read by a task** before the first request; the first frame does not wait for it. A file
  that is unreadable, of another version or of another shape gives a new server, with a warning, and is
  written over. The loopback server refuses to start on such a file instead, and leaves it as it is.
- Nothing is written that could not be read back; with an error, the file stays as it was. Each object
  and each answer is made into text and read back once, by the request that changed it
  (`OnlineHost.answer`), so a write only puts the texts together.
- **It stays small**: a real player keeps 20 battles, and the simulated ones are tidied after each
  request (**The simulated world**). After 300 raids on maxed bases it is 0.9 MB, as after 20; reading it
  takes 0.18 s on the development Mac and a write up to 12 ms, both on the worker.

### The simulated world

`SimulatedWorld` gives each account 60 players of its own, made from its user id alone: evenly over the
Command Center levels that can be attacked, a new player's points give or take 300, a made-up name. They
are stored as the account's first base is, a card and a guard each, and are players like any other to
every rule. A base is laid out when one is first scouted or attacked (about 10 ms), from the expeditions'
`even` outposts at its level, its Command Center at that level exactly, linked to its account, and
holding 30 to 80% of what it can store. It produces from then on, as any stored base does. They raid a
player who is away (**Raids while a player is away**), with an army given for the raid, and nobody else.
Nobody plays them, so after a request that changed something `tidy` lets go of what only
their own clients would ask for: all but the two newest rows of a log, a battle its attacker has let go
of, and their inboxes. That is the fake's upkeep and no rule.

**Their alliances** (`SimulatedAlliances`). The first time an account asks about alliances, four are made of
its own simulated players: a full one and one at 40% of the limit, both open, and a closed one at 27% and at
10%. Their names are two words each, or a number when the catalog's rules or the names there are allow no words; when no
number does either, fewer are made. The rest are in none. A simulated leader answers a request 1 to 10 minutes after it was made, yes three
times in four, no when there is no room by then; and every 2 to 15 minutes one of the players in no alliance
comes to the one the account leads, or asks to when it is closed. Both are drawn from a seed with their time
and done when the player's next sync or alliance call finds that time past, as if done then. They change
nobody's role and put nobody out.

**What they ask for and give** (`SimulatedDonations`). In each 40 minutes one of an alliance's simulated members asks for units
six times in ten, as much as the best Beacon of their level holds; and one to four of them would give for any request,
the player's too, a minute to 40 minutes after it was made. Who, when and what follow from the alliance, the slot and the request,
and go by the rules a player's do. It is done when a player of that alliance next asks for anything, each at the time it falls at and
told in the room there, with the talk brought up to it first, so the room's order rises. How far an alliance has been brought is kept
(`unit_bots`), so the same comes of it asked often or once. Requests of an absence go back two hours, as the talk does; gifts for the player's
own request as far as it was open. **Their units are nobody's**: of the kinds and number a raider of their level brings
(`RaidRules.army_of`), made up as they are given, and those a player gives them are gone. Their bases are not touched, nor made for it, which
would add 8 to 24 KB each to the file. What they asked for goes with the last player to leave the alliance.

**What defends them** (`SimulatedGarrisons`). An attack on one of them in an alliance meets reinforcements half the time: in each 8
hours, by their id and the slot, they hold some or none, 40 to 100% of their Beacon's room as far as the units drawn fit in it, of
the kinds and at the levels of a raider of their Command Center (`RaidRules.army_of`), but none that would stay in the Beacon
(`battle.md`, **The garrison**). `attack_begin` asks
(`OnlineRpcs.garrison_of`), and so does a war as it freezes their base, for the time its battle began. Each lays them over its own copy: the
stored base has nothing of them, the frozen one (`war_base`) keeps them for the war. It is the same garrison
all through the slot, a raid of theirs brings none of it, and those that fall come off nobody's base. A scout is told
nothing of it, as of anybody's.

**Their wars** (`SimulatedWars`). One of an account's simulated alliances answers a search 20 s to 2 minutes after it began, if another that is looking has
not been met by then: one of the two nearest in strength of those with the members, no player in them and no war on. It is met at that time, from
the state of that time (**Wars**). **A simulated leader with a player in the alliance begins a search** half an hour to four hours after the last war,
or after the player came, for the largest size there is an opponent for: a plain member could not, and would never see one.

In the battle each member attacks once in 90 of a hundred and a second time in 75 of those, somewhere between its first and its last
part, a base at most two places off their own. **Everything follows from the war's id, the rosters and the battle's times**, never from
the score or the look, so a war looked at every minute, once at its end or by a host started anew in between is the same one.
An attack on a simulated player is drawn, by the league's odds and 10 in a hundred harder or easier for each Command Center level between
the two. One on a player is entered as `due` and fought by the server between requests, one at a time beside the raids
(`OnlineRpcs.has_raids`, `work_raid`), on the frozen base (`WarRules.fight`): no call waits for one, and the war closes with
the last. Its player sees it among the war's defenses and can watch it. One who is put out attacks no more.

Their bases are frozen with the reinforcements they would have as members then. A war between alliances no player is in, and that
owes nobody, goes with the upkeep. Of the shipped sizes an account meets 5 on the fake: an alliance it founds grows to 8, and the open one it can join to 13, which is
enough for 10.

**A long absence** brings few of them (`HOURS_AT_MOST`, 72, as for the league). A leader begins no search once no player of the alliance has been
heard from for so long, nor one whose war would have been over for as long by now. So at most as many wars are made as 72 hours have room for, two or three by the
shipped times, whether the player was away a week or a year. Back from longer, they find a search
that begins as they come, and its war is theirs from the start. On the development Mac a year away from a maxed base takes the
server 0.6 s, the two battles on it of the war that was on as they left.

**Which searches a leader begins depends on whether anybody else calls** while the alliance's players are away. The next one waits for the last battle of the war
before it on a player's base, which the server fights only after a call, and is dated then if that is later; its time is the seed of who answers and of the war itself. And what has been over for
too long is reckoned from the call that finds it. So a plain member who was away for some days may find another tally of wars won and lost than if nobody else
had been on the server. That is accepted: it takes another player there, no war that was met comes out otherwise, and nothing owed is lost.

**Their league** (`SimulatedLeague`). Two battles an hour among an account's own simulated players move the board while the
player is away from it: no battle is run, but who meets whom and the stars are drawn, and the points move by
`LeagueRules.points_for`, so none are made or lost, and the alliances' totals move with them. They are caught up with as
the account asks for the board; a sync alone changes nothing: the first look notes the hour, and each hour since is drawn from its
own seed, so it comes out the same looked at hour by hour or all at once. Of more than 72 hours the first are passed over,
which bounds a call to 144 draws and a card for each of the sixty. The same calls at the same times give the same league,
but looking at the board does change who raids later: raiders are picked by their points, which it has moved.

**Two accounts on one server** (`--bots`) see one board, with each other and each other's simulated players on it; each
moves only its own sixty. An answer is no longer for it. The time it takes goes with the players there are, since
every card is sorted, which only the fake does (**The league's board**): on the development Mac 1.3 ms with one account
(61 cards) and 2.2 ms with ten (610), and with 72 hours to catch up with 20 to 22 ms, whichever it is, with
nothing else running, 30 to 38 ms on a busy machine.

**Their talk** (`SimulatedChat`). In each five minutes one of an alliance's simulated members says something four times
in ten: which, who and when follow from the alliance, the slot and who is in it. It is done when a player of that
alliance next syncs or asks anything of its room, each line at the time it falls at, and no further back than two
hours. The lines stand in the code, being no balance; none names or answers anybody. A room is made only where a
player is or comes, and after a request `tidy` lets go of every one that only simulated players are left in, so
**an account keeps one room**, that of the alliance it is in: 30 KB as people write, and at the very most 150 KB, a
hundred lines of the longest text under the longest name. A player who comes back to such an alliance finds its talk
begun anew, where a real server would have kept it.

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

## The loopback server

The same host, rules and stores in a process of their own, for games on the same machine: what the game
does on it, it does across a real socket, with nothing shared but the wire. **It is a tool for building and
testing, not a server for players**: it listens on 127.0.0.1 alone, keeps everything in one file it writes
whole, does one request at a time, and knows a player by a device id. Its process is the pattern of the
headless rules service a real server will call.

`tools/online_server.gd` is the process (its header has the arguments), a thin loop over
`LoopbackServer`; `tools/harness/run_pair.sh` runs it, on a free port with a store of its own, and stops
it. It opens no window and no scene of the game's, and keeps nothing under `user://`. `--bots` fills the world with
`SimulatedWorld`'s players; without it the clients are the only ones.

- **A request is run by a worker** (`HostWork`), one at a time over all the connections, and what it changed
  is in the file before its answer leaves, as in the fake. When the file cannot be written the connection is
  ended with no answer, and what there is to push waits until a write has it, the newest 64 notices and 64 lines at
  most (`OnlineApi.PUSHES_WAITING`). Of the notices let go of, an alliance's news is in its player's list; that of an
  attack was only to hurry the next sync, which brings the attack all the same; and that an alliance changed is seen
  at the next look at it. A connection that lost a line is ended, as Nakama ends one with too much waiting, so that its
  client comes in again and lists the room. What waits for a connection goes with it, and with its place in the room,
  so it reaches nobody else. Every connection is polled meanwhile. Whose turn it is goes round the connections; a
  connection's next request waits until its last answer has left, so its answers are in order.
- **Raids** a sync found due are fought when no request waits, a task each, as in the fake (**Raids while a player
  is away**); with `--bots` only, since nobody else raids by itself. Nobody can ask for one.
- **The time** is the machine's clock, given to the host with each request. With `--harness` it is a clock of
  the server's own that only an admin call moves (`{"id", "admin": <secret>, "call": "clock" or "stop",
  "args"}`); there are no admin calls without `--harness`, and none without the `--secret` it was started
  with.
- **However it ends, the file is whole.** An admin `stop` finishes the request at work and answers it. A signal
  ends the process where it stands, which loses at most a request nobody was answered.
- **A store no server wrote is refused**, not written over, unlike the fake's.

### The wire

One JSON text frame each way on a WebSocket:

| | Frame |
| --- | --- |
| A request | `{"id", "call", "args", "token"}` |
| Its answer | `{"id", "ok", "code", "message", "payload", "server_time"}`, as the host gives it; `id` null when the request could not be read |
| A push | `{"notice"}`, no id; to every connection whose `open_socket` its user made |
| A channel's line | `{"message"}`, no id; to each connection that has joined it |

A request's text goes through the one door every request does (`OnlineHost.answer`). Before it:

| What comes | What happens |
| --- | --- |
| Up to 256 KB | the host's limits hold (**Limits**) |
| Up to 512 KB, one frame | read, and answered `too_large` |
| More; a binary frame; one that breaks the protocol; text that is not UTF-8 | that connection ends |
| Bytes that are UTF-8 with a NUL | `invalid`: `LoopbackWire.is_text` looks before the engine makes text of them |
| An opening that is none, or not over in 5 s | the connection ends |
| More than 100 connections | turned away |
| An answer over 511 KB | `internal` in its place, by the host itself; a frame from a server over 512 KB ends the client's connection |
| Answers left unread | the connection's next request is not begun; it ends after 30 s, or with 1 MB waiting |

Nothing a connection sends writes an error to the log. The engine's own WebSocket logs one for every opening
it cannot make out, and for an endless one an error a poll, so its errors are silenced for the instant a
connection that is still opening is polled; an error of a request at work in that instant is lost with them.

### The client: `LoopbackBackend`

`--backend=ws://127.0.0.1:<port>`, exactly so, a port of plain digits and nothing after it, puts it
behind the `OnlineClient`, which does not know the difference. The first call that needs a connection
makes one, so the client's back-off paces the attempts. When a connection ends, the calls sent and not
answered are `timeout`, those not sent `offline`, and `socket_closed` is told; one that takes 5 s to open
or 30 s to answer is given up. Everything travels on the one connection, so a lost request closes the
socket too, which the client opens again (**The client**).

A server's word is not taken for anything: a frame that is neither the answer to the oldest call nor a push,
every part of it of its type, ends the connection, and that call is a `timeout`.

A `FaultPlan` breaks the connection itself: before the request is sent (`offline`), or as its answer comes
(`timeout`).

### Costs

On the development Mac: a `ping` 14 ms there and back against the fake's 7, a `base_sync` of 34 KB 42 ms against 35 to
41 (both wait for frames on the way). The process holds 178 MB, nearly all of it the engine, and 7 MB more with 50
connections; idle it takes 0.3% of a core, 0.9% with 50 connections. Fifty new connections signed in at once
take 0.28 s, and fifty pings at once 62 ms.

## Which backend

| Run | Backend |
| --- | --- |
| A debug build | the fake |
| A release build | none, until there is a server: no player ever meets the fake as one |
| `--backend=local`, `--backend=off` | what it says, in either |
| `--backend=ws://127.0.0.1:<port>` | in a debug build, the loopback server there; none in a release build. Nothing fails or waits unless `--backend-faults` says so |
| Any other `--backend` | none, with a warning |

The fake's file is `backend.json` and the device's `device.json`, both beside the save as
`settings.cfg` is, so a run with `--save-path` has its own. They are not part of the save. Both, and
the save, are written through `AtomicFile` (`src/atomic_file.gd`): a temporary file beside the real
one, read back and compared, that then takes its name. A game killed or a disk filled in the middle of
a write leaves the file as it was. It is no guard against the power failing.

## Tests

`test/net/`: `test_time_source.gd`, `test_online_host.gd`, `test_local_backend.gd` and
`test_online_client.gd`, with `test_online_rpcs.gd` (every function through the host's door, by the players
of `test/support/online_world.gd`), `test_raids.gd` (raids while away, at the same door, the host stopped
between any two steps), `test_alliance_nudge.gd` (what a game shows of an alliance following what others do),
`test_simulated_world.gd` and `test_alliances.gd` (alliances through the door, among
simulated players and in the client), `test_channels.gd` (the channels with nothing in front of them), `test_chat.gd`
(their guards, each one taken away as well), `test_online_chat.gd` (the client's chat, two games on real
sockets), `test_donations.gd` (units given, through the door and a socket, and played at random) and
`test_online_donations.gd` (in the client, two games on real sockets), `test_wars.gd` (wars between players through the door, every way a base is
written after a battle began, and another server's request behind every read), `test_simulated_wars.gd` (the simulated players' part, the same however often
it is looked at), `test_online_wars.gd` and `test_online_wars_played.gd` (in the client: what it does with any state, and whole wars, under faults and
between two games). The runner has no frames, so `test/support/net.gd` pumps a backend's
queue to an answer. `test_loopback.gd` runs a `LoopbackServer` and its clients behind a real socket in the
test's own process (`test/support/loopback.gd`), on a port the system finds free. The `online_session`
harness scenario runs the session in the game, through an outage and back, `pvp_core` an attack with no
screen, under faults and through a killed client, `pvp_attack` one in the game, by taps, and `defenses` a
base raided while its player is away, and `chat` an alliance's chat and `donations` units asked for, given and fought with, under faults too. On the loopback server
(`run_pair.sh`), `pvp_core`, `pvp_attack`, `chat` and `donations`
run as they are, `defenses` its parts that need no more than the client, `pair_attack_a` and `_b` are two
games of which one raids the other, and `pair_alliance_a` and `_b` one alliance, `pair_chat_a` and `_b` its chat,
through a killed server, a lost connection and one put out, `pair_donations_a` and `_b` units given, and `pair_outage_a` and `_b` a raid with the
server killed at work and a game killed in mid-battle.
