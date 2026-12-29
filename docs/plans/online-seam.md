# The online seam: a backend interface, its fake and the online rules

The record of the work that lets PvP, alliances and chat be built before there is a server. Status:
**in progress**, begun 2026-12-26. How the built parts work is in `docs/reference/online.md`.

## 1. The aim

Milestone 3 needs a server (`docs/project_overview.md` §2.2, steps 7 to 9), and the features on it need
long work in the game that does not depend on which server it is. So the client's side comes first,
against a stand-in: one interface for everything online, an in-process fake behind it, and the
server's rules as core code that the fake runs. The real server is then an adapter and a rules
service, not a redesign of the game.

Out of scope: the Nakama adapter, TypeScript, real accounts, purchases, push notifications.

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
  a command of `BaseState`: an attack settled, a loss in defense, a donation.
- **Time follows the server** in a session and never runs backward. A server far behind the device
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
| 5 | Attacked while away: simulated raids, shields, the defense log and its replays | Built 2026-12-27 |
| 6 | Revenge and the league: the rules, the host's functions and the client's calls; Revenge in the Battle log and the league's screen | Built 2026-12-27 |
| 7 | Alliances: the rules, the host's functions, the client's calls and the simulated ones; and the alliance's screen | Built 2026-12-27 |
| 8 | Chat: the rules, the host's channels and their guards, the client's room and the simulated members' talk; and its tab in the alliance's panel | Built 2026-12-27 |
| 9 | Donations: the rules, the save, the host's functions, the client's calls, the simulated members' and the deploy bar; and asking and giving in the chat | Built 2026-12-27 |

| 10 | Wars between alliances: the rules, the host's functions, the frozen bases, the client's calls and the simulated alliances' part; and their tab in the alliance's panel | In progress, begun 2026-12-29 |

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
  only that is recognized. Anything broader would take an old save, put back after a raid, for the base it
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
- **A defense has a color of its own**, the shield's blue, which nothing else on the HUD wears.
- **The shield's chip stands under the Log button.** The top row is full at a phone's width.

**Open, for the maintainer**, each a number in `data/online.json` and untuned:

- `raids.per_absence` 3, `wait_seconds` 1,800 and `spread_seconds` 3,600: how often a player who is away is
  raided. The wait holds after a raid that won no star too, which earns no shield; without it three
  could fall in a row.
- `raids.housing_pct` 60 to 100 and `kinds` 3: how strong a raider is. On simulated bases of Command
  Center 3 to 10 between 39 and 75 in a hundred win a star; on the template base none does.
- What a failed raid is worth. The player raided gains `league.loss_points` less the shift of up to `max_shift`,
  at least 10 points, and nothing limits how often. The template base, away in stretches of 95 minutes for 7.9
  days, took 135 raids and went from 1,000 points to 2,483, and was still gaining about 160 a day. Settled in
  slice 6 (§10).
- Raiders bring no abilities, and any simulated player in reach may raid, one the player has just
  beaten included.

Left for later slices: a push notification of a raid, which needs a phone's own service.

## 9. Decisions of slice 7, alliances without a screen

- **An alliance is stored objects changed by RPCs**, not one of Nakama's groups: read in its source, the group
  calls cannot be made once, charge a base, hold one alliance a player or keep requests private
  (`docs/reference/online-rules.md`, **Why not Nakama's groups**, with the places). `Backend` gains no group call.
  The real server's groups go unused, and the chat is a room channel guarded by membership (§11).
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
- **What founding and joining need is asked in one place**, by the server's functions and by whoever shows it
  beforehand, so a need added later cannot be told by the one and not the other.
- **Members are nudged when their alliance changes**, by a push that names it and is never kept. The game decides
  whether to look again, since only it knows whether the alliance is on the screen, and a push that is lost costs a
  view that is behind until the next look. A request taken back is told so too, to those who could answer it.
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

**On the screen**, the slice's second half (`docs/reference/hud.md`, **Alliance**):

- **The button stands above Expedition.** In the top right column it was the widest of five things, its burst on the league's
  points; at the bottom left it stands with the other way out of the base, under the thumb, and that column stays as it is.
- **The button is there without a session**, unlike the league's, which has points to show: an alliance is something to
  look for, so the panel says why there is none.
- **A role's rights are asked of the rules** for each row, so the screen cannot offer what the server refuses. What
  founding needs of the base has no check of its own in the rules yet, only inside `found`: the link compares the Beacon and the cost
  with `online.json` itself.
- **The emblem is a plate, a mark and a color drawn in code**, twelve marks and eight colors as the data has them.
- **All who ask to join at once are one toast**, since fifty may ask; every other notice is its own.
- **A request taken back is not heard of**: its notice goes with no push, so the badge may count one too many until the alliance
  is next looked at.

## 10. Decisions of slice 6, revenge and the league without a screen

**What a defense can gain is bounded, in data alone.** `league.max_shift` is 20, equal to `loss_points`: a failed attack
moves nothing once the defender is 400 points ahead, so a raider with `r` points never lifts them above `r` + 400
(`docs/reference/online-rules.md`, **League points**). With 10, as before, each failed attack paid at least 10 points
however far ahead the defender was, and there is always a raider, as the search for one widens until it finds three.
Measured on the shipped data through the host: the points after 7 days from 1,000, of a player who comes back every
95 minutes / every day / once, the mean of three accounts, of one for the maxed base:

| Option | CC 3 | CC 6 | CC 10, simulated | The template base |
| --- | --- | --- | --- | --- |
| `max_shift` 10, as before | 759 / 785 / 941 | 1017 / 1026 / 996 | 1183 / 1259 / 1058 | 2386 / 1377 / 1056 |
| **`max_shift` 20, chosen** | the same | the same | the same | 1563 / 1377 / 1056 |
| and `gap_per_point` 10 | 785 / 811 / 946 | 1096 / 993 / 993 | 1151 / 1246 / 1045 | 1407 / 1273 / 1018 |
| at most 40 points a day in defense | 759 / 784 / 941 | 969 / 1004 / 996 | 1058 / 1220 / 1040 | 1290 / 1276 / 1040, still rising |
| raiders with full Hangars | | | | 2283, every 95 minutes |

After 30 days of short absences the chosen rule stands at 1,565 and has since the eighth, for a player who never opens the
league. With the board read at each return the same base reached 1,583 by day 9 and 1,632 by day 24, since the battles
drawn among the simulated players spread them out slowly, and the `r` of the bound rises with the highest of them: they
lie between 451 and 1,535 after 150 days, the highest reaches 1,893 near day 900, and from there to day 1,500 it rises no
further. The bound holds throughout. Giving no points for simulated
raids would hold them still, but not a league of people: in a model of 400 players over 60 days, illustrative only,
its stars drawn from an invented skill, a base nobody beats and nobody plays ended between 49,000 and 75,000 points with
everybody else's median between 213 and 385 under the old rule, and at 2,360 to 2,640 with a median near 995 under this one.

It has side effects: a win pays 10 to 50 points at three stars, not 20 to 40; a defeat costs 0 to 40, not 10 to
30; and failing against somebody 400 points ahead is free. What an active player wins never falls below 10 points at
three stars, so climbing by playing has no end.

- **The defense's row is the right to a revenge.** It is written by the server, once for each defense, with a version of its
  own, so nothing else has to be kept, and of two revenges at once one is stored.
- **A revenge is an attack.** One more argument to the scout and the beginning; everything after that is the path there is.
- **A scout for a revenge is refused for whatever the attack would be**, but an army that is missing: the shield, the
  guard, the Command Center range, an attack of the player's own. One of an offered player is not. The player has
  chosen this one already, and should learn it before choosing an army; the revenge is left.
- **The league is what the tiers already do**: a win bonus of 2 to 8% of the attacker's own storage, paid since
  slice 2. They have names now. Nothing new is paid.
- **The cards are the board.** Nothing is kept beside them, so a player's row is right the moment an attack is settled.
  One answer has the top and the player's part, with no page to ask for.
- **The board waits for raids that are due**, and the client does the waiting: fought inside the call, up to three of
  them would hold every other player up for a second and more.
- **The simulated players fight each other by the hour**, drawn as the board is asked for. A sync alone changes nothing,
  and the same calls at the same times give the same league. Looking at the board does influence who raids later, since it
  moves the simulated players' points and raiders are picked by them; that is accepted, for simulated players.
  Catching up with 72 hours, the most there is, takes 20 to 22 ms on the development Mac with nothing else running and 30 to 38
  ms with it busy, on the worker.
- **A revenge outlives the base it was for.** After a `take_over()` the new base may still avenge what was done to the one
  before it, once: the log is the account's.

**Open, for the maintainer**, as product defaults, all of revenge's:

- It is open for 3 days (`revenge.open_seconds`) from the battle, and while its row is among the 20 of the log. The time runs
  while the player is away: raids fall in the first hours of an absence, so whoever is gone for much longer than that
  comes back to none left to avenge.
- Every defense can be avenged, whatever its stars; a revenge cannot.
- The target's shield, their being online and an attack on them are respected, and the revenge waits; the Command Center
  range is kept, so a target who has left it cannot be avenged on.
- It is used up as it begins, fought or not. It shortens the player's own shield like any attack.
- It leaves the set of players offered as it is and earns no other. Members of one alliance may avenge each other.
- The names of the leagues, Drifter, Prospector, Raider, Marshal, Warlord and Sovereign, are placeholders.

**An attack never submitted** (§5) stays as it was, with two things more: begun as a revenge it uses the revenge up, and
against somebody 400 points ahead it costs nothing at all.

**On the screen**, the slice's second half:

- **Revenge goes by the map.** The raider is scouted from the log first, so a refusal is told there; then their planet and
  sheet are the ones of any player, and nothing of scouting, the shield's warning or the attack is there twice.
- **The raider stands among the players offered**, in the place of one of them when there are three, as many as the map
  has room for; the one left out is there again once it closes.
- **The league's button shows the points**, so they are seen without opening it, and stands under LOG where the
  corner is free; the shield's chip moved below it.
- **The board shows no alliance**, though its rows have it.
- **The map still says "Tier 3"** on a player's label and sheet; the leagues' names wait for the maintainer's word on them.

## 11. Decisions of slice 8, chat without a screen

- **A room channel an alliance, guarded by hooks**, read in Nakama's source
  (`docs/reference/online-rules.md`, **Chat**, with the places). Groups of Nakama's kept in step with the alliances
  would bring its built-in check of membership, and a second store that can drift and a dozen calls to shut.
- **The guards stand apart from the channels.** The host's channels let anybody in, as the real server's do, and each
  guard has a test that takes it away and finds the door open. A stand-in with the check inside it would never
  show a hook forgotten.
- **The host knows connections.** A presence belongs to one: a second device hears nothing until it joins, and one
  that drops hears nothing more.
- **Nobody is told by the room that they were taken out.** Nakama tells only those still in it, so the client hears
  of it by its notice, here too.
- **A repeat is known by the server from the room's own lines**, by sender and id together, since Nakama's chat has no
  request ids. The pace is counted there too, so a line stores nothing but itself.
- **The newest hundred lines, and no cursor.** It is all a client holds, so the stand-in's bound and a server that
  keeps everything look the same.
- **Join first, then list**, and take the hundred in the place of all when there may be a hole. Whether there may be is
  told by the lines held before the join alone: one said just after it is in the newest page whatever was missed.
- **A room the server does not give is asked for once a beat**, sooner than the next would be. A hook that breaks is
  one answer of the real server's, and the chat must neither stay shut for it nor ask without end.
- **A line that failed is sent again by the player alone**: minutes later it may be out of place. It keeps its id, by
  which the server knows it among the room's newest hundred lines. After a hundred others it would be said a second time.
- **What the server says is a kind with names**, told by comparing an alliance before and after a change, so the
  rules of alliances know nothing of a chat.
- **How far a player has read is the device's to know.** On the server it would cost a write a reading.
- **Simulated members say general things**, by a schedule and never in answer, so none is taken for a person who
  speaks to the player.
- **An account keeps one room on the fake**, so its file does not grow with the alliances a player has been through.

**Open, for the maintainer**, the numbers placeholders in `data/online.json`: 160 characters a line and 5 lines in 15
seconds; the words refused, none yet. And as choices:

- **Which characters.** A line holds what the HUD's body font draws: ASCII, Latin-1 and some typographic marks.
  Other scripts, the rest of Latin (Polish, Czech, Turkish) and emoji are refused for now, because the HUD's two
  fonts cannot draw them. Letting them in is a choice of fonts first.
- Whether a refused word refuses the line, as now, or is masked in it.
- Whether a new member reads what was said before they came, as now.
- What a member who was put out had said stays, as now.
- Joining and leaving an open alliance over and over fills its room with the server's lines and pushes the talk
  out of the newest hundred. A wait before joining again would belong to the rules of alliances.
- A demotion is told to its player alone.

**On the screen**, the slice's second half (`docs/reference/hud.md`, **Alliance**, **Chat**):

- **A tab of the alliance's panel**, which opens on it when something is unread, and one badge for all that waits in the alliance.
- **A list keeps its place** unless it is at its foot, so nobody loses the line they are reading to one that comes.
- **A line can be sent with no session or no room yet**, since the client says on the line itself what became of it, and the player
  has the text still.
- **The list is the player's while they hold it.** Writing a scroll ends the engine's drag and its throw, so rows are built over the
  first frames and never on the way up, and whatever would move the list waits until it is let go.

Left for later slices: who is in the room at the moment, muting and reporting.

## 12. Decisions of slice 9, units given between members

- **Lent units live in the Beacon and count apart from the army**, so a gift never waits for room in the Hangars and
  nothing about training changes. Its `capacity` by level was in the data already.
- **Only events change them, and so they fight only in battles the server settles.** An expedition is applied by the device alone; a raid
  that spent lent units would leave the server unable to say what a base holds. As it is, an upload is held to it
  (`BaseSnapshot.check_lent`), and nothing can be claimed.
- **They are units of the army to the sim**, at the receiver's levels, spent first. As a group that drops at once they would
  have needed a command of their own, and every battle kept until then would have been too old to replay.
- **A request ends by what can be read**, its time, its room and the membership, so nothing is written as a member leaves.
- **A member gives once a request**, which is what makes a gift safe to repeat for as long as the request stands, and bounds its size, its
  lines in the room and the receiver's events.
- **The room only tells; the request is what is so.** A line can be lost on the real server and leaves the newest hundred.
- **A gift does not move the receiver's stored base on in time**, or a gift just before they come back would put off the raids of
  their absence.
- **A gift is counted in the giver's guard.** An attack beginning at the same moment reads the base and writes the guard; a
  time written there would be the same value within a second, and so the same version.
- **A tie leaves a base no lent units.** One that takes over may be tied at the number it had, so it is by still holding some
  that the server knows its answer was lost, and tells it again.
- **Units on their way are out**, like those on an attack, from the moment they are given until the base has the event. And
  units in a battle fought here are not given, since the server does not know of an expedition.
- **A gift names the stored base it is out of**, by its revision, so one held back on the network until its player has gone on
  without it gives nothing.
- **A take-over stands until the server has answered it**, in the device's file. A base in the place of one that held lent units
  otherwise looks, to a server that has not heard, like one that lies about them. Any answer about
  the base ends it, a refusal too; one that the game is too old does not.
- **One the game was closed on is held to what the device knew**, or it would put a base from weeks ago in the place of what
  was played elsewhere since, with nobody asked. The server compares how often a device has put a base there, which none of its own
  events moves. A device whose last upload was stored and never answered is refused too, and the player asks again.
- **A take-over asked again is not done again**, so a gift or a raid between the two is kept: the base is known by what it said of
  itself before it was tied.
- **Two bases made within the same second share a sector's seed**, by which the note tells them apart: a kill within
  that second, before the second is saved, lets the note take the older base for the new one, and that one then loses what it was lent. Accepted.
- **A write is held to the version a request read first.** Two servers were tried by running another's gift behind every read of
  whatever writes a base; with the version of the last read a sync could store over a gift.
- **Simulated members' units come from nowhere and go nowhere**, as a raider's army does.

An army is at most 320 housing with them, 280 before; what that costs is in `docs/reference/battle.md`, **Determinism and
performance**. After a month away from a simulated alliance the server's file holds 3.7 KB of requests.

**Open, for the maintainer**, the numbers placeholders in `data/online.json`: 30 minutes between two requests, 8 hours a request is
open, 25 housing a member may give for one, the largest unit's. And as choices:

- A member gives once for a request, whatever they have.
- Who gives gets nothing for it but their name in the room. A count of what somebody has given would start from none on
  the day it is added.
- Units the receiver has not unlocked can be given, and fight at level 1.
- Lent units attack players only, never an outpost, and defend the base while they are in the Beacon.
- They are lost when another base takes over, and when a server has lost its copy of the base.
- **Another set of targets for a lent unit.** What earns one before it is due is an attack with one unit deployed (§5). A
  lent one will do, and it cost the player nothing.
- **What trusted uploads leave open on the giving side** (§5; `docs/reference/online.md`, **The base in step**). A forged upload after a
  gift, or a `take_over()` with a base from before it, has the units again while the receiver keeps them; the second
  needs only another device left behind. It is bounded by 25 housing a member for each request, and for one receiver by
  their Beacon's room, 40 at most, every 30 minutes. Over all receivers it is not: whoever goes back each time can give anew
  to each of the 29 others.

**On the screen**, the slice's second half (`docs/reference/hud.md`, **Alliance**, **Units**):

- **A request stands where it was made**, among the talk, and is no list of its own: the chat is where it is seen and answered.
- **Its card never believes its line.** The line says who and when; whether it is open and how full comes from the requests alone.
- **A card keeps its height**, so requests that fill while the list is scrolled move nothing under a finger.
- **Asking takes no form**, since a request names no units.
- **The sheet has steps and no typing**: a gift is at most 25 housing, so a few taps.
- **The Beacon's panel shows what it holds** only when it holds something.

**Units given to defend** (2026-12-29; `docs/reference/online-rules.md`, **An attack**, and `docs/reference/battle.md`, **The
garrison**):

- **One store, two uses.** The units in the Beacon defend it as they are, with nothing to set aside or turn on. A store of
  their own would have needed a second kind of request and a choice for every gift, and the save gains nothing.
- **A unit is in one battle at a time, and the battle that froze it first has it.** A player can be attacked while an attack of
  their own is open; without this the same unit could be lost in both. The guards keep what each battle froze, since both
  beginnings write them already, so of two at once one is a conflict.
- **What fell is taken by the defense's own event**, held to what the base still has. So an upload is held to the reinforcements by
  the event number, as before.
- **A scout is told nothing.** A base with a garrison looks like one without, and the attacker learns of it in the battle.
- **Every unit held is in the frozen battle, those that stay inside included**: only a battle that was run knows who came out.
- **Units given during a time away defend in every raid of it**, whenever each fell: the raids are worked out as the player
  comes back, and a base does not say since when it holds a unit.
- **Simulated players have a garrison half the time**, made up as the attack begins and never stored, so nothing
  about them has to be kept in step. None is of units that would stay in the Beacon.
- **An army that cannot hit the air has no answer to flying defenders** but the Orbital Strike. It is left so: a mixed army is the
  answer, as it is to a base's own defenses.

The badge for open requests, left for later at first, is built too (`docs/reference/hud.md`), so nothing of this slice remains. What
is open are the numbers and the choices above.

## 13. Decisions of slice 10, wars between alliances

- **A war is fought on frozen copies.** It costs a defender nothing, so it needs neither their shield nor a lock, and any number may attack
  one base at once. The copy holds no resources, so the battle finds nothing to take and no rule has to give it back.
- **An attack in a war is an attack**, with one key more. Verifying, settling, the replay, the client's journal and a game killed in mid-battle are the path
  there is.
- **A base is frozen where bases are written, not where wars are played.** Freezing every roster as a battle begins would need a timer and up to 60 bases
  at once. Freezing late is the same as long as nobody writes the base first. There are many ways to write one, one of them behind
  the chat's guards. All of them go through one batch function, so it is asked there.
- **What the server knows is what is frozen.** What a device had not sent by then is not in it.
- **What falls due is done at the door, before the call that finds it.** A match is dated at the time it fell due, so it has to be made of the members, the
  points and the bases of that time. A look at the war in each function that needs one leaves out the one that changes something without needing it: somebody joins
  an alliance whose search was answered an hour ago, an outsider attacks a base its war has long begun its battle on, or the league's board moves the points
  a roster is picked by. One pass before every call, over the whole server, leaves nothing out, and costs a fraction of a millisecond where there are few alliances.
  A second pass as the call ends does what it made possible, or that would be found later and dated too early.
- **Membership is asked, not followed.** Leaving, a kick and a late join write nothing to a war. An alliance that ends is the one exception.
- **An attack counts from its beginning**, since the setup shows the traps and the garrison: one that could be thrown away would be a free look.
- **One begun in time counts after the end**, so the result stands a few minutes later at most.
- **The host makes a conflict again** for a war's attack, unlike any other: the war is one object that sixty players write, and the client lets go of an attack
  whose submission is a conflict.
- **The bonus waits for the sync of a base that leads on from the stored one.** Paid as soon as the war is over it could go to a base that is about to be replaced.
- **Simulated members follow a schedule** drawn from the war alone. Were they to react to the score, a war would come out differently for being looked at.
- **Their attacks on a player are real battles** and the rest are drawn: only the first are ever watched.
- **Which searches a simulated leader begins may depend on who else is on the server.** Making it independent would mean fighting a war's last battles inside whichever
  call comes first after its end. It touches only wars nobody has met yet, for a player who is away.
- **An absence is held to 72 hours of wars**, as the league is. Wars nobody was there for would each leave bases, battles and something owed, a year of them
  minutes of the server's work.
- **A simulated leader begins wars**, or whoever joins a simulated alliance would never be in one.

**Open, for the maintainer**, every number a placeholder in `data/online.json`: the sizes; 4 hours to prepare and 24 of battle; two attacks; the bonus for a star
by Command Center, and its share for a draw and a defeat. And as choices:

- A match has no limit on the gap in strength. With few alliances a far one is better than none.
- No limit on Command Center levels inside a war.
- An alliance that ends loses at once, and its opponent wins whatever the score.
- A player who changes alliance in a war may be on two rosters.
- Whoever has left is paid for the stars they earned.
- The Battle log has no row of a war.
- What a full war between thirties of real players takes to keep, about 5.6 MB of bases and battles until both alliances have another.
  Leaving the defender out of the battle kept, since the frozen base has it, would take off about half.

## 14. To check before the adapter

The entries marked † in `docs/reference/online.md`: the endpoints' names, that a storage batch is
written whole or not at all, how a lost version is told from a refused permission, the lengths
allowed for device ids and names, and that a before-hook on storage writes can refuse the reserved
collections. Also how a function finds and deletes a user's notification it sent before, for news taken back or said again; without
it such news is only old. For the league: that a leaderboard's ranks are on (`enableRank`). For the chat: that a
time is cut and not rounded to microseconds as it is stored; and every hook listed in
`docs/reference/online-rules.md`, **Chat**, tried by taking it away. For units given: the runtime's
call that writes a server's line into a room, and how a function whose storage batch was refused for a version begins again.
