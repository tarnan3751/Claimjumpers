# Input and camera

How `src/game/` turns touches into commands and draws the base: `main.gd` (with `TemplateBase`),
`IsoCamera`, `WorldInput`, `PlacementController`, `BaseView`, `BuildingView`, `BuildingModels`
and `WallMesh`; and the system map's scene and camera, `SystemView` and `SystemCamera`. The HUD is in `hud.md`; how the models, the ground and the scenery look (the
material kit, `LowPolyMesh`, the shaders, the outlines, the view states, the wall pieces) is in
`art-style.md`. This layer reads `BaseState` and never mutates it except through
`PlacementController.apply` calls (`CLAUDE.md`, **Architecture rules**).

## The scene (`main.gd`)

`scenes/main.tscn` is one `Node3D` with `main.gd`; everything else is built in `_ready`:

1. `Catalog.load_default()`; a non-empty `load_error` is pushed as an error and the scene stops.
   In a debug build (`OS.is_debug_build()`) without a `--no-cheats` user argument
   (`NO_CHEATS_ARG`), `cheats` is set and `catalog.apply_dev_cheats()` makes every level free
   and one second at most (`core-economy.md`); the HUD is told through `hud.cheats` (`hud.md`).
2. The environment: a `WorldEnvironment` (a sky of deep space, stars and haze, cool ambient light,
   linear tonemap) and one warm key light, a `DirectionalLight3D` with a soft single-split shadow
   (`art-style.md`, **Light and shading**).
3. `BaseView` (ground, scenery, building views), `IsoCamera` (made current), `WorldInput`,
   `Hud`, the `SystemMap` (`system_map`, hosted by the HUD through `hud.add_screen`, `hud.md`,
   **System map**, and given the base's camera, `base_camera`), then `PlacementController`, which is given the view, the camera and the clock
   (`placement.clock = time_source.now`) and connected to the input signals. The `OnlineClient`
   (`online`, `online.md`), on the backend this run uses, is made once the state is installed (5).
4. The HUD's signals are wired to the controller (`build_pressed` → `begin_place`,
   `confirm_pressed` → `confirm_place`, `cancel_pressed` → `cancel_place`, `upgrade_pressed` →
   `upgrade_selected`, `close_pressed` → `select(0)`, `reset_pressed` → `_reset_base`,
   `template_pressed` → `_template_base`, `practice_pressed` → `_practice_raid`,
   `expedition_pressed` → `open_system_map`, `replay_pressed` → `_on_replay_pressed`), and the map's: `scan_pressed` → `_on_scan_pressed`
   (`placement.scan`, an error toasted), `attack_pressed` → `_on_attack_pressed` (the battle,
   **A battle**), `world_swapped` → `_show_system` (**The system map**), `closed` →
   `_on_system_map_closed` (the HUD's base parts and the `WorldInput` back); the
   controller's `selection_changed` refreshes the
   HUD, `placing_changed` calls `hud.refresh_placing` (`_on_placing_changed`; a ghost move
   updates only the Place button), and `command_failed` shows a toast. Then the sounds
   (`_wire_audio`, `audio.md`, **Hooks**): the `Audio` node (`audio`, made before the base's view,
   its volumes kept beside the save when the run has its own) plays the base's sounds through
   `_base_sound`, quiet while a battle runs, which the controller and the base's view are given as
   their `sound` (the view hands it to each building view's construction drone, whose laser plays
   `laser_work`) and the view's `building_finished` plays `build_done` through; the HUD and the
   system map are given the node as their `audio` and play their own (their buttons' taps by kind,
   the panels, the toasts, the map). After the state is installed the boot plays its sting
   (`offline_boot` when the save's catch-up finished anything, else `boot_sting`); every
   `BaseState.changed` compares the base's counts for a research done, a unit trained, an ability
   made or a head left waiting for room (`_hear_completions`); and `_process` keeps the base's
   ambience (`base_bed`) looping, ducked under a panel (build, army, settings) or the system map and stopped in a
   battle (`_set_bed`).
5. The state is loaded or created (`_load_or_create`) and installed (`_set_state`: disconnects
   the old state's `changed`, connects the new one, hands it to the controller, cancels any
   placement and selection, clears and syncs the view).
6. A 1 s `Timer` ticks: `state.advance_to(time_source.now())`, marks the view and the HUD for redrawing
   (timer labels change every second), refits the HUD to the safe area (`hud.fit_safe_area()`,
   `hud.md`, **Safe area**), `system_map.tick(state)` while the map is open (Scan's countdown),
   and a save every `SAVE_EVERY_TICKS` (10) ticks.

`time_source` (`TimeSource`, `online.md`, **Time**) is the only clock: the device's, or the server's
in a session, never running backwards. `state.changed` → `_on_state_changed`, which only marks the redraw too, the system map's
with it. The save is written on `NOTIFICATION_WM_CLOSE_REQUEST` and
`NOTIFICATION_APPLICATION_PAUSED` too; on the close request `main` then quits itself, quietly
(`main._quit`, `audio.md` **Quitting**).

**One redraw a frame.** Production fires `changed` on most ticks of a producing base, and a
command fires it once per apply, so the redraw waits for the frame: every frame, `_process`
advances the animation clock (`Motion.tick()`) and sets the shaders' `anim_time` global to it
(`art-style.md`, **Animation**, **One clock**), then, if the tick or a change marked it, syncs
the view (`base_view.sync`), re-checks the ghost (`placement.refresh()`) and refreshes the HUD,
once however many changes came, and `system_map.refresh(state)` while the map is open (a scan, a
raid). Input runs before `_process`, so a command applied from a touch is drawn in the frame it
was made; one applied later in the frame (a child's `_process`, the tick's `Timer`) is drawn in
the next. `main.gd`'s `_process` also tells the HUD when the base is idle (a second after boot, no
drag, `placement.is_dragging()`, nothing being placed, no battle, the system map closed;
`hud.prerender(on)`, called only when that changes), when the cards' pictures are made ahead
(`hud.md`, **Pictures**); `open_battle` turns it off before the battle's HUD runs the preview.

**The save path.** `save_path` is `user://base.json` unless a `--save-path=<file>` user
argument (after `--` on the command line, read from `OS.get_cmdline_user_args()`) names
another file. The gate's headless boot and the harness pass one, so a tool run never opens
the real save. Loading parses the JSON, calls `BaseState.from_dict`, then `advance_to(now)`
for offline progress; an unreadable file starts a new base with a warning. `_reset_base`
(the debug row's Reset base) creates a new base and saves at once; it and Template base tie the new
base to the account the last one had (`_replace_base`).

**The system map.** `open_system_map(quick = false)` (the HUD's Expedition button; `quick` from
`_apply_expedition` and a refused battle, back from a battle) cancels any placement and selection,
takes the `WorldInput` out of the tree, so no touch reaches the base while the map is open, hides
the HUD's base parts (`hud.show_base(false)`) and opens the map (`hud.md`, **System map**). The map
asks for the world as its way in starts (`world_swapped(true)`): `_show_system` takes the `BaseView`
out of the tree, adds the map's `SystemView` in its place, hides the base's key light (`_sun`; the
view has its own) and the HUD's base parts; `world_swapped(false)`, as the way out starts, puts them
back, the HUD's base parts with them, live under the star map's dim. `closed` shows the HUD's base
parts and puts the input back. The map never moves the base's camera. At the end of `_ready` main
calls `system_map.warm()`, which compiles the system screen's new shaders in the boot's slow frames
(`SpaceBackdrop.warm`, the star map's).

**A battle.** `open_battle(setup, mode, expedition = {}, fought_hash = -1, world_hue = -1.0)` runs a `BattleView` in the base's
place: the base's `BaseView` and `WorldInput` leave the tree, the HUD is hidden, the camera is
bounded to the battle's field; on the view's `finished` they come back (`battle-view.md`,
**Entering and leaving**). `battle` is the view while one runs, else null. The debug row's
Practice raid (`_practice_raid`) opens `practice_setup()`, the template base raided by the
Hangars' army, and applies nothing. An expedition's (`_on_attack_pressed`) passes its key
`{"epoch", "index"}`: the view is made with `rival` set, so the defender is drawn as a rival
colony, and on `finished` the result is applied with that key (`_apply_expedition`;
`battle-view.md`, **Expeditions**). An attack on another player (`_on_attack_ready`) passes the
`world_hue` of their planet and applies nothing (**Attacks on players** there). The Battle log's Replay (`_on_replay_pressed`) opens a kept raid's
setup (`BaseState.raid_setup`) in the replay mode, and applies nothing (`battle-view.md`, **Replays**).

**The template base.** `_template_base` (the debug row's Template base, `hud.md`) installs a
showcase base the same way and saves at once: `TemplateBase.build(catalog, grid, now)`
(`template_base.gd`) returns a save dictionary (`data-format.md`, **The save file**), loaded
through `BaseState.from_dict`. Every type in the catalog, hidden ones included, is there as many
times as the top Command Center level allows (`max_count` at `max_cc_level()`), at its top level
and finished, and every resource is at the cap of the base as laid out, which a throwaway
`BaseState` works out. It is the base the practice raid, `tools/sim_battles.gd` and most harness
scenarios fight or look at.

For the shipped roster the layout is drawn by hand: `TemplateBase.DESIGN`, a 48×48 map of one
character a cell (`LEGEND` names the type; a footprint is filled with its character, so the first
cell of a character met reading row by row is a building's cell, and the ids follow that order). It
is a base designed against this game's attackers (`battle.md`, **Targeting**, **Pathing**) and
tuned with `tools/sim_battles.gd` against them:

- **A walled core** at the centre, 12 cells across inside its walls: the Command Center, both
  Antimatter Vaults, a Metal and a Crystal Silo, the Orbital Cannon (its range covers the field),
  a Railgun, a Plasma Mortar, a Shield Generator and a Drone Bay.
- **Eight rooms round it**, inside an outer wall 34 cells across and 32 high with its corners
  stepped in: the spokes from the core to the outer wall are turned like a pinwheel (two off each
  side of the core, at its corner and 9 cells along; two of them step a cell aside halfway), so
  the four corner rooms are 9 or 13 by 8 or 12 and the four side rooms 8 or 9 by 8, every room
  closed by walls of its own, and a breach opens one room. Six of the rooms hold a silo against
  the core; the Alliance Beacon and four Drone Bays stand in rooms too.
- **The guns**: no point on the field puts more than two of the key defences (Plasma Mortars,
  the Orbital Cannon, Railguns, Ion Beams, EMP Towers, Gravity Wells, Shield Generators) under
  one Orbital Strike or one EMP Burst, by the sim's own rules (a strike by footprint within its
  radius, a burst by centre); the Plasma Mortars, the frailest, stand at least four cells in from
  the outer wall, one in the core; every cell of the outer wall is under at least two ground guns
  that are not hidden, the stepped corners included; no two defences of a type stand within a
  cell of each other.
- **The buffer ring** outside the walls: the collectors and the army buildings but the Alliance
  Beacon and the Drone Bays, 34 of the 92 buildings that count, on all four sides and a Hangar in
  each corner, a cell apart and a cell or two from the wall, staggered a cell in and out. Two rows
  of open ground run round the field's edge for deploys.
- **The traps** where scripted attacks were traced walking (a unit's cell every half second,
  over hundreds of battles): a Mega Mine in each side's corridor between the ring and the wall,
  where ground units gather to break in; Proximity Mines at the corridors' other busy cells; Grav
  Traps in the four stepped corners' notches, where units stand to break the corners, and in two
  corridors; Flak Mines where aircraft gather, by the ring and in a top room.

The `template_base` harness scenario checks it: the counts, the overlaps, the rooms by flood fill,
what stands inside and outside, no two of a defence side by side, no ability over more than two
key defences, the open edges (`tools/harness/README.md`). Against the old layout by category
(below) and the first design (2026-12-23 morning), scripted attacks with `tools/sim_battles.gd`
(`--cc=10`, four deploy strategies, 20 seeds each, 80 battles an army) gave, as mean destruction,
the share of battles won with a star, and metal and crystal looted:

| Army (280 housing) | Old layout | First design | This design |
|---|---|---|---|
| mixed (the `sim_matrix` Command Center 10 army) | 29%, 21%, 468K | 35%, 0%, 60K | 31%, 0%, 49K |
| Rangers and Brawlers with a few tanks and aircraft (100 Rangers, 40 Brawlers, 20 Jet Troopers, 5 Hover Tanks, 2 Gunships) | 22%, 16%, 364K | 33%, 0%, 21K | 26%, 0%, 19K |
| heavy (4 Titans, 6 Siege Walkers, 8 Hover Tanks, 20 Breachers, 40 Rangers) | 34%, 20%, 417K | 42%, 22%, 245K | 39%, 6%, 274K |
| air (8 Gunships, 10 Bombers, 30 Skimmers, 40 Jet Troopers) | 35%, 32%, 558K | 33%, 0%, 226K | 32%, 0%, 235K |
| swarm (200 Rangers, 20 Breachers, 20 Brawlers) | 20%, 11%, 408K | 28%, 0%, 42K | 22%, 0%, 26K |
| mixed with two of each ability | 32%, 24%, 508K | 37%, 1%, 66K | 33%, 4%, 63K |
| 80 Rangers, 30 Brawlers, 5 Hover Tanks, 4 Titans | 30%, 15%, 476K | 42%, 31%, 113K | 38%, 4%, 91K |

The first design's buffer ring held 40 of the 92 buildings that count, so a star needed few falls
inside the walls: the last army above won one in 13 of 20 battles from two sides; here in 3.
Every army's destruction and its battles won are lower than the first design's, but for the
abilities army (3 battles of 80 against 1). The trade is in the loot, and in two cases it is not
small:

- **Air from one edge takes about as much metal as from the old layout**: 155K against 165K a
  battle (the first design 148K), though far less crystal (163K against 261K). Air raids reach the
  silos in the rooms behind the outer wall; this design holds them a little less well than the
  first did.
- **The heavy army takes more than from the first design** (274K against 245K a battle, metal and
  crystal), most from one edge and in waves; from two edges, where its 20 Breachers open the walls
  in two places, its metal is 81K against the old layout's 147K. Its stars are fewer (6% against
  22%).

The anti-air is spread so that no stretch of the outer wall stands under less than about 200
damage a second against aircraft, the stepped corners included (71 at the top-left corner before
the last change, which put a Flak Cannon in the top-left room's top corner and the Arc Tower from
there in the top room).

`DESIGN` is read only when the catalog is the one it was drawn for: a 48×48 field and every type
it names at its count and size, and no other. Otherwise (the tests' fixture catalog, a changed
roster) `build()` logs an error naming the first type that does not match and lays the base out
by category instead: the bands are `catalog.categories` in tab order, from the top of the field
(cell y 0) down, with the Command Center (`core`) leading the first and the walls
(`PlacementController.PAINT_TYPE`) left out of the Defence band; in a band, the types in
`menu_order` run left to right from x 0, each type's copies side by side, a cell apart, wrapping to
a new row a cell below the row's tallest footprint when the next would pass the field's right edge.
The row under each band is a fence: walls, one per cell from x 0 rightwards until they run out, and
the next band starts on the row after it; walls left over once every band has its fence carry on in
rows below. That layout is checked on a `BaseGrid` as it is made: a building that does not fit is
left out, with an error naming the first, rather than overlap.

## IsoCamera (`iso_camera.gd`)

A `Camera3D` with a fixed angle: orthographic, pitch −35°, yaw 45°, placed 60 units back
along its own axis from `focus`, the ground point it looks at. It never rotates, so every
building's silhouette is constant and the base stays readable on a phone.

Its near and far planes bracket the scene and no more, at every zoom: `_apply()` sets them from
the camera's distance, the size (the view's top and bottom edges move a point's depth by
size / 2 × cot 35°) and the scene's height range, `scene_bottom` (`SCENE_BOTTOM`, −2, but on a land
that reaches deeper: a gas giant's battle passes its cloud sea's deep, about −30.1, to `setup()`
through `BattleView.scene_bottom()`, and its slice is that much deeper) to `SCENE_TOP` (13: the
terrain dips to about −1 and its mesas rise to about 10.4, and no building with its arriving
construction drone comes near), with `PLANE_MARGIN` (1) on each side: about 29 to 72 at the
closest zoom, 19 to 82 at the start, 5 to 96 at the widest. The key light's shadow map is fitted
to the camera's slice between them, so they set the shadow's texel size (`art-style.md`,
**Light and shading**).

| Member | What |
| --- | --- |
| `size` | The orthographic size: 24 at start, clamped between 10 (closest) and 44. |
| `focus` | Kept inside `bounds`, the world x/z rectangle `setup(area, bottom)` receives (`BaseView.area()`, the buildable grid), with the land's `scene_bottom` (`BaseView.scene_bottom()`, `SCENE_BOTTOM` by default). |
| `ground_point(screen_pos) -> Variant` | Where a screen point hits the y = 0 plane, as a `Vector3`, or `null`. Callers test `typeof(p) == TYPE_VECTOR3`. |
| `pan(screen_pos, screen_delta)` | Moves `focus` so the ground under the finger follows the finger. |
| `nudge(world_delta)` | Adds a world offset to `focus`, clamped like every move: the edge scroll's move. |
| `zoom_at(factor, screen_pos)` | `factor > 1` zooms in; the ground point under `screen_pos` stays put. |

`_apply()` clamps the focus and rebuilds the transform from the fixed basis.

## WorldInput (`world_input.gd`)

Turns the events the HUD did not consume into gestures. It uses `_unhandled_input`, so any HUD
`Control` that is not `MOUSE_FILTER_IGNORE` gets the touch first and the world never sees it
(`hud.md`, the touch rule). Mouse clicks arrive as touches because
`input_devices/pointing/emulate_touch_from_mouse` is on, so desktop and phone share one path.

| Signal | When |
| --- | --- |
| `tapped(screen_pos)` | A single finger lifted within `TAP_SLOP_PX` (12) of where it landed, with no second finger during the gesture and the touch not cancelled. |
| `drag_started(screen_pos)` | A single finger moved past the slop; the position is where it landed. |
| `dragged(screen_pos, screen_delta)` | Each further move; the first carries the delta from the press. |
| `drag_ended(screen_pos)` | The dragging finger lifted, or a second finger landed. |
| `pinched(factor, screen_pos)` | Two fingers: the ratio of their distance to the previous one, at their midpoint. Also the mouse wheel (`WHEEL_ZOOM_STEP` 1.12 per notch) and the trackpad magnify gesture. |
| `panned(screen_pos, screen_delta)` | Two fingers: the midpoint's movement. Also the trackpad pan gesture (`InputEventPanGesture`, scaled by 8 and negated). |

Once a second finger lands, the rest of that gesture can never become a tap or a drag
(`_multi_touch`). A drag that began on the world keeps the drag events even when the finger
passes over a HUD panel: `_input` (which runs before the HUD) catches `InputEventScreenDrag`
for a finger it is already tracking and marks it handled.

Out of the tree (main.gd takes it out for the system map and for a battle) it hears no event, so
a finger down when it left would never be released and the next touch would count as a second
finger. It forgets every finger, and any drag or multi-touch state, on `_exit_tree` and
`_enter_tree` (`_reset`), so the first touch after it comes back is a gesture of its own.

## The system view (`system_view.gd`)

`SystemView`, a `Node3D`, is the system map's scene (`hud.md`, **System map**), made once by the map
and swapped into the main viewport in the base's place while the map shows (`main._show_system`), as
a battle's view is. It holds:

- its `camera`, a `SystemCamera` (below), whose `environment` is, from the view's first entry into
  the world, a copy of the world's (the base's ambient light and tonemap) clearing to
  `SpaceBackdrop.SPACE` instead of the base's sky, which is drawn for the base's orthographic angle. A
  copy, not a new `Environment`: the planets then draw with the shader variants the base compiled,
  where a new environment cost a first frame of about 85 ms;
- one `DirectionalLight3D` along `PlanetModels.SUN`, as strong as the base's key light, with a
  shadow as the base's has (a light with none cost another 85 ms compile), though nothing casts one:
  every planet's body has its casting turned off as it comes;
- the backdrop (`backdrop`, `SpaceBackdrop.make(7, 45)`); a new set of targets (a scan) turns it to
  that set's own sky (`sky_seed(targets)`, the outposts' seeds folded in order, which the sector's
  seed and epoch made; `SpaceBackdrop.set_seed`, its uniforms alone), at once as the change-over
  starts, so a scan always takes the same seed and another scan another, laid out for its first
  framing (below); `frame_sky(focus, distance,
  view)`, which the map calls whenever it frames the whole system, lays the set's sky out round the
  home planet as that first opening view sees it (later framings leave it be) and sizes the quad to
  what the camera can see at its widest zoom anywhere in the pan's bounds (`SpaceBackdrop.reach_for`);
- the home planet at the origin and a planet a raid target, outpost or player, at its place (`place.x` on world x,
  `place.y` on world z, `place_of`; `reach_of` is a target's reach, `RaidTarget.reach`);
- its own `WorldInput`, `input`, whose gestures the map turns into pans, zooms and taps, so the
  base's input never sees the system's touches.

**Building the planets.** `show_planets(cc_level, targets, animate)` keeps the planets of the targets
that stand (the same id and cleared flag, and for a player the same Command Center, place, size and
hue) and the home planet while the level does; what is missing is built off the
main thread: one `WorkerThreadPool` task (`BuildJob`) runs `PlanetModels.home_data` and
`target_data` (a player's `player_data`) for it (about 70 ms for all seven, which a pool spreading them would not shorten), and
`collect()`, which the map calls every frame it is open, makes their nodes on the main thread once
the task has finished (`PlanetModels.node`, a fraction of a millisecond each). Opening, the task
runs while the star map's line grows, about a quarter second before it opens (`SystemMap.OPENS_AT`);
a planet not in by then pops in as it arrives. A set of other outposts (a scan) changes over when `animate`: the old planets shrink out
(`CHANGE_OUT`, 0.22 s, one tween each) and the new pop in (after `CHANGE_OUT`, over `CHANGE_IN`, 0.3
s, overshooting). With the same outposts, only the players who left, came or changed change over so,
and the sky and the outposts' planets stay. A call while a task runs waits for it, then builds what is still missing; a
task's result for an older call is dropped. `is_changing()` says whether a build or a change-over
is under way, and `finish_change()` (and `finish_build()`) ends it at once, waiting for the task,
for the harness. Freed, the view waits for a task running. `targets`, `planets` (null until built)
and `home` are readable.

## SystemCamera (`system_camera.gd`)

A `Camera3D` that looks down on the system's plane (y = 0) at a fixed tilt and never rotates:
pitch -60 degrees (`PITCH_DEG`), from `distance` back along its own axis from `focus`, the plane's
point it looks at. The projection is one switch, `PERSPECTIVE` (true): perspective with a vertical
field of view of 30 degrees (`FOV_DEG`), narrow so a planet at the screen's edge stays round (a
sphere θ off the axis projects 1 / cos θ long, under 1.12 at a 20:9 screen's corners), or
orthographic of the same framing at the focus. Every framing is worked out by hand for either
(`project`, `screen_radius`, `fit`, `centre_at`), so nothing above it knows which.

| Member | What |
| --- | --- |
| `focus`, `distance` | Kept inside `bounds` (world x/z) and between `min_distance` and `max_distance` by every move, or inside what `allow` lets it reach. |
| `setup(bounds, closest, widest)` | The pan's bounds and the zoom's range. |
| `place(focus, distance)` | Puts the view there at once, ending any ease or glide. |
| `allow(point, nearest, farthest = 0)`, `relax(seconds)`, `settle(focus, distance, seconds)`, `is_widened()` | A framing past the limits set up (a selection's: a planet at the edge framed beside the sheet, a small one nearer than the closest zoom; the view as it stood when the players changed and the limits drew in) allowed, kept apart from the limits; `settle` eases to a framing inside them and drops it as `relax` does; `relax` eases the view back inside them and then drops it (a finger taking the view meanwhile leaves the relax owed, run when it lets go); `setup` drops it too. |
| `ground_point(screen_pos) -> Variant` | Where the screen point's ray meets the plane, a `Vector3`, or `null`. |
| `pan(screen_pos, screen_delta)` | The plane under the finger follows the finger; outside a held drag (two fingers, a trackpad) it ends an ease or a glide. |
| `zoom_at(factor, screen_pos)` | `factor > 1` zooms in; the plane's point under `screen_pos` stays put; it ends an ease or a glide (a drag that a second finger turned into a pinch let go into one). |
| `hold()`, `release()` | A drag started and ended: while held the pan's speed is tracked from the drag's own pans only (a pinch's pans never count); let go, the view glides on at that speed, dying exponentially (`GLIDE_DECAY` 7 a second, at most `GLIDE_MAX` 30 units a second, stopping at a bound along its axis). |
| `ease_to(focus, distance, seconds)`, `is_easing()`, `finish_ease()`, `stop()` | A smoothstep ease to a framing; a pan or a pinch ends it. |
| `heading() -> Vector4` | The view it eases to, or is at (focus x, z and distance as x, z and w). |
| `is_resting()` | No ease under way, no finger holding the camera and no glide after a drag: what the system map waits for before it fits the sky's far features. |
| `project(point, focus, distance, view)`, `screen_radius(...)` | A point's screen position and a sphere's screen radius were the view there. |
| `fit(centres, radii, room, view, below = 0, nearest = -1)` | The view (focus x, z and distance as a `Vector4`) that frames those spheres as large as they fit inside `room`, centred, each with `below` pixels kept under it, no nearer than `min_distance` (or `nearest` when given). |
| `centre_at(point, spot, distance, view)` | The focus that puts a plane point at a screen point. |
| `distance_filling(radius, share)` | The distance at which a sphere at the focus fills that share of the screen's height. |
| `revision` | Counts every move, so the screen lays its labels out again only when the view changed (the screen processes after the camera, `process_priority` 1, so it lays them on the move of the frame it draws). |

It processes only while it eases or glides (or a finger holds it, to track its speed), and
allocates nothing then.

## PlacementController (`placement_controller.gd`)

The only game-layer code that calls `BaseState.apply()`. It interprets the gestures above as
camera moves, selection, placement, wall painting and building moves, and scrolls the camera
while a drag nears the screen's edge.

| Member | What |
| --- | --- |
| `state`, `base_view`, `camera`, `sound` | Set by `main.gd`; `sound` plays a base sound by key (`main._base_sound`, quiet while a battle runs). A tap that selects a building not already selected plays its category's voice (`Sounds.select_key`); the ghost, or a dragged building, ticks on every move to another cell (`ghost_tick`, `ghost_tick_low` over a spot it cannot take; the wall brush's moves are quiet), starting quiet on its first cell; a place applied plays `place_ok` and, 0.2 s later (`PLACE_TO_BUILD`), `build_start`, every wall placed `wall_paint` (its cooldown spacing a fast stroke into a ratchet), a building lifted `drag_pickup` and set down `drag_drop` (not a refused move, whose toast buzzes), and an upgrade applied `build_start` (`audio.md`). |
| `clock: Callable` | Returns the unix time in seconds for every command it applies; `main.time_source.now`, which the harness's clock overrides under the harness. |
| `selected_id` | The selected building, `0` for none. `select(id)` updates the view's selection tile and emits `selection_changed`; a change of selection ends a building drag in progress with no move (a second finger can press Close or Reset base). |
| `placing_type` | The type being placed, `""` when not. `is_placing()`, `ghost_is_valid()`, `ghost_cell()` (the ghost's top-left cell, the brush's while painting). |
| `is_painting()` | Placing the type `PAINT_TYPE` (`"barrier_wall"`): the ghost is a brush (**Painting walls**). |
| `is_dragging()` | A finger is dragging: the camera, the ghost, a building or the wall brush. |
| `signal selection_changed`, `signal placing_changed` | Selection changed; placement began, ended or the ghost moved. `main.gd` refreshes the HUD on the first and calls `hud.refresh_placing` on the second (`hud.md`, **Refresh**). |
| `signal command_failed(error)` | A command returned an error code; the HUD shows it as a toast. |
| `signal command_applied(command, at)` | A command of the player's was applied: every one goes through the private `_apply`, which emits it. For a server to hear of (`online.md`). |
| `apply_online(command)` | Applies a command the server sent, with no `command_applied`; returns the error code. |

**Placing** (`begin_place(type)`): any placement is cancelled and the selection cleared; a
`BuildingView` with id 0 is created as the ghost (level 1's model), lifted, and the ground's
cell grid is shown (`BaseView.set_grid_highlight`); its starting cell is the footprint
centred on the screen centre's ground point (the grid centre when the centre is off the ground),
moved to the nearest free spot searching outward in square rings (`_find_free_cell`). While
placing (walls are painted instead, below), a tap moves the ghost so the footprint is centred on
the tapped cell, and a drag that starts on the ghost carries it (with the grab offset); a drag
elsewhere pans. Every move (`_set_ghost_cell`) clamps the cell into the grid, asks
`state.check_place` and colours the footprint VALID or INVALID, and emits `placing_changed`.
`confirm_place()` applies `{"op": "place", "type", "cell"}` at `clock.call()`, and on success
ends placement and selects `state.last_added_id`; on failure emits `command_failed`.
`cancel_place()` ends a ghost or paint drag in progress (a second finger can press Cancel or
Done), frees the ghost and dims the grid again. `refresh()` re-checks the ghost after the state
changed (resources, builders).

**Painting walls.** `begin_place(type)` of `PlacementController.PAINT_TYPE` (`"barrier_wall"`,
a Defence card, one cell by data) enters paint mode: the ghost is a brush. Painting is keyed on
that type id in the game layer, not on data, until a wall flag in `buildings.json` (a schema
change) is needed, as the battle sim will need one. A tap
places a wall on the tapped cell at once, through the same `place` command, and moves the brush
there. A one-finger drag that starts on the grid is `Drag.PAINT`: it places a wall on the cell
it starts on, then on every cell the finger crosses, walking the straight line between two drag
events one orthogonal step at a time (`_paint_to`), so a fast drag leaves no gap and a diagonal
one is a staircase of touching walls. A drag that starts on the terrain around the grid pans,
and a two-finger pan still pans. A taken cell is skipped quietly (`blocked`); any other failure
(`insufficient_resources`, `limit_reached`) emits `command_failed` once a stroke, not once a
cell, and painting stays on, so the next stroke may succeed. The brush stays at the last cell
the finger reached. The cell under it is usually the wall it just placed, so its footprint
follows `check_can_build(type)`, not `check_place`: VALID while another wall can be built,
INVALID when out of metal or at the count limit; `ghost_is_valid()` reports the same while
painting. New walls are not selected. There is nothing to confirm: `confirm_place()` (the HUD's
Done) and `cancel_place()` both end the mode, and the walls stay.

**Selecting and moving.** A tap on a building selects it, a tap on empty ground deselects. Only
the selected building can be dragged (as in Clash); a drag on anything else pans the camera. A
building drag re-syncs the view as it starts (so a lifted wall leaves the merged wall mesh at
once, **Walls**), lifts the view, follows the finger with the grab offset, clamps into the grid
and colours the footprint by `state.check_move`; on release, if the cell changed, it applies
`{"op": "move", "id", "cell"}` and then re-syncs the view (which also drops a failed move back).
`upgrade_selected()` applies `{"op": "upgrade", "id"}`.

**The army's commands.** `train(id, unit)` applies `{"op": "train", "id", "unit", "count": 1}`,
`cancel_training(id, unit)` `{"op": "cancel_training", "id", "unit"}` and `research(unit)`
`{"op": "research", "unit"}`; the Foundry's, `make(id, ability)` `{"op": "make", "id", "ability",
"count": 1}`, `cancel_making(id, ability)` `{"op": "cancel_making", "id", "ability"}` and
`research_ability(ability)` `{"op": "research", "ability"}`; each at `clock.call()`. Unlike the other commands they return the
error code (`""` on success) instead of emitting `command_failed`, so the caller words the
result: `main.gd` connects the HUD's training and research panels to them and toasts the outcome
(`hud.md`, **Training panel**, **Making panel**, **Research panel**).

**The expedition's commands.** `scan()` applies `{"op": "scan"}` (the system map's Scan) and
`raid_result(setup, result, expedition)` an expedition battle's end: `{"op": "raid_result",
"battle"`: the setup with the sim's accepted commands, `"result"`: the rest of `BattleSim.result()`,
`"expedition"`: `{"epoch", "index"}`, `"battle_rules"`: the battle's and the generator's stamps main.gd worked out at boot
(`PlacementController.expedition_rules`; `battle.md`, **The rules' stamp**)}, applied once rather than checked first, since the check lays
the field out again (`expeditions.md`). Both at `clock.call()`, and both return the error code for
`main.gd` to toast (`battle-view.md`, **Expeditions**).

Pinches go to `camera.zoom_at`, two-finger pans and camera drags to `camera.pan`.

**Edge scroll.** A still finger sends no events, so the controller keeps the last finger
position of a `Drag.GHOST`, `Drag.BUILDING` or `Drag.PAINT` drag and runs `_process` only while
one is active (`set_process`, off in `_ready` and when the drag ends). Each frame, with the
finger within `EDGE_MARGIN` (8%) of the viewport's shorter side from an edge, the camera's
focus moves toward that edge's side through `camera.nudge`, so the view reveals what lies beyond
it: the depth into the margin (0 at its inner side, 1 at the edge, per axis, so a corner scrolls
diagonally) times `EDGE_SCROLL_SPEED` (0.6) viewport widths a second, a screen distance turned
into a ground offset, so the speed scales with zoom.
When the cell under the finger changes, the drag is followed again through the drag-event path
with a zero delta, so the ghost, the lifted building or the brush stays under the finger as the
world slides (and the brush paints the cells it reaches). A frame where that cell is unchanged
calls nothing in core and allocates nothing.

## BaseView (`base_view.gd`)

Draws the base and owns the cell ↔ world mapping: 1 cell = 1 world unit, the grid centred on
the origin, cell (x, y) on world (x, z).

| Method | What |
| --- | --- |
| `cell_to_world(cell, size)` | The world centre of a footprint whose top-left cell is `cell`. |
| `world_to_cell(point)` | The cell under a ground point (floor). |
| `footprint_cell_at(point, size)` | The top-left cell of a `size` footprint centred as closely as possible on a point (round). |
| `area()` | The buildable area as a `Rect2` in world x/z; the camera's bounds. |
| `sync(state)` | Makes `views` match `state.buildings`: frees views whose building is gone, changed type or has a new finished level (except the `dragging_id` view, which keeps its model until it is dropped), first handing a view's construction drone to the base view (`release_drone`) and, once the views are made, telling it to leave over the new view's site (`site_height()`) and emitting `building_finished(id)` (a view replaced with its drone is a construction finished; `main.gd` plays `build_done`), creates missing ones, pushes `show_status` to each, and for all but `dragging_id` sets the position, un-lifts, and shows the SELECTED tile on `selected_id`. Last it brings the merged wall mesh up to date (`_sync_walls`, **Walls**). While the state, its `buildings_revision` (`core-economy.md`), `selected_id` and `dragging_id` all stand since the last full pass, a sync only counts the busy buildings' labels down (`show_status`) and returns; it builds no array or dictionary either way. |
| `walls` | The `WallMesh` that draws every finished wall but the dragged one. |
| `set_grid_highlight(on)`, `is_grid_shown()` | Shows the ground's cell lines (`GRID_LINES_PLACING`) or hides them (`GRID_LINES`, 0). `PlacementController._show_grid` derives it from its own mode: shown while placing (the ghost or the wall brush) or while a building is dragged to move it, hidden otherwise; a selection or the open build panel alone does not show it. |
| `clear()` | Frees every view (used when the state is replaced). |
| `terrain`, `boundary`, `rocks`, `outcrops` | The scenery's body instances, each with its ink outline beside it (`terrain_outline`, `boundary_outline`, `rocks_outline`, `outcrops_outline`), which casts no shadow. |
| `craters`, `mesas`, `outcrop_spots` | The terrain's craters as (x, z, radius) and mesas as (x, z, radius, top height), and each crystal outcrop's centre on the ground. |
| `cones`, `liquid`, `props`, `props_outline`, `prop_spots` | A planet's land's (`art-style.md`, **A planet's land**): its volcanic cones as (x, z, radius, height); its liquid's mesh (null without one); its props' merged body and outline (null without them) and each prop's spot as (x, z, footprint radius, its index in the kind's props). |
| `mesa_profile(k, turn)`, `mesa_ledges`, `mesa_indices` | Mesa `k`'s profile `turn` radians round it, as (distance from its middle, height) from the top's inner ring through the rim (`MESA_RIM`) and the wall's rings to the fillet (from `MESA_FILLET_TOP`), which the mesh and `terrain_height` share; each mesa's ledge as (start, length, step out); and each mesa's triangles in the terrain body's index array as (first index, end), for the harness. |

`setup(size, landscape_seed = SCENERY_SEED, ground = null, land = null)` builds the ground and the scenery once; the terrain,
the rocks and the outcrops are drawn from `SeededRng.new(landscape_seed)` in that order: the base's
from `SCENERY_SEED` (7), so every player's base sits in the same landscape, and a battle's field
from the battle's seed (`battle-view.md`); `scenery_seed` keeps it. They are coloured by `ground`, a
`GroundPalette` (a raid's target planet's), or the home's roles when null; `palette` keeps it. The land
is `land`, a `Biome` (a raid's target planet's, by its kind: its relief, features, liquid, ground
pattern and scenery's counts; `art-style.md`, **A planet's land**), or the home's when null; `biome`
keeps it. How each looks is in `art-style.md`, **Environment**:

- **The ground**: a `PlaneMesh` of the grid's size, flat at y = 0 (the camera picks against that
  plane), with `ground.gdshader` on the field texture (`assets/textures/field.png`, an atlas of
  four tiles loaded as an `Image` and mipmapped here) and the field's colour roles: one seamless
  plain, laid with the tiles each turned its own way, with inked craters, pits, pebbles, shards and
  cracks lit from `SUN_ACROSS`, and a cell grid whose `line_strength` is 0 by default and 0.45
  while building, its outermost line along the field's edge; `grid_size` and `sun_across` are
  uniforms.
- **The perimeter** (`boundary`): a concrete kerb round the field, `CURB_GAP` (1.1) outside its
  edge, far enough that no pylon covers a field cell from the camera, with a pylon every four
  cells and one at each corner, `CORNER_PYLON_OUT` (0.9) further out on a concrete footing, and a low rail-and-hologram fence
  between them (`art-style.md`, **Environment**); its body casts a shadow.
- **The terrain**: one smooth-shaded, indexed `ArrayMesh` from the field's edge out to
  ±`TERRAIN_EXTENT` (104), on a lattice of 1 unit within `TERRAIN_FINE_REACH` (54) of the centre
  and of `TERRAIN_COARSE` (2) beyond, drawn by `terrain.gdshader` (`MaterialKit.terrain()`,
  given the ground's field texture), whose inner edge lies on the field's at y = 0, so the two
  meet with no seam; it is flat out to `TERRAIN_FLAT` (2.4), past the kerb, reaches its relief
  between 4 and 11 units out, wandering along the edge, and is roughened by a low rubble from 2.4
  out.
  Its craters, mesas, channel and dunes are placed from the seed; each mesa is a flat top with a
  jagged rim, a rough wall and a fillet into the ground of its own, following its outline, over
  the lattice's ground with the cells under it left out, its jags, roughness and ledge drawn from
  a generator of its own so the rest of the scenery keeps its places; it has its ink outline, receives
  shadows and casts none. `terrain_height(x, z)` is its height function, which the harness
  marches the view's rays over, and `blend_end(x, z)` how far out from the field its relief is full
  there, which the harness checks wanders along each side. At the widest zoom it fills the view
  with the focus anywhere on the grid on every aspect up to about 2.87:1 (a 19.5:9 phone is
  2.17:1); beyond that the sky shows.
- **The rocks**: the biome's count (`Biome.rocks`, the home's 88) of chamfered rocks, some stacked, on the terrain clear of the
  curb (those that would meet a mesa left out), and the biome's count (`Biome.rubble`, the home's 44) of small ones strewn round the field 2.4 to 7.4 units out, all in one
  mesh with its outline.
- **The outcrops**: six to ten clusters of glowing crystal shards in one mesh with its outline,
  never within `OUTCROP_GAP` (4) of the field.

## BuildingView (`building_view.gd`) and BuildingModels (`building_models.gd`)

A `BuildingView` is one building's visual: the model for its finished level, the construction
site and the scaffold's pad and posts while it is busy (`art-style.md`, **Construction site**), a
footprint tile (`Footprint.NONE / SELECTED / VALID / INVALID`, the
last three translucent cyan, green and red, the red one drawn over whatever stands on the spot), and a billboard `Label3D` timer ("Building 10s",
"Lv 2 1m 00s") shown while busy, in the HUD's Lilita One (`Hud.BODY_FONT`, the same resource) and
text colour with an ink outline about 2 px wide at the starting zoom; while a drone works over the
site it is raised, when the drone is spawned, to `LABEL_OVER_DRONE` (0.5) above the highest point
the drone reaches (`ConstructionDrone.ceiling()`), so it never overlaps its flight, and
`set_lifted` passes the lifted or lowered `site_height()` to a working drone (`set_site_top`) and
places the label again. A wall drawn
by the merged wall mesh hides its model (`set_merged(true)`, **Walls**) and keeps the rest; `is_model_visible()` says whether the view
draws its own model. `setup(id, type, level, size, tier)` builds it for one level (level 1's
model while the level is 0) and that level's tier (`BuildingModels.tier_of`, which `BaseView` and
the placement ghost call with the state's catalog); `building_level` records it, and `BaseView.sync` replaces the view when
the finished level changes, so a building mid-upgrade shows its current level until the upgrade
finishes, its site showing the next level rising. `show_status(level, busy, target_level,
seconds_left, total_seconds, target_tier)` is what `BaseView.sync` pushes each tick, the build's
whole time and the next level's tier with it (`BaseView._show`); the busy label's text is set only when its target or its seconds changed. `set_lifted(true)` raises the model by 0.35 while it is dragged or is the ghost. A
selected or dragged view's outlines turn gold; the placement ghost keeps plain ink outlines, and
its body takes the valid or invalid tint through `set_ghost(valid)` (`art-style.md`, **View
states**). The nodes carrying `BuildingModels.MOVE_META` (a `Motion` each) are collected once
in `setup`; while the building is finished and idle, `_process` sets each one's transform from
`Motion.transform_at(Motion.clock(), rest)`, without allocating, on the clock the shaders' effects
run on (`art-style.md`, **Animation**, **One clock**); during an upgrade they hold their last
pose and on resuming snap to the clock's (the surface effects keep running). Those nodes are only
the parts that need the view's state (an aiming head, what rides it, a marching figure): the idle
parts are folded into the body and moved by the shaders, held through copies of the view's
materials with the hold set (`MaterialKit.moving`) while
the building is busy, disabled or lifted, set once a change (`art-style.md`, **Folded parts**). A view with
no moving node turns processing off in `_ready`, so walls, traps and a building whose parts all
folded cost nothing per frame.

While the building is busy a `ConstructionDrone` works over the site (`art-style.md`,
**Construction drone**): `show_status` creates one the first time it reports `busy` with none
there, over the site's model (an instant build is never busy and gets none), and tells it to `leave(site_height())` once it reports the building
not busy. The view turns processing on while it has a drone and drives it from `_process`
(`advance(delta)`); when the drone has left and freed itself the view drops it and processes
only if something moves. A finished level replaces the view, so `BaseView.sync` first calls
`release_drone`, which re-parents the drone to the base view, where it keeps its place in the
world and drives itself; once the new view exists, `sync` tells it to leave over that view's
site (`site_height()`, the top of the site's model while it is busy, else the model's, raised by
its lift while it is dragged), so its climb starts clear
of the finished model, and it frees itself after its climb; the new view plays the finish
(`play_finish`, `art-style.md`, **Construction site**). `drone()` returns the view's drone
(null when none), for the harness. `BaseView.clear()` frees the drones with the views.

`BuildingModels.create(type, level, size, tier)` returns a `Node3D` holding the static body and its
ink outline, and up to three moving parts, four at the Crown tier (the model table in `art-style.md` names each
type's: dishes, radars and gyro rings that spin, heads and launchers that scan, press arms,
doors and cranes that slide): the idle ones folded into the body and its outline, the rest with
their outlines each under a pivot node carrying `MOVE_META`:
at most eight `MeshInstance3D` (ten at Crown), half of them at most outlines that cast no shadow
(`art-style.md`, **Animation**).
The models are built in code, one per type and level of the 33-type roster, each type's in its
category's file under `src/game/models/` but the wall's, which has a file of its own
(`walls.gd`) although the wall is a defence type; `MODELS` gives each type the footprint its
models are built for and its level count. A level above that shows the top model, a catalog size
other than the footprint scales the model, and an unknown type gets a hull block with a hazard
stripe and one warning. `tier_of(catalog, type, level)` is the tier a level is built for
(`art-style.md`, **Tiers**), which every caller passes. Meshes are built once per type, level
and tier and cached in a static dictionary, so a level shown as its type's top model is painted
for its own tier; the nodes are per view. `create_scaffold(size)` is one cached, outlined model in
hazard stripes; `create_drone()` and `create_drone_effect(part)` build and cache the
construction drone and its laser's beam and flare the same way. How a
model is built and what it must keep (the contract, the budgets, the vocabulary) is in
`art-style.md`, **Models**.

## Walls (`wall_mesh.gd`)

Finished walls are not drawn one model each: they are one merged mesh, a `WallMesh` that
`BaseView` owns, in which each wall is the piece of its level and neighbour mask, a post plus a
half-segment toward each orthogonal neighbour that is also a finished wall (the pieces, the mask
bits and the look per level are in `art-style.md`, **Walls**). Two adjacent walls meet on their
shared edge and each draws its own level's style, so a painted line reads as one barrier and
corners, T-junctions and crossings close. Walls connect four-connected, at any levels, never
diagonally; where a neighbour's solid segment stands lower (`solid_top` in `art-style.md`,
**Walls**: by height, so a level 5 wall's low slab is the lowest), the piece's segment towards it
ends in an outlined step (its lower mask). A wall under upgrade keeps its finished
level's piece.

| `WallMesh` member | What |
| --- | --- |
| `body`, `outline` | Its two `MeshInstance3D`: the pieces' bodies and their ink outlines. The outline casts no shadow. |
| `draws(building)` | Static: whether the merged mesh draws a building, a wall (type `PlacementController.PAINT_TYPE`, `"barrier_wall"`, 1x1) with `level >= 1`. |
| `rebuild_cells(catalog, levels)` | The same from a map of wall levels by cell, for a caller with no `BaseState` (the battle's field, whose walls fall); `rebuild` collects its map and calls it. |
| `rebuild(state, skip_id)` | Collects every wall `draws` accepts but `skip_id`, computes each one's mask from the others' cells and its lower mask from their solid tops, and appends each piece's body and outline arrays, moved to its cell, into one `ArrayMesh` for each. The copy is the engine's bulk calls (`Transform3D * PackedVector3Array`, `append_array`), nothing per vertex in script. |
| `mask_at(cell)` | The mask of the wall drawn on a cell at the last rebuild, `-1` when none is. |

`BaseView.sync` ends with `_sync_walls`: every wall view the mesh draws gets
`BuildingView.set_merged(true)`, which hides its model but keeps the footprint tile, the label
and the lift; then the walls drawn, each `(x, y, level)` packed into an int in id order, are
compared entry by entry with the last rebuild's, kept in one `PackedInt64Array` rewritten in place
(no array built per sync), and the mesh is rebuilt only when they differ (a
wall placed, moved, upgraded or lifted), never on the one-second tick alone. The rebuild is
deferred to the end of the frame, so a fast paint stroke that places several walls in one drag
event rebuilds once. The dragged wall (`dragging_id`) is the exception: the mesh skips it and
its view gets `set_merged(false)`, so its own post follows the finger, lifted with gold outlines
like any dragged building, while its neighbours lose their joints. The drag's start re-syncs the
view (`PlacementController`, **Selecting and moving**) and the drop's sync adds it back. A
selected wall's gold outlines belong to its hidden model, so a merged wall shows its footprint
tile only. The merged mesh costs a fixed handful of draw calls (the body, the outline, the
body's shadow) however many walls there are.

## Format (`format.gd`)

Display formatting shared by the views and the HUD: `amount(12345)` → `"12,345"`; `short`, the
meters', as `amount` below a million, then `short(1250000)` → `"1.2M"`, `short(4000000)` →
`"4M"`, `short(1200000000)` → `"1.2B"` (one decimal, cut, its `.0` dropped);
`compact`, for a row with little room (a build card's cost row that does not fit in full), in
thousands, millions and thousand millions with one decimal like `short`, but rounded up to the next
tenth, so a cost never reads cheaper than it is: `compact(250)` → `"250"`, `compact(1050)` →
`"1.1K"`, `compact(2500)` → `"2.5K"`, `compact(10000)` → `"10K"`, `compact(999999)` → `"1M"`;
`duration(75)` → `"1m 15s"`, `duration(4000)` → `"1h 06m"`, `duration(66600)` → `"18h 30m"`,
`duration(237600)` → `"2d 18h"` (days from 24 hours, the hours under them cut); `ago(300)` →
`"5m ago"`, how long ago in its largest unit alone (`"Just now"` under a minute); `cost({"metal": 150}, catalog)` →
`"150 Metal"`, each resource named by `catalog.resource_name`, an empty cost → `"Free"`.
