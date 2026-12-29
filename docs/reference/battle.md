# Battle sim

How `src/core/battle/` works: a deterministic battle of an attacker's army against a defended
layout on the field, run from a setup that is exactly its replay. It is the one battle sim of
`docs/vision.md` §2: expeditions (step 6) run it against a generated outpost, PvP (Milestone 3)
against a player's saved base, and the server will replay it in headless Godot. The data it
reads is in `data-format.md` (`rules.battle`, the buildings' battle fields and classes, the
units' battle fields); applying a result to the attacker's base is `raid_result`
(`core-economy.md`). The battle view and its HUD are step 5. The abilities the attacker brings
are made in the Nanite Foundry (`core-economy.md`, **The Foundry**; their data in
`data-format.md`, `abilities.json`).

Everything here `extends RefCounted`, like the rest of `src/core`: no clock, integers only, ties
broken by id.

## Units of measure and time

- **Field units**: 1 cell = 1000, so a cell's center is `cell * 1000 + 500`. A building's
  footprint is the rectangle `[cell * 1000, (cell + size) * 1000]` on each axis.
- **Distances** are compared squared (the largest on 48×48 is 4.6e9, inside 64 bits). Moving
  along a line takes an integer square root (`BattleMath.isqrt`). No float enters a battle.
- **Ticks**: 20 a second (`BattleSim.TICKS_PER_SECOND`, 50 ms). A battle lasts
  `rules.battle.seconds` × 20 ticks. Speeds are field units a second; a unit moves
  `speed × 50 / 1000` a tick with the remainder carried, the way production carries
  resource-seconds. Cooldowns are milliseconds counted down 50 a tick.
- **Randomness**: none. The setup's `seed` seeds a `SeededRng` (`BattleSim.rng`) kept for rules
  to come; **no rule draws from it yet**, so two seeds give the same battle. `tools/sim_battles.gd`
  varies its scripted attack by seed instead.

## Modules

| File | Class | Holds |
| --- | --- | --- |
| `battle_sim.gd` | `BattleSim` | The setup, the tick loop, commands, the end, destruction, stars, loot, the hash and the result. The only surface the view reads. |
| `battle_layout.gd` | `BattleLayout` | The defender's buildings in id order (index 0 is the lowest id): type, cell, class, the level's stats as ints, the hull, fallen and revealed flags. |
| `battle_field.gd` | `BattleField` | Per cell: free, wall or building (`kind`), what stands there, and the deploy zone's cover count. |
| `battle_pathing.gd` | `BattlePathing` | The ground search and the reach maps (**Pathing**); the air units' pick (**Targeting**). |
| `battle_army.gd` | `BattleArmy` | The units in deploy order (a unit's id is its index + 1): stats at the attacker's levels, positions, targets, paths; the unit phase; the unit buckets the defenses search. |
| `battle_combat.gd` | `BattleCombat` | The defenses' cooldowns and targets, shells in flight, shields, statuses, traps and the EMP's disabled timers; `damage_building`; the defense phase. |
| `battle_garrison.gd` | `BattleGarrison` | The defender's units, when the setup has any (**The garrison**). |
| `battle_abilities.gd` | `BattleAbilities` | The abilities brought, left and used, the swarms at work and the strikes on their way; the ability phase (**Abilities**). |
| `battle_events.gd` | `BattleEvents` | The last tick's events, for the view (**What the view reads**). |
| `battle_math.gd` | `BattleMath` | Cell centers, `isqrt`, the squared distance to a rectangle, whole-number and cell parsing. |
| `battle_verify.gd` | `BattleVerify` | A battle run again to check a claimed result (**Verifying a battle**). |
| `scripted_attack.gd` | `ScriptedAttack` | The commands of an attack played by a script (**Scripted attacks**). It runs no battle. |

State lives in packed arrays of the class that writes them, never written from another object:
an array written through a chain (`layout.hp[i] = v`) is copied first. Each array is sized at
setup, so a tick allocates nothing in the steady state but the paths it searches.

## The setup and the commands

```
{"seed": int,
 "attacker": {"army": {unit: count}, "unit_levels": {unit: level},
              "abilities": {ability: count}, "ability_levels": {ability: level}},
 "defender": {"buildings": [{"id", "type", "level", "cell": [x, y]}, ...],
              "resources": {resource: int},
              "garrison": {"units": {unit: count}, "unit_levels": {unit: level}}},
 "commands": [command, ...]}
```

- `BattleSim.create(catalog, setup)` builds a battle; `setup_error` is `""` or why it was
  refused (no `rules.battle`; an unknown building type or unit; a level the type does not have;
  an id that is not a new positive whole number; a footprint off the field or over another; an
  unknown ability; a negative count or stored amount; more than `BattleSim.MAX_UNITS` (2,000)
  units or `MAX_ABILITIES` (200) abilities in all, checked before anything is sized by them, so
  a setup from elsewhere cannot size the battle at will; abilities or ability levels not objects; commands whose ticks are not whole and in order). A refused
  battle never runs. `BattleSim.run(catalog, setup)` runs one to its end and returns `result()`
  (`{}` when refused). The step 4 plan's `bad_setup` code became this: a refusal is a non-empty
  `setup_error`, the reason in words, not a code.
- **Defender buildings** take a save's building shape (other keys ignored). A level-0 building
  (under first construction) is left out; one upgrading fights at its finished level.
- **Attacker levels** are clamped into each unit's levels, 1 when left out; so are the abilities'
  levels. `abilities` is how many of each the attacker brings (the base's stock), taken in sorted
  id order like the army.
- An attack on a player may have `attacker.reinforcements` beside its `army`, how many of it others gave
  (`online-rules.md`, **An attack**). The sim does not read it: the army has them in it already.
- **A garrison** is optional (**The garrison**). It is refused when it, its `units` or its `unit_levels` is not an object, for
  an unknown unit or a bad count, for more than `BattleSim.MAX_GARRISON` (200) units, and by a catalog without
  `rules.battle.garrison`. Its levels are clamped like the attacker's; one that is no whole number is 1, and one of a unit it does not bring is
  ignored.
- **Commands** in `setup.commands` are applied at the start of their tick, in list order; the
  view sends them live through `command(cmd)` at the current tick. A command naming a tick must
  name the current one. `command` returns `""` or a code, and accepted commands are logged
  with the tick they ran on: the log is the replay.

| Command | Refusals |
| --- | --- |
| `{"op": "deploy", "tick": t, "unit": String, "cell": [x, y]}` | `battle_over`, `bad_tick`, `unknown_unit` (not a catalog unit), `none_left` (none of it left in the army, or none brought), `blocked` (off the field or in the deploy zone) |
| `{"op": "ability", "tick": t, "ability": String, "cell": [x, y]}` | `battle_over`, `bad_tick`, `unknown_ability` (not a catalog ability), `none_left` (none of it left, or none brought), `blocked` (off the field); anywhere in the field is allowed, buildings included (**Abilities**) |
| `{"op": "surrender", "tick": t}` | `battle_over`, `bad_tick`; ends the battle on its tick |
| anything else | `unknown_op` |

`check_deploy(unit, cell)` and `check_ability(ability, cell)` ask the question without acting.

**The deploy zone** is every standing footprint, walls included, grown by one cell; traps are
left out, since they are hidden, so a deploy on a trap's cell is allowed and the trap goes off
that tick if the unit's class matches. The zone opens as buildings fall: each cell counts the
grown footprints covering it, and a fall lowers the count over its own grown footprint only,
so a cell under two footprints opens when both have fallen. A unit is deployed at its cell's
center.

## A tick

1. The commands due.
2. **The ability phase** (`BattleAbilities.tick`): the strikes due land, in the order they were
   called, then the swarms at work heal, in the order they were cast; the falls are passed on.
3. **The unit phase, first half** (`BattleArmy.act`), units in id order, a stunned one
   skipped: a unit with a target walks along its path (ground) or flies straight at it (air,
   not while held), and in reach attacks every `fire_ms`; a unit whose target has fallen drops
   it and wants another. A unit with a defender in reach fights it instead (**The garrison**).
4. The falls of the first half are passed on: the field frees the cells and lifts the deploy
   zone, the reach maps forget the building, its loot share is taken. (The units' fallback
   counts drop the moment a building falls.)
5. **The unit phase, second half** (`BattleArmy.aim_and_act`): the ground search left in flight
   last tick goes on first (**Pathing**, **Budget**); then, units in id order, every unit
   wanting a target, the newly deployed included, gets one (**Targeting**), so its search sees
   the falls of this tick's first half, and acts on it at once, or waits for its search. A target that falls in this
   half is noticed by the units on it in the next tick's first half; its falls are passed on
   in turn.
6. The unit buckets are rebuilt.
7. **The defense phase** (`BattleCombat.tick`): shells due land; each defense in id order
   reveals itself if hidden and a unit is in range, then fires if its cooldown allows; each trap
   goes off if a unit of its class is in range; the shields recharge. A disabled defense skips
   all of it (**Abilities**).
8. **The garrison's phase** (`BattleGarrison.tick`), when the setup has one: a unit comes out if one is due; those outside, in id
   order, move or fire; then those that want a target or a way get theirs.
9. The falls and reveals of both are passed on, the clock moves, and the end is checked.

The battle ends after a tick at the timer, at 100% destruction (when anything counts), or when
no unit stands, none is left to deploy, no ability is left to use and no strike is on its way;
or at once on a surrender.

## Pathing

A ground unit's search finds its target and its path together: Dijkstra over the cells from the
unit's cell.

- An orthogonal step costs 1000, a diagonal 1414.
- A non-trap building's cells are closed, the target's included: no unit's reach is under 500
  (`BattleArmy.MIN_REACH`), and a cell orthogonally next to a footprint is 500 from it.
- A wall cell is open at `rules.battle.wall_cost_units` more (8000 in the shipped data, eight
  cells' walk), so a short detour is walked round and a long one is broken through.
- A diagonal step is allowed only when both cells beside it are free of buildings and walls:
  no corner cutting.
- The search stops at the cost of the first cell it settles from which a candidate is in reach.
  Of the cells at that cost, the one whose pick (the nearest candidate in reach, then the lowest
  id) has the lowest id wins. The heap orders by cost, then cell index.
- If the path walks into a wall, it is cut at the cell before it and that wall becomes the
  target: a blocking wall is in reach from any of its eight neighbors. When it falls, the unit
  searches again.
- A unit that finds nothing waits, IDLE, and searches again after the next fall. With no
  candidate of its set standing (the battle's last tick, when everything counted has fallen), it
  finds nothing without a search, which would have settled every cell it can reach.

**Reach maps.** "A candidate in reach" is read from a map per (candidate set, reach): per cell,
the number of standing candidates within that reach of the cell's center. Every map the army can
ask for is built at setup: for each ground type brought, its own set and the two fallbacks
(**Targeting**: `any`, then `any` with the unrevealed) at its reach, so no tick builds one. A map
is kept up to date: a fall removes the building's stamp, a reveal adds it, about a hundred cells
each, a row's span in reach found by an integer square root. The maps live side by side in one
array of the pathing's own. The search runs on the field grown by a border of closed cells, so a
step needs no bounds check; a cell keeps its order there, so ties break as on the field.

**Budget.** The ground searches settle at most `rules.battle.search_cells` cells a tick between
them (300 in the shipped data, about 0.45 ms on the development Mac), one search in flight at a
time:

- The search left in flight last tick goes on first.
- Then the units wanting a target are served in id order. A unit takes a search this tick has
  finished from its cell on its map; units asking the same map from the same cell in a tick
  share one search, so a stack deployed on one cell costs one. Else, while nothing is in flight
  and the budget lasts, it begins one.
- A search the budget cuts short stays in flight and goes on next tick; the unit that began it,
  and every unit after it that needs a new search, waits (IDLE). When it finishes, every unit
  asking that map from that cell that tick takes it.
- A search in flight sees the field as it is when it settles each cell. A fall between two of
  its ticks opens cells, which only the cells it has not settled yet reach, and takes counts off
  the maps, so its path stays walkable and it goes on. A pick that falls between its slices stays
  its goal: the unit takes it and drops it in the next tick's first half, as any fallen target
  is, and searches again. The path is cut at a wall as the field stands when the search
  finishes.
- A search in flight whose set has nothing standing left (its last defense fell, say) is dropped
  at the start of the next second half, before it settles anything more; the units that asked
  for it ask again and find nothing without a search, or take their fallback set.
- A search reaches at most every cell once (2,304 on 48×48), so one crosses the field in about
  eight ticks; most settle under a hundred cells and finish in the tick they begin.

Paths are searched again only when the target falls, when a thrown unit lands, and after a
fall for a unit that found nothing; never per tick.

## Targeting

**Unit candidates** are standing, revealed buildings of the class the unit `prefers`
(`data-format.md`, **Battle classes**): `any` is every class but walls and traps; `defense`,
`resource`, `hq` and `wall` are that class. With none of its class standing, a unit takes `any`;
with nothing of that standing either, the unrevealed buildings too, so the hidden sentry is
found at last.

- Ground units pick by path cost (**Pathing**), air units by straight distance to the footprint,
  ties to the lowest id. The air pick reads a list of each set's members built at setup, so it
  never looks at what a set leaves out (the walls and traps of `any`).
- A unit keeps its target until it falls; defenses do not distract it, and a defender in its reach only holds it up (**The
  garrison**). Units overlap freely.
- An air unit flies at its target's nearest point and stops in reach.

**Defenses** hit the nearest unit of their `targets` class within `range_cells × 1000` of their
center, then the lowest unit id, and keep that target while it is alive and in range. A
defense fires when its cooldown is spent, and a ready one with nothing in range stays ready.
The nearest-unit search reads the unit buckets (4×4 cells) its range touches.

## Damage and the specials

- **Unit hits**: `damage × damage_pct[class] / 100` of the target's class, at the attacker's
  level. The first lands on arrival, then one every `fire_ms` (at least one tick). With
  `splash_units`, every standing building whose footprint is within that of the target's center
  takes the hit at its own class's percent, walls included. A `self_destruct` unit dies with its
  first hit, splash included.
- **Defense hits**: `damage`, one unit. Every type without a special below is this.

| Type | Fields | Rule |
| --- | --- | --- |
| `plasma_mortar`, `orbital_cannon` | `splash_units`, `shell_ms` | The shell is aimed at the target's position and lands `shell_ms` later, hitting every unit of the defense's class within `splash_units` of that point: a unit that has walked out is missed. |
| `shield_generator` | `shield_hp`, `shield_regen`, `shield_delay_ms`, `range_cells` | A pool that absorbs any damage to the buildings whose center is within `range_cells` of the generator's. It covers neither walls, nor traps, nor the generator itself, so a raid can pop it. Overlapping pools drain lowest id first. A pool recharges `shield_regen` a second (carried per tick) once `shield_delay_ms` have passed since it last absorbed, up to `shield_hp`, and is gone when its generator falls. |
| `gravity_well` | `hold_ms`, `fire_ms` | When an air unit is in range, it holds every air unit in range for `hold_ms`: a held unit does not move but still attacks. |
| `emp_tower` | `stun_ms` | Its hit stuns the unit for `stun_ms`: no move, no attack, its cooldown paused. A stun or a hold over another keeps the later end. |
| `cloaked_sentry` | `hidden` | Unseen, it neither fires nor is targeted; it is revealed when a unit of a class it targets comes within range, and fires that tick. It counts for destruction throughout. |
| `proximity_mine`, `flak_mine`, `mega_mine` | `damage`, `range_cells` | On the first tick a unit of its class is within `range_cells` of its center, it hits every unit of that class there, then is gone. |
| `grav_trap` | `throw_cells`, `range_cells` | Goes off the same way and throws every ground unit in range up to `throw_cells` cells opposite to its heading (away from the trap when it has none), in one of the eight directions, stopping on the last free cell before a building, a wall or the edge; the unit lands on that cell's center and searches again. No damage. |
| `barrier_wall` | `hp` | Blocks ground units (**Pathing**); air units fly over. |

Traps never block, are never targets and never count for destruction.

## The garrison

`setup.defender.garrison` is the units that defend the base (`BattleGarrison`): those others gave the defender, which are in the
building `rules.battle.garrison` names (`data-format.md`), the Beacon, at the defender's own levels. They come out as attackers
come near, and fight the attacking units.

A battle has one only when its setup does. A setup without one runs, hashes and gives its result as if there were no such
thing.

A defender's id is `BattleSim.GARRISON_IDS` (10,000) plus its place among those that have come out, from 1, which is above any
attacker's id, so an id alone says whose unit it is.

**Coming out.** The first tick an attacking unit, on the ground or in the air, is within `trigger_cells` of the center of the
Beacon calls them, for the rest of the battle. From that tick on one comes out every `interval_ms`, the types in sorted order,
while the Beacon stands. It appears at the center of the cell next to the Beacon, corners included, that no building stands on and
that is nearest the attacker that called them, then the lowest cell; with buildings all round it waits for the next interval. Units
still inside when the Beacon falls, or when the battle ends, never come out and are not lost. Neither are those that `self_destruct`:
their blast is for walls, so they stay in. A layout without a Beacon keeps them all.

**Whom it goes for.** The nearest living attacker its `targets` allows (`data-format.md`), then the lowest id, and it keeps to that
one until it falls. While it is not firing it looks again every `think_ms`. It goes as near as it reaches, but **no farther off than
its target could answer from**, when its target could hit it: else a long reach would cost a defender nothing against an army with a
short one. Once in place it fires for as long as its target is within its own reach. It also fires from where its way ends, if it
reaches from there.

**Moving.** An air unit flies straight. A ground unit takes the cheapest way over the cells to the first from whose center it can
stop (A*, an orthogonal step 1000 and a diagonal one 1414, ties by cost, then cell): buildings are closed, with no cutting of
their corners, and **walls are open**, being its own side's. A base may be walled all round with no gate, so nothing would leave it
otherwise. A search settles at most `search_cells` cells and then gives the way to the one of them nearest the target, from whose
end the unit searches on. When that is the cell it is in, it goes to the cell's center first, since it may reach from there and not
from where it stands; but not away from a target it reaches already.

**What a tick costs** is bounded, however many are out: at most eight of them pick a target in a tick, each a look at every
attacker, and at most one searches for a way, whose turn it is going round (`_cursor`). A unit that has to wait stands, or goes on
the way it had.

**The attackers answer.** An attacking unit with a defender within its reach that its `targets` allows fights that one first: the
nearest, then the lowest id, kept until it falls or is out of reach. It stands where it is meanwhile, whatever it was doing, and
then goes on as if nothing had been: the building it is after, its path and its state wait untouched. **It has one rate of fire
for both**: after a shot at a defender it owes its `fire_ms` before the next at anything, a building it has just reached or picked
included, and after one at a building the same before a shot at a defender. The time owed runs down as it walks, flies or fights,
and stands still only while it is stunned. Between two buildings nothing changes: a unit that reaches one fires at once. It does
not go after a defender out of its reach, and one that `self_destruct`s, being for buildings, never turns. A unit without a foe
looks for one every fifth tick, by its id, and only when the box round the defenders is in its reach, so a large army costs little
more for a garrison.

**Hits between units.** A unit's `damage` every `fire_ms`, in full to its target, whatever `damage_pct` says of buildings; and with
`splash_units`, `splash_pct` of that to every other unit of the target's side that it can hit within that distance of the target. It is
the same for both sides. An attacker's hit on a defender does nothing to a building beside it, nor the other way round. An Orbital
Strike does its full damage to the defenders in its radius too. The defenses and the traps know nothing of the garrison, and the
Repair Swarm and the EMP Burst do nothing to it.

**The end** of a battle, its stars, its destruction and its loot do not depend on it: a battle with no attacker standing and nothing
left to bring ends whoever is still outside, and 100% needs none of them fallen.

## Abilities

An ability is used at the center of its command's cell, at the start of its tick, and acts by its
`effect` (`data-format.md`, `abilities.json`) at the attacker's level of it. Distances are
squared field units, as everywhere; the ms fields are floored to ticks (`ms / 50`).

| Effect | Rule |
| --- | --- |
| `swarm` (the Repair Swarm) | For `duration_ms / 50` ticks from its own, in each tick's ability phase, it heals every living unit, ground or air, within `radius_units` of its point by `heal_per_second × 50 / 1000`, the remainder carried per swarm from tick to tick as the shields' recharge is, up to the unit's hull. Swarms over one another each heal. |
| `emp` (the EMP Burst) | At once, every standing defense (class `defense`: the guns, the gravity well, the EMP tower, the shield generator and the cloaked sentry; not traps) whose center is within `radius_units` is disabled until `tick + stun_ms / 50` (a later end kept): while disabled it skips the defense phase, so it neither reveals itself nor fires, its cooldown and target held as a stunned unit's; a shield generator neither recharges nor counts its delay, though its pool still absorbs. Shells already fired still land. |
| `strike` (the Orbital Strike) | It lands `delay_ms / 50` ticks later, in that tick's ability phase: `damage` to every standing building whose footprint is within `radius_units` of its point, walls and hidden buildings included (a hidden one is not revealed by it), traps left out, through `damage_building`, so shields absorb it; then `damage` to every living unit within the radius too, ground or air, the attacker's own as well as the garrison's. Its falls are passed on before the unit phase. |

`BattleCombat.disabled_until` (per building) and the swarms and strikes of `BattleAbilities`
(fixed lists sized at setup for every ability brought) are the only state the abilities add; a
tick allocates nothing for them. An emp and a strike read every building once; a swarm reads
every unit once a tick.

## Destruction, stars and loot

- **Destruction** is the buildings destroyed out of those that count (neither walls nor traps),
  as a whole percent rounded down.
- **Stars**: one at 50%, one for the Command Center destroyed, one at 100%.
- **Loot**: each resource's loot is `stored × loot_pct / 100` of the defender's `resources`,
  spread over the buildings that hold it, weighed by their `storage` of it plus one hour of their
  `produces` of it (so a collector counts as an hour of its output), rounded down, the rest one
  by one to the lowest ids. A building's share is taken when it falls; one that stands keeps it.
  The cap by the attacker's storage is applied by `raid_result`.
- An expedition's outpost (`expeditions.md`) supplies `defender.resources` from its loot
  profile, sized so that `loot_pct` of it is the profile's target; a loot deposit is a storage
  building of the outpost outside its walls, so it takes its share by the same rule.

## The result

```
{"abilities_used": {ability: n}, "commands": [accepted commands], "deployed": {unit: n},
 "destruction": int, "hash": int, "loot": {resource: n}, "stars": int, "ticks": int}
```

A setup with a garrison gives `"garrison_lost": {unit: n}` too, those of it that fell (`{}` when none did).
Every key and sub-key is in sorted order, so equal battles give equal text. `deployed` counts
the units deployed (all are spent, alive or not), `abilities_used` the abilities used (only those
above 0; `{}` when none), `ticks` the ticks run, `hash` the final
`state_hash()`.

## Verifying a battle

`BattleVerify.run(catalog, setup, claimed)` runs a battle again from its setup, the commands
included, as a server does with an attack a player sends:

```
{"result": Dictionary, "matches": bool, "refused": String}
```

- `result` is the run's own (**The result**). It is what is applied, whatever was claimed.
- `matches` is whether `claimed` agrees with it on `hash`, `loot`, `stars`, `destruction`,
  `ticks` and `deployed`. A claim's `garrison_lost` is not looked at, so `matches` says nothing of it: a caller
  takes who of the garrison fell from `result`, never from the claim. A claim that differs is reported here, not refused.
- `refused` is `""`, or a code when the setup cannot be honored; then `result` is `{}` and
  `matches` false:

| Code | When |
| --- | --- |
| `bad_commands` | The commands are missing or not a list of objects with whole ticks in order. |
| `bad_setup` | The setup nests deeper than `MAX_DEPTH` (8; a setup needs 5) or holds a number that is not finite or is past 2^53 − 1, anywhere in it; the defender stores more than `MAX_STORED` (10^9) of a resource, or has a building whose id is past 32 bits or whose cell is not in the grid; or the sim refuses the attacker, the defender or the seed (`setup_error`), its limits on units and abilities included. |
| `too_many_commands` | More commands than the units and abilities brought and one surrender; found before a tick is run, and a list longer than the sim's limits allow any battle (2,201) before it is even read. |
| `command_rejected` | The accepted commands are not the list sent: one was refused, came after the end, or was not taken as it was written. |

**Numbers.** The setup and the claim may come straight from JSON, whose numbers all parse as
floats: the function makes the whole ones ints (`Catalog.ints`) in copies of its own, so a setup
of ints and the same setup after a JSON round trip give the same answer. Cells are `[x, y]` lists,
the portable form, not `Vector2i`.

**Input from elsewhere.** A few hundred nested lists would overflow a worker thread's stack in a
recursive conversion and end the process, so both the setup and the claim are first walked with an
explicit stack. 2^53 − 1 is the largest whole number a JSON float holds that no other
whole number shares (2^53 + 1 rounds to 2^53), so up to it both forms of a setup agree, and past 64 bits a
conversion may differ between processors. The bound on the stored amounts keeps the loot's products
inside 64 bits, and those on ids and cells keep a number from wrapping round into a legal one in 32
bits; `BattleSim` alone does not check these, its other callers building their own setups. Of a
claim only the six parts compared are read; one that is nested too deep or holds such a number is a
mismatch, not a refusal, because the claim never decides the result.

**A list cut short** (the game closed in mid-battle) is a valid battle: it runs on with what was
deployed, to the timer while units or abilities are left. **A list too long** is not: a client
sends the commands of its battle's result, the accepted ones, never what it meant to do.

It does not check that the attacker owned the army or that the defender is the base attacked;
that is the caller's. It holds no state and only reads the catalog, so it may run on a worker
thread beside another battle.

## The rules' stamp

A replay reproduces only under the rules it was recorded with. `BattleSim.rules_stamp(catalog)`
names them, `"<version>-<hash>"` (`1-` and sixteen hex digits), so that a stored replay can carry
the stamp of its battle and be refused when the stamp has changed. The game works it out once at
boot (`main.battle_rules`; about 1.5 ms); it is what a server is sent.

What it does not cover is where the defender came from. An expedition's raid is kept without its
layout (`core-economy.md`, **Raids**), so it plays again only if the same field is laid out again too,
which the generator's stamp names (`expeditions.md`, **The generator's stamp**). So the `battle_rules`
a kept raid carries, an opaque string to the base, depends on its kind:

| Raid | `battle_rules` |
| --- | --- |
| an expedition's | the battle's stamp, `+`, the generator's: `1-0123456789abcdef+1-0123456789abcdef` (`main.expedition_rules`, worked out once at boot; `PlacementController.raid_result` sends it) |
| any other, kept with its defender | the battle's stamp alone |

A raid is replayable when its string is the one today's rules give for its kind. One with none, or an
expedition's with the battle's stamp alone, was kept before the game stamped it so, and is taken for
older rules.

- **The version** is `BattleSim.RULES_VERSION`, for the rules written in code. **It is bumped
  whenever a pinned sim hash in the tests changes** (`test_the_hash_at_every_tick_is_pinned` and
  the others that compare a hash with a number), because a stored replay then no longer reproduces.
- **The hash** covers the data the sim reads and nothing else: the grid, `rules.battle`, the
  resources with their loot percents, each building's class, size, targets, `hidden` and battle
  numbers by level with its `storage` and `produces` (the loot's weights), the garrison's rules, each unit's battle
  fields, and each ability's effect, radius and numbers. Any of these changing changes the stamp.
  Prices, times, counts, names and unlocks are left out, so repricing keeps every replay, and a
  catalog with the dev cheats applied has the stamp of one without. A change of a building's
  storage or production does change it, through the loot.
- **The garrison's rules and the units' `targets` joined it on 2026-12-29**, so a replay stored before then is refused as one of
  older rules, those of the local expedition raids included.
- **New content changes it too.** Every type and every level in the catalog is hashed, so adding a
  building, a unit, an ability or a level refuses every stored replay, those that never used it
  included: the sim reads the number of levels to clamp the attacker's, and one stamp for the whole
  catalog is simpler to trust than one per battle.

Types and units are hashed in sorted order. Resources and abilities are hashed in the catalog's
order, because the state hash depends on it. A field the sim comes to read must join
`rules_stamp`; `test_rules_stamp.gd` changes every number of the fixture data in turn and fails on
one that is neither in the stamp nor on its list of numbers a battle does not read.

## Scripted attacks

`ScriptedAttack.commands(catalog, setup, strategy, seed)` returns the commands that throw a
setup's whole army and its abilities at its defender, for a simulated attacker and for the batch
battles of `tools/sim_battles.gd`. It is a pure function: it reads the setup's attacker and the
deploy zone and defenses of its layout (any commands in the setup are ignored) and draws from a
`SeededRng` of its own, seeded by the argument. `[]` when the strategy is unknown, the sim refuses
the setup, or no cell is open to a deploy.

| Strategy | Deploy points |
| --- | --- |
| `random` | One to four among the deploy cells. |
| `edge` | Three on one drawn side of the field. |
| `two_edges` | Two on each of two drawn sides, the army alternating between them. |
| `waves` | Three on one drawn side, the tanks (a unit whose hull at its level is 150 or more) first, the rest five seconds later. |

A point on a side is the deploy cell nearest the base on a line in from the field's edge. Each
unit deploys at a tick in the first three seconds of its wave, the units in the army's key order;
then, for each ability brought, a tick from 3 to 8 seconds and a cell: a swarm on one of the deploy
points, a burst or a strike on a defense's cell. The abilities are drawn after the deploys, so
bringing some does not change the deploys.

The key order matters to the draw, so the same army with its keys in another order (a JSON round
trip sorts them) is attacked with differently: what is kept of an attack is its commands, not its
seed. And a battle can end before the last command drawn, which the sim then never takes, so the
commands to keep are the result's `commands`, the accepted ones.

## What the view reads

| Member | What |
| --- | --- |
| `tick`, `ticks_total()`, `seconds_left()`, `is_over()` | The clock. |
| `step()`, `run_to_end()`, `command(cmd)`, `check_deploy(unit, cell)`, `is_deploy_cell(cell)`, `left_to_deploy(unit)` | Running it and the deploy tray's unit cards. |
| `check_ability(ability, cell)`, `left_to_use(ability)` | The deploy tray's ability cards. |
| `unit_count()`, the attacker's; per unit id, a defender's too: `unit_type`, `unit_position` (field units), `unit_heading` (the last move, not normalized), `unit_hp`, `unit_max_hp`, `unit_state`, `unit_target` (a building id, 0 for none, and for a defender) | Units. `unit_state` is one of `BattleArmy.IDLE`, `WALKING`, `ATTACKING`, `DEAD`, `STUNNED`, `HELD`. |
| `building_ids()`; per building id: `building_hp`, `building_max_hp`, `is_destroyed`, `is_revealed`, `shield_hp`, `building_disabled` (an EMP burst has it off now), `building_target` (the unit id a defense is aiming at, `BattleCombat.aim`: the one it last chose to fire on, kept until its next shot though it may have died since; 0 for none, a building that does not fire, or a fallen one) | Buildings. `building_target` is for the view's turning heads; reading it changes nothing. |
| `has_garrison()`, `garrison_count()`, `garrison_alive()`; `unit_foe(id)` | Whether the setup has a garrison, how many of it have come out and how many of those stand; the id of the living unit of the other side a unit is on, 0 for none, and for an id that is no unit's that has come out. |
| `destruction_pct()`, `stars()`, `loot()` | Progress. |
| `events` (`BattleEvents`) | The last tick's events, the first `count` of its arrays: `UNIT_HIT`, `SHOT`, `SHELL` (with its `land_tick`), `SHELL_LAND`, `HOLD`, `DETONATE`, `THROW`, `REVEAL`, `FALL`, `DEATH`, `UNIT_FIGHT` (a unit hits a unit of the other side, both by id), `SORTIE` (a defender comes out: source the Beacon), each with a source and target id and from and to points; and `ABILITY` (an ability used at `to`: a swarm's cloud until its `land_tick`, a burst's flash with the defenses waking at it, a strike's incoming marker landing at it) and `STRIKE_LAND` (the blast at `to`), their source the ability's place in `catalog.ability_types()` plus one. A live ability command keeps its event for the tick it runs on: only an accepted ability command clears the last tick's events before adding its own (as the next tick does); a deploy or a refused command leaves the last tick's events in place. |
| `state_hash()`, `result()` | Determinism and the end. |

## Determinism and performance

The same setup gives the same `result()` text and the same `state_hash()` at every tick: ties go
through id order or the heap's (cost, cell) order, the setup's dictionary order does not matter
(the defender's buildings are taken in id order and the attacker's unit types and abilities in
sorted order, so a setup sent as JSON, whose parse sorts its keys, replays to the same hash), and
nothing reads a clock or draws a random number. The hash covers the abilities' state too: what
is left and used, every swarm (point, end, heal, radius, carry), every strike on its way (point,
landing tick, damage, radius) and every building's disabled timer. A battle stepped tick by tick,
fed its commands live, or replayed from its logged commands gives the same result
(`test_battle_sim.gd`, and with abilities `test_battle_abilities.gd`). The hash covers the ground
search in flight too: whether there is one, its start, its map and the cells it has settled. With a garrison it covers all of that too,
and without one nothing of it. The
search budget in cells (**Pathing**, **Budget**) replaced a budget of four searches a tick on
2026-10-27, which moved when units start walking, so a replay recorded before then does not
reproduce either; none exists outside a base's local raid log, which is never replayed. Until
the reach maps were built at setup, a map first built in a pass where a unit had just felled a building counted every
cell in that building's reach one low (the fall was left out, then taken off again), so a replay
recorded before then whose first build of a map fell in that window does not reproduce; none
exists outside a base's local raid log.

**Budget**: a full 180 s battle with 280 housing of units against a maxed layout simulates
headless in well under 2 s on the development Mac, so the view can run it at real time with
headroom on a phone. Measured on 2026-10-24 on the template base (363 buildings, 92 of them
counted, 250 walls, 21 traps), with the machine shared with other runs (load average 7 to 10):

- `tools/sim_battles.gd`, ten seeds of its default army (100 Rangers, 40 Brawlers, 20 Jet
  Troopers, 5 Hover Tanks and 2 Gunships, the Hangars' 280 housing): 145 to 357 ms at the tool's
  default level 3, 145 to 472 ms at level 8 (each unit's top level at most); most armies die
  before the timer.
- The `battle` scenario's full 180 s battle (3,600 ticks), the same army at its top levels: 455
  to 494 ms.
- The worst case found, 280 Rangers given a thousand times their hull so all of them walk and
  fight for the whole 180 s: 1.1 to 1.6 s.

**With reinforcements** an attack on a player has up to 320 housing, the Hangars' 280 and the Beacon's 40. Measured on
2026-12-27 on the template base, every unit at its top level, five seeds, each tick the fastest of three runs: the slowest
tick is 1.26 to 1.28 ms with 40 Rangers more, against 1.19 to 1.29 ms with the 280 above, and a battle 181 to 189 ms against
146 to 161. In the view, 200 ticks in at camera size 44 (the `profile` scenario): 540 draw calls and at most 1.64 million
primitives against 546 and 1.54 million, 1.1 to 1.3 ms of render CPU against 1.5, and a frame of 6.3 to 6.6 ms against 6.5: all
within the ceilings (`docs/vision.md` §6).

**With a garrison** nothing in a tick grows with it but moving and firing. Measured on 2026-12-29 with `tools/sim_battles.gd`, five
seeds of 320 housing (180 Rangers, 40 Brawlers, 20 Jet Troopers, 5 Hover Tanks, 2 Gunships) against the template base, all at top
levels, each tick the faster of two runs and each battle the fastest of three, with the machine shared (load average 7): the slowest
tick is 1.16 to 1.54 ms with 40 Rangers defending, 1.14 to 1.63 ms with the other garrisons tried (20 Jet Troopers, a Titan and 15
Rangers, a mix of four types), and 1.07 to 1.50 ms with none; a battle takes 186 to 367 ms against 207 to 315. With no defenses
standing and a thousand times the hull on both sides, so that 320 Rangers and 40 defenders fight on and on, the slowest tick is
1.18 ms against 1.07.

What `splash_pct` is for, on the template base without its defenses, three seeds each: five Hover Tanks killed all of 280 Rangers at
100 percent and nearly all at 50, and at 25 left 50 to 66% of them, all five lost. Four Gunships killed them all at 100 and at 50
too, and left 50 to 66% at 25. Attackers' splash goes by the same share: 35 Hover Tanks kill 40 Rangers at any of the three. It
does not help an army that cannot hit the air: four Gunships or six Bombers alone kill 140 Brawlers, and nearly always 35 Hover
Tanks, unharmed.

Most of the worst case is the unit phase (walking, attack cooldowns and about 530 path searches),
then the defenses' nearest-unit searches.

**A tick's cost** is flat but for the targets units choose. The reach maps are built at setup,
about 0.5 to 1.3 ms each on the template base, so a six-map army (the `battle` scenario's) adds
about 5.5 ms to a setup of about 5.4 ms. A ground search costs about 15 µs and 1.44 to 1.57 µs a
cell it settles; one from a deploy cell settles at most about 350 cells on the template base and
560 on an outpost, and late in a battle one crossing the field to the last buildings 1,000 to
1,400. An air unit's pick reads its set's members, about 25 µs. Measured on 2026-10-27, headless,
the faster of two runs per tick, load average 7 to 14:

- Before the search budget in cells, the slowest ticks were a group of Jet Troopers choosing a
  target together (165 µs each when the pick read every building), the battle's last tick (each
  unit noticing the last fall searched the whole field for nothing, up to four times 2,304
  cells, about 16 ms) and four searches crossing the field (up to 6.5 ms): 2.3 to 3.3 ms in the
  `battle` scenario; with `tools/sim_battles.gd` (five seeds, `max_tick_ms`) 1.1 to 3.8 ms on the
  template base and 11 to 19 ms on the outposts at Command Center 1 and 5.
- With it, the searches' share of a tick is at most 300 cells, about 0.45 ms: the `battle`
  scenario's slowest tick is 1.24 to 1.28 ms (tick 40, a deploy wave of 93 units; the scenario
  checks it under 2.0 ms), `max_tick_ms` 0.86 to 1.38 ms on the template base, 0.90 to 1.52 ms on
  the CC 1 outpost and 0.99 to 1.41 ms on the CC 5 one. A phone three to ten times slower puts
  that at 4 to 15 ms.

What the budget costs is waiting: on the 48×48 field a whole ground army deployed on 26 cells at
once waits, between its units, about as many unit-ticks as before on the template base and two
and a half to four times as many on a sparse outpost, where the last groups start walking 2 to
3 s late rather than about 0.35 s. In `tools/sim_battles.gd`'s five seeds the stars did not
change; destruction did on some: on the template base at level 8 two of five moved (61% to 55%,
5% to 18%), on the Command Center 5 outpost one (88% to 85%), on the Command Center 1 outpost none
(all 100%). A tick of scripted deploys (a setup's commands, applied in `step()`) costs about 8 µs
a unit with its first move, so a wave of 260 at once is 1.5 to 2 ms; the view sends deploys live
through `command()`, outside the step. Two other levers are not built yet: idle defenses sleeping while
the unit buckets their range touches are empty, and per-segment walking state, so a walking unit
does not recompute its segment every tick.

## Tools

- `tools/harness/scenarios/battle.gd` (headless): a scripted attack of five of the eleven unit
  types (Rangers, Brawlers, Jet Troopers, Hover Tanks, Gunships; 280 housing) and one Orbital
  Strike (called at tick 40 on the first defense, which must have lost hull when it lands) on the
  template base, logged (duration, destruction, stars, loot, wall time), run twice to check it
  repeats, and its result applied to a copy of the game's base, the units and the strike spent.
- `tools/sim_battles.gd`: N seeds of a scripted attack against the template base, a save file or
  an expedition field, by one of `ScriptedAttack`'s strategies, with abilities when `--abilities` names
  them, one CSV row each (`testing-tools.md`).
