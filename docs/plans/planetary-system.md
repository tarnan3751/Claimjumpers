# The planetary system screen

Started 2026-12-22, on `main` at `90f2773`. Roadmap step 6h (`docs/project_overview.md` §2.2). This
file was the plan the lanes built to; §8 on is the record of what was built (2026-12-22, `main` at
`0cda4c0`). Where §3 and §4 give numbers that §8 supersedes, §8 and the reference files are right.

## 1. Goals

The raid selection screen becomes a planetary system screen: 3D geometric planets, stylised as
comics, round the player's home planet (the one with the base), showing who can be raided and what
resources they hold. The screen is the bridge to the whole of the next phase of the game
(Milestone 3).

Settled before the build (2026-12-21 and 22):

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
- **A look study first**: the `planet_gallery` scenario renders the kit, the home planet's ladder and
  a composed system, with the ink width, facet count and halftone tried in a few variants, for the
  coordinator to choose from; the choice stays open to revision.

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
| B, targets | `15c4cdf`..`1fb1e7a` (8) | `OutpostLayouts` (the layout pool out of the screen), `RaidTarget` and `RaidTargets.of`, `TargetSheet` (the detail as a sheet that holds a narrow column, with waiting and cleared states), the places, a colony name for every outpost, the `raid_targets` scenario |
| A, planets | `8090e0e`, `b538645` (2) | the ink outline holding its width under a perspective camera and off the ground (orthographic output unchanged, 294 of 294 `anim_identity` shots identical); `PlanetModels` and `models/planets.gd`: the home planet's ladder of ten, six archetypes of target, rival colonies by band, cleared colonies, the backdrop shader; the `planet_gallery` and `planet_budget` scenarios |
| C, system view | `1fe3a82`..`0cda4c0` (6) | `SystemView`, `SystemCamera`, `SystemMap` in the sector map's place (`sector_map.gd` deleted), the pull-back, the labels, the selection marker, `Hud.show_base`, `expedition_flow` rewritten, the `system_map` scenario, the docs |

**The numbers that changed from §3 and §4.** After the first renders the planets were made about
a fifth larger on average and given about a fifth more detail. So: the home planet's radius 1.2 and its reach 1.92; a target's radius 0.55
to 0.95, its reach at most 1.35 times it; targets 3.4 to 4.1 (easy), 4.4 to 5.3 (even) and 5.6 to
6.6 (hard) from the home planet's centre, stretched 1.4 along the screen's width, reaches 0.25
apart, the angles spread so no 120 degree wedge is empty; a target 1,800 triangles at most (swept
maximum 1,798) and the home planet 3,000 (2,946 at level 10), asserted in the builders; the scene
30,000 triangles (the scenario checks 25,000 while it passes). The camera is perspective, 30
degrees, pitched 60. `PlanetModels` gained `setup(catalog)`, `warm(parent)`, `SPACE`, the reach
constants and a thread split (`home_data`, `target_data`, `node`).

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

**Decisions open to revision** (with §6's): the INKED look of the three studied; the
colony names (two made-up words from the field's seed); a planet's accent as variety, not
information (below); the far label as the band's chip with skulls and total loot; the selected
planet centred at 55% of the room beside the sheet with corner brackets, neighbours left where they
fall; a return from a battle reopening the system without the pull-back; the title "SYSTEM".

**Left by it.**
- **A planet's colour does not say what it holds.** Every field of a sector has the same mix of
  resources (a band's share of the player's own storage), so no rule on the loot can make six
  targets differ; the accent is a seeded pick among near-equal resources. Making it information
  needs a per-field loot bias in `src/core` (tier A): an open product decision.
- **A phone is unmeasured**: the backdrop's fragment shader over the full screen (about 250
  operations a pixel by estimate), the perspective scene, the build of the planets' arrays (about
  70 ms on one thread, on a background task).
- The home planet's levels 6 and 7 differ by two domes; a cleared colony's smoke is still puffs
  rather than a plume; rival colonies are all the faction's teal.
- On a 73 px minimap the CLEARED stamp covers most of the plan.
- The sheet scrolls below a safe area about 600 px tall (636 for a cleared target).
- `hud_menu`'s rendered glint-timing check fails on this Mac, as it does on `1f6a527`: not this
  step's, and unlooked at.
- A Milestone 3 provider merges into `RaidTargets.of`'s list. Built on 2026-12-26 (`hud.md`,
  **Players**; `art-style.md`, **Another player's planet**): `RaidTargets.merge` places the players in
  the room the outposts leave instead of placing the whole list again, so no outpost moves when they
  come or go, and a player's planet is the home planet's model in a hue of its own. The map takes the
  cards and the scouted bases from outside; connecting them to the online game is still to do.

**Seeing it again**: `tools/harness/run.sh planet_gallery --rendered` (the kit, the ladder, the
look study), `tools/harness/run.sh system_map --rendered` (the screen at every state and safe
area, the way in as a strip), `tools/harness/run.sh expedition_flow --rendered` (the loop through
it), `tools/harness/run.sh planet_budget --timeout 900` (the swept budgets).

## 9. The first round of revisions (2026-12-22)

The built screen was sound but short of its aim in three places: the sky was low in quality and
needed a significant improvement; the labels juddered and popped in and out under a zoom or a pan,
and had to move smoothly; and the planets needed significantly more variety in their places (not
the same spots every scan), colour, features, size (a moon at random) and number. Added while the
lanes ran: parallax in the sky, its visuals stacked in layers; five to seven targets a scan, in place
of the four to eight first planned; and the count of every band varying, with at least one in
each.

Four Opus developers in parallel, each in a clone of its own, each series reviewed by an independent
reviewer and by the coordinator from its renders; nineteen commits.

| Lane | Tier | Commits | What landed |
| --- | --- | --- | --- |
| Labels | B | `3a2dfbe`..`68c3f56` (3), `25853d4`, `7fe93b8`, `7d824b8`..`6f9000e` (3) | the labels laid out after the camera has moved (`process_priority`), on the planet's projection of that frame; a label keeps its side and glides round to another over 0.2 s, fades in over 0.15 s and out over 0.12 s, cross-fades its near and far looks with a hysteresis, appears only where it will stay, and rests 0.4 s after any change, held on its side inside the room meanwhile; during the camera's own eases it does not turn; the selection's brackets fade between planets; the `system_labels` and `system_labels_sweep` scenarios |
| Planets | B | `83dd1df`, `6e07a47` (2) | `plan(seed)`: ten bodies (rock, desert, ocean, jungle, giant, ice, molten, crystal, shattered, fungal), five palette families free of the loot, a radius of 0.45 to 1.25, rings on a quarter, a debris belt, one moon on about 30 % and two on about 15 %, a tilt up to 25 degrees, clouds as inked streaks, polar caps; 2,200 triangles a target at most (2,198 seen), three draws |
| Sky | B | `4363f07`..`fae15b4` (4) | `SpaceBackdrop` and `backdrop.gdshader`: one quad and one pass, five depth planes below the system (far patches, a star river on about two skies in three, galaxies and a ringed silhouette; deep clouds; middle clouds, krackle, a comet, stars; wisps; near sparkle stars) that slide against each other under a pan, inked three-tone clouds with halftone, a generated tiling noise texture, a sky of its own for every scan; the `system_sky` scenario |
| Count and places | A | `777e32e`..`b5e3362` (5) | the sector's field count from the data, five to seven a scan, every band one to three; the targets scattered freely round the home planet; the sector's seed in an outpost target's id |

**The count's rule** (`Sector`, `rules.json`'s `expedition`): a total of `fields_min` to
`fields_max` (5 to 7) drawn from the sector's seed and the epoch; every band starts at its own `fields_min` (1)
and the rest are dealt one at a time to a band with room under its `fields_max` (3). The first form,
a range a band drawn independently, could not hold both the required total and a minimum for every
band, so the total is drawn first. Measured over 210,910 scans by the reviewer's own
reimplementation: the three totals a third each, every band 2.0 fields on average, all nineteen
compositions seen. A field's seed and its outpost are what they were for the same index. No save
format change and no version bump: an old save's current scan is derived again once, so its fields
may differ in number from what the player last saw; a raid's record stays tied to its own catalog.

**The places** (`RaidTargets`): the widest reach placed first, each target up to forty tries of a
random angle and a distance from its band's range (easy 3.0 to 6.0, even 3.4 to 6.8, hard 4.2 to
7.6, overlapping on purpose, so difficulty is a tendency and no longer a ring), reaches 0.25 apart,
inside a radius of 9.7 stretched 1.4 along the screen's width. Over 10,000 systems the reviewer
found no overlap and none outside the ellipse.

**Measured on the development Mac**: the sky about 0.15 to 0.22 ms a frame more than the old
backdrop, the open map's draw calls unchanged at 62; the layers' rates against the planets' under a
pan near 0.87, wisps 0.72, middle 0.56, deep 0.39, far 0.18, within 0.01 of the geometry's; in the
label sweep (24 systems, selections and pans) the least time between two changes of one label
0.40 s.

**What review caught.** Sky: checks that could not fail, a scenario leaking 6,085 objects, far
patches that read as rectangles, loop bounds the shader compiler could not see. Labels: a 168 px
jump on a fading label's last frame at eight targets and some 1,400 engine errors a run from a rect
grown inside out, both shown up by the bigger planets; under the free scatter, a label hidden 0.33 s
after it appeared, and one turning and whipping 500 px round its planet inside a selection's ease;
a held label that could be left at the room's edge when the view stopped. Planets: the shattered
world's second chunk on a period that does not divide the hour clock (a 72 degree jump at the wrap;
it no longer spins, and every period is now checked). Count: the labels' scenario failing headless
under the new scatter, stale docs, and a target id that two sectors could share. The coordinator's
own, from the renders: molten and crystal worlds too dark, moons too small to read, the shattered
world unreadable at the map's size, clouds as blobs, the sky's calm middle not following the
opening view.

**Decisions open to revision**: a planet's colour is variety and no longer follows its
loot (the accent of §6 is gone; the sheet says what a target holds); the sky is the cosmic-clouds
candidate of three rendered, with the far features of another and a faint star river; a new sky with
every scan; a label that has just changed is held 0.4 s, at the room's edge if its planet has left,
rather than flash; the brackets fade between planets; bands overlap in distance.

**Left by it.**
- A held label can stand at the room's edge, away from its planet, for up to 0.4 s; one fading out
  under a sheet that just opened can show a sliver beside it for the fade's 0.12 s.
- A label and its planet can differ by half a pixel while both move (the HUD snaps controls to
  pixels); left alone.
- The label checks do not judge a step within six frames of a frame the label was unseen in, and
  the sweep runs at one screen shape.
- At the whole system's view a moon is a few pixels across; it reads from a selection's zoom in.
- A phone is still unmeasured: the sky's five planes are one pass, but a full-screen one.
- `sim_battles` and `sim_matrix.sh` fight a band's first field (`--band=<id>`), since a field's
  index no longer names its band.

**Seeing it again**: `tools/harness/run.sh system_sky --rendered` (the sky's layers, their parallax,
two scans), `tools/harness/run.sh system_labels --rendered` and `system_labels_sweep` (the labels
under every gesture), `tools/harness/run.sh planet_gallery --rendered` (the ten bodies and their
modifiers), `tools/harness/run.sh raid_targets --rendered` (the scatter over many scans).

## 10. The way in and out: the star map (2026-12-22)

After §9 the pull in and pull out between the base and the system was redesigned. The
coordinator read the pull-back frame by frame (a near black screen for about a
sixth of a second as the burst closes; two pulls with a stop between; a loud spiked burst for a calm
trip; the swap of base for planet hidden; a second each way) and drew eleven mock-ups over stills of
the game, in four families (travel, comic page, map opens, quiet), each playable in and out. The
star map is the one built.

**As built** (`8c66f62`, one Opus developer, one independent review, one fold): the base stays and
dims under the HUD's ink; a cyan line grows across the screen's middle and opens into the whole
screen, the system inside it clipped, under a tint and scanlines that fade; 0.8 s in, the same
backwards out (`SWITCH_IN`, `SWITCH_OUT`). Neither camera moves: the base's is never touched and
the system's is at the whole system from its first frame. One overlay with `starmap.gdshader`
(`iris.gdshader` is gone), shown only on the way. One side is a still picture of the screen's last
frame, copied on the GPU by a SubViewport that draws once: the base on the way in, the system on
the way out, where the base under the dim is live. The two worlds are never in the tree together.
The close button, a tap on the home planet and the device's back still leave; a touch skips either
way and is swallowed whole; a quick open (the return from a battle) keeps its fade from ink.

**Measured on the development Mac**: the slowest frame 5.3 ms on the way in and 6.0 ms on the way
out (the pull-back's was 7 to 12 ms), no read-back; the darkest frame's mean brightness 0.166 both
ways (ink over the whole screen is 0.064, the scenario's floor 0.1); forty ways in and out leave
the object count within six and the orphan count unchanged; `profile` with the map open 54 draw
calls, as on the commit before.

**What review caught**: a leave within the quick open's fade froze a nearly black frame as the
system's picture (a leave now waits for the fade); a leak check whose slack hid one object a cycle;
a stale line in `battle-view.md`. The coordinator's own, from a 60 fps recording: a toast up when
the map opens drawn twice, live and in the picture (the HUD now holds it hidden on the way); the
touch that skips the way out also pressing the base's button under it (now swallowed, on the way in
too); a resize stretching the picture (it now cuts the way short).

**Decisions open to revision**: the home planet stays a way out though the screen no
longer flies to it; the device's back during the way in turns it back where it is; the HUD's cyan
(`Hud.ACCENT`) for the line, a little bluer than the mock's.

**Left by it.**
- The way in turned back shows the base as it was when the map opened; its idle animations jump a
  little when the live base returns.
- On a first open after boot the planets finish building about 70 ms in, while the line is still
  thin; a slow phone could show one arrive inside the opening.
- The still picture is a render target the screen's size, made once a way. A phone is unmeasured,
  and so is whether every phone's driver keeps the screen's last frame for the copy.
- If a touch's release never arrives (the app loses focus mid-touch), the next touch is swallowed.
- The `system_labels` scenario's rendered jump check failed for two agents on `main` after §9's last
  label series (one label, 8 px, in a quick pinch at eight targets) and passed for two others: the
  check's measure of a label kept inside the room read a steady move as a spike when a glide ended
  on the frame a pinch stopped, which came and went with the machine's load. `5c7bf17` judges every
  label by its offset from its planet again; no label behaviour changed.

**Seeing it again**: `tools/harness/run.sh system_map --rendered` (strips of the way in, the way out
and the quick open, and the checks).
