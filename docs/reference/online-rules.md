# Online rules

The server's rules for an attack on another player's base: who can be met, beginning an attack,
settling it for both sides, shields and league points. They are core code (`src/core/online/`), so
every host runs the same ones: the in-process stand-in for a server, a local server, the real one.
A host stores objects, tells the time, draws the seeds and moves messages; it decides nothing.
Every number is in `data/online.json` (`data-format.md`), untuned.

Not here: revenge, alliances, donations and chat. The economy of an uploaded base is trusted;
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

with more keys of its own. The host stores `writes` in one batch, all or none, and hands each event
to its player; an error comes with neither. The inputs are never changed. They may be fresh from
JSON, every number a float; what comes out holds ints.

## The stored objects

| Collection | Key, user | Value |
| --- | --- | --- |
| `base` | the user, the user | The save (`BaseState.to_dict`) without `raids`, with `rev` (one up at each write), `seq` (the number of the last event in it, always its `online.seq`) and `device` (the one that wrote it). `BaseSnapshot.stored` and `stored_state` build it and `BaseState.from_dict` loads it as it is. |
| `player` | the user, the user | The public card: `user_id`, `name`, `cc`, `points`, `tier`. `BaseSnapshot.card_of` builds it. |
| `guard` | the user, the user | `user_id`; `shield_until`; `last_seen`; `device`, the active one; `lock`, the attack open on this player, `{"attacker", "attack_id", "until"}` or `{}`; `attacking`, the attack this player has open, `{"attack_id", "until"}` or `{}`. `AttackRules.new_guard` builds a new player's. |
| `attacks` | the attack id, no user (`""`) | `attack_id`; `attacker` and `defender`, user ids; `setup`, the frozen battle (`battle.md`, **The setup and the commands**), its `commands` empty; `commands` and `result`, the battle fought (`[]` and `{}` until then); `battle_rules`, the stamp of the rules that play it; `begun_at`, `expires_at`; `state`, `open`, `settled` or `expired`; `answer`, what closing it gave. |
| `battle_log` | the attack id, the user | One row a side: `attack_id`, `side` (`attack` or `defence`), `opponent`, `opponent_name`, `stars`, `destruction`, `loot` (what the attacker took; what the defender lost), `bonus` (the attacker's), `points` (this side's change), `at`. |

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

in integers, rounding towards 0. Beating a stronger player pays more and losing to one costs less.
No more moves than the loser has, so neither falls below 0. A closed system needs points to begin
with, which is why a new player has `start_points`.

`tier_of(catalog, points)` is the tier, from 1. `bonus(catalog, tier, stars, capacity)` is the win
bonus per resource: the tier's `bonus_pct` of the attacker's own capacity, scaled by `stars_pct`,
rounded down.

## Shields (`shield_rules.gd`)

A shield is the unix time it ends. `shield_after(catalog, stars)` is the seconds a defence earns, 0
without a star. `after_attacking(catalog, shield_until, now)` is when a shield ends once its player
has begun an attack: `attack_cost_seconds` sooner, never before `now`. `new_player_until(catalog,
now)` is a new player's.

## Snapshots of a base (`base_snapshot.gd`)

| Function | What |
| --- | --- |
| `defender_of(state)` | The base as the sim's defender: `buildings` as `{id, type, level, cell}` in id order, and `resources`. A building under first construction is listed at level 0, which the battle's layout leaves out; one being upgraded fights at the level it has. |
| `scouted(catalog, defender)` | A copy without the types the catalog calls `hidden`, for showing a target before the attack begins. The frozen setup of an attack holds them: the attacker's sim needs them to run. |
| `card_of(state, user_id, name, points)` | The `player` object. |
| `stored_state(state, rev, device)` | The `base` object of a base. |
| `stored(catalog, save, rev, device)` | The `base` object of an uploaded save `check_save` passed, written out anew by `BaseState`, so a key at the top that the game does not know never reaches the store. |
| `check_save(catalog, save)` | `""`, or why an uploaded save cannot be a base (a sentence for a log, not a code). |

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

`refresh_seconds_left(catalog, offered_at, attacked_at, now)` is the wait for a new free set:
`refresh_seconds` after the last, none once an attack has begun since. The host keeps the set and
the two times.
