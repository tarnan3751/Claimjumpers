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
| 1 | The foundation: the interface, the client's session, the time source, the host with accounts, storage and RPCs, the fake with its faults, limits and file. Beside it, in core: the battle check and the rules' version, and the rules and numbers of matchmaking, attacks, shields and the league | Built 2026-12-26 |
| 2 | PvP underneath: the base's snapshot and its sync, attacks begun, submitted and settled, the simulated players | Built 2026-12-26 |
| 3 | PvP in the game: players' planets in the system, scouting, the attack and its result, its row in the Battle log and its replay | Built 2026-12-26 |
| 4 | The loopback server, and two games run against it | Built 2026-12-27 |
| 5 | Attacked while away: simulated raids, shields, the defence log and its replays | Built 2026-12-27 |
| 6 | Revenge and the league | Planned |
| 7 | Alliances: the rules, the host's functions, the client's calls and the simulated ones built 2026-12-27; the screens to come | In progress |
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

Left for the slices that use them: channels, leaderboards, changing a
name, blocking.

## 5. Decisions of slice 2

- **The host's functions are wrappers.** `OnlineRpcs` reads, asks a rule, and stores its answer in one
  batch against the versions read, which is what two servers' worth of raiders need to share one lock.
- **An attack's id counts down with time**, so the first page of a log in key order is the newest.
- **A battle is seeded by the defender**, not drawn: the planet shown is the ground fought on. No rule of
  the sim draws from the seed yet; one that does will make every raid on a player roll alike, and the
  ground's seed will then have to part from the battle's.
- **The first sync of a run takes the account over**, and no later one does, so two devices left on do not
  pass it back and forth.
- **A game killed in battle has fought it.** Its commands are noted as it goes, and the server runs the
  battle on. One never submitted costs points and no units.
- **The fake writes what a request changed before it answers.** A base may be behind its server, since
  events bring it up; nothing brings a server up to a base, so a file written later, even a second later,
  left a base in conflict for good when the game was killed in between.
- **What the fake stores is proven as it is stored**, a piece at a time by the request that changed it:
  proving a megabyte at once took a sixth of a second on the development Mac.
- **There is always a way out of a sync that has stopped**: `take_over()` makes the base there is the
  account's.
- **A player may scout and attack only whom they were offered**, or a list of everybody would let a client
  pick the richest; and from a set only once, and for an hour, or one kept for good would let it come back
  whenever a shield ends.
- **A base tied to the account is told so until it says so.** A game can be killed between the server tying
  a base and the base being saved with it, so what the base said of itself before is kept until then, and
  only that is recognised. Anything broader would take an old save, put back after a raid, for the base it
  was, and undo the raid.
- **Another base ends the attack of the last one**, on both sides.
- **Another set of targets is earned by fighting**, or waited for.
- **A lost request is made again** before the session is given up. Under a third of requests failing, a
  session otherwise hardly ever outlives its first few calls.

**Open, for the maintainer.** An attack never submitted costs the points of a defeat and no units, so a
player who sees a raid go wrong can end the game and keep the army. And uploads are trusted: an upload's
`seq` proves only that a client knows the number, so one forged after a settlement keeps the army it spent
or undoes a loss. The second goes with validating the economy command by command
(`docs/project_overview.md` §3.2). A third is what earns another set of targets before it is due: now an
attack with one unit deployed, so somebody ready to spend a unit a set can look at every base in reach
(`docs/reference/online-rules.md`, **Who can be attacked**).

Left for later slices: a screen that offers `take_over()` after a `conflict` or on another device; attacks
on the player by the simulated players; revenge, as another list beside the offered one.

## 6. Decisions of slice 3

- **`main` is the one place the client meets the screens.** It hears the client's signals and hands on
  what the client keeps; the map, the battle and the log know nothing of a server, as before.
- **No players, and why.** A map without them looks the same whatever the cause, so a chip says it. It
  stands in the header, since anything in the planets' room would change their framing.
- **Beginning an attack blocks other battles, not the screen.** The answer may take seconds on a bad
  network. The player may look elsewhere meanwhile; the battle opens wherever they are, because by then
  the server has begun it.
- **The result shows at once and is set right in place.** Waiting for the server would put a pause after
  every battle for an answer that nearly always agrees.
- **Units out on an unsettled attack are left out of an expedition.** Expeditions work with no server, and
  the base shows those units until the server has settled; without this they would fight twice.
- **A player's battlefield is one of three dry kinds of land in their planet's hue.** Their planet is the
  home planet's design, so a sea or a cloud under the battle would be another planet's.
- **What came of an attack nobody saw settled is told once the log names the player**, one path for a
  result left early and for a game closed in mid-battle.
- **Units out on an attack stay out until the server answers**, with no time limit: a submission whose
  answer was lost may have been settled. The price is that a player who sent in every unit and lost the
  server cannot raid until it is back.
- **The log's rows carry the rules' stamp**, so a card says that its battle is too old to replay before
  anybody asks for it. A row stored before has none and counts as old.

## 7. Decisions of slice 4

The loopback server is there to find out what leaned on being in one process. The rules and the host's calls
did not and are as they were. The client did, in how it lost a session, and it believed what it was sent.

- **One connection carries everything**, calls and pushes, where a real server has HTTP beside its socket. It
  is simpler, and harder on the client: any lost request ends the session.
- **The engine's WebSocket is used**, not one of our own. Its frames were tried with everything that should
  break them and closed quietly; its opening handshake logs errors, which are silenced for that poll. A
  handshake of our own would have meant the framing too.
- **A connection is served one request at a time, by turns**, so a client that floods or never reads costs the
  others one request's wait at most.
- **The shared clock is the server's under the harness.** A driver moves it with a call it waits for, so two
  drivers and the server never disagree about an order that matters; the drivers tell each other what
  they have done by files in the run's folder, not through the server.
- **Scenarios read the server's side from its file**, on the fake and on the loopback server alike, which also
  proves each time that the file has what was answered.
- **A read names at most 100 objects.** One request could otherwise ask for the same large object thousands of
  times, a gigabyte of answer to build while everybody waits.
- **A closed socket is not a lost session while a request is being made again.** One lost request closes the one
  connection, so the client went offline where the fake, which loses only the request, did not; and after any
  failed request but a beat it waited for the next beat, up to 45 s, before it tried again.
- **Nothing sent is believed, on either side.** Every part of a request, an answer and a push is read by its
  type, and a payload is held to a shape before any of it is used, so a bad one is a failed call and never half
  an answer taken.
- **Numbers no game uses are refused before they are parsed**, as control characters are, since the engine logs
  what it cannot hold. The look at them is one walk over the text and no pattern: a pattern that skipped the
  strings looked for the end of one that never ends from every quote in it, 100 s for a request of 256 KB.
- **A server's time is believed within two days of the device's.** The base is advanced to it and saved, which
  no broken server should be able to do to a base. The price is that a device whose clock is further off has to
  be set right before it can go online.
- **A release build has no way to a loopback server**, and a debug build's leads to this machine alone.

## 8. Decisions of slice 5

- **A raid is an attack by the rules that are there.** The simulated player is given an army and a script;
  everything else is what a player's attack goes through. So what is seen, the loss, the shield, the
  replay, is what a real raid will show, and nothing of it is thrown away when there are players enough.
- **Raids are worked out as the player comes back**, from what is stored and the time, as late attacks are closed.
  No timer runs, and a server that was off for a week gives the same raids as one that was on.
- **They are fought on the base as it was stored**, before the base that comes back is taken. The client is
  told that there is more and asks again: the player plays on, and sees the first events within a second.
- **A raid is stored whole.** Begun, fought and settled in one batch, it leaves no lock and no open attack
  for a killed game to find.
- **The report waits for the last raid**, so an absence is told of once, all together.
- **A raid on request is no RPC.** The fake has a method for it, and a socket carries only calls.
- **A defence has a colour of its own**, the shield's blue, which nothing else on the HUD wears.
- **The shield's chip stands under the Log button.** The top row is full at a phone's width.

**Open, for the maintainer**, each a number in `data/online.json` and untuned:

- `raids.per_absence` 3, `wait_seconds` 1,800 and `spread_seconds` 3,600: how often a player who is away is
  raided. The wait holds after a raid that won no star too, which earns no shield; without it three
  could fall in a row.
- `raids.housing_pct` 60 to 100 and `kinds` 3: how strong a raider is. On simulated bases of Command
  Center 3 to 10 between 39 and 75 in a hundred win a star; on the template base none does.
- What a failed raid is worth. The player raided gains `league.loss_points` less the shift of up to `max_shift`,
  at least 10 points, and nothing limits how often. The template base, away in stretches of 95 minutes for 7.9
  days, took 135 raids and went from 1,000 points to 2,483, and was still gaining about 160 a day. The league's
  slice has to settle it.
- Raiders bring no abilities, and any simulated player in reach may raid, one the player has just
  beaten included.

Left for later slices: revenge on a raider; a push notification of a raid, which needs a phone's own service.

## 9. Decisions of slice 7, alliances without a screen

- **An alliance is stored objects changed by RPCs**, not one of Nakama's groups: read in its source, the group
  calls cannot be made once, charge a base, hold one alliance a player or keep requests private
  (`docs/reference/online-rules.md`, **Why not Nakama's groups**, with the places). `Backend` gains no group call.
  The real server's groups go unused, and the chat slice needs a room channel guarded by membership.
- **A name is an object of its own**, created only where there is none, and a player's membership another. Both
  are in the batch that founds or joins, so a race for either has one winner.
- **A role is asked for by its name**, not a step up or down, so a repeated request does it once.
- **What founding costs is a base event**, `alliance_founded`, like everything a server does to a base. It adds
  nothing to the save, so the save's version stays 7.
- **Founding is asked with the base's event number**, which founding itself moves on, so a request that comes again
  after its answer is forgotten is refused with nothing kept for it. And whatever a function writes without having
  read it is only ever created.
- **Raids due come first** for founding and joining, which read the base; no other call here does.
- **News comes twice, by a push and by the next sync**, and is told once. The client's own state never depends on
  a notice: a sync says how the player stands, and news is told after a sync later than it. A request that is over takes the
  news of it back.
- **Name and emblem are fixed**, so nothing has to rewrite the cards of thirty members.
- **Simulated leaders answer lazily**, like raids fall: the answer and its time are drawn, and done when the player
  next asks.

**Open, for the maintainer**, every number a placeholder in `data/online.json`: the cost (4,000 metal and 2,000
crystal); the Beacon's level; 30 members; the lengths of names and descriptions; the characters of a name, ASCII
alone for now; the words refused, none yet; how many emblems; 5 requests a player and 50 an alliance. And
as rules: whether officers may make officers; whether a kicked player may ask again at once, or a ban is
needed; what becomes of an alliance whose leader never returns; whether members of one alliance may be offered
each other to attack, as they are now; and whether a founding undone by a `take_over()` is charged again: now
the alliance stays and the resources are back.

## 10. To check before the adapter

The entries marked † in `docs/reference/online.md`: the endpoints' names, that a storage batch is
written whole or not at all, how a lost version is told from a refused permission, the lengths
allowed for device ids and names, and that a before-hook on storage writes can refuse the reserved
collections. Also how a function finds and deletes a user's notification it sent before, for news taken back or said again; without
it such news is only old. Before the chat: that a room channel can be guarded by a check of alliance membership.
