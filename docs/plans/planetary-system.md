# The planetary system screen

Started 2026-12-22, on `main` at `244d6ba`. Roadmap step 6h (`docs/project_overview.md` §2.2). This
file was the plan the lanes built to; §8 on is the record of what was built (2026-12-22, `main` at
`7cebc3b`). Where §3 and §4 give numbers that §8 supersedes, §8 and the reference files are right.

## 1. Scope

- **The home planet is persistent** and updates with the base: in this first version it is the purple
  of the base's ground, and it changes visibly as the Command Center levels up (its level and tier,
  not a miniature of the layout).
- **The raid targets' planets are random**: a scan brings a fresh set, their look, place and colony
  all new; between scans a planet stays as it is.
- **Players later** (Milestone 3) appear in the same system: generated colonies and real players
  mixed, all refreshed by a scan.
- **The map pans and zooms** from this first version.
- **The home planet is the way in and out**: opening the screen pulls back from the base to orbit,
  and tapping the home planet goes back down.
- **Every planet is a real 3D model** in the comic style.

## 2. What exists (the seams to keep)

- `SectorMap` (`src/game/sector_map.gd`, a 2D `PanelContainer`): six field cards, Scan with its
  cooldown, a detail page (the outpost's minimap, its loot, four "holds" tiles, Attack). It never
  changes state: it emits `closed`, `scan_pressed`, `attack_pressed(index, field)` and
  `toast_zone_changed(zone)`, and `main.gd` does the rest through `PlacementController`.
- Core (`src/core/expedition/`, `docs/reference/expeditions.md`): six fields an epoch, derived from
  `(sector seed, epoch, index)`; `OutpostGenerator.summary` gives a field's band, Command Center
  level, loot and seed without laying it out; the layout (1 to 25 ms) runs on worker threads.
- The battle swaps the world in the main viewport (`main.open_battle`); there is no live 3D inside
  the HUD.

**Nothing in `src/core`, `data/` or the save changes in this step.** It is tier B throughout.

## 3. The architecture

Three parts, each a lane.

### 3.1 Targets (lane B): the bridge

The screen draws a list of raid targets and does not know where they come from. Today one provider
fills the list from the sector's fields; in Milestone 3 a second fills it from the server.

```gdscript
# src/game/raid_target.gd
class_name RaidTarget extends RefCounted
const OUTPOST := "outpost"
const PLAYER := "player"       # reserved for Milestone 3; nothing makes one yet
var id: String                 # stable within an epoch: "o:<epoch>:<index>"
var kind: String
var index: int                 # the sector's field index for an outpost, -1 otherwise
var name: String               # the colony's name, as the cards show it today
var owner: String              # "Rival colony" now, a player's name later
var band: String               # "easy", "even", "hard"
var cc: int
var loot: Dictionary[String, int]
var seed: int                  # the field's seed: the planet's look, the outpost, the battle
var cleared: bool
var place: Vector2             # on the system's plane, world units, the home planet at ZERO
var radius: float              # the planet's, world units

# src/game/raid_targets.gd
class_name RaidTargets
const HOME_RADIUS := 1.0
const SYSTEM_RADIUS := 10.0    # no planet's far edge lies beyond it
static func of(catalog: Catalog, state: BaseState) -> Array[RaidTarget]
```

- **Places are random per scan**, from `(sector seed, epoch, index)` through `SeededRng`, never
  `randf`: difficulty reads as distance (easy 3.0 to 4.5 from the home planet's centre, even 4.5 to
  6.5, hard 6.5 to 9.0), a free angle, the plane stretched 1.4 along the screen's width so the system
  suits a landscape screen, planets' surfaces at least 0.8 apart, radius 0.45 to 0.8. The same
  inputs always give the same system.
- **The detail becomes a sheet** (`TargetSheet`, a `Control` of its own): the present detail page's
  content (minimap, loot, holds, Attack), taking a `RaidTarget` and its laid-out field. The layout
  job pool moves out of the screen into a class of its own (`OutpostLayouts`).
- Lane B lands with the old grid still on screen, drawn from `RaidTargets`, so nothing visible
  changes and `expedition_flow` still passes.

### 3.2 Planets (lane A): the look

```gdscript
# src/game/planet_models.gd
class_name PlanetModels
const SUN := Vector3(...)      # the direction the system's one light shines along
static func home(cc_level: int) -> Node3D
static func target(seed: int, radius: float, loot: Dictionary, band: String, kind: String,
		cleared: bool) -> Node3D
static func backdrop(seed: int, extent: float) -> Node3D
```

Each returns a node at the origin, pole up, of the radius given (`RaidTargets.HOME_RADIUS` for the
home planet), body and ink outline with their materials set, everything that moves moving in the
vertex shader (no script per frame). Builders live in `src/game/models/planets.gd`.

- **Comic and geometric**: bold masses, ink outlines, the toon light's three bands with the halftone
  in the shadow as the terminator, saturated accents; faceted or banded forms, never photoreal,
  never grim.
- **The home planet**: the ground's purple (`MaterialKit.TERRAIN`, `FIELD_LIGHT`, `FIELD_DARK`), with
  the colony on it in the player's tier (`BuildingModels.tier_for_cc`): a ladder of ten, one visible
  step a Command Center level (the colony's dome cluster growing, lights, an orbital ring,
  satellites, the orbital cannon late), the tier's paint as on the buildings.
- **Target planets**: a kit of archetypes (cratered rock, banded giant, ice, molten, ringed,
  crystal) picked and varied by the seed; the planet's accent says its dominant loot in the
  resources' own colours (`Catalog.resource_color`); a small rival colony on it in the faction tint;
  `cleared` shows on the planet (the colony dark and smoking). `kind` is drawn for `OUTPOST` only,
  with `PLAYER` taking the same look until Milestone 3 gives it one.
- **The backdrop**: a starfield and comic nebula plates, one or two draws.

### 3.3 The system view (lane C): the screen

- `SystemView` (`Node3D`): the scene swapped into the main viewport as the battle is: backdrop,
  one sun light along `PlanetModels.SUN`, the home planet at the origin, a planet a target. The base
  stops drawing while it is open.
- `SystemCamera`: pan, pinch and wheel zoom through `WorldInput`'s gestures (one code path for
  desktop and phone), bounded to the system; from the whole system on screen to one planet filling
  half its height; a tap on a planet selects it and eases the camera to it. Perspective if the toon,
  ink and halftone hold under it (the lane verifies and reports), orthographic otherwise.
- `SystemMap` (the screen, replacing `SectorMap` with the same public surface: `open`, `close`,
  `refresh`, `tick`, the four signals): the header (title, Scan with its countdown, close), a label a
  planet that keeps its screen size at every zoom (far: the band's colour and the dominant loot's
  coin; near: name, Command Center level, loot amounts, skulls; a cleared stamp), the `TargetSheet`
  docked at the right when a planet is selected with the camera framing the planet in what is left.
  Nothing under 17 px, controls 56 px, a planet's tap target at least 72 px.
- **In and out**: opening pulls back from the base (the base's camera zooms out under a comic wipe,
  the system opens tight on the home planet and eases out to the whole system, about a second in
  all, skippable by a tap); tapping the home planet, or close, goes back the same way.
- Lane C develops against stubs of the two contracts above, rebases onto lanes A and B once they
  have landed, removes the grid, rewrites `expedition_flow` for the new screen and adds a
  `system_map` scenario.

## 4. Budgets

- The whole system scene: 40 draw calls and 25,000 triangles at most beyond the HUD's own; a planet
  1,500 triangles at most (the home planet 2,500).
- Opening: no frame over 33 ms on the development Mac; planets built once an epoch, off the main
  thread or under 20 ms in all.
- No allocation in `_process`; no script per planet per frame.
- A phone is unmeasured, as everywhere (`docs/project_overview.md` §2.3).

## 5. Lanes

| Lane | Area | Lands |
| --- | --- | --- |
| A, planets | `src/game/models/planets.gd`, `planet_models.gd`, the `planet_gallery` scenario, `art-style.md` | first or second |
| B, targets | `raid_target.gd`, `raid_targets.gd`, `target_sheet.gd`, `outpost_layouts.gd`, `sector_map.gd` on top of them, `hud.md` | first or second |
| C, system view | `system_view.gd`, `system_camera.gd`, `system_map.gd`, `main.gd`, the harness scenarios, `hud.md`, `input-camera.md` | last, on A and B |

Each series is reviewed by the coordinator from its own renders and by an independent reviewer
before it lands.

## 6. Decisions open to revision

Difficulty as distance from the home planet; the plane stretched for a landscape screen; a
perspective camera if the shaders hold; the sheet docked at the right; labels that thin out when
zoomed far; the home planet's ladder of ten steps; the dominant loot as the planet's accent; no new
rules, costs or timers.

## 7. Out of scope

The Milestone 3 provider and anything of the server; a change to the sector's rules, the scan or the
bands; new sound effects (the present map's hooks are reused); the brawler-era items of
`docs/plans/human-troops-pass.md` §8.

## 8. As built (2026-12-22)

Three Opus developers in parallel, one a lane, lane C against stubs of the other two's contracts
until they landed; each series reviewed by the coordinator from its renders and by an independent
reviewer; landed in the order B, A, C. Sixteen commits, nothing in `src/core`, `data/` or the save.

| Lane | Commits | What landed |
| --- | --- | --- |
| B, targets | `9e08053`..`19e95ea` (8) | `OutpostLayouts` (the layout pool out of the screen), `RaidTarget` and `RaidTargets.of`, `TargetSheet` (the detail as a sheet that holds a narrow column, with waiting and cleared states), the places, a colony name for every outpost, the `raid_targets` scenario |
| A, planets | `41a2a92`, `29403d6` (2) | the ink outline holding its width under a perspective camera and off the ground (orthographic output unchanged, 294 of 294 `anim_identity` shots identical); `PlanetModels` and `models/planets.gd`: the home planet's ladder of ten, six archetypes of target, rival colonies by band, cleared colonies, the backdrop shader; the `planet_gallery` and `planet_budget` scenarios |
| C, system view | `962f6f9`..`7cebc3b` (6) | `SystemView`, `SystemCamera`, `SystemMap` in the sector map's place (`sector_map.gd` deleted), the pull-back, the labels, the selection marker, `Hud.show_base`, `expedition_flow` rewritten, the `system_map` scenario, the docs |

**Measured on the development Mac**: the system scene 21 draw calls and 23,098 primitives; the way
in about a second, its slowest frame 7 to 12 ms with the planets building on a background task;
`profile`'s sample with the map open 62 draw calls, 27,600 primitives and 1.2 ms a frame, against
the sector map's 595, 1.37 million and 4.3 ms (the base leaves the tree while the system shows); a
selected planet 330 px across on 16:9 and 20:9, 287 px on a notched phone.

**What review caught.** Lane A: the target's triangle budget broken on 450 of 1,000 hard, cleared
seeds while the gallery measured one seed an archetype (now swept over 2,000 seeds and asserted);
`warm()` leaking a node a call; reach and the culling box leaving out what stands on the surface;
gallery checks that could not fail. Lane B: the pool emitting signals during teardown, a sector
that moved on before the next request, a determinism claim that overstated a float computation.
Lane C: a drag after a pinch flinging the view; a glide running on through a pinch; the device's
back ignored during the transition; a selection widening the camera's limits for good; the title
slab letting taps through; scenario checks that could not fail. The coordinator's own: the planets
too small on a phone at the plan's distances, a target's ring and a nebula plate too like the home
planet, the home planet's early steps lost at small size, no marker on the selected planet, the
home planet dominating a selection on a short screen.

**Left by it.**
- **A phone is unmeasured**: the backdrop's fragment shader over the full screen (about 250
  operations a pixel by estimate), the perspective scene, the build of the planets' arrays (about
  70 ms on one thread, on a background task).
- The home planet's levels 6 and 7 differ by two domes; a cleared colony's smoke is still puffs
  rather than a plume; rival colonies are all the faction's teal.
- On a 73 px minimap the CLEARED stamp covers most of the plan.
- The sheet scrolls below a safe area about 600 px tall (636 for a cleared target).
- `hud_menu`'s rendered glint-timing check fails on this Mac, as it does on `42177fe`: not this
  step's, and unlooked at.
- A Milestone 3 provider merges into `RaidTargets.of`'s list and re-runs the placement (`hud.md`,
  **A Milestone 3 provider**); `RaidTarget.PLAYER` is drawn as an outpost until it has a look.

**Seeing it again**: `tools/harness/run.sh planet_gallery --rendered` (the kit, the ladder, the
look study), `tools/harness/run.sh system_map --rendered` (the screen at every state and safe
area, the way in as a strip), `tools/harness/run.sh expedition_flow --rendered` (the loop through
it), `tools/harness/run.sh planet_budget --timeout 900` (the swept budgets).
