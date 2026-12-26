# The online seam: a backend interface, its fake and the online rules

The record of the work that lets PvP, alliances and chat be built before there is a server. Status:
**in progress**, begun 2026-12-26. How the built parts work is in `docs/reference/online.md`.

## 1. The aim

Milestone 3 needs a server (`docs/project_overview.md` §2.2, steps 7 to 9), and the features on it need
long work in the game that does not depend on which server it is. So the client's side comes first,
against a stand-in: one interface for everything online, an in-process fake behind it, and the
server's rules as core code that the fake runs. The real server is then an adapter and a rules
service, not a redesign of the game.

Out of scope: the Nakama adapter, TypeScript, real accounts, purchases, alliance wars, push
notifications.

## 2. The design

- **One interface, shaped as Nakama.** `Backend`'s calls are Nakama's concepts (sessions, storage
  objects with versions and permissions, RPCs, groups, channels, leaderboards, notifications), with
  its limits held by the fake, so the adapter translates.
- **One client in front of it.** The game talks to one long-lived `OnlineClient` and never to the
  backend. Screens come and go, and a coroutine that resumes on a freed node is an engine error; the
  client awaits, and screens read what it keeps and hear its signals.
- **Everything can fail.** The fake passes every request as JSON text, late, and drops requests or
  answers when told to. A lost answer may have taken effect, so a changing call carries a
  `request_id` and repeating it gives the first answer.
- **The rules are core code, as "stored objects in, writes out".** Godot runs them; Nakama's
  TypeScript cannot. So the real server's functions will read the objects, call a headless Godot
  service that holds these rules, and commit the writes. Written that way from the start, the same
  rules serve the fake, the loopback server and that service.
- **The fake first, then a loopback server.** The second is a headless Godot process with the same host
  behind a socket on this machine, so two games can meet. The host's one door, JSON text in and out,
  is the boundary both share. It is also the prototype of the rules service.
- **The base stays the client's for now.** It runs `BaseState` locally and will send snapshots. Whether
  the server validates the economy command by command stays open (`docs/project_overview.md` §3.2);
  hosting the rules in headless Godot makes running the core there the natural answer. Every command
  of the player's already passes one point (`PlacementController.command_applied`), so sending them
  instead would change the client and the backend, not the game.
- **What the server does to a base** will arrive as numbered events, each applied once and in order by
  a command of `BaseState`: an attack settled, a loss in defence, a donation.
- **Time follows the server** in a session and never runs backwards. A server far behind the device
  means a clock set ahead; the base's times are then moved back together rather than frozen.
- **No fake in a release build.** Its players are simulated, and a build for players must not pass them
  off as people.

## 3. The slices

| # | Slice | Status |
| --- | --- | --- |
| 1 | The foundation: the interface, the client's session, the time source, the host with accounts, storage and RPCs, the fake with its faults, limits and file. Beside it, in core: the battle check and the rules' version, and the rules and numbers of matchmaking, attacks, shields and the league | Built 2026-12-26; nothing calls the rules yet |
| 2 | PvP underneath: the base's snapshot and its sync, attacks begun, submitted and settled, the simulated players | Planned |
| 3 | PvP in the game: players' planets in the system, scouting, the attack and its result | Planned |
| 4 | The loopback server, and two games run against it | Planned |
| 5 | Attacked while away: simulated raids, shields, the defence log, the replay viewer | Planned |
| 6 | Revenge and the league | Planned |
| 7 | Alliances | Planned |
| 8 | Chat | Planned |
| 9 | Donations | Planned |

Shields come with the simulated raids, which would drain a base without them; chat before donations,
since a request for units is a message in the alliance's chat.

## 4. Decisions of slice 1

- **The host answers text, the fake moves it.** `OnlineHost` has no socket, file, thread or clock, so
  the loopback server wraps the same object.
- **Requests run on a worker thread, one at a time.** Checking a battle takes 0.15 to 1.6 s on the
  development Mac and many times that on a phone (`docs/reference/battle.md`), which no frame can hold.
- **Offline, the clock goes on from the session's** by the device's rather than falling back to it bare,
  so a short outage moves no timer, and a device's clock changed during a session earns nothing when
  the session drops. What the device's clock ran while the app was paused is added, since a sleeping
  phone's counter stands still; a clock set forward in a pause looks the same, and offline play trusts
  the device's clock as much.
- **What the game trusts lies in reserved collections**, which only the server's side writes. A
  permission cannot carry the rule: a client may store an object no client may write.
- **Whatever is stored can be loaded.** The checks on a write, by a client or by the server's own code,
  are the ones on a file, and a file is read back before it is written. A server's file is one text, so
  a single character its parser refuses would take every player with it.
- **The limits are constants, not data.** They belong to the transport and are not balance.
- **Payloads are checked before they are walked.** A payload nested a few hundred deep ends the process
  when a script recurses over it on a worker thread, so the one place text becomes an object refuses
  deep nesting and numbers JSON cannot hold.
- **The device's file is `device.json`**, apart from the save: an account belongs to the device, and
  resetting a base does not make a new player.

Left for the slices that use them: groups, channels, leaderboards, notification lists, changing a
name, blocking; the client's journal of a battle under way; what listens to `rebase_needed`; what
listens to `command_applied`.

## 5. To check before the adapter

The entries marked † in `docs/reference/online.md`: the endpoints' names, that a storage batch is
written whole or not at all, how a lost version is told from a refused permission, the lengths
allowed for device ids and names, and that a before-hook on storage writes can refuse the reserved
collections.
