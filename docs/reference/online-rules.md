# Online rules

The server's rules for an attack on another player's base: who can be met, beginning an attack,
settling it for both sides, shields and league points, the raids of simulated players on one who is
away, revenge, and alliances, their chat, the units their members give each other and their wars. They are core code (`src/core/online/`), so
every host runs the same ones: the in-process stand-in for a server, a local server, the real one.
A host stores objects, tells the time, draws the seeds and moves messages; it decides nothing.
Every number is in `data/online.json` (`data-format.md`), untuned.

The economy of an uploaded base is trusted;
whether a server checks it command by command is open (`docs/project_overview.md` §3.2), and
`BaseSnapshot.check_save` below catches impossible bases only.

## The shape of a rule

Static functions that hold nothing between calls. A rule takes the stored objects it needs as plain
dictionaries, `now` as unix seconds and a seed where it draws. One that changes something returns:

```
{"error": "" or a code,
 "writes": [{"collection", "key", "user_id", "value"}, ...],
 "events": [{"user_id", "event": a BaseState command with its "seq"}, ...]}
```

with more keys of its own, always all of them, an error or not. The host stores `writes` in one batch, all or none, and hands each event
to its player; an error comes with neither. The inputs are never changed. They may be fresh from
JSON, every number a float; what comes out holds ints.

## The stored objects

| Collection | Key, user | Value |
| --- | --- | --- |
| `base` | the user, the user | The save (`BaseState.to_dict`) without `raids`, with `rev` (one up at each write), `seq` (the number of the last event in it, always its `online.seq`) and `device` (the one that wrote it). `BaseSnapshot.stored` and `stored_state` build it and `BaseState.from_dict` loads it as it is. |
| `player` | the user, the user | The public card: `user_id`, `name`, `cc`, `points`, `tier`. `BaseSnapshot.card_of` builds it. |
| `guard` | the user, the user | `user_id`; `shield_until`; `last_seen`; `device`, the active one; `lock`, the attack open on this player, `{"attacker", "attack_id", "until"}` or `{}`; `attacking`, the attack this player has open, `{"attack_id", "until"}` or `{}`. Each of the two has `reinforcements`, `{unit: count}`, while that battle has some of this player's in it (**One battle at a time**). `AttackRules.new_guard` builds a new player's. Once they have given units, `gifts`, how often. |
| `attacks` | the attack id, no user (`""`) | `attack_id`; `attacker` and `defender`, user ids; `setup`, the frozen battle (`battle.md`, **The setup and the commands**), its `commands` empty; `commands` and `result`, the battle fought (`[]` and `{}` until then); `battle_rules`, the stamp of the rules that play it; `begun_at`, `expires_at`; `state`, `open`, `settled` or `expired`; `answer`, what closing it gave. A revenge has `revenge_of` more, the id of the attack it avenges; an attack in a war `war`, `{"war_id"}` (**Wars**). |
| `offers` | the user, the user | The players this one may scout and attack: `user_id`; `targets`, the ids of the set they hold; `offered_at`, when it was offered; `attacked_at`, when an attack was begun from it, 0 for none yet; `fought`, whether that one was fought. The host keeps it; `check_offered`, `is_offer_over` and `refresh_seconds_left` read it. |
| `inbox` | the user, the user | The host's own, no rule reads it: `user_id` and `events`, the events above that the player's client has not shown to have applied, oldest first; and `tied`, `{"at", "account", "seq"}`, while a `link` made by the host has not been shown either: its number, and what the base said of itself before it (`online.md`, **The base in step**). |
| `away` | the user, the user | The time a player was away, while raids of it are still to be fought: `user_id`; `from`, when they were last seen; `to`, when they were seen again; `fought`, the raids fought so far; `ended_at`, when the last of them ended, 0 for none. `RaidRules.absence` makes it; it goes once the last raid is fought. |
| `battle_log` | the attack id, the user | One row a side: `attack_id`, `side` (`attack` or `defense`), `opponent`, `opponent_name`, `stars`, `destruction`, `loot` (what the attacker took; what the defender lost), `bonus` (the attacker's), `points` (this side's change), `battle_rules` (the attack's stamp, so a player sees which battles today's rules can still replay), `at`. A defense in which reinforcements fell has `reinforcements`, `{unit: count}`, those lost; the attacker's row says nothing of them. A defense that has been avenged has `revenged`, the id of the attack that did it; both rows of a revenge have `revenge`, true. |

| `alliance` | the alliance's id, no user | `alliance_id`, `name`, `description`, `open`, `emblem` (`shape`, `color`), `creator_id`, `created_at`; `points`, the members' added up; `members`, in the order they came, each `user_id`, `role`, `joined_at`, `points`; `requests`, oldest first, each `user_id`, `at`. |
| `alliance_name` | the name in lower case, no user | `alliance_id`. There is one for a name, which is what makes the name one alliance's. |
| `member` | the user, the user | `user_id`; `alliance_id`, `""` for none; `requests`, the ids of the alliances they have asked to join. |
| `unit_request` | the user, the user | The player's last request for units (`DonationRules`): `user_id`; `alliance_id`, where it was made; `asked_at`; `room`, the housing it is for; `gifts`, in the order they came, each `user_id`, `at`, `units`. |
| `alliance_war` | the alliance's id, no user | How it stands with wars: `alliance_id`; `war_id`, the war it is in or was last in, `""` for none; `search`, `{}` or `size`, `strength`, `at`, `by`; `won`, `lost`, `drawn`; `idle_at`, when it last came to be in neither. |
| `war` | the war's id, no user | `war_id`, `size`; `matched_at`, `battle_at`, `ends_at`; `closed_at`, 0 until its result stands; `winner`, -1 until then, 0 or 1 for a side, 2 for a draw; `sides`, two, each `alliance_id`, `name`, `emblem`, `strength`, `gone_at` (0, or when it was disbanded) and `roster`, the strongest first, each `user_id`, `name`, `cc`, `points`; `attacks`, each `attack_id`, `side`, `user_id`, `target`, `at`, `until`, `state` (`open`, `due`, `done`), `stars`, `destruction`, `gained` (what it added to the score) and `battle_rules` (`""` with no battle to play again). |
| `war_base` | `<war id>:<user id>`, no user | `war_id`, `user_id`; `defender`, a battle's, the base as it stood when the war's battle began. |
| `war_member` | the user, the user | `user_id`; `wars`, the ids of the wars they are on a roster of and have not been paid for. A simulated player has none. |

A card has `alliance` (`id`, `name`, `emblem`) while the player is in one, and no such key else.

A guard says who it belongs to, so a rule given two of them knows both players. A `lock` and an
`attacking` end at `until` whether or not anything has released them, so a host that is late to
close an expired attack holds nobody up.

## League points (`league_rules.gd`)

`points_for(catalog, attacker_points, defender_points, stars)` is the change of the attacker's
points; the defender's is its negative, so an attack only moves points from one to the other:

```
shift = clamp((defender_points - attacker_points) / gap_per_point, -max_shift, max_shift)
win   = (win_points + shift) * stars_pct[stars] / 100       a star or more
loss  = loss_points - shift                                 no star
```

in integers, rounding toward 0. Beating a stronger player pays more and losing to one costs less.
No more moves than the loser has, so neither falls below 0. A closed system needs points to begin with, which is
why a new player has `start_points`.

**What a defense can gain is bounded.** With `max_shift` equal to `loss_points`, as shipped, a failed attack
between equals moves `loss_points`, one point less for each whole `gap_per_point` the defender stands above the attacker,
and nothing from `gap_per_point` × `loss_points` on, 400 points. So a failed attack by a raider with `r` points
never lifts the defender above `r` + `gap_per_point` × `loss_points`, however many there are. With a smaller
`max_shift` each failed attack would go on paying `loss_points` - `max_shift` for ever, and a base nobody can
beat would drain everybody else's points while its player is away.

`tier_of(catalog, points)` is the tier, from 1, `name_of(catalog, tier)` its name, and
`next_at(catalog, points)` the points the next one starts at, 0 in the last. `bonus(catalog, tier, stars, capacity)` is the win
bonus per resource: the tier's `bonus_pct` of the attacker's own capacity, scaled by `stars_pct`,
rounded down.

`board(catalog, cards, user_id, top, around)` is the league's board as a player sees it, from every player's card:
`top`, the first so many; `around`, the player with so many before and after, more on one side where the other runs
out, so it is as long as it can be wherever they stand; `me`, their own row. A row is a card with its `rank`. Players
below `matchmaking.min_cc` have no place, as they can neither win points nor lose them; asked for by one, `around` is
empty and `me` `{}`. Of two with as many points the higher user id is first, as on Nakama's leaderboards
(`online.md`, **The league's board**).

## Shields (`shield_rules.gd`)

A shield is the unix time it ends. `shield_after(catalog, stars)` is the seconds a defense earns, 0
without a star. `after_attacking(catalog, shield_until, now)` is when a shield ends once its player
has begun an attack: `attack_cost_seconds` sooner, never before `now`. `new_player_until(catalog,
now)` is a new player's.

## Snapshots of a base (`base_snapshot.gd`)

| Function | What |
| --- | --- |
| `defender_of(state)` | The base as the sim's defender: `buildings` as `{id, type, level, cell}` in id order, and `resources`. A building under first construction is listed at level 0, which the battle's layout leaves out; one being upgraded fights at the level it has. |
| `garrison_of(state, committed)` | The reinforcements that defend the base, as the sim's `defender.garrison`: `units` and their `unit_levels`, all that are held but those `committed` to another battle, or `{}`. At most `BattleSim.MAX_GARRISON` units, in sorted order of type, and none when the catalog has no garrisons, so what a base holds never makes a battle that is refused. `begin` asks, and `WarRules.freeze` (**Wars**); a scout is shown none of it. |
| `scouted(catalog, defender)` | A copy without the types the catalog calls `hidden`, for showing a target before the attack begins. The frozen setup of an attack holds them: the attacker's sim needs them to run. |
| `card_of(state, user_id, name, points)` | The `player` object. |
| `stored_state(state, rev, device)` | The `base` object of a base. |
| `stored(catalog, save, rev, device)` | The `base` object of an uploaded save `check_save` passed, written out anew by `BaseState`, so a key at the top that the game does not know never reaches the store. |
| `check_save(catalog, save)` | `""`, or why an uploaded save cannot be a base (a sentence for a log, not a code). |
| `check_lent(catalog, save, stored)` | `""` when an upload holds the reinforcements the stored base does, else why not. `lent(catalog, base)` is what a base says it holds, whatever is there. |

`check_save` is the one rule that reads what a client wrote, so it checks the save's shape in full
first and answers any junk with a refusal: a key missing or of the wrong type, a fraction, a
negative number, one above 2^53 − 1 (the largest JSON's floats count to). Ids must be below
`next_id`, itself within 32 bits, and cells on the field, before anything is built from them, since
the grid keeps both in 32 bits and a larger one would wrap onto a valid one. It walks no value to an
unknown depth: the raids, the one part of a save with nested battles, are left out unread. Then: the
current save version; every building of a known type and level, its whole footprint on the field and
over no other, one still under first construction included (the battle's layout leaves those out);
one Command Center; no more of a type than `max_count` and no level, reached or being built, beyond
`requires_cc` at its level; no more of a resource than the capacity; the army and its queues within
the housing; the abilities and theirs within the stock's room. It does not ask how the base came by
any of it.

Last, what `BaseState` writes back must be what came in, so a save that `stored` would drop a part
of, clamp or mend is refused instead: an unknown unit, a queue on a building that is gone, a key the
game does not know inside a building. Only the keys at the top are free, and an unknown one is not
stored.

**Reinforcements are held to what was given** (`check_lent`). Events alone change them, so at the same event number a
base and its stored copy hold the same, and a claim of anything else was made up. It is asked only there: a base at an
earlier number is behind, by a gift as by a raid, and gets its events first. `check_save` holds them to their shape alone,
not to the Beacon's room, so making a Beacon smaller in the data refuses nobody's base. `defender_of` and `scouted` say
nothing of them, so a scout never learns that a base has any: the attacker does as the attack begins, with the hidden
buildings.

**What that asks of later changes:**

- **Lowering a storage, a housing or a `max_count`** needs a migration of the stored bases or a grace
  rule in `check_save`. The game keeps what is over a lowered cap, and nothing demolishes a building,
  so without one an honest base over it could never be uploaded again.
- **A save of an older version is refused on its version.** The client loads it and saves it again
  first, which migrates it.
- **A key added inside the save** (below its top level) needs a version bump, since a server that does
  not know the key refuses the save.

A base that passes is one `BattleVerify` (`battle.md`, **Verifying a battle**) takes as a defender:
its ids, cells and stores are within the verifier's bounds, the stores while the catalog's storage
is within `BattleVerify.MAX_STORED`, which `test_catalog.gd` holds the shipped data to.

Bounding the stores at the capacity also keeps a stored defender inside the sim's arithmetic, whose
products of a store would pass 64 bits at about 2e17. The win bonus multiplies a capacity, which is
the catalog's own storage added up, by at most 10,000, so it fits up to a capacity of 9e14; the
points are only added to and subtracted from.

A host also refuses an upload whose `online.seq` is not the stored object's `seq`: that client has
yet to apply an event, and its save would undo it. And it compares the save's `now` with its own time,
on which `check_save` sets no upper bound: a base from the future would stand still until then.

## Who can be attacked (`matchmaking.gd`)

`pick(catalog, me, cards, guards, recent, seed, now)` offers up to `targets` cards, in the order
drawn. `guards` holds the candidates' guards by user id, `recent` the ids offered or attacked
lately; a player in `recent` or without a guard is passed over, and so is the player asking. The
rest must pass the two tests `begin` makes too, so a target offered can be attacked until something
changes:

- `check_levels(catalog, mine, theirs)`: `needs_command_center_level` while the attacker is below
  `min_cc`; `target_out_of_range` when the target is, or is more than `cc_window` levels away.
- `check_guard(catalog, guard, now)`: `target_shielded`; `target_under_attack` while locked;
  `target_online` when seen less than `seen_seconds` ago.

Of those, only the ones within `points_window` of the player's points are drawn from; when that is
fewer than `targets`, the window widens by whole `points_step`s until it holds enough, or all there
are. `begin` does not look at points: they move between the offer and the attack.

The candidates are taken once each (of two cards of one player, the first as text) and sorted by id
before the draw, and one `SeededRng` draws without putting back,
seeded from the host's seed through `Sector.mix`, so seeds one apart draw unrelated sets.

`check_offered(catalog, offers, target, now)` is whether a player may scout or attack somebody at all:
`target_not_offered` unless the target is in the set they hold and the set still stands. Cards are public,
so without it a player could look through everybody and pick the richest. `is_offer_over(catalog, offers,
now)` is whether the set stands no more: an attack has begun from it, which uses all of it up, or it is
`offer_seconds` old, or it holds nobody. Without that a player who never asked for another could keep a
set for good and come back whenever a shield ends. `offer_seconds` is longer than `refresh_seconds`, so a
player who leaves the list open is refused only when a new set is theirs for the asking; one code serves
both refusals, since the answer to either is to ask. A host asks it before a scout and before `begin`,
which itself does not know the set. A revenge needs no offer (**Revenge**).

`raider(catalog, me, cc, cards, seed)` is the same question from the other side, for a simulated player's
raid: one of `cards` who may attack a player of Command Center `cc` (`check_levels`, theirs first), drawn
from those within the same window round the player's points; `{}` for nobody. Their own shields and locks
keep nobody from attacking.

`refresh_seconds_left(catalog, offers, now)` is the wait for another set: none before the first, none once
the player has fought an attack from this one (`fought`), else `refresh_seconds` after it was offered.
`AttackRules.was_fought(attack)` says which attack that is: one settled with at least one unit deployed.
One that expired, was refused, or was given up with nothing deployed leaves the set used up and the next
where it was due. The host keeps the set and the two times, and marks it `fought`.

**An open product rule.** Without `was_fought`, an attack surrendered at once brought a new set for a few
points and no units, and a player could scout everybody in minutes. As it stands it costs a unit: on the
fixture, among 60 players, an hour of asking alone shows 46 of them, attacks left to expire or surrendered
with nothing deployed 42, and attacks of one unit each all 60 within 14 minutes, for 80 units. Whether one
unit is price enough is the maintainer's to settle.

## An attack (`attack_rules.gd`)

**`begin(catalog, attacker_base, attacker_guard, defender_base, defender_guard, attack_id, seed, now,
battle_rules = "", revenge = {})`** advances both stored bases to `now` and freezes the battle: the attacker's
army with their reinforcements in it, abilities and their levels, the defender's buildings, stores and reinforcements, and the seed (its low 32 bits,
all `SeededRng` reads and exact in JSON). It writes the `attacks` object, open until the battle's
length plus `grace_seconds` from `now`, locks the defender and marks the attacker as attacking until
then, and takes the attack's cost off the attacker's shield. Nothing is spent. `battle_rules` is the
stamp of the rules the host verifies with (`BattleSim.rules_stamp`, `battle.md`), kept so that a replay
knows them. The answer adds `attack`, the object. An empty `attack_id` is refused as `bad_attack_id`.

**Reinforcements** (`core-economy.md`) are units of the army to the sim, at the attacker's levels and deployed one by one
like the rest, so the sim, the verifier and the rules' stamp know nothing of them. How many of the army they are stands
beside it as `setup.attacker.reinforcements`, a key there is only when there are any. The defender's are their garrison,
`setup.defender.garrison` (`battle.md`, **The garrison**), again only when there are any. They defend for as long as they
are held, with nothing to turn on or off, against players and simulated raiders alike.

**One battle at a time.** A player can be attacked while an attack of their own is open, so the same units could be frozen
into both battles and lost twice. The battle that froze a unit first has it. Each side's guard keeps what its battle froze
(`lock.reinforcements`, `attacking.reinforcements`), and `begin` freezes for each side what it holds less what its other
battle has (`AttackRules.committed`):

| Order | What happens |
| --- | --- |
| An attack of the player's begins, then one on them | Only units given since then defend. |
| One on them begins, then their own | Only units outside the garrison go; with those alone and no army it is `no_army`. |
| Either is settled first | The two have no unit in common, so each takes its own. |
| Units are given during either | They are held and in neither battle, so they are safe from both. |
| One expires, is abandoned or refused | It takes none and lets its units go. From `until` on they are free whether or not it has been closed, since a battle settled then closes as never fought. |
| Both begin at once | Both write the player's guard, so the second is a conflict and begins anew. |
| Another base takes over during a defense | It holds none, so none is lost; of units given to it in those minutes no more go than are held, as with its loot. |

An attack that was open when this came in has no `reinforcements` in its guard, so for the length of that one battle a unit
could be in two; what is held never falls below none. On two servers there is one order more in which a unit could be: a raid that
ends without a star can leave the guard as it was, so an attack of the player's begun around it on another server meets no
conflict; there too what is held never falls below none.

`check_begin`, with the same arguments less the id, the seed and the stamp, gives the code alone.
In order:

| Code | When |
| --- | --- |
| `no_online_rules` | The catalog has no `online.json`. |
| `wrong_player` | A base is not linked to the account its guard names, or not linked at all. |
| `own_base` | Both guards are one player's. |
| `attack_open` | The attacker has an attack open. |
| `needs_command_center_level`, `target_out_of_range` | `check_levels`. |
| `target_shielded`, `target_under_attack`, `target_online` | `check_guard`. |
| `no_army` | The attacker has no unit housed, and no reinforcements but those defending their base. |

**`settle(catalog, attack, verified, attacker_player, defender_player, attacker_base, defender_base,
attacker_guard, defender_guard, now)`** closes the attack with the server's own run of the battle:
`verified` is `{"result", "matches", "refused"}`, the sim's result of the frozen setup with the
attacker's commands, whether the attacker's claim agreed with it, and why it could not be run, or
`""`: what `BattleVerify.run` answers. The verified result alone counts, whatever was claimed.

It refuses, writing nothing and leaving the attack open, with `wrong_player` when a card, a guard or a
base is not that of the attack's attacker or defender, and with `bad_battle` when `verified` is not of that
shape. A base says whose it is by its `online.account`: a host links a base with the user id as its
account (`core-economy.md`, the `link` op), and an unlinked one takes no part in an attack, since it
can receive no event.

- The attacker's event is `attack_settled`: the units deployed and the abilities used, and the loot
  with the win bonus of the tier they attacked from. Of the units deployed, `reinforcements` says how many of each type
  were given by others: as many as the frozen setup had, so the player's own are spent last and units given during the
  battle not at all. An attack closed without a battle spends none. The defender's is `defense_loss`, the loot and, when
  some fell, the `reinforcements` lost: the result's `garrison_lost`, no more of a type than the setup froze or the base holds
  (`core-economy.md`, **Events from a server**).
- Each event is applied to the stored base there and then, by the op the client will apply, so the
  next raider meets the reduced stores. The numbers are the stored bases' next.
- The loot is the frozen battle's. The defender loses no more than is left to lose; the attacker
  still receives what the battle gave.
- The points move, by the points both have now. A defense with a star against it earns its shield,
  which never shortens one already there. The lock and the open attack are released, if they are
  still this attack's.
- The writes are the attack, both cards, both guards, a `battle_log` row a side and both bases.

The answer adds `corrected`, true when the attacker's claim does not stand, and `outcome`:
`{"attack_id", "state", "refused", "stars", "destruction", "loot", "bonus", "points"}`, the points
the attacker's.

**`expire(catalog, attack, attacker_player, defender_player, attacker_guard, defender_guard, now)`**
closes an attack nobody submitted, from `expires_at` on (`not_expired` before, `wrong_player` as
`settle`): a defeat with no
commands. The points of a defeat move; no unit is spent, nothing is looted, no base changes and no
event is sent. `settle` closes an attack the same way when the battle was refused, or when it comes
at `expires_at` or later: the lock is over by then, and another raider may be inside.

**`abandon(...)`**, with the arguments of `expire`, closes an open attack before its time in the same way,
for an attacker whose base has been replaced: nothing of the old base's battle comes to the new one.

**An attack in a war** is `begin_war`, `settle_war`, `expire_war` and `abandon_war`, which only `WarRules` calls (**Wars**). They
share the attacker's side with the others: the army with its free reinforcements, `attacking`, `no_army` and `attack_open`, the
event that spends. Of the defender they ask and change nothing: no levels, shield or presence, no lock, no
`defense_loss`. No points move, the attacker's shield stands, `loot` and `bonus` are empty, and no log has a row.

**A closed attack stays closed.** `settle`, `expire` and `abandon` keep their answer in the attack, and called
again they return it with nothing to write, whatever they are given, so a client that lost the
answer asks again safely.

## Revenge (`revenge_rules.gd`)

A player may attack whoever attacked them, once for each time it happened, whoever they are offered. The defense's
row in their own log is the right to it and the only record of it, so it needs no object of its own and ends when the
row leaves the log (a host keeps the newest 20). `check(catalog, row, target, now)` is `""` or a code:

| Code | When |
| --- | --- |
| `no_such_defense` | The row is not there, is not a defense, or was against somebody else than `target`. |
| `revenge_answered` | The attack was itself a revenge. |
| `revenge_taken` | It has been avenged. |
| `revenge_over` | `revenge.open_seconds` have passed since the battle. |

`begin` is given the row and asks this after everything else it asks of any attack, so a target who is shielded,
online, under attack or out of the Command Center range is refused as ever, and so is an attacker with no army: **a
beginning that is refused uses nothing up**, and the revenge waits. One that begins writes the row as `revenged` in
its own batch, so of two at once one is stored, and the revenge is spent whether or not the battle is then fought:
the target was locked for it. It costs the attacker's shield what any attack does, and it is settled, verified, paid
and counted in points as any attack is. It takes nothing from the set of players offered and earns no other set.

Every defense can be avenged, one that lost nothing included. A revenge cannot: two players who avenged each other
in turn would have a way to attack each other for the win bonus for ever, past what matchmaking offers.

A simulated raider is attacked as they are stored: the base they raided from, with what they took banked in it as
far as it fits. They avenge nobody themselves; they raid as ever.

## Raids by simulated players (`raid_rules.gd`)

Until there are enough players, simulated ones raid whoever is away. A raid is an attack like any other:
`AttackRules.begin`, a battle, `BattleVerify` and `AttackRules.settle` decide it, and the player gets the
loss, the shield, the points, the log's row and the replay they would from anybody. What is new is when
one falls and what it brings, over `raids` in `data/online.json`.

**When.** Nothing runs by itself: the raids of a time away are worked out as the player comes back, each
stamped with the time it fell at. `absence(catalog, guard, now)` gives the `away` object of a player seen
again at `now`, `{}` when it was too short for a raid. `falls_at(catalog, away, guard, stands_at, seed)` is
when its next one begins, or `NEVER`:

- `wait_seconds` after the player was last seen, or after the last raid ended;
- not before the shield is over, so the shield a lost defense earned protects, and not before
  `stands_at`, the time the stored base is at, so nothing falls before an attack of another player's in
  the same absence;
- up to `spread_seconds` later, drawn from the seed, so nobody can say when to be back;
- never more than `per_absence`, never one whose whole battle would not fit before the player is back,
  and none at all while an attack on the player is open, whose battle was frozen from the base as it is.

`wait_seconds` is at least `matchmaking.seen_seconds`, so a player who counts as online is not raided.
One below `matchmaking.min_cc` is raided by nobody (`Matchmaking.raider`), by the Command Center as it
is when the raid falls.

**What it brings.** `army_of(catalog, cc, seed)` is an army a base of Command Center `cc` could have: a
share of the housing of its best Hangars drawn between the two of `housing_pct`, up to `kinds` types
drawn among those it can train, each an equal part of the room and the rest to whichever still fits, at
the highest level its best Research Lab allows. No abilities.

**The raid.** `raid(catalog, raider, target, away, attack_id, ground_seed, seed, at, battle_rules)` is the
whole of it, from the two players' stored objects (`{"player", "guard", "base"}` each) to `settle`'s
answer, with `attack_id` and `ended_at` more: the raider's base with that army, begun at `at`, fought by
`ScriptedAttack` with a strategy drawn from the seed, run once for the commands a battle takes and once
by `BattleVerify`, and settled as many seconds later as the battle lasted. One that `settle` closes as never fought
does not count: it comes back as `raid_unfought` with nothing to write. The writes of `settle` hold
all that `begin` wrote, so a host stores a raid whole or not at all and none is ever left open. The
player is met as last seen `from`, though they are back by the time it is worked out, and their guard
keeps when they were really seen.

`raid_now(...)` is one raid at once for whoever is building the game: begun and over at `now`, whatever
shield stands and however lately the player was seen. A longer shield is not shortened by it. Every other
rule holds.

The player's reinforcements defend them in a raid as in any attack. `tools/sim_matrix.sh --raids` (`testing-tools.md`) fights the
same raids on simulated bases with no reinforcements and with a full Beacon, of units of the kinds and at the levels a raider of the
base's level brings, on the shipped data. Seeds 0 to 99 at each level, on the seven or eight bases of it there are in turn, the
raider a Command Center level below, the same and one above in turn (2026-12-29):

| Command Center | Stars 0/1/2/3, no reinforcements | A full Beacon | Mean destruction | Raids in which some fell | Of the units held, lost |
| --- | --- | --- | --- | --- | --- |
| 3 | 22/17/21/40 | 38/17/16/29 | 68% to 58% | 95 | 87% |
| 5 | 68/13/10/9 | 74/12/7/7 | 40% to 33% | 70 | 48% |
| 7 | 50/24/9/17 | 63/23/6/8 | 54% to 45% | 77 | 53% |
| 10 | 48/27/20/5 | 73/16/8/3 | 50% to 39% | 76 | 63% |

So a full Beacon helps and does not stop a raid, and it is worn down over an absence of several. The numbers of `raids` are
left as they were. Scripted raids seldom get deep into a base, so against people it may weigh more.

The figures without reinforcements that stood here before (0/1/2/3 stars 25/16/22/37 at 3, 60/16/17/7 at 5, 49/21/14/16 at 7 and
61/24/10/5 at 10) were of other bases and raiders, whose seeds were not written down. The raids have not changed since: these
seeds give the same stars on the code those were measured on. With so few bases a level, another choice of them moves a figure by
as much as 13 in a hundred.

**Flying defenders are out of reach of an army that cannot hit the air.** With no defenses standing, six Bombers or four Gunships
destroyed 140 Brawlers without loss (`battle.md`, **Determinism and performance**). It is left so: the attacker's answers are units
that hit the air, and the Orbital Strike, which hits defenders.

The template base with no reinforcements, everything at its top level, lost no star to any such raid, nor more than three in a
hundred to a full housing.

## Alliances (`alliance_rules.gd`)

An alliance has a leader, always one, officers and plain members (roles 0, 1 and 2). A changing rule's answer
has two keys more: `notices`, `[{"user_id", "kind", "content"}]`, what others are to be told, or with `"withdrawn": true`
what they need not be told anymore, and `alliance`, the alliance as it is afterward. A write may say `"delete": true`.

| Rule | Who, and what |
| --- | --- |
| `found` | A player in no alliance whose stored base has the Beacon (`building`, built, at `building_level`) and the `cost`, which `alliance_founded` takes (`core-economy.md`). `seq` is the base's number as it was asked, and nothing is at the id: so the same request again, however late, founds nothing. Their requests elsewhere end. |
| `join` | The same but for the cost. An open alliance admits at once; a closed one keeps the request and tells its officers and leader (`asked`). `enter` is `join` without the Beacon, for simulated players. |
| `cancel` | Whoever has asked. Like every way a request ends, it withdraws the `asked` of it from all the members. |
| `accept`, `decline` | An officer or the leader, of a player who has asked (`accepted`, `declined`). Every other request of a player let in ends. |
| `kick` | The leader anybody, an officer a plain member (`kicked`). They may ask again. |
| `set_role` | By the role's name, so asked twice it is done once. An officer or the leader makes a plain member an officer (`promoted`); the leader alone makes an officer a plain member (`demoted`) or the leader (`leader`), and is an officer from then on. |
| `change` | The leader: the description, and whether it is open. The name and the emblem are fixed. |
| `leave` | Anybody but a leader who is not alone (`last_leader`), who passes the lead on first. A leader alone dissolves it: the alliance and its name are gone, and whoever had asked is told (`dissolved`). |

Nobody does any of it to themselves (`not_yourself`). A Beacon lost later ends no membership.

**Asked beforehand.** What a player needs is said in one place, for the server's functions and for whoever shows it:

| Check | Over what | Refuses, the first that holds |
| --- | --- | --- |
| `check_found(catalog, state, alliance_id, wanted, named)` | the base as it is, the player's own alliance (`""` for none), and once they are known what is to be founded and the server's `alliance_name` object for its name | `in_alliance`, `needs_beacon`, the words and the emblem, `name_taken`, `cannot_afford` |
| `check_join(catalog, state, seen, alliance_id, requests)` | the same, the alliance's `summary` (`{}` for none) and the ids the player has asked | `needs_beacon`, then as `check_enter` |
| `check_enter(catalog, seen, alliance_id, requests)` | without the base | `in_alliance`, `no_such_alliance`, `alliance_full`; for a closed one `already_asked`, `too_many_requests` |
| `check_beacon(catalog, state)`; `short_of(catalog, state)` | the base | `needs_beacon`; the resources the cost is short of |

`wanted` is as much as is known yet: what it has is checked and what is left out is not, so a form can be asked about with
a name alone. Nothing malformed is let through: a field of the wrong type is refused as that field is, anything that is
no summary is `no_such_alliance`, and a list of requests that cannot be read is `already_asked`.

Only the server can refuse with `base_moved_on` and `alliance_exists`, told right after `in_alliance`, and with
`alliance_has_too_many_requests`, told last.

**Who is told that it changed.** `nudged(before, after, by)`: the members as they are after a change of who is in it, a
role or the settings; the leader and the officers alone when only the requests changed, since no other member sees any;
nobody when only points did. Never `by`, who changed it, nor whoever is out.

**Names.** `check_name`: `name_min` to `name_max` characters once spaces at the ends and doubled ones are gone, each an
ASCII letter or digit, a space or one of `name_symbols`, one letter or digit at least; compared whatever the
case. `check_description`: at most `description_max` characters on one line, any script, no control character
and none that breaks the line or turns the direction of the text (`TURNING`: marks, embeddings, overrides and isolates), and
unless it is empty one that can be seen (`UNSEEN` cannot). Both end in `check_words`, the word filter: `refused_words`
when a whole word of the text is in the list, which is empty for now.

**Limits**: `members`; `requests_player` open requests a player, `requests_alliance` an alliance.

| Code | When |
| --- | --- |
| `needs_beacon`, `cannot_afford` | The stored base has no such building, or too little. |
| `base_moved_on`, `alliance_exists` | A founding asked of an earlier base, or at an id that is taken. |
| `in_alliance`, `not_in_alliance`, `no_such_alliance` | As they read. |
| `bad_name`, `name_taken`, `bad_description`, `refused_words`, `bad_emblem` | The words and the emblem. |
| `alliance_full`, `too_many_requests`, `alliance_has_too_many_requests`, `already_asked` | The limits, and a second request. |
| `no_such_request`, `no_such_member`, `not_allowed`, `not_yourself`, `not_an_officer`, `bad_role`, `last_leader` | Managing. |

**Points.** `with_points(alliance, user_id, points)` is the write for a member whose points have moved. The total is
the members' own added up, at most thirty, each time the alliance is written.

**Why not Nakama's groups.** Their calls were read in the source of Nakama 3.43.1 and cannot keep these rules:

| What the rules need | What a group call does |
| --- | --- |
| Done once, however often asked | No call has a `request_id`, and `promote` goes one step up each time (`server/core_group.go:1179`): repeated after a lost answer it makes an officer the leader. |
| Founding charged once | `multiUpdate` writes accounts, storage and wallets together, and no group (`server/runtime_javascript_nakama.go:5619`). |
| The emblem and the limit set by the server | A client's create has no metadata, and has its own `max_count` (`CreateGroupRequest` in `api.proto`; `server/api_group.go:69`). |
| One alliance a player | A before-hook runs before the join and outside its transaction (`server/api_group.go:228`), so two joins at once both pass it. |
| Requests seen by officers alone | `ListGroupUsers` gives anybody every state, requests included (`server/core_group.go:1387`). |
| The lead passed on | Nobody can demote themselves (`server/core_group.go:1299`). |
| A name whatever its case | The constraint `groups_name_key` compares it (the first schema migration, line 182). |

As stored objects they take one batch with the base, the cards and the names, all or none. The roles' numbers are
Nakama's states, so moving onto its groups later would change nothing on the game's side. **The cost**: the
real server's groups go unused, and an alliance's chat is a room channel guarded by a check of membership, not
a group's own channel.

## Chat (`chat_rules.gd`)

An alliance talks in a room of its own, over `chat` in `data/online.json`. What a line says is an object with a `kind`:

| Kind | Who sends it | Holds |
| --- | --- | --- |
| `say` | A player | `id`, the sender's own name for the line (1 to 40 letters, digits and dashes), and `text` |
| `joined` | The server | `user_id`, `name`; `by`, `by_name` when an officer let them in |
| `left` | The server | `user_id`, `name` |
| `kicked`, `promoted`, `leader` | The server | `user_id`, `name`, `by`, `by_name` |
| `asks` | The server | `user_id`, `name`, who asks for units; `asked_at`, `room` (**Donations**) |
| `gave` | The server | `user_id`, `name`, whose request it was; `by`, `by_name`, who gave; `asked_at`; `units`, `{unit: count}` |

Names are as they were then. No line holds a sentence: the game words it. More kinds may join the server's; a player
has `say` alone. Who sent a line says which kinds it may be (`is_line`), since anybody can write a content.

| Rule | What |
| --- | --- |
| `room_of`, `check_room(member, room)` | A player is in the room of the alliance their `member` object names and in no other: `not_in_alliance`. A new member reads what was said before they came. |
| `check_text(catalog, text)` | 1 to `line_max` characters once spaces at the ends and doubled ones are gone, else `bad_line`; each one that the HUD's body font draws: ASCII, the letters and marks of Latin-1, and `symbols`. Then the word filter of alliances: `refused_words` refuses the line. |
| `said(catalog, content)` | What a player asks to say, made anew of its three parts; `bad_line` for any other shape or kind. |
| `check_pace(catalog, user_id, id, recent, now)` | `already_sent` when the room's newest hundred lines hold this player's line of this id, by the sender and the id together (after a hundred others it is said again); `too_fast` after `lines` of theirs in `seconds`. Counted from the room itself, so nothing more is stored. |
| `told(before, after, by)`, `server_line` | What a change to an alliance is announced as. Not told: a demotion, which its player hears of by their notice, the settings, a request to join, and an alliance's beginning and end. `units_line(request, by)` is a request for units just made, or the gift `by` just gave for it. |

**What the real server must hook.** Nakama checks nothing on a room, so each of these fails open when it is
forgotten. Read in its source, 3.43.1:

| Hook | What fails open without it |
| --- | --- |
| `registerRtBefore("ChannelJoin")` | Any signed-in player joins any alliance's room by its name (`server/core_channel.go:611`), unseen or sending lines that are not kept, both of which the client chooses (`server/pipeline_channel.go:69`); and direct messages and group channels open to everybody. |
| `registerRtAfter("ChannelJoin")` | One put out while joining stays in the room and hears all of it. |
| `registerRtBefore("ChannelMessageSend")` | A send asks only for a presence (`server/pipeline_channel.go:210`): any length under 4,096 bytes, any kind, any pace. |
| `registerBeforeListChannelMessages` | The history of any room for anybody who knows its name (`server/core_channel.go:99`). |
| `registerRtBefore("ChannelMessageUpdate")`, `("ChannelMessageRemove")`, always refusing | A player put out changes or takes back their old lines through any other channel (`server/core_channel.go:386`, `:441`). |

A hook refuses by throwing `{message: <the rule's code>}`: the session stays open and nothing is done. One that
returns nothing closes the session (`server/pipeline.go:203`).

**Nakama's other ways to pass text between strangers**, which the game does not use and nothing above covers. Each
is open to any signed-in player until its hook refuses:

| Hook, always refusing | What is open without it |
| --- | --- |
| `registerRtBefore` of `PartyCreate`, `PartyJoin`, `PartyUpdate`, `PartyDataSend`; `registerBeforeListParties` | Parties, whose members send each other any data, and whose label, a text of the leader's given at its making or changed later (`server/pipeline_party.go:48`, `:624`), anybody can list (`server/api_party.go:27`). |
| `registerRtBefore` of `MatchCreate`, `MatchJoin`, `MatchDataSend`, `MatchmakerAdd`, `PartyMatchmakerAdd` | Relayed matches, the same as parties; and being put together with strangers, each shown the texts the others gave as properties (`server/pipeline_matchmaker.go:90`). |
| `registerRtBefore` of `StatusUpdate`, `StatusFollow` | A status text of one's own that whoever follows sees. |
| `registerBeforeCreateGroup`, `registerBeforeUpdateGroup`, `registerBeforeJoinGroup`, `registerBeforeAddGroupUsers` | Groups with names and descriptions nobody has checked, and channels of their own; the alliances use none (**Why not Nakama's groups**). |
| `registerBeforeAddFriends` | Requests with a name on them, which the server tells the other of. |
| `registerBeforeUpdateAccount` | A display name, a place and an avatar's address of any text. |
| `registerBeforeWriteLeaderboardRecord`, `registerBeforeWriteTournamentRecord` | A record's `metadata`, any JSON object, shown to whoever lists the board (`server/api_leaderboard.go:194`). Closed as well by making every board authoritative, which refuses a client's write (`server/core_leaderboard.go:427`). |
| `registerBeforeAuthenticateCustom`, `…Email`, `…Apple`, `…Facebook`, `…FacebookInstantGame`, `…GameCenter`, `…Google`, `…Steam`, `…Provider` | An account whose user name is the client's own text: every one of them takes a `username`, up to 128 bytes and checked for control characters alone (`server/api_authenticate.go:34`, `:177`). Google's sign-in also takes over a display name (`server/core_authenticate.go:827`). |

Two calls the game does use carry text to others too, and need a check rather than a refusal:
`registerBeforeWriteStorageObjects`, since a player may store an object everybody can read, and
`registerBeforeAuthenticateDevice`, whose `username` is the same as the others'.

Read only as being there, in the runtime's types, and not followed: the `registerBeforeLink…` hooks, which tie another
identity to an account, `registerBeforeImportFacebookFriends` and `…SteamFriends`, `registerBeforeJoinTournament` and
`registerBeforeEvent`. What each could show to another player is to be read before the adapter.

Direct messages need no hook of their own: they are a type of `ChannelJoin`, which lets in the alliance's room alone.

## Donations (`donation_rules.gd`)

A member asks their alliance for units, others give some out of their army, and the receiver holds them apart
(`core-economy.md`, **Reinforcements**) until a battle takes them, one of theirs on a player or one on their base (**An attack**), over `donations` in `data/online.json`. The answers
have one key more, `request`, the request as it is afterward.

**Room.** `capacity(state)` is the `capacity` of the finished Beacon (`alliance.building`) at its level. The Hangars have no
part in it.

**Asking.** `ask` makes the player's request, whatever unit it may be answered with, for as much as the Beacon has room for at that
moment; the room asked for stays that. There is one a player: the next, `wait_seconds` later at the soonest, takes its
place, and `asked_at` tells one from the other. The wait is the player's, whatever alliance they asked in.

**A request is open** (`is_open`) for `open_seconds`, while its room is not given and while its player is in the alliance
it was made in without having left since: `asked_at` is not before they last came in. So nothing has to be written when
somebody leaves or is put out. What they were given stays with them.

**Giving.** `give` takes what the client sent, which member, the `asked_at` of the request meant, and the `rev` of the stored base the giver's device knows it is giving out of. A member gives once a
request, any mix, up to `giver_housing` of housing and what there is room for, all of it or none. Room is the
request's and the Beacon's, whichever is less, since another base may have taken the place of the one that asked. A type
the receiver has not unlocked can be given; it fights at level 1. The giver gets nothing for it but their name on
the gift.

| Code | When |
| --- | --- |
| `not_in_alliance` | The player asking, or giving, is no member. |
| `asked_lately` | `wait_seconds` have not passed (`ask_at`). |
| `needs_beacon`, `reinforcements_full` | The stored base has no Beacon, or no room in it. |
| `own_request`, `no_such_request` | A gift to oneself; for a request there is not, that is over, or another took the place of. |
| `already_gave` | This member has given for this request, which is also what a repeated gift meets. |
| `request_full` | Nothing more fits. |
| `bad_gift`, `gift_too_large` | Not whole counts above 0 of known units; more housing than a member gives, or than is left. |
| `attack_open` | The giver has an attack open. |
| `not_enough_units` | They are not in the giver's army now; units in training are not. |
| `base_moved_on` | The giver's stored base is not at that `rev`. |

**Exactly once.** The writes are both bases, the request and the giver's guard, and the events `units_given` and
`reinforced`, each its base's next. A repeat is `already_gave` for as long as the request stands and `no_such_request` after it.

- **A gift that comes late**, held back on its way until its device has given up on it, brought its base in step without it and
  gone on with the units, is of a stored base that has moved on: every upload raises `rev`. It gives nothing.

- **An attack that is open** was frozen with the giver's whole army in it, so a unit given meanwhile would fight and be
  given both. Beginning one reads the base and writes the guard, and a gift the other way round: two servers could let each
  past the other. So a gift counts itself in the guard, `gifts`, and one of the two is a conflict, as long as the version a write expects is
  the one its request read first (`online.md`, **The RPCs**), and the guard is read before the base. The count is there
  because a version is made of the value: `last_seen` alone, set again in the same second, would be the same.
- **The receiver's base is written at the time it stands at**, and not moved on to now. A raid of a time away
  falls no earlier than the stored base's time (**Raids by simulated players**), so moving it would put raids off: in 200
  absences of 8 hours, with a gift half an hour before the end, every first raid shifted and 105 never fell. The raids of
  a time away are worked out as the player comes back, so units given during it defend in all of them, those that fall
  before the gift included: a base does not say when it was given what it holds.
- **Any other two at once** meet on a base or on the request, or are the same as one after the other.

**Simulated players** have no base in this: `give` takes `{}` for theirs, their units are made up as they are given and gone as
they are taken, and `asked` makes their request.

## Wars (`war_rules.gd`)

Two alliances of one size fight a war, over `war` in `data/online.json`: a search, a match, a time to prepare, a battle on
frozen copies of the members' bases, and a bonus. More stars win, then more destruction. The answers have two keys more,
`record` and `war`, the alliance's `alliance_war` and the war as they are afterward.

**Phases** (`phase`). `prep` until `battle_at`, `battle` until `ends_at`, then `counting` while an attack begun in time is still
fought, and `ended` once the result stands. All of it is reckoned from the war's times, so nothing has to run as one begins.

| Rule | What |
| --- | --- |
| `check_start`, `start`, `cancel` | The leader or an officer has the alliance look for a war of a size it has the members for (`sizes_for`), with none on; or stop. |
| `lapse` | Ends a search the alliance no longer has the members for. |
| `opponent_of` | Of the alliances looking for the same size, the nearest in strength, then the one that has looked the longest, then the lower id. No gap is too great. |
| `matched` | The war, from both alliances. **A roster** is the members with the most league points, ties by the lower id, listed the strongest first. **Strength** is a Command Center level times `cc_points`, and the points, added up over the roster. Refused while either is in a war that is not over (`war_open`) or looks for another size (`bad_war_size`), and for one alliance as both. |
| `freeze` | A player's base as it stood at `battle_at`, with nothing in its stores (`unstocked`) and all the reinforcements it held to defend it. |
| `check_scout`, `check_attack` | Who may look at a base of the other side, and attack it. |
| `new_entry`, `enter`, `finish` | An attack in the war's list, and its result. An attack counts from its beginning. |
| `begin` | A player's attack on a frozen base: `check_attack`, then `AttackRules.begin_war`, and the attack is in the war's list. |
| `settle`, `expire`, `abandon` | `AttackRules`' own for one of a war, and its result in the war. The outcome has `war` more: `war_id`, `name`, whose base it was, and `gained`. |
| `fight` | A simulated player's attack on a player's base (`due`), run as a raid's battle is (`RaidRules.fought_out`), with an army of their level and nobody spending anything. The battle is kept, so its defender can see it again. |
| `scores`, `best_against` | The best result against each base, by stars and then destruction, added up. |
| `can_close`, `close` | The result, once every attack begun in time is in or its time is up. `closed_at` is the war's own end and not the time of the look. |
| `disbanded` | An alliance that is gone loses a war in `prep` or `battle`, there and then. One that is `counting` is left as it is and closed by its score like any other, so that it ends the same whether or not the last battles had been run. Its record goes. |
| `reward_of`, `pay` | For each star of the player's own attacks the amount of the Command Center they were matched with, times the percent of how it ended. The event `war_reward`, the base and `war_member` go in one batch, so it is paid once. |
| `state_of`, `mark_of` | The war as a member sees it, and a text that is another whenever there is something new in that. |
| `skip` | The next phase at once, for whoever is building the game. |

**A frozen base is a copy.** A war takes nothing from the base it was made of and asks neither its shield nor whether
its player is online. Its stores are empty, so the battle finds nothing to loot and no rule has to take it away.

**Frozen late, and the same.** A stored base changes only as somebody writes it, so until then it can be moved on to `battle_at`
as if it had been done then. **Whoever writes a player's `base` once a war of theirs has begun its battle has to have it
frozen first**; that is the one thing these rules cannot see to. A change the player's device had not sent by then is not in
it.

**Members come and go without a write.** Who may attack is asked of the alliance as it is (`is_fighting`): on the
roster, and a member since before the match. One who leaves stays as a base and attacks no more, and coming back does not change
that; whoever has moved to another alliance may be on two rosters at once. All are paid for the stars they earned.

| Code | When |
| --- | --- |
| `war_open`, `already_searching`, `not_searching` | A search begun with a war on or another search, and one ended that there is not. |
| `bad_war_size`, `not_enough_members` | The size is none of `sizes`, or too many for the alliance. |
| `no_war` | The player's alliance is not in that war. |
| `not_in_war` | They are not on its roster, or have not been members since the match. |
| `war_not_begun`, `war_over` | The phase. |
| `no_such_base`, `already_attacked`, `no_attacks_left` | The target is not on the other roster; they have attacked it, however that went; they have used the `attacks` of the rules. |

On the development Mac, with 30 a side and all 120 attacks made: what a member sees 3.3 ms, a result entered 0.9 ms, the close 1.7 ms.

## Determinism

The same inputs give the same answer on every host. The rules read no clock and draw only through
`SeededRng`; amounts are integers and division rounds toward 0; candidates are sorted by id before a
draw and buildings listed by id; the resources go in the catalog's order. JSON changes nothing:
ids, seeds, times and amounts all fit a float exactly, and every number is made an int on the way
in. A battle is settled from its frozen setup and its commands, both kept in the `attacks` object
with the stamp of the rules that played it, so it can be run again.

On the development Mac, loading a stored maxed base (363 buildings, 33 KB of JSON), advancing it an
hour and saving it takes 2.2 ms; `check_save` takes 6 ms on it, `begin` 4.5 ms and `settle` 7 ms, the
battle's own run not counted.
