# Data format

The JSON under `data/` and the save file. `Catalog` (`core-economy.md`) loads and validates the
game data; the server will load the same files. Change numbers here, not in code. The tests
load their own copy of the same shape from `test/support/fixtures/`, never `data/`.

Godot parses every JSON number as a float; `Catalog` converts whole numbers to `int` on load.
A non-whole number stays a float and fails validation wherever an int is required.

## `data/rules.json`

```json
{
  "resources": [
    { "id": "metal", "name": "Metal", "color": "7fb2ee" },
    { "id": "crystal", "name": "Crystal", "color": "d05cff" },
    { "id": "antimatter", "name": "Antimatter", "color": "6b5bff" }
  ],
  "categories": [
    { "id": "resources", "name": "Resources" },
    { "id": "army", "name": "Army" },
    { "id": "defense", "name": "Defense" },
    { "id": "traps", "name": "Traps" }
  ],
  "grid": { "width": 48, "height": 48 },
  "army": { "housing": "hangar", "research": "research_lab", "foundry": "nanite_foundry" },
  "battle": {
    "seconds": 180,
    "loot_pct": { "metal": 20, "crystal": 20, "antimatter": 5 },
    "wall": "barrier_wall",
    "trap_category": "traps",
    "wall_cost_units": 8000,
    "search_cells": 300,
    "garrison": { "building": "alliance_beacon", "trigger_cells": 12, "interval_ms": 300, "splash_pct": 25,
                  "think_ms": 2000, "search_cells": 200 }
  },
  "expedition": {
    "scan_seconds": 10800, "margin": 4, "jitter": 2, "spacing": 1, "wall_gap_cells": 2, "slack_pct": 115,
    "fields_min": 5, "fields_max": 7,
    "bands": [
      { "id": "easy", "fields_min": 1, "fields_max": 3, "cc_offset": -1, "level_offset": -1, "density_pct": 60,
        "loot_pct": 15, "wall_gaps": 2, "deposits": 2, "hazards": 0 },
      { "id": "even", "...": "..." },
      { "id": "hard", "...": "..." }
    ]
  },
  "premium": { "currency": "antimatter_shards", "skip_minutes_per_shard": 10 },
  "menu_order": ["drone_bay", "metal_extractor", "crystal_harvester", "antimatter_siphon",
                 "metal_silo", "crystal_silo", "antimatter_vault", "hangar", "cadet_academy",
                 "...", "mega_mine", "barrier_wall"],
  "start": {
    "resources": { "metal": 750, "crystal": 750, "antimatter": 0 },
    "buildings": [
      { "type": "command_center", "cell": [22, 22], "level": 1 },
      { "type": "drone_bay", "cell": [28, 23], "level": 1 }
    ]
  }
}
```

`menu_order` is abbreviated here; the file lists every type but the Command Center.

| Field | What |
| --- | --- |
| `resources` | The resources, in the order production is paid out and the HUD shows them. Each is `{ "id", "name", "color" }`: the id that costs, rates and saves use; the display name (defaults to the id); and the HUD color as a hex string without `#` (optional; the HUD falls back to its text color). Must not be empty. |
| `categories` | The build-menu categories in tab order, each `{ "id", "name" }` (the name defaults to the id). Every type but the Command Center belongs to one. `core`, the Command Center's category, is never listed. |
| `grid` | `width` and `height` in cells, both positive. |
| `army` | `housing`: the building type whose `capacity` houses the army; `research`: the building type that researches unit and ability levels; `foundry`: the building type that makes the abilities, whose `capacity` caps their stock. Each names a type in `buildings.json`; `housing` and `research` are required once `units.json` lists a unit, `foundry` once `abilities.json` lists an ability. |
| `battle` | Optional; the battle sim's rules (`battle.md`). `seconds`: the battle's length, at least 1. `loot_pct`: `{resource: percent}`, 0–100, of the defender's stored amount a raid can take (a resource left out gives none). `wall`: the wall type, the `wall` class. `trap_category`: the category whose types are traps, the `trap` class. `wall_cost_units`: the extra path cost, in field units, of walking into a wall cell, which decides when a ground unit breaks through a wall rather than walk round it; at most 100,000 (`Catalog.MAX_WALL_COST_UNITS`, the outposts' trap search keeping a bucket per hundred). `search_cells`: the cells the ground units' path searches may settle in a tick between them, at least 1; a search it cuts short goes on next tick (`battle.md`, **Pathing**). `garrison`: the units that defend a base (below). Without the section the catalog has no battle rules and a battle refuses to set up. |
| `expedition` | Optional; the sector and the outpost generator (`expeditions.md`). `scan_seconds` (whole): the cooldown from one scan to the next. `margin` (at least 1, and less than half the grid): the free cells between every outpost footprint and the field's edge. `jitter`: how far the outpost's center may move on each axis. `spacing`: the free cells kept between footprints outside the compound. `wall_gap_cells` (at least 1): one gap's width in a wall ring. `slack_pct` (at least 100): the compound's and the middle band's area as a percent of what their buildings take. `fields_min` (whole, at least 1) to `fields_max` (whole, at least `fields_min`): an epoch's field count, drawn per epoch from the sector's seed and dealt among the bands (`expeditions.md`). `bands`, in field order, each `{ "id", "fields_min", "fields_max", "cc_offset", "level_offset", "density_pct", "loot_pct", "wall_gaps", "deposits", "hazards", "wall_pct", "forward_pct", "designs" }`: from `fields_min` (whole, 0 or more) to `fields_max` (whole, at least 1 and at least `fields_min`) of an epoch's fields are in the band; the bands' minima must add up to no more than the epoch's `fields_min` and their maxima to at least its `fields_max` (a lone `fields` is refused); the outpost's Command Center is the player's plus `cc_offset` (any whole number, clamped to the levels); its levels are the highest its Command Center allows plus `level_offset` (0 or less); `density_pct` of each type's `max_count`, rounded half up; `loot_pct` of the player's storage capacity as the loot target; `wall_gaps` openings in the outpost's hull (its outer wall; the rooms inside are closed); `deposits` storages outside the walls, with `hazards` defenses each; `wall_pct` (a whole percent, 0-100) of the wall's `max_count`, rounded half up, the outpost's walls (`density_pct` sets every other type); `forward_pct` (a whole percent, 0-100) of the defenses meant for inside the walls set forward of them instead, the shortest-ranged first; `designs`, an object weighing the outpost designs (`fort`, `keep`, `horseshoe`, `twin`, `citadel`, `pinwheel`, `bastions`, `courtyard`; `Catalog.OUTPOST_DESIGNS`) with whole numbers up to 100 (`Catalog.MAX_DESIGN_WEIGHT`), a design left out weighing 0 and one at least above 0, from which each field's design is drawn. The shipped bands are easy (Command Center −1, levels −1, 60%, 15% loot, two gaps, two deposits, no hazards), even (+0, 55%, 25%, one gap, one deposit, one hazard) and hard (+1, 70%, 40%, closed, one deposit, two hazards), one to three fields each, of five to seven a scan; their `wall_pct` is 100, 80 and 100, their `forward_pct` 50, 34 and 15, easy and even weigh the eight designs alike, hard the citadel at half the others. Without the section the catalog has no fields. A block with any error is reported and not kept. |
| `premium` | Reserved, and read by no code: the premium currency's id and how many minutes of a timer one unit of it would skip. The retune's timers were chosen with that price in mind (the longest, the Command Center's 66 hours to level 10, is 396 at 10 minutes a unit); nothing is sold until PvP exists (`docs/vision.md` §5). |
| `menu_order` | The build menu's types in order: every type except `command_center`, exactly once. Within a category, this is the order the HUD lists them. |
| `start.resources` | Starting amounts; each is capped at the starting base's capacity. A resource left out starts at 0. |
| `start.buildings` | Placed finished at `level` (default 1, and one of the type's levels) when a new base is created. `cell` is the footprint's top-left. An entry of an unknown type is a load error; one that does not fit the grid is skipped. |

**`battle.garrison`**, optional (`Catalog.garrison`, `{}` for none): the units others gave a defender (`core-economy.md`,
**Reinforcements**) as defenders in a battle (`battle.md`, **The garrison**).

| Field | What |
| --- | --- |
| `building` | The type they are in and come out of. A test holds it to `online.json`'s `alliance.building`, which the sim does not read. |
| `trigger_cells` | How near its center an attacking unit brings them out, 1 to 1,000. |
| `interval_ms` | The time between two of them coming out, 50 to 600,000. |
| `splash_pct` | The percent of its damage a splash does to the units beside its target when units fight units, 0 to 100. The units' damage is set against buildings, and units stand close together, so in full a few Hover Tanks would clear a whole army. |
| `think_ms` | How long a defender keeps its way before it looks for a target again, 50 to 600,000. |
| `search_cells` | The cells their path search may settle in a tick, 1 to 100,000. |

## `data/buildings.json`

An object keyed by building type. Each type:

```json
"flak_mine": {
  "name": "Flak Mine",
  "size": 1,
  "category": "traps",
  "hidden": true,
  "targets": "air",
  "max_count": [0, 0, 0, 2, 4],
  "levels": [
    { "cost": { "metal": 4000 }, "build_seconds": 3600, "requires_cc": 4, "damage": 100,
      "range_cells": 3 },
    { "cost": { "metal": 10000 }, "build_seconds": 7200, "requires_cc": 4, "damage": 130,
      "range_cells": 3 },
    { "cost": { "metal": 14000, "antimatter": 11 }, "build_seconds": 12000, "requires_cc": 5,
      "damage": 160, "range_cells": 3 }
  ]
}
```

| Field | What |
| --- | --- |
| `name` | Display name. Defaults to the type key. |
| `size` | Footprint side in cells, 1 to 8. Buildings are square. |
| `category` | Required. One of `rules.categories`; `core` for `command_center`, and only for it. |
| `hidden` | Optional, default `false`. Hidden from an attacker until it triggers: the traps and the Cloaked Sentry. In battle, a hidden defense is not targeted until a unit comes within its range (`battle.md`). |
| `targets` | Optional: `"ground"`, `"air"` or `"both"`, on the defenses and traps that attack: which unit class they hit. |
| `max_count` | How many a base may own at each Command Center level: exactly one whole, non-negative entry per Command Center level (entry 0 is level 1). It is 0 below the type's unlock level (level 1's `requires_cc`) and above 0 at it. |
| `levels` | One entry per level, level 1 first. Must not be empty; its length is the type's max level. |

Per level:

| Field | Used by | What |
| --- | --- | --- |
| `cost` | core | `{resource: int}` paid when construction or the upgrade to this level starts. `{}` is free. |
| `build_seconds` | core | Required, a whole non-negative number. `0` completes at once and needs no builder. |
| `requires_cc` | core | The Command Center level needed to start this level, 1 to the Command Center's level count. Default 1. Level 1's is the type's unlock level. |
| `produces` | core | `{resource: int}` per hour while the building is at this level and idle. |
| `storage` | core | `{resource: int}` added to the base's capacity while the building is at this level, busy or not. |
| `builders` | core | Builders (drones) this level supplies. |
| `capacity` | core | The army's housing on the Hangar (`rules.army.housing`), the ability stock's cap on the Nanite Foundry (`rules.army.foundry`), and, on the Alliance Beacon, the room for the units other members give (`online-rules.md`, **Donations**); the HUD shows it as "Capacity". Unrelated to `BaseState.capacity(res)`, which is storage. Reserved for the army. |
| `hp` | HUD, battle | Shown as "Hull". The building's hull in battle; every type but the traps has it at every level. |
| `damage`, `range_cells` | HUD, battle | Shown as "Damage N   Range N", each part when the level has it. `range_cells` is the reach in cells from the building's center, a trap's trigger and blast radius, or the Shield Generator's bubble radius. |
| `fire_ms` | HUD, battle | Milliseconds between shots, shown as "Fires every N s". |
| `splash_units`, `shell_ms` | battle | The Plasma Mortar's and the Orbital Cannon's shell: it lands `shell_ms` after the shot at the point aimed at and hits every unit of its class within `splash_units`. |
| `shield_hp`, `shield_regen`, `shield_delay_ms` | battle | The Shield Generator's pool, which absorbs damage to the buildings in its bubble; it recharges `shield_regen` a second once `shield_delay_ms` have passed without damage. |
| `hold_ms` | battle | The Gravity Well: every `fire_ms` it holds every air unit in range this long. |
| `stun_ms` | battle | The EMP Tower: the ground unit it hits is stunned this long. |
| `throw_cells` | battle | The Gravity Trap: how far it throws the ground units in range. |

`builders`, `capacity`, `hp`, `damage`, `range_cells`, `fire_ms` and the battle fields above are
whole and non-negative when present.

**Lowering a cap** (`storage`, the `capacity` of the housing or the Foundry, `max_count`) leaves what
is over it in a base's save, which still loads and plays, but an online server refuses such a base's
upload (`BaseSnapshot.check_save`, `online-rules.md`). So it needs a migration of the stored bases or
a grace rule there.

**Battle classes** (`Catalog.battle_class`), what a unit's `prefers` picks among, decided in this
order: `hq` the Command Center; `wall` the type `rules.battle.wall` names; `trap` a type in
`rules.battle.trap_category`; `defense` a type with `targets`, or whose level 1 has
`range_cells` (so the Shield Generator is one); `resource` a type with `produces` or `storage`
at some level (the collectors and storages, not the Drone Bay); `other` the rest (the army
buildings and the Drone Bay). A unit preferring `any` picks among every class but walls and
traps; a trap is never a target and never counts for destruction.

The type `command_center` must exist: its level is `cc_level()`. One type's `size` applies to
every level; a building cannot change footprint when it upgrades.

## `data/units.json`

An object keyed by unit type; its order is the training menu's order. Each type:

```json
"breacher": {
  "name": "Breacher",
  "producer": "cadet_academy",
  "producer_level": 2,
  "class": "ground",
  "crew": "human",
  "housing": 2,
  "train_seconds": 60,
  "speed": 2200,
  "prefers": "wall",
  "targets": "ground",
  "splash_units": 1500,
  "damage_pct": { "wall": 1000 },
  "self_destruct": true,
  "levels": [
    { "train_cost": { "crystal": 36 }, "hp": 34, "damage": 26, "fire_ms": 1000, "range_units": 500 },
    { "train_cost": { "crystal": 49 }, "research_cost": { "crystal": 2800 }, "research_seconds": 1800,
      "requires_lab": 2, "hp": 38, "damage": 29, "fire_ms": 1000, "range_units": 500 }
  ]
}
```

| Field | Used by | What |
| --- | --- | --- |
| `name` | HUD | Display name. Defaults to the type key. |
| `producer` | core | Required. The building type that trains it. |
| `producer_level` | core | The level a producer building needs to train it, 1 to the producer's level count. Default 1. |
| `class` | battle | Required. `ground` or `air`: walls stop ground units, and a defense's `targets` says which it can hit. |
| `crew` | models | Required. `human` (a colonist on foot), `piloted` (a machine with a colonist at the controls) or `autonomous` (a robot or drone). Display and models only. |
| `housing` | core | Required, at least 1. Housing units one takes in the Hangars. |
| `train_seconds` | core | Required, at least 1. Seconds one takes to train, at every level. |
| `speed` | battle | Field units per second (1000 = one cell). |
| `prefers` | battle | The building class it picks first: `any`, `defense`, `resource`, `wall` or `hq`. |
| `targets` | battle | What it hits when units fight units: `ground` or `both`. Default `both`. Every unit hits buildings. |
| `splash_units` | battle | Splash radius in field units; 0 or absent hits one target. |
| `damage_pct` | battle | Optional `{class: percent}` against one of the target classes; 100 when absent. |
| `self_destruct` | battle | Optional, default `false`: the unit is spent by its first attack. |
| `levels` | core | One entry per level, level 1 first. Must not be empty; its length is the unit's max level. |

Per level:

| Field | Used by | What |
| --- | --- | --- |
| `train_cost` | core | `{resource: int}` paid when one is queued at this level. |
| `research_cost` | core | Levels 2 and up only. `{resource: int}` paid when research to this level starts. |
| `research_seconds` | core | Levels 2 and up only; required there, at least 1. |
| `requires_lab` | core | Levels 2 and up only; required there. The research building's finished level needed to research this level, 1 to its level count. |
| `hp`, `damage`, `fire_ms`, `range_units` | battle | Hull, damage a hit, milliseconds between attacks, and reach in field units (sub-cell, so melee can reach 800). |

The "battle" fields are read by the battle sim (`battle.md`), against the buildings' battle
classes (above). Unknown fields are ignored, as for buildings.

## `data/abilities.json`

An object keyed by ability id; its order is the making menu's order. The abilities are what the
attacker uses in battle besides deploying (`battle.md`, **Abilities**), made in the Nanite
Foundry (`core-economy.md`, **The Foundry**). Each:

```json
"repair_swarm": {
  "name": "Repair Swarm",
  "effect": "swarm",
  "make_seconds": 180,
  "requires_foundry": 1,
  "radius_units": 3500,
  "levels": [
    { "make_cost": { "crystal": 900 }, "heal_per_second": 30, "duration_ms": 6000 },
    { "make_cost": { "crystal": 1400 }, "research_cost": { "crystal": 40000 }, "research_seconds": 7200,
      "requires_lab": 4, "heal_per_second": 40, "duration_ms": 6000 }
  ]
}
```

| Field | Used by | What |
| --- | --- | --- |
| `name` | HUD | Display name. Defaults to the id. |
| `effect` | battle | Required. `swarm`, `emp` or `strike`: the rule the battle sim runs, so the sim never keys on an id. |
| `make_seconds` | core | Required, at least 1. Seconds one takes to make, at every level. |
| `requires_foundry` | core | The Foundry's finished level that unlocks it, 1 to the Foundry's level count. Default 1. |
| `radius_units` | battle | Required, whole. The effect's radius in field units round the cell's center. |
| `levels` | core | One entry per level, level 1 first. Must not be empty. |

Per level:

| Field | Used by | What |
| --- | --- | --- |
| `make_cost` | core | `{resource: int}` paid when one is queued at this level. |
| `heal_per_second`, `duration_ms` | battle | `swarm` only, required there: hull healed a second to each unit in the radius, and for how long. |
| `stun_ms` | battle | `emp` only, required there: how long each defense in the radius is disabled. |
| `damage`, `delay_ms` | battle | `strike` only, required there: the damage to everything in the radius, and the delay from the use to the landing. |
| `research_cost`, `research_seconds`, `requires_lab` | core | Levels 2 and up only, as in `units.json`: the price, the time, and the research building's level needed. |

An ability's level belongs to the whole type, as a unit's does: the stock carries no level, and a
battle uses the attacker's levels when it starts. The ms fields are floored to the battle's 50 ms
ticks.

## `data/online.json`

The numbers of the online rules (`online-rules.md`), which every host of them loads: the game, a
local server and the real one. **Every value here is an untuned placeholder**: each is a product
decision still open, and the file exists so that settling one is a data change.

```json
{
  "matchmaking": { "min_cc": 3, "cc_window": 1, "points_window": 200, "points_step": 100,
                   "targets": 3, "refresh_seconds": 900, "offer_seconds": 3600, "seen_seconds": 120 },
  "attack": { "grace_seconds": 120 },
  "shield": { "stars_seconds": [0, 43200, 50400, 57600], "attack_cost_seconds": 10800,
              "new_player_seconds": 259200 },
  "revenge": { "open_seconds": 259200 },
  "raids": { "per_absence": 3, "wait_seconds": 1800, "spread_seconds": 3600, "housing_pct": [60, 100],
             "kinds": 3 },
  "alliance": { "building": "alliance_beacon", "building_level": 1, "cost": { "metal": 4000, "crystal": 2000 },
                "members": 30, "name_min": 3, "name_max": 20, "name_symbols": "-'.!&", "description_max": 200,
                "refused_words": [], "emblem_shapes": 12, "emblem_colors": 8,
                "requests_player": 5, "requests_alliance": 50 },
  "chat": { "line_max": 160, "lines": 5, "seconds": 15, "symbols": "ıŁłŒœŠšŸŽž…" },
  "donations": { "wait_seconds": 1800, "open_seconds": 28800, "giver_housing": 25 },
  "war": { "sizes": [5, 10, 15, 20, 30], "prep_seconds": 14400, "battle_seconds": 86400, "attacks": 2, "cc_points": 300,
           "reward": { "stars": { "metal": [100, 500, 1300, "..."], "crystal": ["..."], "antimatter": ["..."] },
                       "result_pct": { "won": 100, "drawn": 50, "lost": 25 } } },
  "league": { "start_points": 1000, "win_points": 30, "loss_points": 20, "gap_per_point": 20,
              "max_shift": 20, "stars_pct": [0, 34, 67, 100],
              "tiers": [ { "name": "Drifter", "points": 0, "bonus_pct": 2 },
                         { "name": "Prospector", "points": 1100, "bonus_pct": 3 }, "..." ] }
}
```

| Field | What |
| --- | --- |
| `matchmaking.min_cc` | The Command Center level below which a player neither attacks nor is attacked: 1 to the Command Center's level count. |
| `matchmaking.cc_window` | How many Command Center levels a target may be above or below the attacker. |
| `matchmaking.points_window`, `points_step` | How many league points a target may be above or below the attacker, and by how much the window widens at a time (at least 1) when it holds fewer than `targets`. |
| `matchmaking.targets` | The targets offered at a time, at least 1. |
| `matchmaking.refresh_seconds` | Seconds until a new set of targets is free. |
| `matchmaking.offer_seconds` | How long a set of targets may be scouted and attacked from; more than `refresh_seconds`, so a set still held is good until a new one is free. |
| `matchmaking.seen_seconds` | A player seen less than this long ago cannot be attacked. |
| `attack.grace_seconds` | At least 1. An attack expires at the battle's length (`rules.battle.seconds`) plus this after it begins. |
| `shield.stars_seconds` | The shield a defense earns, by the attacker's stars, 0 to 3: four numbers, none below the one before. |
| `shield.attack_cost_seconds` | What beginning an attack takes off the attacker's own shield. |
| `shield.new_player_seconds` | A new player's shield. |
| `revenge.open_seconds` | How long after an attack on a player they may avenge it; more than the longest shield a defense earns, since a target's shield is waited for. |
| `raids.per_absence` | The most raids by simulated players in one absence of a player's; 0 for none ever. |
| `raids.wait_seconds` | How long after a player was last seen, or after the last raid ended, the next may fall, at the soonest and once no shield stands; at least `matchmaking.seen_seconds`. |
| `raids.spread_seconds` | How much later than that it may fall, drawn. |
| `raids.housing_pct` | The least and the most a raider's army fills of the housing a base of its level has: two whole percents, up to 100. |
| `raids.kinds` | How many types of unit such an army has at most, at least 1. |
| `alliance.building`, `building_level` | What a base needs to found an alliance or join one: a building type and the level it must have reached. Its `capacity` at each level, at least 1, is the housing it has for units other members give. |
| `alliance.cost` | What founding takes, by resource; no more than a Command Center of the level that building asks for stores, so whoever has it can hold the cost. |
| `alliance.members` | The most members, the leader included. |
| `alliance.name_min`, `name_max`, `name_symbols` | A name's length in characters (`name_max` at most 100), and what it may hold beside ASCII letters, digits and spaces. |
| `alliance.description_max` | A description's length in characters. |
| `alliance.refused_words` | Words neither may hold, in lower case. Empty: which ones is open. |
| `alliance.emblem_shapes`, `emblem_colors` | How many shapes and colors an emblem is chosen from; it is kept as two indices from 0. |
| `alliance.requests_player`, `requests_alliance` | The most requests to join a player may have open, and an alliance. |
| `chat.line_max` | The longest line of an alliance's chat, in characters, 400 at most (`Catalog.MAX_CHAT_LINE`), so one message of a server's socket holds it whatever is in it. |
| `chat.lines`, `seconds` | How many lines a player may say in how long. |
| `chat.symbols` | What a line may hold beside ASCII and Latin-1: the other characters the HUD's body font draws. |
| `donations.wait_seconds` | How long after asking for units a player may ask again. |
| `donations.open_seconds` | How long units can be given for a request; at least `wait_seconds`. |
| `donations.giver_housing` | The most housing one member gives for one request; the shipped value is the largest unit's, so every unit can be given. |
| `war.sizes` | How many members a side a war may have, rising, 1 to `alliance.members`. |
| `war.prep_seconds`, `battle_seconds` | How long a war is prepared for, and how long it is fought; the second at least the battle's length plus `attack.grace_seconds`, since an attack begun in the last second outlives the battle by its own length. |
| `war.attacks` | The attacks each member has, each on another base. |
| `war.cc_points` | How many league points a Command Center level weighs in an alliance's strength, by which opponents are chosen. |
| `war.reward.stars` | What a star brings, by resource: an amount for each Command Center level at least, none below the one before. The shipped amounts are about 5% of the most a base of that level stores. |
| `war.reward.result_pct` | The percent of it paid to a side that `won`, `drawn` or `lost`: at most 100, a loss at most a draw and a draw at most a win. |
| `league.start_points` | A new player's points. An attack only moves points between two players, so without a start above 0 there would be none to move. |
| `league.win_points`, `loss_points` | What the attacker gains for a three-star win and loses for a defeat, between players of equal points. |
| `league.gap_per_point`, `max_shift` | Each `gap_per_point` (at least 1) points the defender stands above the attacker adds one to a win and takes one off a loss, up to `max_shift`; below, the reverse. `max_shift` is at most `win_points` and `loss_points`; in the shipped file it is `loss_points` (`test_catalog.gd` holds it to that), so that a defense's gain dies out with the gap (`online-rules.md`, **League points**). |
| `league.stars_pct` | The percent of the win's points and of the win bonus each count of stars earns, 0 to 3: four numbers from 0, none below the one before, at most 100. |
| `league.tiers` | The tiers, lowest first, each `{ "name", "points", "bonus_pct" }`: its name; the points it starts at (rising, the first 0) and the win bonus as a percent of the attacker's own storage capacity. Tiers are numbered from 1; a player reads the name. |

What a raid can take from a player is the sim's own rule, `rules.battle.loot_pct`, so this file
holds no loot share. Every number is whole and at most 1,000,000,000 (`Catalog.MAX_ONLINE_NUMBER`),
so no sum or product of the rules comes near 64 bits. The file is optional to `Catalog.from_json` (a catalog without it has no
online rules, `Catalog.online` empty) and required by `load_default`. A file with any error is
reported and not kept.

### Validation

`Catalog.load_error` collects every problem; the game refuses to start on any:

- A value of the wrong shape, reported rather than read: `rules.resources`,
  `rules.categories`, `rules.menu_order`, `rules.start.buildings`, and a type's `levels` and
  `max_count` must be lists; `rules.start`, `rules.start.resources`, each type, each level,
  each start entry, and each `cost`, `produces` and `storage` must be objects; a start entry's
  `cell` must be `[x, y]`; a starting amount must be whole and non-negative.
- `rules.resources` empty; a `rules.resources` or `rules.categories` entry without an id, or an
  id listed twice; a resource `color` that is not a hex color; `rules.categories` listing
  `core`; `rules.grid` without a positive width and height.
- No `command_center` in `buildings.json`.
- A `menu_order` entry naming an unknown type, `command_center`, or a type twice; a type other
  than `command_center` missing from `menu_order`.
- A `start.buildings` entry naming an unknown type or a level the type does not have.
- Per type: `size` outside 1–8; `category` other than `core` for `command_center`, or not one
  of `rules.categories` for any other type; `hidden` not a bool; `targets` not ground, air or
  both; `levels` empty; `max_count` empty, not one entry per Command Center level, holding a
  negative or non-whole entry, or not 0 below level 1's `requires_cc` and above 0 at it.
- Per level: `build_seconds` missing, negative or not whole; `requires_cc` outside 1 to the
  Command Center's level count; `builders`, `capacity`, `hp`, `damage`, `range_cells`,
  `fire_ms` or a battle field negative or not whole; `shell_ms` above 0 with a `fire_ms` below
  50 (the battle holds a shell until it lands, sized by the fire rate); a `cost`, `produces` or `storage` entry naming an unknown
  resource or holding a non-whole number.
- `rules.battle` not an object; its `seconds` or `search_cells` below 1 or not whole;
  `wall_cost_units` negative, not whole or above 100,000; `wall` naming an unknown type; `trap_category` not one of `rules.categories`;
  `garrison` not an object, its `building` an unknown type, or one of its numbers missing, not whole or outside its bounds;
  `loot_pct` not an object, naming an unknown resource, or holding a percent outside 0–100.
- `units.json` missing or not an object; `rules.army` not an object, naming an unknown type, or
  without `housing` and `research` while there are units.
- Per unit: not an object; `producer` not a building type; `producer_level` outside 1 to the
  producer's level count; `class`, `crew`, `prefers` or `targets` not one of its values; `housing` or
  `train_seconds` below 1 or not whole; `speed` or `splash_units` negative or not whole;
  `self_destruct` not a bool; `damage_pct` not an object of target classes and whole
  percentages; `levels` not a list or empty.
- Per unit level: not an object; `train_cost` or `research_cost` not an object, naming an
  unknown resource or holding a non-whole number; `hp`, `damage`, `fire_ms` or `range_units`
  negative or not whole; level 1 carrying a research field; a later level without a
  `research_seconds` of at least 1 or with `requires_lab` outside 1 to the research building's
  level count.
- `abilities.json` not an object; `rules.army.foundry` naming an unknown type, or missing while
  there are abilities.
- Per ability: not an object; its id also a unit's (they share the research slot and the
  `research` op); `effect` not one of its values; `make_seconds` below 1 or not whole;
  `requires_foundry` outside 1 to the foundry's level count; `radius_units` negative or not
  whole; `levels` not a list or empty.
- Per ability level: not an object; `make_cost` or `research_cost` not an object, naming an
  unknown resource or holding a non-whole number; one of its effect's fields missing, negative
  or not whole; level 1 carrying a research field; a later level without a `research_seconds` of
  at least 1 or with `requires_lab` outside 1 to the research building's level count.
- `online.json` missing or not an object, or, when it is not empty, a section missing or a value
  outside what the table above allows.

`test_catalog.gd` checks that the shipped files load cleanly, that the start layout fits, that
every level's price fits the storage a base can reach when that level unlocks, that no curve
goes down from one level to the next, that every type's final level requires the top Command
Center level, that no count goes down from one Command Center level to the next, and that no
level takes more than three days to build (`testing-tools.md`).

## The shipped data

Three resources: metal, crystal, and antimatter (rare: unlocked at Command Center 4, produced
slowly, spent only on top-tier levels). A 48×48 grid, the Command Center with ten levels, and
32 types in four build-menu categories. The ids are final.

| Category | Type | Name | Size | Unlock (CC) | Levels | `max_count` at CC 1–10 | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- |
| core | `command_center` | Command Center | 4 | 1 | 10 | 1,1,1,1,1,1,1,1,1,1 | stores all three resources |
| resources | `drone_bay` | Drone Bay | 2 | 1 | 3 | 2,3,4,5,5,5,5,5,5,5 | one builder; instant |
| resources | `metal_extractor` | Metal Extractor | 3 | 1 | 10 | 2,3,4,5,6,6,6,7,7,7 | produces metal |
| resources | `crystal_harvester` | Crystal Harvester | 3 | 1 | 10 | 2,3,4,5,6,6,6,7,7,7 | produces crystal |
| resources | `antimatter_siphon` | Antimatter Siphon | 3 | 4 | 8 | 0,0,0,1,2,2,3,3,3,4 | produces antimatter |
| resources | `metal_silo` | Metal Silo | 3 | 1 | 10 | 1,2,3,4,4,4,4,4,4,4 | stores metal |
| resources | `crystal_silo` | Crystal Silo | 3 | 1 | 10 | 1,2,3,4,4,4,4,4,4,4 | stores crystal |
| resources | `antimatter_vault` | Antimatter Vault | 3 | 4 | 8 | 0,0,0,1,2,2,2,2,2,2 | stores antimatter |
| army | `hangar` | Hangar | 5 | 1 | 10 | 1,1,2,2,3,3,4,4,4,4 | capacity 20–70 |
| army | `cadet_academy` | Cadet Academy | 3 | 1 | 10 | 1,2,2,3,4,4,4,4,4,4 | |
| army | `fabricator` | Fabricator | 3 | 2 | 10 | 0,1,2,2,2,2,3,3,3,3 | |
| army | `heavy_fabricator` | Heavy Fabricator | 3 | 4 | 8 | 0,0,0,1,2,2,2,2,2,2 | |
| army | `research_lab` | Research Lab | 3 | 2 | 10 | 0,1,1,1,1,1,1,1,1,1 | |
| army | `nanite_foundry` | Nanite Foundry | 3 | 3 | 8 | 0,0,1,1,1,1,1,1,1,1 | makes the abilities; capacity 2–6 |
| army | `drydock` | Drydock | 4 | 5 | 7 | 0,0,0,0,1,1,1,1,1,1 | |
| army | `alliance_beacon` | Alliance Beacon | 3 | 3 | 7 | 0,0,1,1,1,1,1,1,1,1 | capacity 10–40 |
| defense | `laser_turret` | Laser Turret | 3 | 1 | 10 | 1,2,3,4,5,5,6,6,6,6 | ground, range 7 |
| defense | `missile_battery` | Missile Battery | 3 | 2 | 10 | 0,1,2,3,4,4,5,5,6,6 | both, range 10 |
| defense | `plasma_mortar` | Plasma Mortar | 3 | 3 | 8 | 0,0,1,2,3,3,4,4,4,4 | ground, range 11 |
| defense | `shield_generator` | Shield Generator | 3 | 3 | 8 | 0,0,1,1,2,2,2,2,3,3 | bubble radius 5; no damage |
| defense | `flak_cannon` | Flak Cannon | 3 | 4 | 8 | 0,0,0,1,2,2,3,3,4,4 | air, range 10 |
| defense | `arc_tower` | Arc Tower | 3 | 4 | 8 | 0,0,0,1,2,2,3,3,4,4 | both, range 7 |
| defense | `cloaked_sentry` | Cloaked Sentry | 2 | 4 | 7 | 0,0,0,1,2,2,3,3,4,4 | hidden; both, range 6 |
| defense | `gravity_well` | Gravity Well | 2 | 5 | 6 | 0,0,0,0,1,1,2,2,2,2 | air, range 12; no damage |
| defense | `emp_tower` | EMP Tower | 3 | 5 | 6 | 0,0,0,0,1,1,1,2,2,2 | ground, range 6 |
| defense | `railgun` | Railgun | 3 | 5 | 7 | 0,0,0,0,1,1,2,2,3,3 | both, range 14 |
| defense | `ion_beam` | Ion Beam | 2 | 5 | 6 | 0,0,0,0,1,1,1,2,2,2 | both, range 9 |
| defense | `orbital_cannon` | Orbital Cannon | 4 | 5 | 5 | 0,0,0,0,1,1,1,1,1,1 | both, range 50 |
| defense | `barrier_wall` | Barrier Wall | 1 | 1 | 10 | 25,50,75,100,150,175,200,225,250,250 | instant at every level |
| traps | `proximity_mine` | Proximity Mine | 1 | 2 | 6 | 0,2,4,6,6,6,6,6,6,6 | hidden; ground, blast 2 |
| traps | `grav_trap` | Gravity Trap | 1 | 3 | 5 | 0,0,2,4,6,6,6,6,6,6 | hidden; ground, blast 1; no damage |
| traps | `flak_mine` | Flak Mine | 1 | 4 | 5 | 0,0,0,2,4,4,4,5,5,5 | hidden; air, blast 3 |
| traps | `mega_mine` | Mega Mine | 2 | 5 | 5 | 0,0,0,0,2,2,3,3,4,4 | hidden; ground, blast 3 |

The curve, which `test_catalog.gd` checks for affordability and for never going down:

- **Unlocks.** Levels and counts follow the level map in `docs/plans/upgrade-pass.md` §3; a
  level's tier (`art-style.md`, **Tiers**) is set by its `requires_cc`. Every type's final level
  requires Command Center 10, and no count goes down from one Command Center level to the next.
  The Command Center's level k requires k-1.
- **Costs** were built rising about ×2.5 per level to Command Center 5 and about ×2.2 per level
  beyond it, rounded to two significant figures; the retune (`docs/plans/retune.md`) then
  multiplied every level but the Command Center's own by a factor set by its `requires_cc`: ×1 to
  Command Center 4, ×0.55, ×0.65, ×0.8, ×1.1, ×1.3 and ×1.5 at 5 to 10, rounded to two
  significant figures again (half to even: 1,850 becomes 1,800, 1,950 becomes 2,000), capped at
  95% of the storage reachable at that level (itself rounded to two figures) and never below the
  level before. Collectors and storages cost the other main resource
  (the Extractor and the Siphon crystal, the Harvester and the Vault metal, each silo the other
  silo's resource, the Drone Bay metal); army and defenses cost metal plus about a quarter as
  much crystal; traps and walls cost metal. The Command Center costs 1,500 metal to reach
  level 2, rising to 25,000 metal and 10,000 crystal for level 5, then 60,000/25,000,
  150,000/60,000, 350,000/150,000 + 1,000 antimatter, 800,000/350,000 + 3,000 and
  2,000,000/800,000 + 10,000 (metal/crystal) for levels 6 to 10 (the retune left them).
- **Antimatter, by tier**, as built (the retune's cost factors above then scaled it with the
  rest). It first appears on the levels that require Command Center 5 of army, defense and
  trap types, and on the Siphon's and the Vault's top levels there: 20 to
  300. A type that pays it keeps paying it, at least as much each level. The Siphon and the
  Vault carry it ×2.2 a level, uncapped (up to 2,400 and 3,500 at Command Center 9). Army and
  defense types carry it ×2.2 too, but their Obsidian levels (requiring Command Center 8–9)
  are held to 200–2,000, at least a thousandth of their metal, so the cap flattens the top of
  that band; every Crown level (requiring Command Center 10) pays 2,000 to 19,000, at least a
  two-hundredth of its main price. Traps pay 100–500 on Obsidian and 500–2,000 on Crown
  levels; the Barrier Wall pays metal only.
- **Reachable storage** per main resource at Command Center 1–10 is 2,500, 9,500, 26,000,
  66,000, 120,000, 240,000, 480,000, 960,000, 2,000,000 and 3,840,000 (the Command Center plus
  its silos); antimatter is 500, 2,100, 4,200, 8,400, 16,800, 33,600 and 67,200 at 4–10 (the
  Command Center plus its vaults). Every price fits the storage at its level's `requires_cc`.
- **Build times**: the levels requiring Command Center 1 take 10–20 s; a 3×3 or bigger
  building's highest level requiring Command Center 2, 3, 4, 5, 6, 7, 8, 9 and 10 takes 15 min,
  1 h 30, 3 h, 5 h, 8 h, 14 h, 22 h, 30 h and 40 h, each lower level of the type requiring the
  same Command Center level half the one above it, a 2×2 building or a trap two thirds of that,
  and never less than the type's level before. The Command Center takes 5 min, 1 h, 4 h, 8 h,
  14 h, 20 h, 30 h, 48 h and 66 h to reach levels 2 to 10, the longest timer in the game (no
  level takes more than three days, which `test_catalog.gd` checks); walls and the Drone Bay
  are instant.
- **Production** per hour: Extractor and Harvester 900, 1,000, 1,300, 1,800, 2,600, 3,600, 5,000,
  6,500, 9,000, 14,000 (at a maxed count, 72% of the reachable storage an hour at Command Center 1,
  falling to 6% at 7 and 2.5% at 10); Siphon 20, 40, 70, 105, 160, 240, 360, 540. **Storage**: silos
  1,500, 3,500, 7,000, 14,000, 25,000, 50,000, 100,000, 200,000, 420,000, 800,000 (level 9 is
  420,000 rather than a doubled 400,000 so that the Command Center's level 10 fits at 9); Vault
  100, 300, 800, 1,600, 3,200, 6,400, 12,800, 25,600; Command Center 1,000 to 640,000 of each
  main resource (doubling from level 4) and 200, 500, 1,000, 2,000, 4,000, 8,000, 16,000
  antimatter at levels 4–10. **Capacity**: Hangar 20 to 70, Alliance Beacon 10 to 40, +5 a level
  beyond Command Center 5.
- **Combat fields**: `hp` and `damage` rise with level (beyond Command Center 5
  about ×1.15 and ×1.2 a level); `range_cells` and `fire_ms` are fixed per type and grow with
  tier. Traps have no `hp` or `fire_ms`.
- **Battle specials**: the Plasma Mortar's shell splashes 1,500 units and
  lands after 1,000 ms, the Orbital Cannon's 2,000 after 2,000 ms; the Shield Generator's pool is
  400, 550, 750, 1,000, 1,350, 1,800, 2,400 and 3,200, recharging a tenth of that a second after
  3,000 ms; the Gravity Well holds for 1,500, 1,750, 2,000, 2,250, 2,500 and 3,000 ms, the EMP
  Tower stuns for 500 to 1,000 ms in steps of 100, and the Gravity Trap throws 3, 3, 4, 4 and 5
  cells. A battle lasts 180 s and takes 20% of the defender's metal and crystal and 5% of its
  antimatter; a wall cell costs a ground unit's path 8,000 units, eight cells' walk.

### The units

Eleven unit types: three colonists on foot from the Cadet Academy, six machines a colonist
pilots and two autonomous ones. The ids are provisional.

| Unit | Name | Producer, level (CC) | Class | Crew | Housing | Train (s) | Prefers | Levels | Notes |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| `ranger` | Ranger | Cadet Academy 1 (1) | ground | human | 1 | 30 | any | 8 | rifle, range 3.5 cells |
| `breacher` | Breacher | Cadet Academy 2 (2) | ground | human | 2 | 60 | wall | 8 | ×10 against walls, splash, spent by its attack |
| `jet_trooper` | Jet Trooper | Cadet Academy 4 (4) | air | human | 2 | 90 | any | 7 | jetpack |
| `brawler` | Brawler | Fabricator 1 (2) | ground | autonomous | 2 | 48 | any | 8 | melee robot |
| `dune_runner` | Dune Runner | Fabricator 3 (3) | ground | piloted | 2 | 48 | resource | 7 | fast buggy, ×2 against resource buildings |
| `skimmer` | Skimmer | Fabricator 6 (6) | air | autonomous | 2 | 72 | defense | 5 | hover drone |
| `siege_walker` | Siege Walker | Heavy Fabricator 1 (4) | ground | piloted | 6 | 180 | defense | 7 | armored biped |
| `hover_tank` | Hover Tank | Heavy Fabricator 3 (5) | ground | piloted | 8 | 270 | any | 6 | range 4.5 cells, splash |
| `titan` | Titan | Heavy Fabricator 5 (7) | ground | piloted | 25 | 720 | defense | 4 | giant walker, splash |
| `gunship` | Gunship | Drydock 1 (5) | air | piloted | 10 | 360 | any | 6 | splash |
| `bomber` | Bomber | Drydock 3 (6) | air | piloted | 6 | 270 | defense | 5 | bombs with a wide splash |

- **Training** costs crystal only, 12 (the Ranger) to 3,600 (the Titan) at level 1. The prices
  were built about ×1.35 a level; the retune multiplied each level's by a factor set by the
  Command Center level the level needs (its lab level's, or its producer level's for level 1):
  ×0.6 to Command Center 3, ×0.7 at 4–5, ×0.8, ×0.9, ×1.2, ×1.5 and ×1.9 at 6 to 10, never
  below the level before, so a full army costs 5–8% of the crystal storage of its Command
  Center level. `train_seconds` is the same at every level: the development values ×6, so the
  top army takes about 26 minutes on its slowest producer and a Command Center 3 army about 10.
- **Research** of a level needing lab level L costs about 30% of the crystal a base can store at
  the Command Center level that lab level needs (2,800 at labs 1 and 2, up to 1,200,000 at lab
  10), plus 40, 90, 200, 440, 970 and 2,100 antimatter at labs 5 to 10; it takes 15 min, 30
  min, 1 h, 2 h, 4 h, 6 h, 9 h, 12 h, 18 h and 24 h at labs 1 to 10. A unit's levels spread its lab
  levels evenly from its unlock to lab 10, which every final level requires.
- **Battle fields**: `hp` and `damage` were built rising about ×1.12 a level; the retune
  multiplied them by a factor set by the same Command Center level as training: ×0.85 to 3,
  ×1.35, ×1.6, ×1.45, ×1.3, ×1.3, ×1.28 and ×1.25 at 4 to 10, each level at least 5% above the
  one before, so a full army of each Command Center level beats the expedition fields of its
  level (`docs/plans/retune.md`). `speed`, `fire_ms`, `range_units` and `splash_units` are fixed
  per type.
- `test_catalog.gd` checks that every training and research price fits the storage a base can
  reach when it unlocks, that one unit of each type fits the Hangars then, that no unit curve
  goes down, and that every final level requires the top lab level.

### The abilities

Three abilities, made in the Nanite Foundry, whose `capacity` caps the stock: 2, 2, 3, 3, 4, 4, 5
and 6 at its levels 1 to 8. Each has five levels, the last needing lab 10.

| Ability | Name | Effect | Unlock: Foundry (CC) | Make (s) | Radius | Level 1 → 5 | Make cost, level 1 → 5 |
| --- | --- | --- | --- | --- | --- | --- | --- |
| `repair_swarm` | Repair Swarm | swarm | 1 (3) | 180 | 3.5 cells | 30 → 75 hp a second for 6 s | 900 → 9,500 crystal, 12 antimatter at 4, 38 at 5 |
| `emp_burst` | EMP Burst | emp | 3 (4) | 300 | 3 cells | defenses off 3 → 5 s | 1,800 → 13,000 crystal, 12 → 66 antimatter from 3 |
| `orbital_strike` | Orbital Strike | strike | 5 (6) | 360 | 2 cells | 600 → 1,300 damage after 1.5 s | 3,200 → 21,000 crystal, 16 → 170 antimatter |

- **Research** of each level sits on the units' price at the same lab level (40,000 crystal at
  lab 4 up to 1,200,000 crystal and 2,100 antimatter at lab 10), labs 4, 6, 8, 10 for the swarm,
  6, 8, 9, 10 for the burst and 8, 9, 9, 10 for the strike, taking the units' research times.
- **Making** takes 3, 5 and 6 minutes, so a top Foundry's stock of six refills in about the time
  the top army trains; the make prices take the units' training factors (`units.json`, above).
- `test_catalog.gd` checks that every making and research price fits the storage a base can reach
  when it unlocks, that no ability curve goes down, and that every final level requires the top
  lab level.

**These are the retune's values** (`docs/plans/retune.md` records the rules that derived them from
the development ones and the measurements behind them). A debug build's dev cheats make every
price free and every timer one second at most, so development still sees a change in one
sitting.

## The fixture catalog (`test/support/fixtures/`)

The same files in miniature for logic tests: three resources (metal, crystal, antimatter),
four categories (resources, army, traps, walls), a 10×10 grid, 500/500/0 to start, a 2×2
Command Center at (0, 0) with two levels (storage 1000/1000 and no antimatter; level 2 costs 400
metal and takes 100 s), a 1×1 drone bay at (3, 0) with one builder, and types chosen for round
numbers: `extractor` (2×2, 100 crystal, 60 s, 3600 metal/h = 1 per second), `harvester` (1×1,
50 metal, instant, 1800 crystal/h = 1 per 2 s, max 1), `silo` (2×2, 100 metal, 30 s, +1000
metal storage), `siphon` (1×1, 50 crystal, instant, 3600 antimatter/h, stores 100 antimatter),
`hangar` (2×2, `capacity` 20 then 30), `academy` (1×1, instant at level 1, 10 s to level 2, up to
two), `foundry` (1×1, instant at level 1, `capacity` 2 then 3, 10 s to level 2, one), `lab` (2×2, locked until Command Center 2, two levels), `mine` (1×1, hidden, targets ground)
and `wall` (1×1, instant, up to 25). Every type but the traps has an `hp`, and nine more 1×1
types serve the battle tests: seven defenses (`turret`, `tower`, `mortar`, `shield`, `well`,
`emp`, `sentry`, in the army category) and two traps (`air_mine`, `throw_trap`); their numbers
are listed in `fixtures.gd`. `rules.army` names the hangar, the lab and the foundry; `rules.battle` is 60 s,
50% loot of each resource, `wall` the wall, the traps category, a wall cost of 8,000. Its
`units.json` has three units, all trained by the academy: `grunt` (ground, housing 1, 10 s,
10 crystal; level 2 researched for 100 crystal in 60 s at lab 1), `flyer` (air, housing 2, 20 s,
20 crystal; level 2 for 200 crystal in 120 s at lab 2) and `walker` (ground, housing 5, 30 s,
50 crystal, needs academy level 2, one level). Its `abilities.json` has three abilities, all made
by the foundry: `swarm` (swarm, 10 s, 10 crystal, radius 2,000, 40 hp a second for 1,000 ms; level
2 researched for 100 crystal in 60 s at lab 1, 80 a second), `burst` (emp, 20 s, 20 crystal,
radius 2,000, 1,000 ms, one level) and `strike` (strike, needs foundry level 2, 30 s, 30 crystal,
radius 1,000, 100 damage after 500 ms; level 2 for 200 crystal in 120 s at lab 2, 150 damage).
`Fixtures.catalog()`, `catalog_with_grid` and `battle_catalog` load them; the expedition catalog
does not.
`battle_units.json` holds seven more units for the battle tests (`melee`, `gunner`, `breaker`,
`raider`, `hunter`, `drone`, `bomber`), merged in only by `Fixtures.battle_catalog(size)` (20×20 by
default), so the plain catalog keeps its three. `online.json` is the online rules in small round
numbers, loaded only by `Fixtures.online_catalog(change)`, the battle catalog with them.
`expedition_rules.json` and `expedition_buildings.json` are a catalog of their own for the
expedition tests (`Fixtures.expedition_catalog(change)`, with the units and battle units): a 40×40
field, a copy of the development-era `rules.expedition` block (a 60 s scan), and seventeen types with ten Command Center levels,
so an outpost can be laid out at every level (`fixtures.gd` lists them).
`test/support/fixtures.gd` loads it (`Fixtures.catalog()`, `Fixtures.new_base(start_time)`,
`Fixtures.army_base()`, `Fixtures.battle_catalog(size)`, `Fixtures.expedition_catalog(change)`).
Rebalancing `data/` never touches it.

## The save file

`user://base.json` by default; a `--save-path=<file>` user argument (after `--` on the command
line) replaces it, which is how the gate and the harness keep off the real save. Written by
`main.gd` as the pretty-printed `BaseState.to_dict()`, through a temporary file beside it that then
takes its name (`AtomicFile`), so a write cut short leaves the last save whole:

```json
{
  "version": 8,
  "grid": { "width": 48, "height": 48 },
  "now": 1760400000,
  "next_id": 4,
  "resources": { "metal": 750, "crystal": 600, "antimatter": 0 },
  "remainders": { "metal": 0, "crystal": 0, "antimatter": 0 },
  "buildings": [
    { "id": 1, "type": "command_center", "cell": [22, 22], "level": 1, "target_level": 1, "finish_at": 0 }
  ],
  "army": { "ranger": 12 },
  "reinforcements": { "brawler": 3 },
  "unit_levels": { "ranger": 2 },
  "research": { "unit": "brawler", "done_at": 1760400300 },
  "training": [
    { "building": 9, "units": ["ranger", "ranger"], "paid_levels": [2, 2], "done_at": 1760400010, "left": 0 }
  ],
  "raids": [
    { "at": 1760400200, "battle": { "seed": 7, "attacker": {...}, "defender": {...}, "commands": [...] },
      "result": { "abilities_used": {}, "deployed": { "ranger": 8 }, "destruction": 63, "hash": 1234567,
                  "loot": { "antimatter": 0, "crystal": 1600, "metal": 1800 }, "stars": 2, "ticks": 2412 } }
  ],
  "sector": { "seed": 2941771520, "epoch": 3, "cleared": [0, 2], "last_scan": 1760400100, "cc": 4,
              "capacity": { "metal": 30000, "crystal": 30000, "antimatter": 700 } },
  "abilities": { "stock": { "repair_swarm": 1 }, "levels": { "repair_swarm": 2 },
                 "making": [ { "building": 12, "units": ["emp_burst"], "paid_levels": [1],
                               "done_at": 1760400090, "left": 0 } ] },
  "online": { "account": "", "seq": 0 }
}
```

Saved every 10 ticks (10 s) and when the window closes or the app is paused. On load, buildings
of unknown types or that no longer fit are dropped, missing keys take defaults (a resource the
save does not list, such as antimatter in a save from before it existed, starts at 0), and the
state is advanced to the current time for offline progress. An unreadable file starts a new
base. A data change rewrites no saved timer: a build, a queue head, a research or the scan's
cooldown in flight finishes at its saved time, and the new times apply from the next start.

`grid` is the field the base was laid out on (`rules.json`'s `grid`), from version 2. A version
1 save has none: every version 1 save was laid out on the 40×40 field, so `BaseState.from_dict`
moves its buildings by half the field's growth since (floored at zero), (4, 4) on 48×48, and the
base stays centered. A save with no `version` reads as version 1.

`army` (housed units per type), `unit_levels` (each type's level), `research` (the unit being
researched and when it completes, `{}` when none) and `training` (each producer's queue: the
units oldest first, the level each was paid for, and the head's `done_at` while it runs or
`left`, its seconds to go, while it is stopped) are from version 3; a version 1 or 2 save has
none and loads with no army, every unit at level 1. Units the catalog no longer has, levels
above a unit's top and queues on a building that is gone or no longer trains the unit are
dropped or clamped on load (`core-economy.md`).

`raids` (from version 4) holds the last five raids applied, newest last: when, the battle's
setup with its accepted commands, and its result (`battle.md`, `core-economy.md`, **Raids**). An
expedition's raid has no `battle.defender` and carries `"expedition": {"seed", "epoch", "index",
"cc", "capacity"}`, the inputs that lay its field out again (`expeditions.md`). From version 7 an
entry may carry `battle_rules`, an opaque string: the stamp of the rules that played its battle, and
for an expedition's the stamp of the generator that laid its field out after a `+` (`battle.md`, **The
rules' stamp**); older entries have none. A version 1, 2 or 3 save has no raids.

`sector` (from version 5) is the expedition sector (`expeditions.md`): its seed, the epoch (the
scans so far), the field indices cleared this epoch, the last scan's unix time, and the Command
Center level and capacity the epoch's fields are laid out against. A save from before version 5
loads with a sector seeded from its `now` (0 when absent), at epoch 0, nothing cleared, the
snapshot taken of the loaded base.

`abilities` (from version 6) holds the abilities (`core-economy.md`, **The Foundry**): the stock
by ability id, each ability's level (only what differs from a new base, as for the army), and
each Foundry's making queue in the training queue's shape, its `units` holding ability ids.
`research` is `{"ability", "done_at"}` while an ability's level is researched. A save from before
version 6 loads with nothing made, every ability at level 1.

`online` (from version 7) ties the base to an account: its id, `""` while the base is unlinked, and
the sequence number of the last event a server did to it (`core-economy.md`, **Events from a
server**). The shield, the league points and the alliance are the server's and never in the save. A
save from before version 7 loads unlinked.

`reinforcements` (from version 8) counts the units other members of the alliance gave (`core-economy.md`,
**Reinforcements**), only the types there are any of. An older save has none. The next save is version 8. A change to this shape keeps old saves loading or bumps `version` with a migration
(`CLAUDE.md`, **Agent workflow**, tier A).

The development server's file (`backend.json`, beside the save in a debug build) is no part of the save
and has a version of its own, 2. It is not migrated: with a file of another version the server starts
afresh (`online.md`, **The host**).
