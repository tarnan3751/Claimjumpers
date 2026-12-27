# Expeditions

How `src/core/expedition/` works: the sector of fields a base can raid, and the outpost generator
that lays out a rival colony on each field for the battle sim (`battle.md`) to fight. This is
`docs/vision.md` §3.4 in core; the system map screen (`hud.md`, **System map**) and the outpost's
faction tint (`battle-view.md`, **The faction tint**) are the game layer's. The data is
`rules.expedition` (`data-format.md`).

Everything here `extends RefCounted`, like the rest of `src/core`: no clock, integers only, ties
broken by order, and every draw from one `SeededRng` per field.

## Modules

| File | Class | Holds |
| --- | --- | --- |
| `sector.gd` | `Sector` | A base's sector: its seed, the epoch, the fields cleared this epoch, the last scan, and the snapshot of the base the epoch's fields are laid out against; the seeds; the save shape. |
| `outpost_generator.gd` | `OutpostGenerator` | A field's layout, its band, its loot; the summary the map shows; the battle setup for a field. |
| `outpost_designs.gd` | `OutpostDesigns` | The designs' geometry: from what an outpost must hold inside its walls, the hulls, rooms and wall segments of a design (a `Plan`). |

## The sector

A sector is not stored as fields: field `index` of `epoch` is derived from the sector's seed, so
the save holds only `{seed, epoch, cleared, last_scan, cc, capacity}`.

- **The seed**: `Sector.seed_from_time(t)` mixes `SEED_SALT` with the unix time the base was
  created (`BaseState.create_new`), or, for a save from before the sector existed, its saved
  `now` (0 when it has none). Never `randi()`.
- **Field seeds**: `Sector.field_seed_of(seed, epoch, index)` mixes `FIELD_SALT` with the three,
  32-bit FNV-1a steps like the battle hash's. It seeds the generator and is the battle's `seed`
  (and the view's scenery seed).
- **The snapshot**: `cc` and `capacity` are the player's Command Center level and storage
  capacity when the epoch began (at the base's creation, at the migration of an older save, then
  at each scan). Fields are laid out against them, not against the live base, so a field stays
  the same while the base grows, a battle's defender can be laid out again to check it, and the
  server can lay it out from the save.
- **The fields**: an epoch has from `rules.expedition.fields_min` to `fields_max` fields, and each
  band of `rules.expedition.bands` (in order, `Catalog.expedition_bands()`) from its own
  `fields_min` to `fields_max` of them. In the shipped data a scan has 5, 6 or 7 fields, a third of
  scans each, and every band one to three, two on average, so the average loot is two fields a band's.
  Fields are numbered in band order, easy first, 0 to the count less one. The rule, integers only,
  pure in the sector seed and the epoch, drawing from no `SeededRng` stream, so no field seed moves:
  1. the total is `fields_min + hash(TOTAL_SALT, seed, 0, epoch) % (fields_max - fields_min + 1)`;
  2. every band starts at its `fields_min`;
  3. the total's remaining fields are dealt one at a time: the k-th goes to the band
     `hash(DEAL_SALT, seed, k, epoch) % n` picks among the `n` bands still under their
     `fields_max`, in band order. The catalog makes sure the bands' minima never pass the total's
     `fields_min` and their maxima always reach its `fields_max`, so every field finds a band.

  `hash` is the FNV-1a mix of the salt, the seed, the index, the epoch and the salt again, its high
  16 bits (`Sector._hash`). Each part of that is load-bearing, measured over 120,000 simulated
  epochs: FNV-1a's low bits depend only on its inputs' low bits (with them a deal never came out
  2/2/2 and a two-way pick flipped every epoch); the high bits still lean on the last input until
  the salt is mixed in again; and with the epoch before the index the picks of one epoch leaned
  together, the deal's mixes up to 12% off their odds, against 2.4% as it is (`sector.gd`). The
  sector answers: `Sector.field_count_of(catalog, seed, epoch)` is the total,
  `band_counts_of(catalog, seed, epoch)` every band's count (a new array),
  `band_fields_of(catalog, seed, epoch, band_index)` one band's and `band_of(catalog, seed, epoch,
  index)` the band of a field (the shared empty dictionary out of range); `field_count(catalog)` and
  `band(catalog, index)` ask the same of the sector's own seed and epoch. Nothing about the count
  is saved: a save made before the counts varied loads its epoch with the count and bands the rule
  gives now, its cleared entries kept below that count. `Catalog.expedition_max_fields()` is the
  epoch's `fields_max`, the most fields an epoch can have, for pools sized once.
- `cleared` is sorted; `clear_field(i)` keeps it so. `from_dict(catalog, data, now)` cleans a
  loaded sector: the level clamped into the Command Center's, cleared entries kept only when
  they are whole field indices (0 to the field count less one), once each, capacity for the
  catalog's resources only, and `last_scan` brought back to `now` when it is later, so a clock
  set back costs at most one cooldown.

## The base's sector

`BaseState.sector` holds it (`core-economy.md`, **Expeditions**): `create_new` seeds it and takes
the snapshot, `from_dict` migrates an older save, `{"op": "scan"}` (`check_scan`,
`scan_cooldown`) starts the next epoch once `rules.expedition.scan_seconds` have passed since the
last (the first scan is free), and `sector_fields()` and `scan_seconds_left()` are the map's
queries. `OutpostGenerator.generate(catalog, state, index)` lays out a field of the base's sector.

## The expedition flow

1. The map reads `state.sector_fields()` and `state.scan_seconds_left()`.
2. The game lays out the chosen field, `OutpostGenerator.generate(catalog, state, index)`, and
   builds the battle, `OutpostGenerator.battle_setup(field, army, state.unit_levels)`, for
   `BattleSim` (the view, step 5).
3. When the battle ends, `PlacementController` applies `{"op": "raid_result", "battle": the
   setup with the accepted commands, "result": the rest of the result, "expedition": {"epoch":
   state.sector.epoch, "index": index}, "battle_rules": the battle's and the
   generator's stamps}`. The check lays the field out again and refuses (`bad_expedition`) a battle
   that is not that field's, a field of another epoch, one out of range or one already cleared. Applied, the deployed units are spent and the loot comes home
   as for any raid; with a star the field is cleared for the epoch. The raid is logged without
   its defender, with the field's inputs instead (`core-economy.md`, **Raids**): `seed`,
   `epoch`, `index`, `cc` and `capacity`, from which `generate_field` lays the field out again
   with the band the rule gives that index; `BaseState.raid_setup(i)` does it, for a replay. A
   record is tied to the catalog and the generator it was made under: a change to the bands (their
   counts as much as their offsets) or to the layout (the designs of 2026-12-23 among them) lays an
   old record's field out differently, and its commands then play another battle. The battle rules'
   stamp (`battle.md`, **The rules' stamp**) covers the data the sim reads, not
   `rules.expedition` or the generator's code; the generator's own does (**The generator's stamp**).
4. `{"op": "scan"}` starts the next epoch once the cooldown allows.

In the game: the HUD's Expedition button opens the system map in the base's place, a planet a field
(its raid target, `RaidTargets.of`, from the fields' summaries) and its Scan counting down
`scan_seconds_left()`; a planet tapped opens the field's sheet, the field laid out off the main
thread once for its minimap; Attack builds the battle with `battle_setup` from
that layout and the Hangars' army, and `BattleView` draws the outpost as a rival colony in the
landscape of the field's seed; at its end `PlacementController.raid_result` applies it once, a toast
says the field was cleared or is still open and what came home, and the map opens again with the
field's planet stamped (`hud.md`, **System map**; `battle-view.md`, **Expeditions**). The
`expedition_flow` harness scenario drives it end to end.

`check_raid_result` with the expedition key lays the field out again (10 to 30 ms for a hard
Command Center 10 field on the development Mac), and `apply` runs the same check, so the game
layer should call `apply` directly and read its code rather than check and then apply, or accept
two layouts.

There is no expedition cost in this step: the army spent is the cost and the scan the gate.

## The generator's stamp

An expedition's raid is kept by its field's inputs, so it plays again only while they lay the same
field out. `OutpostGenerator.rules_stamp(catalog)` names the rules they are laid out by, in the shape of
`BattleSim.rules_stamp`: `"<version>-<hash>"`, `1-` and sixteen hex digits.

- **The version** is `OutpostGenerator.GENERATOR_VERSION`, for what is written in code: the generator,
  the designs (`OutpostDesigns`) and the sector's rules (`Sector`). **It is bumped whenever a pinned
  output of the generator in the tests changes**. The pins are whole
  fields: every variant of every design at Command Center 6 and 10, and the compact's
  (`test_every_variant_of_every_design_is_pinned_whole`), every field of an epoch at every level on the
  fixture's own rules (`test_the_fields_are_pinned_whole`), and `test_the_designs_are_pinned`. A change to
  the fixture data alone moves a pin without a bump.
- **The hash** covers the data the generator reads and nothing else: the grid, the wall's path cost,
  `rules.expedition` but for `scan_seconds`, the resources with their loot percents, and each
  building's class, size, targets and `max_count` with, by level, its `requires_cc`, range, throw,
  storage and production. Prices, times and names are left out, so a catalog with the dev cheats
  applied has the stamp of one without.

Bands, types and resources are hashed in the catalog's order, which the layout depends on. A field the
generator comes to read must join `rules_stamp`; `test_generator_stamp.gd` changes every number of
the fixture data in turn and fails on one that is neither in the stamp nor on its list of numbers the
generator does not read.

## The outpost generator

`OutpostGenerator.generate_field(catalog, sector_seed, epoch, index, player_cc, capacity)` lays
out one field; it is a pure function of its inputs and the catalog, and the same inputs give the
same dictionary, byte for byte, in `JSON.stringify` (`test_outpost_generator.gd`). An index that
is not a field gives `{}`.

```
{"seed": int, "index": int, "band": "even", "cc": int, "design": "fort", "variant": 1, "court": [x, y, width, height],
 "defender": {"buildings": [{"id", "type", "level", "cell": [x, y]}...], "resources": {res: n}},
 "loot": {res: n}, "deposits": [id...], "hazards": [id...],
 "rings": [{"rect": [x, y, width, height], "gaps": [[x, y]...], "mouth": [x, y]}...], "dropped": n}
```

`defender` is the battle setup's (`battle.md`, **The setup and the commands**), with ids 1..n in
placement order; `OutpostGenerator.battle_setup(field, army, unit_levels, abilities = {},
ability_levels = {})` builds the whole setup with no commands, the abilities the attacker brings
(ability: count, the stock) and their levels in `attacker` (none when left out). `design` is the
design built (**The designs**): `fort`, `keep`, `horseshoe`, `twin`, `citadel`, `pinwheel`,
`bastions`, `courtyard`, or the fallbacks `compact` and `ring`; `variant` its variant (1 to 4; 1
for the ring); `court` the court's inside (the horseshoe's, the courtyard's, the twin's corridor),
`[]` for none. `rings` are the closed wall loops, inner first: the core room when its four sides
stand, then each hull (the twin's A, then B; the bastions' body, then each pod), each with the
middle cell of every gap, and the horseshoe's hull with the middle cell of its `mouth`; the walls
inside a hull that are not the core room's are not listed, so a citadel lists two rings, its core
room and its hull, and not its inner ring (wall lines that share the hull's sides in three of its
variants), and the bastions list the body and every pod (a pod has no gaps). With the `ring` fallback there is one ring, round the Command Center and the
storages, open where the walls ran out. `dropped` counts the buildings no room was left for (0 on
the shipped data at every level, which `test_shipped_data_lays_out_every_field` checks, and on
every field of sector seeds 1 to 200 at every level, measured when the designs were built).

### The plan

- **Band**: `Sector.band_of(catalog, sector_seed, epoch, index)`; an index that has none is not a
  field, and the generator gives `{}`.
- **Outpost Command Center**: the player's (`cc`) plus the band's `cc_offset`, clamped to 1..the
  top level (`outpost_cc`).
- **Counts** (`plan`): one Command Center; every other type `density_pct` of its `max_count` at
  that level, rounded half up, never above it, so a type allowed once still appears in easy.
  Walls are counted the same way.
- **Levels** (`outpost_level`): the highest level whose `requires_cc` the outpost's Command Center
  allows, plus the band's `level_offset` (−1 for easy), never below 1.
- **Roles**, from `Catalog.battle_class` and the level's stats, never from type names: the hq; the
  wall; traps; defences; storages (resource class with `storage`); collectors (resource class
  without); other (the army buildings, the lab, the drone bay).

### The designs

An outpost is laid out as one of eight designs, each a grid of rooms inside a walled hull
(`OutpostDesigns`), drawn in a frame with its special side on top and then mirrored and turned a
quarter 0 to 3 times onto the field. A design is a template: a small grid of cells, each a room's
id (the core, the court, or a room), its columns and rows sized to what it holds; the walls stand
on every border between two rooms, one segment per run between the same two rooms on a line, the
core room's, the court's and a key room's essential (the citadel's outer ring is its key room),
the rest optional (the compact's deferred):

- **fort**: a 3×3 grid of rooms, the core room in the middle: two wall lines between every side
  and the Command Center, each breach opening one room.
- **keep**: a 3×3 grid with the core room in the top middle: the thin side one wall line from the
  Command Center (and a skin wall two cells out, when walls are left), two rows of rooms on the
  deep side. The hull is pushed to the thin side's edge of the box, so the belt is deep behind it
  and thin or missing along the thin side: a deliberate exception to the belt all round, the skin
  wall and its trap lane being that side's defence.
- **horseshoe**: a 3×3 grid, the core in the middle, the top middle room a court: no hull wall
  (the mouth), closed walls to its neighbours and the core, nothing built in it but traps. The
  mouth is the cheapest way in and leads nowhere.
- **twin**: two compounds `CHANNEL` (3) cells apart, each split by one wall line into an inner room
  by the channel and an outer one: compound A holds the Command Center in its inner room and half
  the defences, B the storages in its inner room and the other half (its second variant stacks B,
  one room as wide as A, below A). It is drawn only where both compounds fit and B has something
  to hold.
- **citadel**: three rings: a small core room holding the Command Center and the support only (as
  the compact's; its other core defences stand in the inner ring), an inner ring round it against
  the hull's top side, and the outer ring, a yard, round that on the other three sides. Every line
  between them is essential and the hull's gaps keep out of line with the core room, so the Command
  Center is three wall lines in from three sides (two from the top). The variants differ at the
  scale of the whole base, where the rings sit and how the yard lies, and in the inner ring's
  shape, never a plain rectangle: the rings in a corner with the yard deep on two sides, the inner
  ring stepped; the rings along the whole top, the inner ring a T; the yard split in two by a long
  wall down from the rings; a small keep centred on the top, a gate court between it and the yard.
  The middle defences stand in the inner ring and the outer ones in the yard, one in each yard
  first, so each breach opens a closed ring with defences in it. It is drawn only where the walls
  cover its rings and it has a middle and an outer defence at least.
- **pinwheel**: the core room and the rooms round it long spokes turning one way, every spoke's
  line essential and every spoke holding a defence (one placed in each first), and the hull's gaps
  never in line with the core room, so every straight line in from the field's edge to the Command
  Center crosses two wall lines at least: each room an attack opens leads round, not in. It is
  drawn only where the walls cover every spoke and it has a defence or a storage for each.
- **bastions**: a 3×3 body with the core in the middle, and two to four small walled pods (hulls
  of their own, with no gaps) `POD_GAP` (2) cells off its corners or flanks, each holding one of
  the inside defences, the shortest-ranged first, which covers the body's walls from outside. It is
  drawn only where at least two inside defences are left for the pods and one for the body.
- **courtyard**: a 3×3 grid with a closed court inside it, walled all round with no mouth, empty but
  for the larger ground traps; the core room in a corner beside it, so an attack that breaks into
  the court must break out again.
- the fallbacks: **compact**, one hull sized to its contents, the core room (the Command Center and
  the support) and one or two rooms for the rest, split by wall lines the walls are budgeted for and
  laid unless a room would stand empty, when the drawn design's walls are not affordable (the low
  levels); and **ring**, one
  ring round the Command Center and the storages, when the walls are too few for a hull and a line
  (on the shipped data: easy at player Command Center 1 and 2, even at 1).

**Variants.** Every design and the compact have four (`OutpostDesigns.VARIANTS`), drawn from the
field's own `SeededRng` after its turn, mirror and centre (the design's, then the compact's, both
every time). Turn and mirror apply on top, so each design gives 4 × 4 × 2 oriented plans (fewer
where a variant is symmetric), each sized to its roster. Drawn in the canonical frame (`H` the
core room, `C` a court, `=` an open side, `V` a vault, `~` a skin wall, digits rooms; widths only
suggest the sizes):

```
fort (V a walled vault for the storages)
 1 classic             2 cross               3 lopsided            4 a strongroom band
 +---+---+---+         +---+---+---+         +-----+---+-+         +---+---+---+
 | 1 | 2 | 3 |         |   | 2 |   |         |  1  | 2 |3|         | 1 | 2 | 3 |
 +---+---+---+         |   +---+   |         +-----+---+-+         +---+---+---+
 | 4 | H | 5 |         | 1 | H | 3 |         |  4  | H |5|         | 4 | H | 5 |
 +---+---+---+         |   +---+   |         +-----+---+-+         +-----------+
 | 6 | 7 | 8 |         |   | 4 |   |         |  6  | 7 |8|         |     V     |
 +---+---+---+         +---+---+---+         +-----+---+-+         +-----------+
                                                                   | 6 | 7 | 8 |
                                                                   +---+---+---+

keep (the top the thin side, pushed to the box's edge)
 1 core top middle     2 core in a corner    3 one deep row        4 a strongroom wing
   ~~~~~~~               ~~~~~~                ~~~~~~~                   ~~~~~~~
 +---+---+---+         ~+---+-----+---+      ~+---+---+---+~       +---+---+---+---+
 | 1 | H | 2 |         ~| H |  1  |   |      ~| 1 | H | 2 |~       |   | 1 | H | 2 |
 +---+---+---+         ~+---+     |   |       +---+---+---+        |   +---+---+---+
 | 3 | 4 | 5 |          |   1     | 2 |       | 3 | 4 | 5 |        | V | 3 | 4 | 5 |
 +---+---+---+          +---------+   |       +---+---+---+        |   +---+---+---+
 | 6 | 7 | 8 |          |     2       |                            |   | 6 | 7 | 8 |
 +---+---+---+          +-------------+                            +---+---+---+---+

horseshoe (the mouth on the top)
 1 middle court        2 corner court        3 front yard          4 long court
 +---+===+---+         +===+---+---+         +===========+         +---+===+---+
 | 1 | C | 2 |         | C | 1 | 2 |         |     C     |         | 1 | C | 2 |
 +---+---+---+         +---+---+---+         +---+---+---+         +---+   +---+
 | 3 | H | 4 |         | 3 | H | 4 |         | 1 | H | 2 |         | 3 | C | 4 |
 +---+---+---+         +---+---+---+         +---+---+---+         +---+---+---+
 | 5 | 6 | 7 |         | 5 | 6 | 7 |         | 3 | 4 | 5 |         | 5 | H | 6 |
 +---+---+---+         +---+---+---+         +---+---+---+         +---+---+---+
                                                                   | 7 | 8 | 9 |
                                                                   +---+---+---+
twin (A left, B right, the channel between)
 1 two compounds       2 B stacked below A   3 B half down         4 a corridor court
 +-+--+   +--+-+       +-+--+                +-+--+                +-+--+---+--+-+
 |1|H |   |S |2|       |1|H |                |1|H |   +--+-+       |1|H | C |S |2|
 +-+--+   +--+-+       +-+--+                +-+--+   |S |2|       +-+--+---+--+-+
                                                      +--+-+
                        +----+
                        | S  |
                        +----+
citadel (the core room H small, the inner ring 2, the yard 1 and 3; the hull's top side is the inner ring's)
 1 rings in a corner   2 rings along the top 3 two yards           4 a keep, a gate court
 +-+---------+------+  +----------------+    +-----+-------+---+   +-----+-------+-----+
 | |    2    |      |  |       2        |    |     |   2   |   |   |     |   2   |     |
 | | +---+   |      |  +---+ +---+ +----+    |     | +---+ |   |   |     | +---+ |     |
 |1| | H |   |      |  |   | | H | |    |    |  1  | | H | | 3 |   |  1  | | H | |  1  |
 | | +---+ +-+   1  |  | 1 | +---+ |  1 |    |     | +---+ |   |   |     +-+---+-+     |
 | |   2   |        |  |   |   2   |    |    |     |   2   |   |   |       | C |       |
 | +-------+        |  |   +-------+    |    |     +---+---+   |   |       +---+       |
 |                  |  |       1        |    |         |       |   |          1        |
 |                  |  +----------------+    |    1    |   3   |   +-------------------+
 +------------------+                        +---------+-------+

pinwheel (every spoke's line standing, no gap in line with the core)
 1 four spokes         2 three spokes        3 hooked spokes       4 core off centre
 +-----+---+           +-----+---+           +-------+---+         +-------+---+
 |  1  |   |           |  1  |   |           |   1   |   |         |   1   | 2 |
 +---+-+-+ |           +---+-+-+ |           +---+---+   |         +---+---+-+ |
 |   | H |2|           |   | H |2|           |   | H   2 |         |   | H |3| |
 | 4 +---+-+           | 3 +---+ |           |   +---+-+ |         | 4 +---+ | |
 |   |  3  |           |   |   2 |           | 4   | 3 | |         |   |  3  | |
 +---+-----+           +---+-----+           |   +-+   +-+         |   +-----+-+
                                             |   |   3   |         |   |   5   |
                                             +---+-------+         +---+-------+

bastions (P a pod, walled, no gaps)
 1 four corners        2 two flanks          3 two diagonals       4 three, a skin
 P  +---+---+---+  P      +---+---+---+       P  +---+---+---+       P  +---+---+---+  P
    |     1     |         |     1     |          |     1     |          |     1     |
    +---+---+---+       P +---+---+---+ P        +---+---+---+          +---+---+---+
    | 2 | H | 3 |         | 2 | H | 3 |          | 2 | H | 3 |          | 2 | H | 3 |
    +---+---+---+         +---+---+---+          +---+---+---+          +---+---+---+
    |     4     |         |     4     |          |     4     |          |     4     |
 P  +---+---+---+  P      +---+---+---+          +---+---+---+  P    P  +---+---+---+
                                                                          ~~~~~~~

courtyard (the court closed, no mouth)
 1 middle court        2 long court          3 three rooms round   4 small court
 +---+---+---+         +---+---+---+---+     +---+-------+         +---+--+---+
 | H | 1 | 2 |         | H | 1 | 2 | 3 |     | H |   1   |         | H |1 | 2 |
 +---+---+---+         +---+---+---+---+     +---+---+   |         +---+--+---+
 | 3 | C | 4 |         | 4 |   C   | 5 |     |   | C |   |         | 3 |C | 4 |
 +---+---+---+         +---+---+---+---+     | 3 +---+---+         +---+--+---+
 | 5 | 6 | 7 |         | 6 | 7 | 8 | 9 |     |   |   2   |         | 5 |6 | 7 |
 +---+---+---+         +---+---+---+---+     +---+-------+         +---+--+---+

compact (the low levels)
 1 core on top         2 core in a corner    3 core across the top 4 corner, two rooms
 +-------+             +---+-----+           +---------+           +---+-----+
 |   H   |             | H |     |           |    H    |           | H |  1  |
 +-------+             +---+  1  |           +----+----+           +---+-----+
 |   1   |             |   1     |           | 1  | 2  |           |    2    |
 +-------+             +---------+           +----+----+           +---------+
```

Each band of a scan has a **design deck** (`OutpostGenerator.design_deck`): each design of its
`designs` as many times as its weight, in `Catalog.OUTPOST_DESIGNS` order, shuffled with a
`SeededRng` seeded with `Sector.mix(Sector.field_seed_of(seed, epoch, band_index), DECK_SALT)`,
the band's index in place of a field's. The cards whose design does not fit are taken out: a
design fits when one of its variants, with as many defences forward as the plan may move
(`EXTRA_FORWARD_PCT`), has the room and its walls are covered, judged on the roster in catalog
order, so every field of a band at a level judges alike. Where fewer than `MIN_FITTING` (3)
designs are left, a compact card joins them, so the low levels vary. A field takes the card of
its place in its band (fields are numbered in band order) modulo what is left. The
deck depends on the sector's seed and the epoch alone, so a field laid out alone is the field laid
out among the others in any order, and the fields of one band in a scan are different designs
while the deck has enough of them.

**Designs by level.** On the shipped data (easy and even weighing the eight designs alike, hard
the citadel at half the others), the share of fields of each design by the player's Command
Center, measured over sector seeds 1 to 200 (the fallbacks where the walls are few; the twin does
not fit hard from 6):

| Player CC | easy | even | hard |
|---|---|---|---|
| 1 | ring | ring | compact |
| 2 | ring | compact | compact |
| 3 | compact | compact | compact |
| 4 | twin 63%, compact 36% | compact | fort 19%, keep 19%, horseshoe 18%, twin 19%, courtyard 22% |
| 5 | keep 32%, horseshoe 33%, twin 33% | keep 26%, horseshoe 23%, twin 23%, courtyard 25% | fort, keep, horseshoe, twin, pinwheel, bastions, courtyard (11 to 16%) |
| 6 | fort, keep, horseshoe, twin, pinwheel, courtyard (14 to 18%) | the same six (13 to 19%) | fort, keep, horseshoe, pinwheel, bastions, courtyard (13 to 17%), citadel 7% |
| 7 | all eight (10 to 15%) | those six and bastions (10 to 17%) | as at 6 |
| 8 to 10 | as at 7 | all eight (8 to 15%) | as at 6 |

The compact's variants appear as its walls allow: below Command Center 5, 65% of fields are the
compact's first variant or the ring (every easy and even field at 1 to 3, whose 50 to 60 walls
afford only the narrowest hull), the rest the compact's second and fourth on hard at 2 and 3, all
four on easy at 4 and three on even.

### The layout, step by step

Every footprint stays inside the **margin box**, the field less `margin` cells on every side, so
a deploy zone exists all round.

1. **Deposits** are the band's `deposits` storages, taken from the storages (the type with the
   most copies left each time, its last copy), so every count stays within `max_count`.
2. **The shuffles** of the storages, the other buildings, the defences and the collectors
   (Fisher-Yates); **hazards** are then the first `hazards` × deposits defences of the shuffled list.
3. **Inside or forward**: the other defences, the support first (a defence that targets nothing,
   the Shield Generator), then by `range_cells`, longest first (ties in their shuffled order). The
   band's `forward_pct` of them, rounded half up, come off the end, the shortest-ranged, to stand
   forward of the walls. The rest have a **depth**: 0, the core room, for the support and the two
   longest-ranged that are not air-only; then 1 (the middle) for the first half of the rest and 2
   (by the hull) for the other half.
4. **The design**: the field's card of its band's deck, less the designs that do not fit; then the draws of its turn (0 to 3), its
   mirror (0 or 1), the centre's jitter on x and y (`jitter`), the design's variant and the
   compact's (each 1 to 4).
5. **The plan**: what the design must hold inside its walls (the Command Center, the core
   defences, the storages and the inside defences, defences with `spacing`, all times
   `slack_pct`), leaving the box the room the belt needs. The core room is the Command Center
   beside the largest core defence, or the room its contents need. The first plan whose walls (each
   hull less its gaps and the mouth, plus the core room's and the design's other essential lines)
   the outpost's walls cover is built: the drawn design's drawn variant with every inside defence,
   then with one fewer at a time (the shortest-ranged moved forward), at most `EXTRA_FORWARD_PCT`
   (15) percent of all the outpost's defences beyond the band's share; then the first of its
   variants that fitted the deck the same way; then the compact one's variants the same way, from
   its drawn one round (the design's drawn variant when the deck's card was a compact); then the
   compact one's first,
   sized with one storage fewer at a time (the last of their order, which still try the rooms),
   then one defence fewer, as far; then that with as many defences moved as it takes; with none,
   the ring fallback. Each plan the walls cover is laid out whole (steps 6 to 9) and kept only if
   it holds: every closed room holds a building, no storage stands outside the walls (but where the
   compact sheds them), no more defences stand forward than the band's share and
   `EXTRA_FORWARD_PCT` of all of them beyond it (but in the last resort), and every forward defence
   and belt building finds room outside every hull, pod and court. Else the field is laid out
   afresh from the same draws with the next plan, so a design whose rooms or box cannot hold its
   roster does not stand for it.
   The walls are the band's `wall_pct` of the wall's `max_count` at the level, the other types'
   counts its `density_pct`; a band whose outposts push defences forward for want of walls takes
   more walls (`wall_pct`), not a larger forward share.
6. **The walls**: each hull clockwise from a drawn cell, with the band's `wall_gaps` runs of
   `wall_gap_cells` open, evenly spaced, each slid along to the first place clear of a corner, an
   inner wall line, the core room and the mouth; every gap and mouth cell reserved (only a trap may
   take it). Then the essential lines and the extras (the keep's skin), each whole or not at all
   while the walls last. The optional lines (the rest of the grid, and the compact's line, which
   the plan budgets for) wait, their cells kept free (`LINE`), until the rooms are filled (step 7):
   then each is laid in the design's order, whole, while the walls last, and only when every closed
   room it leaves inside the hulls holds a building, the court apart, so no room stands
   empty and the rooms are as many as their contents. The walls left are not placed. The rings
   (the core room when its four sides stand, then each hull) are recorded once every line stands.
   The core room and the inner lines have no gaps: the band's gaps are the only openings, and the
   horseshoe's mouth leads only into its closed court.
7. **Inside**: the Command Center at its place in the core room; the core defences at slots spread
   round the core room (the compact's and the citadel's core holds only the support; their other
   core defences go with the middle ones);
   the air-only defences at slots spread round the whole hull (a twin's dealt to its two compounds
   in turn); one inside defence in each of the bastions' pods, the shortest-ranged first; the middle
   defences at slots spread on their track; the storages round the core (the
   twin's in B's inner room, the compact's in its room below), packed tight; then the outer
   defences at slots spread on theirs, so a storage never gives way to an outer defence; none of
   these three takes a slot in the core room, where a core in a corner of its hull has the middle
   track run through it. Each at the first spiral cell from its slot inside its hull, clear of the
   court. A defence keeps `spacing` cells from every other defence, never sharing an edge or a
   corner with one (storages and the Command Center pack against it); one with no room so goes
   forward. A storage with no room in any hull goes to the belt.
8. **Forward**: the forward defences at slots spread along the track two cells outside the walls,
   `spacing` from every other defence there or, failing that, anywhere in the box; packed only in a
   box with no room left for the spacing (none on the shipped data), never inside a hull, a pod or a
   court. The hazards beside their deposits are placed the same way.
9. **The belt**: the army and other buildings and the collectors mixed evenly, the deposits put at
   drawn places among them, each with its own slot round the walls: spread evenly from a drawn
   start, each moved along by a drawn third of the pitch at most and out to a drawn 2 to 4 cells,
   so they stagger rather than line up. The deposits go first, each with its hazards on the nearest
   free spiral cells, then the rest, largest first, each from its slot with `spacing` within
   `PLACE_REACH` (6) rings of it, then without spacing anywhere in the box outside every hull, pod
   and court (the twin's corridor); a belt building with no room there fails the plan (step 5).
10. **Traps**, where the attack walks (below).

**Traps.** A search like the sim's ground path search (**Pathing** in `battle.md`: an orthogonal
step 10, a diagonal 14 with no corner cut, a wall cell `wall_cost_units` / 100 more, buildings
closed) runs back from the free cells beside every building inside the walls, a bucket queue over
the field. From a start every second cell round the margin box's outer ring, a walk down its costs
(the lowest neighbour each step, ties to the lowest cell; the cost falls each step, so every walk
ends) adds one to the **heat** of each cell it crosses: the cells many attacks would cross on their
way in. The candidates are the free cells inside the walls or at most `TRAP_REACH` (3) cells
outside them with heat, hottest first, ties to the lowest cell. Then:

- one 1×1 ground trap on the middle cell of each gap, the throwers (`throw_cells`) first; never an
  air trap; but where the outpost has no larger ground trap for its court, the court takes a 1×1
  one after the first gap's, before the other gaps, so a court is trapped wherever the outpost has
  two ground traps (with one, it goes on the first gap);
- the larger ground traps in the court (the horseshoe's, the courtyard's), from its middle out, else on the hottest cells
  inside the walls;
- the 1×1 throwers just outside the walls, on the breach approach;
- the other ground traps on the hottest cells left, each at least `TRAP_APART` (2) cells from
  another trap;
- the air traps (targets `air`) beside the defences farthest from the walls' middle (air units
  fly straight in from the edge), one beside each in turn, on its outer side.

A trap with no such cell takes a drawn free cell inside the walls, then anywhere.

**The spiral** visits the square rings round its anchor outwards, each ring in the field's drawn
rotation (0–3 quarter turns) and mirror, so it visits every cell of its area once and every
search ends. **The fallback**: a building with no room in its zone is searched for over the whole
margin box with no spacing, from the same anchor; one that still finds none is dropped. A zone
that had no room for a size is remembered as full for that size and larger (the field only
fills), so a crowded field does not search it again.

### The loot profile

Per resource, the **target** is the band's `loot_pct` of the snapshot's capacity, when a placed
building other than a wall or a trap (which hold no loot share in the battle) stores or produces
it and `rules.battle.loot_pct` is not 0;
otherwise 0 (antimatter, for one, while the player stores none). The outpost's `resources` are
`ceil(target × 100 / loot_pct)`, so `floor(stored × loot_pct / 100)`, what the battle spreads over
the buildings that hold it (`battle.md`, **Destruction, stars and loot**), is the target exactly:
a raid that destroys every holder takes it. A deposit is a storage, so it takes its share by the
same rule.

`OutpostGenerator.summary(catalog, sector, index)` gives `{index, band, cc, loot, seed}` from
the plan alone, without laying the field out: the loot counts a type as held when its planned
count is above 0, walls and traps left out as in the field.

### Cost

Laying out a field takes 1 to 30 ms headless on the development Mac on the shipped data, the
hard fields at the top levels the most; the five to seven fields of a Command Center 10 scan take
about 60 to 100 ms (`tools/gen_outposts.gd` prints the times; measured 2026-12-23 with the designs,
the machine shared with other runs). The trap search is about 5 ms of a field. Nothing lays a field out per frame: the map
reads the summaries, and a field is laid out when it is opened, fought or checked.

## Tools

`tools/gen_outposts.gd` writes a sector's fields as JSON and can print each as a map
(`testing-tools.md`).
