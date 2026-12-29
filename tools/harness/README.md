# Harness

A scripted driver for behavior checks: it boots the real game scene on an isolated save,
runs a scenario that acts on it the way a player does, and writes a log and screenshots.
It is how a developer or reviewer verifies a change in a clone without touching the real
save, and how the coordinator sees a change without clicking through it. It is not a test
runner: logic has tests under `test/`; the harness checks what the tests cannot, the wiring
between `src/core`, `src/game` and the scene.

- `driver.gd` — a `SceneTree` script (`HarnessDriver`). Boots `scenes/main.tscn`, installs
  the harness clock, runs one scenario, writes `log.txt` and the screenshots, quits with
  exit code 0 when every check passed.
- `scenario.gd` — `HarnessScenario`, the base class every scenario extends: `run(main)` plus
  the helpers below.
- `scenarios/*.gd` — one scenario per file, named by its file: `place_and_build.gd` is the
  worked example.
- `online_scenario.gd` — `OnlineScenario`, the base of the scenarios that raid other players: the client's
  news, waiting for it, the two bases brought in step, a raid begun and fought, and what a pair shares.
- `server_link.gd` — `HarnessServer`, a driver's line to the loopback server: the shared clock, and
  killing the server.
- `run_pair.sh` — runs one or two scenarios on the loopback server (**On the loopback server**).
- `run.sh` — the wrapper that imports the project, picks the output directory and the save
  file, runs the driver and fails on any script error.

## Running

```
tools/harness/run.sh place_and_build                 # headless: logic checks only
tools/harness/run.sh place_and_build --rendered      # a window; screenshots are saved
tools/harness/run.sh place_and_build --rendered --show # the window open and on top, not minimized
tools/harness/run.sh place_and_build --rendered --keep-focus  # Godot keeps the keyboard it takes
tools/harness/run.sh sounds --rendered --audible      # a rendered run that plays its sounds
tools/harness/run.sh place_and_build --out <dir>     # output elsewhere
tools/harness/run.sh place_and_build --timeout 60    # fail if still running after 60 s
tools/harness/run.sh                                 # lists the scenarios
```

`GODOT` names the engine binary; without it, `godot` on `PATH`, then the macOS app bundle.
Output goes to `tools/harness/out/<scenario>/` (gitignored) unless `--out` says otherwise:
`log.txt`, `NN-<name>.png` per screenshot in a rendered run, and `base.json`, the run's
save file. The directory is emptied before each run, so every run starts from a new base
laid out from `data/rules.json`.

**Headless** (`--headless`, the default) renders nothing: `screenshot()` logs that it was
skipped and the run checks logic only. It is the mode for a gate-style check, and any number
of headless runs may go at once. Every run uses the engine's Dummy audio driver, so nothing
reaches the speakers while agents test (the harness observes plays through `main.audio`); pass
`--audible` to a rendered run to hear it. **Rendered** (`--rendered`) opens the game window at the
project's 1280x720 and saves each screenshot from the window's viewport texture.

A rendered run goes on while the person at the machine works in other apps, so its window keeps
out of the way and it gives the keyboard back:

- **The window is minimized** as the driver starts (`--hide-window`, which `run.sh` passes): it
  shows for a fraction of a second as Godot opens it, then folds into the Dock. `--show` keeps it
  open and on top (`--always-on-top`) instead, for watching a run.
- **Every frame is drawn, seen or not.** Godot's main loop stops drawing a window that cannot be
  seen (minimized, covered, or on another Space) and sleeps between frames instead, which would
  leave the viewport texture, and every screenshot after it, on the last frame drawn. The driver
  turns that sleep off (`OS.low_processor_usage_mode_sleep_usec`) and adds a node, `Drawer`, that
  processes last in each frame and forces a draw (`RenderingServer.force_draw(false, delta)`) on
  every frame after one the main loop left undrawn; a frame the main loop draws is never drawn
  twice. A hidden run therefore draws every frame at about a shown run's rate, and gives the same
  shots, strips and verdicts. Motion in a strip advances by the real clock either way: the
  shaders' animation reads `anim_time` (`main.gd`), not the engine's `TIME`, and the forced draw
  passes the frame's delta, so `TIME` would advance too.
- **The keyboard goes back.** On macOS Godot makes itself the frontmost app at launch and again
  during a run. `run.sh` samples the frontmost app every 0.1 s (`lsappinfo`, which needs no
  permission) and, whenever it is the run's Godot (by pid), activates the app that was frontmost
  before: the one at the run's start, or one the person brought to the front since. Apps are
  told apart by pid and activated by pid (`NSRunningApplication` through `osascript`'s
  Objective-C bridge, which sends no Apple Events and needs no permission), so an app the person
  quit during the run is not relaunched. Only an app with windows (`ApplicationType`
  Foreground, not the menu bar or a system agent) is one to return to, and never a Godot: not
  this run's, nor the coordinator's or another lane's. Godot holds the focus for a sample at
  most, and the person's app is frontmost at the end. `--keep-focus` lets Godot keep it, for a person who wants to use the window. Elsewhere
  the watcher does nothing.
- At most two rendered runs happen on a machine at once (decided 2026-12-23;
  `HARNESS_RENDER_SLOTS` sets another number): `run.sh` holds one of two lock directories,
  `${TMPDIR:-/tmp}/space-game-harness-rendered.lock` and the same with `.2` (made with `mkdir`,
  which is atomic), for the run and removes it on exit, a failure or an interrupt. A rendered
  run that finds both held prints that it is waiting and polls every two seconds for up to
  twenty minutes, then fails; a lock older than fifteen minutes was left by a run that died and
  is taken over. A lane just runs `run.sh` and waits. Headless runs take no lock. A check that
  measures real frame times can read slower with another rendered run beside it: rerun it when
  no other rendered run is going before calling it a failure.
- A rendered run fails when any screenshot is byte-identical to any earlier one, so frames that
  stop being drawn part-way are caught. A shot meant to show that nothing changed is taken with
  `screenshot(name, true)`: the log line ends in `(may repeat)` and `run.sh` exempts it.
- A rendered run fails when a screenshot, or any frame of a strip, is one color all over at
  each point of a 32x18 grid (the driver's `BLANK_PROBES`): a black or blank frame, one never
  drawn.

What still wants the window shown: watching or using the game (`--show --keep-focus`), and reading
a frame's cost. A hidden run's frames are drawn by the driver inside the frame's processing and
never presented to the screen (no buffer swap), so the frame times `profile` and `battle_view`
measure are best read from a `--show` run; their counts (draw calls, primitives) are the same.

A run exits 0 only when every `check()` passed, Godot logged no `SCRIPT ERROR` and no `SHADER
ERROR` (a shader that does not compile, which only a rendered run compiles), and no rendered
screenshot repeats an earlier one unless it may or is blank. The last lines of `log.txt` are `HARNESS PASS:
<scenario>` or `HARNESS FAIL: <scenario>, N failed check(s)` followed by each failed check. A
scenario that does not parse ends the run at once with `HARNESS FAIL: <scenario>, script failed
to load` and exit code 1. A watchdog ends a scenario still running 300 seconds after it started
(the driver's `HARNESS_TIMEOUT_SECONDS`; `--timeout <s>` sets another) with `HARNESS FAIL:
<scenario>, timed out after N s (last check: <message>)` and exit code 1, so one awaiting a
signal that never comes cannot hang the run; the longest real run, `battle_view`, takes under two
minutes. A runtime error inside `run()` ends the scenario where it happened;
Godot logs it as a `SCRIPT ERROR`, which fails the run in `run.sh`.

## How a run is isolated

- **The save.** `run.sh` passes `--save-path=<out>/base.json` after `--`; `main.gd` reads it
  from `OS.get_cmdline_user_args()` and loads and saves there instead of `user://base.json`.
  The driver refuses a save path under `user://`. This is the only way to boot the game in a
  clone: `$GODOT --path .` without the argument opens the real save.
- **The numbers.** `run.sh` also passes `--no-cheats`. Without it, a debug build (the editor
  binary the harness runs on) applies the dev cheats (`Catalog.apply_dev_cheats`: every level
  free and built in one second at most) and the HUD shows the resources as infinite; with it,
  `main.cheats` is false and every scenario runs on the real costs and times.
- **The clock.** The driver's clock starts 1,000,000 s ahead of the device clock and moves
  only when a scenario calls `advance()`. It overrides the game's `TimeSource`
  (`docs/reference/online.md`, **Time**) before `main` enters the tree, so the base is made at
  harness time, and every command, the game's own one-second tick, the debug buttons' new bases and
  the fake backend's server run on it. A run is therefore repeatable to the second whatever the
  machine's speed.
- **The backend.** A run of `run.sh` plays on the in-process fake (`docs/reference/online.md`), its files
  `<out>/backend.json` and `<out>/device.json` beside the save. The device's id is the harness's own, so
  the account and the players simulated for it are the same in every run. The driver gives the fake no
  latency and no faults; `--backend-faults <plan>` does (`FaultPlan.parse`), or a scenario
  (`main.faults`). Requests are answered some frames later, so a
  scenario waits for the client's signals or status, never for a number of frames.
- **The settings and the sounds.** `main.gd` keeps the volumes (`Audio.settings_path`) beside a
  `--save-path` save, `<out>/settings.cfg`, never in `user://settings.cfg`. Sounds play in every
  run, on the Dummy audio driver too, so the plays are recorded and checked the same either way;
  only a rendered run with `--audible` plays them aloud. When the scenario returns, the driver shuts
  them down (`Audio.shut_down()`) and waits `SILENCE_SECONDS` (0.3 s) before it quits: a sound still playing
  at exit is reported as leaked resources, and 0.1 s was too short for a rendered run's mixer.
- **The engine's own files.** Like any Godot run, a harness run writes the `.godot/` cache
  and any missing `*.uid` files in the tree it runs in. That is why the harness, like the
  gates, is run in a lane's own clone and never in the main tree by anyone but the
  coordinator.

## On the loopback server

```
tools/harness/run_pair.sh pvp_core --bots                     # one game on a server of its own
tools/harness/run_pair.sh pvp_attack --bots                   # the attack in the game, by taps
tools/harness/run_pair.sh defenses --bots                     # raided while away
tools/harness/run_pair.sh revenge --bots                      # raids avenged, and the league's board
tools/harness/run_pair.sh league --bots                       # the league's screen, by taps
tools/harness/run_pair.sh alliance_screen --bots              # the alliance's
tools/harness/run_pair.sh alliance_chat_screen --bots         # and its chat's
tools/harness/run_pair.sh donations_screen --bots             # units asked for and given there
tools/harness/run_pair.sh garrison_raid --bots                # those units defending, lost and kept
tools/harness/run_pair.sh pair_garrison_a pair_garrison_b     # one gives, then attacks what it gave
tools/harness/run_pair.sh pair_attack_a pair_attack_b         # two games, which meet there
tools/harness/run_pair.sh pair_revenge_a pair_revenge_b       # one attacks, the other avenges it
tools/harness/run_pair.sh pair_war_a pair_war_b --bots        # two alliances at war; it takes five members a side
tools/harness/run_pair.sh pvp_core --bots --backend-faults seed=7,latency=5-40,fail=20,lose=10
```

`run_pair.sh` starts `tools/online_server.gd` (`docs/reference/online.md`, **The loopback server**) on a port the
system finds free, waits for its listening line, and runs each scenario through `run.sh --server <dir>
[--role a|b]` in a process of its own, with its own save and device. `--timeout`, `--rendered` and
`--backend-faults` go to the games; `--bots` gives the server simulated players. Output goes to
`tools/harness/out/<scenario_a>+<scenario_b>+server/`: `a/` and `b/` as from `run.sh`, and `server/` with the
store and the server's logs. A game that fails or dies ends the run at once, the other game and the server with
it. It fails when a game fails, or the server ends by itself, will not stop or logs an
error. The server is stopped on any exit, and ends by itself after an hour if the script was killed outright.

- **The clock is the server's**, one for all: a driver starts at it, `advance()` moves it and waits until it has
  moved, and the other of a pair catches up as it next hears from its partner. Nothing else moves it.
- **The two of a pair take turns by telling each other**: `tell_other(point, what)` and `await
  hear_other(point)`, files in `server/meet/`. Each waits for the other's word before a step whose order
  matters. `harness.role` is `a` or `b`; `a`'s header tells the story of both.
- **The server's side is read from its file**: `stored(main, collection, key, user)`, on the fake too, so a scenario runs on
  either. `set_faults(main, plan)` sets either's faults, for a client made anew too; on the loopback server a fault breaks the connection.
- `harness.server.kill(now())` kills the server where it stands (SIGKILL); the runner starts it again on its file, its
  port and that time.

`pair_alliance_a` and `pair_alliance_b`: one founds a closed alliance, the other finds it by its name, asks, is let in,
made an officer and put out, each learning of the other's doings from the server's push. In between a third player, a
bare connection of the second game's, asks, takes it back, asks again, is let in, made an officer and leaves. Both games
have the alliance's panel open all along, and it follows every step.

`pair_revenge_a` and `pair_revenge_b`: one attacks the other, who may avenge it, but not while the raider is about; once
they are silent it is avenged, and the revenge cannot be. After each attack both read the league's board, the two of
them alone on it with the server's points.

`pair_donations_a` and `pair_donations_b`: one asks its alliance for units, the other sees it in the room and gives, and the
first has them at once; then each game in turn is closed while the other asks or gives, and finds what happened as it starts
again. The first attacks the other with what it was lent, and the server fights the same battle.

`pair_garrison_a` and `pair_garrison_b`: one gives the other units and then attacks it, its game closed. What was given comes
out and fights; the other's game starts again on a Beacon that has lost those that fell and kept the rest, with the row in its log, and
both have the one battle.

`pair_donations_screen_a` and `pair_donations_screen_b`: the same on two screens: one presses Request, the other gives through the sheet, the first one's card
fills by itself, and an attack has the units on its deploy cards.

`pair_war_a` and `pair_war_b` (`--bots`): each game leads an alliance that it fills to five with simulated players, both search for a war of five and
meet at once. Each attacks the other's frozen base, with a new player's shield standing, and the other hears of it unasked, loses nothing
and plays the battle again; the war ends with one result seen from two sides, and each is paid once.

`pair_chat_a` and `pair_chat_b`: two in one alliance talk, each hearing the other as it is said; the server is killed and
started again, and what the first one back says is there for the second; then the second's connection alone is gone
while the first says forty lines and one more as the second has joined and not received the lines yet; after each both hold
the server's own lines, each once, and a line sent twice under one id is one line. Then the second is put out,
hears nothing more, and can neither join, send nor list.

`pair_chat_screen_a` and `pair_chat_screen_b`: the same on two screens, each with the alliance's panel open on Chat: what one types
stands in the other's list, and the second, put out with a line half typed, loses the tab and is told why.

`pair_attack_a` and `pair_attack_b`: with no simulated players the two are each other's only targets. One who has just
been heard of is offered to nobody; silent for two minutes, each is offered the other; one is raided, its game
closed, and while the attack is open a third player cannot attack it; it takes the loss as it starts again; both
fetch the battle and get one hash. `pair_outage_a` and `pair_outage_b`: the server is killed as it works on a raid's
submission and started again, the raid settling once; then the raider's client is killed in mid-battle and made anew
on its files, as in `pvp_core`. Both end with both bases the server's.

## Writing a scenario

A scenario is a script in `scenarios/` that extends `HarnessScenario` and overrides
`run(main: MainScript) -> void`, where `main` is the root node of `scenes/main.tscn`
(`MainScript` is `main.gd` preloaded; it has no `class_name`). `run` may `await`. Act
through the game layer as the player would, and read the state through `BaseState`:

| Through | What |
|---|---|
| `main.placement` | `begin_place(type)`, `confirm_place()`, `cancel_place()`, `select(id)`, `upgrade_selected()`, `train(id, unit)`, `cancel_training(id, unit)`, `research(unit)`, `make(id, ability)`, `cancel_making(id, ability)`, `research_ability(ability)`, `scan()`, `raid_result(setup, result, expedition)`, `is_placing()`, `is_painting()`, `ghost_is_valid()`, `ghost_cell()`, `selected_id` |
| `main.world_input` signals | `tapped`, `drag_started`, `dragged`, `drag_ended`, `pinched`, `panned`; emit them to simulate a gesture (`tap_cell` below does) |
| `main.hud` signals | `build_pressed`, `confirm_pressed`, `cancel_pressed`, `upgrade_pressed`, `close_pressed`, `reset_pressed`, `template_pressed`, `practice_pressed`, `train_pressed`, `cancel_training_pressed`, `research_pressed`, `make_pressed`, `cancel_making_pressed`, `research_ability_pressed`, `expedition_pressed`, `replay_pressed(row)`; emit them to press a button |
| `main.hud` queries | `build_button()`, `is_menu_open()`, `build_panel()`, `close_button()`, `tab_button(category)`, `entry_button(type)`, `entry_status(type)`, `entry_preview(type)`, `previews_done()`, `entry_strip()`, `resource_panel(res)`, `resource_fill(res)`, `place_button()`, `drones_panel()` (the `DroneRing`: `free_count()`, `total_count()`, `count_rect()`, `slot_rects()`, `trough_rect()`), `reset_button()`, `template_button()`, `practice_button()`, `action_button()`, `army_panel()`, `is_training_open()`, `is_research_open()`, `army_close_button()`, `army_title()`, `housing_text()`, `housing_bar()`, `housing_fill()`, `train_card(unit)`, `train_card_info(unit)`, `train_card_chip(unit)`, `queue_shown()`, `queue_entry(index)`, `queue_head_status()`, `research_card(unit)`, `research_card_lines(unit)`, `research_line()`, `research_fill()`, `is_making_open()`, `make_card(ability)`, `make_card_info(ability)`, `research_ability_card(ability)`, `research_ability_card_lines(ability)`, `army_card_cost_row(card)`, `queue_card(index)`, `queue_scroll()`, `info_detail()`, `info_panel()`, `info_picture_key()`, `info_picture()`, `move_button()`, `upgrade_content()`, `upgrade_button()`, `upgrade_progress()`, `upgrade_fill()`, `info_maxed()`, `gear_button()`, `settings_open()`, `settings_values()`, `music_slider()`, `sound_slider()`, `mute_button()`, `settings_close_button()`, `is_panel_open()`, `toast_text()`, `toast_rect()`, `toast_kind()`, `expedition_button()`, `expedition_badge()`, `log_button()`, `is_log_open()`, `battle_log()` (the `BattleLog`: `rows()`, `card(index)`, `replay_button(index)`, `card_lines(index)`, `close_button()`, `is_empty()`, `strip()`) (`docs/reference/hud.md`); `apply_safe_area(inset)` to try a notch-like inset, `place_toast(zone)` to give the toast a place (the system map does) |
| `main.state` | the `BaseState`: `buildings`, `resources`, `capacity()`, `builders_free()`, `seconds_left(id)`, `check_*` |
| `main.camera`, `main.base_view` | `IsoCamera` and `BaseView`, for cell and screen mapping |
| `main.system_map` | the `SystemMap`: `open(state, quick = false)`, `close()`, `leave()`, `instant` (set it so the way in and out complete at once), `finish_transition()`, `is_open()`, `is_moving()`, `phase()`, `show_whole()`, `select(i)`, `deselect()`, `selected()`, `selected_field()`, `pick(point)`, `is_sheet_open()`, `sheet()` (the `TargetSheet`: `attack_button()`, `back_button()`, `is_waiting()`, `minimap()`, `cleared_line()`, `target()`, `has_failed()`, `name_label()`, `loot_line()`, `tile_texts()`), `set_player_cards(cards)`, `set_scouted(id, defender)`, `set_scout_failed(id, reason)`, `sheet_panel()`, `view()` (the `SystemView`: `camera`, `input`, `targets`, `planets`, `home`, `backdrop`, `is_changing()`, `finish_change()`), `planet_count()`, `planet_center(k)`, `planet_radius(k)`, `planet_reach(k)`, `marker()`, `marker_shown()`, `label(k)`, `label_shown(k)` (true while it shows or fades in), `label_rect(k)` (where it heads), `label_drawn_rect(k)`, `label_near(k)`, `label_side(k)`, `label_alpha(k)`, `label_held(k)`, `label_room()`, `label_cleared(k)`, `label_lines(k)`, `whole_framing()`, `room(with_sheet)`, `scan_button()`, `close_button()`, `header_controls()`, `hint_shown()`, `hint_strip()`, its signals `scan_pressed`, `attack_pressed`, `player_attack_pressed`, `scout_requested`, `closed`; `main.open_system_map(quick = false)` (`docs/reference/hud.md`, **System map**) |
| `main.audio` | the `Audio` node: `play(key)`, `schedule(key, delay)`, `loop(key)`, `stop(id)`, `music(key)`, `sting(key)`, `set_volume(bus, linear, keep)`, `volume(bus)`, `set_muted(on)`, `is_muted()`, `set_loop_volume(id, db)`, `silence()`, `shut_down()`; its queries `recent_plays()`, `recent_times()`, `play_count(key)`, `playing_count()`, `scheduled_count()`, `keys()`, `stream(key)`, `loop_level(id)`, `current_music()`, `music_playing()`; `main.ambience()`, the base's ambience's loop id (0 off) (`docs/reference/audio.md`) |
| `main.open_battle(setup, mode, expedition = {}, fought_hash = -1)` (`mode` a `BattleView.Mode`), `main.practice_setup()`, `main.battle`, `main.battle_hud` | a battle in the base's place and its `BattleView` while it runs: `sim` (read only), `script_commands(list)`, `deploy(unit, cell)`, `select_unit(unit)`, `surrender()`, `leave()`, `mode`, `speed`, `deploy_unit`, `is_masked(cell)`, `input` (its own `WorldInput`), `field` (its `BaseView`, `deploy_strength()`), `units`, `step_ms()`, `slowest_tick()`, `clock()`, `finished` (`docs/reference/battle-view.md`); and its `BattleHud`'s queries (`docs/reference/hud.md`, **Battle HUD**) |

Helpers on `HarnessScenario`:

- `check(condition, message)` — records a failure and carries on, like the tests' asserts.
- `heard_counts(main)`, `check_heard(main, before, key, times, what)` — how many times every sound
  has played (`Audio.play_count`), and a check that `key` played `times` more since that mark. Two
  plays of a key closer than its cooldown (40 ms for a tap; a headless frame is a few ms) sound
  once, so a scenario spaces the steps it counts.
- `say(text)` — a line in `log.txt` and on stdout.
- `now()` — the harness clock in unix seconds.
- `advance(seconds)` — moves the clock and calls `BaseState.advance_to`, as the game's tick
  does; construction finishes and production is paid exactly as it would over real time.
- `await frames(n)` — waits `n` frames, so the views and the HUD catch up with a state change
  before a screenshot or a check of a view.
- `await screenshot(name, may_repeat = false)` — saves `NN-name.png` in a rendered run, logs a
  skip headless. `may_repeat` exempts the shot from the guard against repeated frames. It returns
  two frames after the capture: reading the texture back and encoding the PNG make that frame
  long (a fifth of a second or more), and a timer awaited in the frame whose delta carries it
  would count the capture's time as its own and fire early (a check of a sound `Audio` scheduled
  by the real clock then ran before the sound played).
- `await strip(name, count, step_ms, crop = false)` — a frame strip: `count` frames of the window about
  `step_ms` of real time apart, each downscaled to 640x360 and laid out in reading order four to
  a row, saved as one `NN-name.png` numbered with the screenshots. A frame is taken on the first
  frame at least `step_ms` less 4 ms after the last (the driver's `STRIP_EARLY_MS`), so the log
  line, `strip NN-name.png (8 frames, 100 ms, 0 identical; camera size 7.0; gaps 100 99 ... ms)`,
  gives the gaps measured, the camera's size and how many frames were byte-identical to the one
  before: a still subject or a stalled one, a signal for whoever reads the strip. Frames inside a
  strip may repeat; the composed PNG is one shot to the guard against repeated frames, like a
  screenshot. `crop` takes the center half of the window each way instead of the whole (the log
  line says "center half"), twice the pixels on a close subject. A count under 1 fails a check
  and saves nothing, a frame one color all over fails one, and like a screenshot it returns two
  frames after the last capture. Headless runs log and skip it. A battle's strip can be shot on the
  battle's clock instead: with `BattleView.frame_step` set (a harness hook no game code sets), each
  frame shows that many seconds of battle whatever it took to draw and capture, at most four ticks
  (200 ms) a frame, and `strip(name, count, 1)` takes every frame, so the frames are evenly spaced in
  the battle (the `anim_defenses` and `anim_effects` scenarios' `_battle_strip`, which also waits the
  frames headless and logs the step). While the battle is stepped the driver holds the animation
  clock (`Motion.clock()`, the shaders' `anim_time`) in step with it, a step a frame (`ClockHold`,
  first in the frame, before `main.gd` ticks it; wrapped as `Motion` wraps it), so the rigs, flames and idle
  parts, which run on the animation clock, show at the game's real speed against the battle; it
  lets the clock run free again when the stepping stops, and leaves a clock the scenario holds
  itself (`fix_clock`) alone. The buildings' spread is 0 meanwhile, as under `fix_clock`, and the
  clock steps back when the hold ends where it ran ahead of wall time (headless), so nothing may
  time across a stepped section with `Motion.clock()`.
- `fix_clock(time)`, `release_clock()` — holds the animation clock (`Motion.clock()`, and through
  `main.gd` the shaders' `anim_time`) at `time` seconds from the next frame on, so every moving
  part and surface effect stands at that moment, the same in every run and on every tree: two
  trees' shots at the same fixed clock compare pixel for pixel. A strip under a fixed clock
  repeats its frames. `release_clock()` lets it run on real time again.
- `frame_world(main, size, world_pos)` — sets the camera to `size` with `world_pos` at the
  screen's center, the framing every close-up shares. A size under the camera's own closest zoom
  (`IsoCamera.MIN_ZOOM_SIZE`, 10) is set directly, as no gesture can, so a unit can be framed at
  size 4 to 8.
- `frame_span(main, a, b, margin, minimum, crop = false)` — frames two world points together:
  the camera centered between them, sized so the strip's tile shows their projected span (the
  larger of its height and its width over the screen's aspect) plus `margin`, and at least
  `minimum` high; twice that for a strip that will crop (`crop`). Returns the size set.
- `await frame_settled(main, size, world_pos, seconds, count)` — `frame_world`, then waits
  `seconds` and `count` frames, so the window (a frame or more behind the scene) has caught up
  before a shot.
- `zoom_to(main, size, world_pos, share = Vector2(0.5, 0.5))` — zooms to `size` about the
  screen's center and pans `world_pos` to the screen's `share` (its center by default) through
  the calls a pinch and a drag make (`IsoCamera.zoom_at`, `pan`), so the size stays within the
  camera's own zoom range, unlike `frame_world`.
- `await shot_at(main, name, at, size)` — `zoom_to` on `at`, then the screenshot `name` six
  frames later.
- `leave_online(main)` — plays on without a backend, as a build with none does: the online client gives
  way to one that is off, so no players join the system map. For a scenario about what the game shows
  without them; `player_targets` gives the map players of its own.
- `await wait_seconds(main, seconds)` — waits `seconds` and 50 ms more, then two frames: a timed
  HUD change (a panel sliding, a toast) has finished and drawn.
- `tap_cell(main, cell)` — emits `WorldInput.tapped` at the screen position of a cell's
  center, so `PlacementController` handles it exactly as a real tap.
- `touch_screen(main, point, pressed)`, `await tap_screen(main, point)` — a finger down or up,
  and a tap (down, two frames, up, two frames), at a point in the HUD's coordinates, through
  `Input.parse_input_event` as a real touch arrives (mapped through the viewport's final
  transform), so the HUD's controls take it before the world does.
- `await open_build_menu(main)` — presses the HUD's Build button (unless the build panel is
  already open), waits for the panel to slide up and checks that it is open. A scenario that
  picks a building from the menu opens it this way first.

A scenario never reads a clock, never writes outside the output directory, and never calls
`BaseState.apply` for something the player does through `PlacementController` (the point is
to exercise that path). Reading a private member (`_ghost_cell`) is a sign the controller
needs a query, not a reason to reach in.

`scenarios/place_and_build.gd` does all of this: it screenshots the fresh base, begins
placing a Metal Extractor, confirms it, checks the cost, the drone and the construction
timer, advances to one second before completion and then past it, and screenshots the
built extractor. The info panel shows it under construction (its meter) and built (its upgrade),
its picture the extractor at its level; Move toasts how to move it; and the panel is as wide for
the Command Center (`info-command-center`, its upgrade short of metal, shot once its picture came).

`scenarios/dev_cheats.gd` checks the dev cheats, which `--no-cheats` keeps off: it checks that
`main.cheats` is false, empties the base's resources, checks that the first menu type that takes
time to build is unaffordable, applies `main.catalog.apply_dev_cheats()` itself, and places that
type through `PlacementController`: it builds for one second on the only drone. Meanwhile a
12-cell paint stroke of Barrier Wall places 12 walls, since instant levels stay instant. Then it
checks that nothing was spent and that one `advance(1)` later the building is finished at level
1. It takes no screenshots, so it is meant to run headless.

`scenarios/format.gd` checks `Format` (`docs/reference/input-camera.md`, **Format**): durations
from seconds to days ("45s", "1m 15s", "18h 30m", "2d 18h", and the edges between them), amounts,
the meters' short form and the cost rows' compact form, rounded up ("1.1K" for 1,050, "1M" for
999,999), each against its text. Headless; it acts on nothing in the game.

`scenarios/battle.gd` runs the battle sim on the real data (`docs/reference/battle.md`): the
five of the eleven unit types (100 Rangers, 40 Brawlers, 20 Jet Troopers, 5 Hover Tanks and 2
Gunships, the Hangars' 280 housing) at their top levels, deployed in three groups on the
template base (`TemplateBase`), on the open ground beyond its buffer ring at the left, the top and
the right, with
one Orbital Strike at its top level called at tick 40 on the template's first defense (stepped
to its landing in a second copy, which must show the defense's hull lowered), run
to the end and logged (battle seconds and ticks,
destruction, stars, loot, and the wall time of the run, which the scenario reads as the
performance budget's measure, never the sim); each tick's step is timed in both runs and the
faster kept, and the slowest tick must be under 2.0 ms (`TICK_BUDGET_MS`, the searches' 300 cells
a tick and a deploy wave with room to spare), logged rather than failed while the average tick says the machine is loaded
(over 0.4 ms); the same setup run again must repeat its result and hash, and the result applied with `raid_result` to a copy of the game's base given the
army and the strike must spend the units deployed and the strike and bring the loot home up to
storage. `main.state` itself
is untouched, since no player action leads to a raid yet. Headless; no screenshots.

`scenarios/garrison.gd` fights a garrison in the battle view (`docs/reference/battle-view.md`, **The garrison**), a tick a frame: the
template base, its defenses at level 1 so the attackers last, with 20 Rangers, 4 Jet Troopers, 2 Brawlers and a Hover Tank in its
Alliance Beacon, raided from the side the Beacon stands on. Nothing shows of them at first; they come out one by one and are heard, each
drawn where the sim has it with its ring under it (read from the buffers they are drawn from), over a wall and through the air; attackers turn to them and go back to their buildings; an Orbital Strike lands among them; the
result's `garrison_lost` is what fell. The battle run headless gives the same result, and its replay on another player's lightest,
darkest and reddest ground ends on its hash; there the wall under one that fires from it is taken away in the view, and it comes down
over some frames. Screenshots: `sortie`, `fight` and `fight-near` with the draw calls the garrison costs, `after` (the strike, a
second on), the fight on each ground, and the strip `wall-falls`.

`scenarios/expedition.gd` runs an expedition on the real data
(`docs/reference/expeditions.md`): a copy of the template base with a fixed sector seed lays out
its epoch's fields (five to seven), each logged (band, outpost level, counts, rings, deposits, hazards, loot, and the
wall time, read in the scenario, never in the generator) and checked to drop nothing and to set
up a battle; the battle scenario's army attacks the even field from the middles of the four
edges (the epoch's first even field, found by band), and the result is applied with `raid_result` and the expedition key: the field must be
cleared exactly when the attack took a star (which one it gets is the development balance's, so
it is logged), and the raid logged with the field's inputs, not its layout; then the first scan
must start epoch 1 with every field new and the next scan wait. `main.state` is untouched.
Headless; no screenshots.

`scenarios/make_abilities.gd` drives the Foundry's HUD (`docs/reference/hud.md`, **Army panel**,
making and research pages) on the Template base: the Nanite Foundry selected by a tap, its info panel's
"Stock N / C" line and Make; the making page's cards in stock 0; two abilities queued from their
cards, paid for and shown in the queue column with the head's time, every entry's cancel a 56 px
touch target or more, every making card's cost row inside its border; the newest canceled from the
column and refunded; the first made into the stock, on its card and on the stock line; then the
Research Lab's research page with the abilities after the units, the Repair Swarm's level 2
researched from its card, paid for and on the progress line, a unit's research refused while it
runs, every ability's research card's cost row inside its border, and the level reached. Screenshots: the info panel, the making page, the stock, the research
page scrolled to the abilities.

`scenarios/online_session.gd` (headless) checks the online session on the fake backend
(`docs/reference/online.md`): the client signs in at boot, an outage ends the session at once while
the base plays on, the server coming back finds the same account, a beat with no answer is survived
the same way, no clock runs backward at any frame whichever way a server's time jumps, and which
backend each build and `--backend` choice gets.

`scenarios/replay_view.gd` drives the Battle log and a raid's replay (`docs/reference/hud.md`,
**Battle log**; `docs/reference/battle-view.md`, **Replays**) on the debug build's Template base, by
real taps. The Log button lies inside the margin, a touch high and 8 px clear of the meters, the gear,
Build, Train and Expedition, on the whole screen and on a 1560x720 one with a notch; it opens the log,
which is empty and says so. An easy field is then raided through the system map's Attack by a scripted
attack (`ScriptedAttack`, an Orbital Strike in it), four ticks a frame, and kept with the battle's and the generator's stamps;
two raids are planted before it as a save would hold them, a defeat with no stamp and a victory with the
battle's alone. The log shows the three newest first with their words; only the raid just fought can be
replayed, a refused Replay buzzes and opens nothing, a minute changes the words on the same cards, and
a building tapped closes the log. The replay has no tray, its plate up, Exit in End's place and nothing
selected; a tap on the field deploys nothing and a drag pans; run to its end its state hash and ticks
are the stored result's; Back returns to the base with the log open and the base's save, byte for
byte, as it was. A second replay is left by Exit at tick 60, with the same. Then Replay is asked for on
raids that cannot be, past their cards' buttons: under other stamps, the battle's alone on an
expedition's, with an `expedition`, a defender, an attacker or a result that is not whole, or with no
such raid; each is refused with its toast. Last, a replay held to another hash than it ends on logs a
warning and says so on its result, which fits the screen, and with every unit type deployed and every
ability used, two rows of tiles, a safe area 34 px short of its bottom. Screenshots: the HUD, the log empty and with
its three cards, the replay in mid-battle, its result, one that differs and the tallest of those, the log and the HUD on
the wide phone.

`scenarios/pvp_core.gd` (headless) carries an attack on another player's base from the offer to its
settlement with no screen (`docs/reference/online.md`, **An attack, as the client carries it**): the
template base in step with the fake server, a player scouted, attacked, fought with `ScriptedAttack`
through the sim and submitted, both bases, the log and the replay checked; three raids more under
heavy faults; the client killed in mid-battle and made anew on the same files; and what a pause and the
server's calls on two maxed bases cost, in the log. Its raids begin at a fixed time, so but for the
costs two runs are the same.

`scenarios/league.gd` opens the league by taps on a phone's screen with a notch (`docs/reference/hud.md`, **League**), on the
fake or, with `run_pair.sh league --bots`, over a socket: the top right corner with LOG, the league's button and the shield's
chip, nothing over anything else; the panel waiting, its top, a drag, and the players around with the player's own row in
view, chosen before the first board has come too; a newer board leaving a scrolled list where it is; the server gone, Retry, and the board coming by itself with the server; opened as the first thing after a day
away, with no failure on the way and the report waiting behind it; the ends of what it can show, on boards of the
scenario's own, with a row in each league; the badge on the button at each league's points, the standing's and every row's checked against the league
it stands for, and no word of a row touched by it or cut; the same at 1280×720 with the notch, and the system map's status chip beside its header; and a new base, too
low for a place. Screenshots of each.

`scenarios/alliance_screen.gd` does all there is to an alliance by taps and typed text on a phone's screen with a notch
(`docs/reference/hud.md`, **Alliance**), on the fake or, with `run_pair.sh alliance_screen --bots`, over a socket: the button in the
base's corner with every chip showing; one found by its name, joined and left; a closed one asked, the request canceled
and made again until its leader says yes; one created, which the meters pay for once, and led, down to making another its leader; the
server gone and back; and all of it again with an eighth of the requests and an eighth of the answers lost (`--backend-faults` sets another
share). Then every state on a panel of its own that nobody answers, wide and at 1280×720: each list, form, role and
question, a keyboard's room, and fifty members, whose nodes, draw calls and time go to the log; and a toast for every notice. About
seventy screenshots, a minute and a half rendered.

`scenarios/war.gd` (headless, on the fake; again with `--backend-faults seed=4,fail=120,lose=120`) fights a war with the client alone (`docs/reference/online.md`,
**Wars**): an alliance of five is filled and searches, an enemy is scouted in both phases, two attacks are fought by a script and settled and every
refusal between them is met; the day passes by the hour, the score moving at the beats; the attacks on the player's own base are fetched and end on their
hashes; and the bonus comes once, a client made anew included.

`scenarios/war_screen.gd` first plays such a war by taps on a phone's screen (`docs/reference/hud.md`, **War**): the search, canceled and begun again, answered by the
debug row's Skip war; Scout, the map and back; two attacks through it, a frozen garrison coming out of one, each result with its stars; a replay of a defense; and the end, its toast and the
bonus in the stores. Then it shows the war's page in every state on a panel of its own that nobody answers, wide and at 1280×720:
loading and failed, the sizes and the question before a war, a search, each phase and each end, for whoever may start one and whoever may not; every
button's press and what it reads meanwhile; the countdown; what leaving, kicking and disbanding say with a war on; and thirty a side with the longest
names and the tabs' longest counts, with no word cut but a name and the card its size. About seventy screenshots, two minutes rendered.

`scenarios/revenge.gd` avenges the raids of a day away, first by taps on a phone's screen with a notch
(`docs/reference/hud.md`, **Battle log**): from the report to the log, whose cards have Revenge beside Replay; refused with
the server gone and by a raider's shield, the card as it was; then "LOADING", the raider's planet and sheet, Attack, the battle
and its result, and the card "REVENGE USED"; a card of every kind side by side, and the largest losses inside theirs; and the time running out with the log
open. Screenshots of each. Then with no screen (`docs/reference/online.md`, **Revenge, as
the client carries it**, **The league, as the client carries it**): the league's board, asked for as the first thing
on the return, comes by itself once the raids are fought; each raider is scouted, attacked and settled, the log saying at once
that the defense is used up, a second try refused, and the player's row on the board the server's after each; hours
later simulated players who fought nobody of the player's have moved. Then four days more under heavy faults, no defense avenged twice. In the log, what a
board costs with one account and with ten. It begins at a fixed time, as `pvp_core` does.

`scenarios/pvp_attack.gd` plays an attack on another player as a player does (`docs/reference/online.md`,
**In the game**; `docs/reference/battle-view.md`, **Attacks on players**), by real taps on the Template
base with an army. With the server gone the system map shows the outposts alone under "Offline" and one
is raided; the server back, three players join and the chip goes. One is tapped, scouted and attacked:
"STARTING...", no second press and no other battle meanwhile; the battle on the frozen setup, in their
planet's colors; six units and an ability put down by taps, the rest by `ScriptedAttack`, every command
noted by the client; the result waiting and then settled with no part of the card moved; and the base,
spent and paid once to the last number, the server's copy, with no raid of its own applied. The log's
newest card is that battle, beside the outpost's, and its replay is fetched and ends on its hash; old
battles, by another stamp or none, have their Replay grayed, and one fetched under another stamp, or with the
server gone, is refused. Then an offer that ran out, at Attack and at
a scout; a battle ended by a take-over, after which the map counts down to the next players and brings
them; a result the server corrects, most of the commands kept from it, the card then showing the army the base was
charged for; the server gone as a battle ends, an expedition then going without the units out on it, the
attack settled during it and told after the expedition's own toast; the sync stopped in mid-battle by
another device, with an expedition's toast under the chip that says so, and by a base of another version
than the server's, the card and the chip read at three screens; the outcome's toast cut short by another and
by a battle and shown again, and two outcomes told in order; the client made anew in mid-battle,
which submits what was fought and tells what nearly full stores gained; the whole army out, which an
expedition waits for; and a battle that cannot be opened, given up. Last a 1560x720 screen with a notch. Its battles stand still until the scenario runs
them and it begins at a fixed time, so two headless runs make the same checks. Each step is a screenshot.
It logs the main thread's time to open the map with and without players. About two minutes. With `--backend-faults
seed=11,latency=0-30,fail=150,lose=150` it tries six raids under those faults instead, each settling once
at most, and the base ends as the server's copy.

`scenarios/defenses.gd` has the base raided while its player is away (`docs/reference/online.md`, **Raids
while a player is away**), on a simulated player's base of Command Center 6. After a day the first sync answers before
any raid is fought; they come once and in order, and the base is the server's copy; the report shows, adds up
to the log's defenses and gives way to the log, where one is played again to its hash. The shield's chip
counts down and goes with the shield, and the target sheet says what attacking takes off it. An attack
and an outpost's raid stand beside the defenses in the log. A later start tells of nothing again; "Raid me" brings
one raid; a report waits behind the log, the map and a battle; one that waits as another
day's raids come tells of its own alone; and one after the stores were spent offline says that nothing was lost. Rows made by
hand have reinforcements lost, alone and beside the most a raid can take, in the report and on the log's cards. The game is then killed at eight moments of
the raids being fought, its three files copied as they lie, and each start on them ends with the same
raids, each once, in step. Last the phone's screen, and the costs, in the log. With `--backend-faults` it
is five days away under those faults instead. On the loopback server it ends before Raid me, which only the fake has. Its times are fixed, so but for the costs two runs are the same.
Screenshots: the report, a defense's replay, the chip, the sheet's warning, the log with a card of each
kind, the report and the log with reinforcements lost, and the report, the chip, the warning and the log on the phone.

`scenarios/alliances.gd` (headless; `run_pair.sh alliances --bots` on the loopback server) founds an alliance on the
template base, paid for once, searches and looks at others, joins an open one and is in it after a new start,
asks to join a closed one and is answered, then leads: a simulated player asks, is accepted, promoted, demoted and
kicked, the settings change, another is made leader and the player leaves. Then all of it under heavy faults
(`--backend-faults` sets others, for this part alone), a new start included, each thing asked for until it is so and done once. The server's file is measured in the log.

`scenarios/chat.gd` (headless; `run_pair.sh chat --bots` on the loopback server) joins an open simulated alliance on
the template base and reads what was said there, talks, hears its members as time goes on, says too much too fast and
sends the line again, loses the server and finds what it missed, makes the client anew with nothing unread, then
says thirty lines under heavy faults (`--backend-faults` sets others), each said once, and leaves, after which the room
is shut to it. The lines held are compared with the server's own; the log has the bytes of a line and a page and what
one line costs the fake with a full room.

`scenarios/alliance_chat_screen.gd` talks on the screen (`docs/reference/hud.md`, **Alliance**, **Chat**), by taps and typed text, on the fake or, with
`run_pair.sh alliance_chat_screen --bots`, over a socket: into an open alliance and its room, a line dim and then said, a refused word as it is
typed, a sixth line too fast and sent again, one that failed with the server gone and is removed, members heard, the badge and the panel opening
on the chat, and out of the alliance while typing; then a dozen lines with an eighth of the requests and an eighth of the answers lost
(`--backend-faults` sets another share), each said once. Then every state on a panel of its own, wide and at 1280×720, with a full
room of the longest lines, whose build time, nodes and draw calls go to the log, and a finger's swipes through the list as lines come, before
its rows are all built and as the oldest goes, each followed frame by frame, and what asks for the foot in the middle of a throw. Some twenty-five screenshots.

`scenarios/donations.gd` (`run_pair.sh donations --bots` on the loopback server) joins an open simulated alliance on the
template base and asks for units, which simulated members give over the next 40 minutes; opens the chat, where the request and the gifts stand; raids an
outpost with none of them in the battle, and can give nothing of the army that is; attacks a player with them
beside its army, those lent spent first, the server's run and the replay agreeing; and gives for a simulated member's
request. Then all of it under heavy faults (`--backend-faults` sets others), done once each. Then another base takes this one's place with no server and the game is closed before there is one, which
the next start makes good. The log has what a month
away adds to the server's file. Last a battle with some of its units lent: the deploy cards' chips count them down, and it is left.
Rendered, the room, and that tray at 1560×720 and 1280×720, before and after.

`scenarios/garrison_raid.gd` (`run_pair.sh garrison_raid --bots` on the loopback server) has the units the template base was given lost and
kept as it is raided (`docs/reference/online.md`, **Units given**): the Beacon's panel says that they defend; raids come until one costs some of them, each
taking from the Beacon what its row in the log says; the report and the log's card say how many; the raid is played again on the
screen to its hash, the garrison drawn. Then it attacks simulated players until one has a garrison: no scout shows it, and the server
fights the same battle. Screenshots: the Beacon's panel, the report, the log, the replay as they fight.

`scenarios/donations_screen.gd` asks for units and gives them on the screen (`docs/reference/hud.md`, **Alliance**, **Units**), by taps, on the fake or, with
`run_pair.sh donations_screen --bots`, over a socket: Request without a Beacon, then with one, the card filling as simulated members give, a second request refused with
the time left, the Beacon's panel and the deploy bar with the units; the game started anew with the chat opened at once; then a gift
through the sheet up to its limit, canceled, one for somebody else refused beside it, one that never reaches the server, and most of what there is given with a slow server, and not twice; and
both again with an eighth of the requests and an eighth of the answers lost (`--backend-faults` sets another share). Then the Beacon's panel holding nothing, some and
one of each, and every state on a panel of its own, wide and at 1280×720: cards of every kind, the button's, the sheet's, and twenty cards, whose cost goes to the log and through which a
finger swipes while all of them change. Some forty screenshots.

`scenarios/donation_badge.gd` has members ask while the alliance's panel is closed (`docs/reference/hud.md`, **Alliance**, **Units**), on the fake: the button's
second burst counts them, beside the first and alone, and on a screen with no notch. Then what it counts, with the requests set by hand: not the player's own, one given to,
full or over, none that no unit here fits, and none with the server gone or the sync stopped. The panel opens on the chat, whose pill leads to the oldest one's card, which is donated to, and to the next.
Last the pill on a panel of its own, wide and at 1280×720: over two lines, over sixty, at the foot, as it comes and goes, under a finger, and for a request whose line is gone, and the sheet when no unit fits. Fourteen screenshots.

`scenarios/expedition_flow.gd` drives the expedition flow in the game (`docs/reference/hud.md`,
**System map**; `docs/reference/battle-view.md`, **Expeditions**) on the debug build's Template
base, pressed through its button, its sector seed set to 20261024 so the run repeats, the system
map's way in and out completed at once (`instant`; `system_map` drives them for real). A second
finger is held on the world as the Expedition button is pressed and lifted while the map is open.
The Expedition button, its badge counting the epoch's open fields, opens the system map in the base's place
with the world's input out of the tree, every planet built; a real touch that goes down on a planet
and comes up off it (dragged there) selects nothing; the first scan is free and starts epoch 1, Scan then counts down and a scan pressed while
it recharges is refused with "The scanner is still cooling down", and once the harness clock has
moved through the cooldown (`advance`) Scan reads "SCAN" again; each planet's label shows its
target's name, "Rival colony · CC N" and its band's skulls. While the map is open every toast (the
refused scan's, the refused Attack's, the field's end's) keeps clear of the header's controls, the
hint and the sheet (`_check_toast`, `Hud.toast_rect()`). A real tap on the easy field's planet
selects it: its sheet waits for the field, then shows the generator's layout, its minimap drawing
every building but the walls (drawn apart) and the traps, and its Back and ATTACK, 72 tall, side by
side inside the sheet's panel (`_check_actions`); Attack with the Hangars empty is refused with
"Train some units first". Then `main.state` is given the battle scenario's army at its top levels,
one of the first ability in stock and half of every storage (set directly, as the `expedition`
scenario sets its copy's: training 167 units would take its real time), and Attack opens the
battle: the map closed, the field's seed the landscape's, its colors the tapped planet's
(`GroundPalette.of_planet` of the target's seed; a practice raid's the home's), and every defender building's toon body
and the merged walls on `MaterialKit.rival` (or, for the moment of a hit, `hit_flash_rival`, under
an EMP `disabled_rival`, and while a building holds its folded parts its held copy of one,
`MaterialKit.moving` with `rival` 1) while nothing else in the battle carries it, checked at the
start and at tick 300, and the battle brings the army and the stock at their levels. The army is
deployed in four waves from the middles of the field's edges through `script_commands` and run at
2x to its end, and the result panel's Return (`BattleHud`) leaves it. Back on the base it checks the
raid applied and logged with the field's inputs, the field cleared exactly when a star was taken
(which it gets is the development balance's), the deployed units spent, the loot banked up to
storage, the toast (the stars and what came home, a reward's when the field was cleared or anything
came home), and the map open again, straight into the system, the planet's label stamped exactly
when cleared; with the sector's snapshot set a Command Center below the base (and set back after)
the hint shows and every planet stays on screen under it; for a cleared field, that its sheet shows
it cleared with Attack off and that its result applied again is refused with "That expedition does
not add up". Close gives the world its input back, the first real tap on the world after it is a tap
(the finger held at Expedition forgotten), and the badge counts the fields still open. Then the
green faction at Command Center 10: the even field's battle (Command Center 10, one EMP burst in
stock) opened tinted, shot at its start paused and framed on its buildings' middle at camera size
26; the EMP cast on a defense, every defender body checked still on a rival material while the
disabled ones are gray (`disabled_rival`) and again once they wake; then ended; and the practice
raid on the template opened with no tint anywhere and shot the same way. Last, under `hud_layout`'s
notch-like safe area every planet stays on screen under the header, and with Scan counting down and
the hint showing, the longest reward toast the data can bring (three stars, three amounts of six and
seven figures) keeps to the header on the map and with a hard field's sheet open, whose Back and
Attack show whole inside the sheet's panel; the safe area is set back. Rendered, the share of the shots' middles (800×400, clear of the HUD) in the green
band, measured on a frame with the field's ground and scenery hidden so that only the buildings
count (a green planet's ground would pass alone), (hue 0.17 to 0.47, saturation 0.35 and value 0.25 at least) must be at least twice the
practice's and 0.03 above it; both are logged. Screenshots: the map, Scan counting down with the
refused scan's toast in the header, the sheet, the battle at tick 300 framed on the outpost's
Command Center, the map after it (the field's end's toast), the hint, the even field tinted, the
practice, and the narrow map, the same with the longest toast, and the narrow sheet with it.

`scenarios/system_sky.gd` checks the system screen's sky (`docs/reference/art-style.md`, **Planets**:
the backdrop) on the Template base, the system map open (`instant`), its sector seed 20261222, the
clock held. Both modes: the backdrop is one draw; its sky is the target set's
(`SystemView.sky_seed`), laid out for the opening view the map framed (`whole_framing`); a scan (the
sector's seed and epoch moved on, the state's `changed` emitted) brings another sky, and the first
scan again the first sky; the same seed sets every seed-made uniform the same and another seed
changes them, and `set_seed` turns a backdrop to a seed's sky; over 300 seeds every cloud's reach at
least 5 units (the middle plane's) from its plane's clear middle and every far feature's at least 8
from the far plane's (the scenario's own bounds, every sky laid out for the opening view), one or two
far features a sky, each showing a picture of its own kind from the sheet's layout, a river on some
skies and not all, the clouds varying in count and kind, every sky with deep and middle clouds and
some with wisps (all logged), every cloud tone out of the home planet's violet and between the ink's
value and 0.45, every cloud's densest gas between 0.5 and 0.92 and spread at least 0.25 over the
skies, the star tints at most 0.86; comets on more than a quarter of the skies, every comet's
picture (points along it from its head to its tail's end) clear of every far feature's (measured 171
comets, 2.0 far units at the nearest); the planes' depths strictly increasing and the
shader's; at the widest zoom with the focus at each corner of the pan's bounds (at 16:9 and 20:9
rendered, the window's shape headless), every screen corner's ray meeting the quad inside it and
inside the camera's far plane. Rendered, measured from the frames: the clouds' share of the screen
at the opening framing (the frame against the same frame with the clouds taken out, the HUD hidden,
as its labels ease while the view settles) at most 36 % on
six scans, at 20:9 and with the opening view pushed 3 units to each side (the sky laid out for it),
and at least 85 % open sky on each side of the home planet (a quarter of the disc four radii round
it; measured 97 to 100 %; both logged); the parallax, over a 2-unit pan with the planets and the HUD
hidden: a pure green probe cloud on each cloud plane and a ringed world's picture on the far plane
(found as the pixels it changes), put under the screen's middle, each moving on the screen within 0.05 of h / (h + depth)
of the home planet's move and each at least 0.08 slower than the plane before it (logged: wisps 0.72,
middle 0.56, deep 0.39, far 0.19 at the opening framing); the clouds are gas: a probe cloud of pure
green under the screen's middle, as dense as any cloud can be (0.9), the share of the sky it hides
worked out per pixel from the frames with and without it, hides at least 0.5 at its middle (the most
within 12 pixels of it, the gas between the krackle's dots; measured 0.90), at most 0.92 anywhere,
on average under 85 % of its middle's in the band between 0.4 and 0.6 of its reach (measured 0.72)
and under half in its outer fifth (measured 0.11); the far features as drawn (each drawn alone
against the frame without any): on six skies not shown before at the opening framing, and on the
first 30 of 300 skies at each of 1280×720, a phone's 1560×720 and 4:3's 960×720 (each screen's first
check the sky laid out on the screen before, re-fitted after the resize), every feature placed drawn,
all of it on the screen under the header, clear of every planet's reach, every shown label and every
other far feature's drawn box by 4 pixels (0 faults; round 1's placement had 3 on the six skies and
31, 31 and 43 on the 30); a far world's body under 0.6 of the smallest target's on its sky (measured
0.55; round 1's 1.10); over the 300 skies at each screen, how many show three, two, one and no far
features (logged; at least 60 % two or more, at most 10 % none; measured 102, 148, 50, 0 at 16:9, 106,
148, 46, 0 at 19.5:9 and 57, 142, 88, 13 at 4:3; a comet that finds no room at its whole length is
tried shorter, down to half); no star drawn over a far feature: a ringed world's
picture under the screen's middle, the clouds out, none of its body's pixels changing under two shifts
of the stars (measured 0 of 1,371); no dark fringe: each comet level under the screen's middle on a
light sky (`FRINGE_SKY`, where a fringe would show), crossed at three places behind its middle, the two
pixels at each end of what it draws no darker than both its darkest inside pixel and the sky by 0.02
(measured 0.000; round 1's premultiplied sheet 0.057); a comet heading left is its picture
mirrored, not turned over: each comet drawn heading right and heading left under the screen's
middle, the second frame the first flipped left to right on 99 % or more of its solid pixels
(measured all of them; `comet-heading-right` and `comet-heading-left` are its pictures); the far features fade, never pop, and come in
however the map opens and is handled, the map not `instant`: opened the player's way on a set not
shown before, wholly in within 3 s of the Expedition button's press and seen part-way on 3 frames at
least (measured 1.20 s); opened the quick way back from a battle on a set not shown before (0.30 s)
and again on the same set (at once); after each opening, every feature as drawn clear of every planet,
label and other feature; a scan, the old features, their places unchanged, seen part-way faded out on
3 frames at least before the new ones come (measured 148); a scan with a two-finger pan ten frames in
and then nothing, wholly in within
2.5 s (measured 1.15 s), a planet selected and let go and the features still in, and back on the
whole framing the features fitted again for it and clear as drawn there; a resize fading them out and
in again (round 2's code: no feature after an opening the player's way, none after the pan, no refit,
no fade); no gap, the clear color made magenta, at
the widest zoom in each corner of the pan's bounds at 20:9 and 16:9; another scan's sky differing
over at least 20 % of the screen, the first scan's again the first picture to the pixel (both
without the HUD); and no
shimmer: with the planets, the HUD, the clouds and the far features hidden, a slow pan of 40 frames (0.01
units a frame on the system's plane) changes the stars' summed light over the screen's middle
480×320 smoothly, no frame out of line with the frames either side of it (its second difference) by
over 1.5 % of the mean (logged; the old single-plane sky measured 2.15 %, this one about 0.8 %).
Also logged: each plane's rate worked out at the opening framing and the closest zoom. It closes the
map at the end. Screenshots: the whole system, another scan's, a corner of the pan's bounds at the
widest zoom at 20:9 and 16:9, a pan from one bound of the pan to the other and a zoom from the whole
system to the closest (seven frames each: the planets slide over the wisps, the wisps over the
middle clouds, those over the deep ones, the far stars hardly move), the palest and the darkest
target at the closest zoom with a cloud put right behind it (their ink line against a cloud's core)
and the most colorful one on a magenta and on a teal cloud, the gas probe, the ringed world over
the stars,
the closest zoom, a selection, 20:9 and a notched safe area.

`scenarios/system_map.gd` drives the system map (`docs/reference/hud.md`, **System map**;
`docs/reference/input-camera.md`, **SystemCamera**, **The system view**) on the Template base, its
sector seed 20261222. The way in, the star map, for real from the Expedition button, and the close
button's way out: each timed frame by frame (the slowest frame logged, under 33 ms rendered), the way
in about 0.8 s with the planets building in the background, and watched at every frame: the base's
camera keeps its size and focus, the system's camera never eases, the overlay shows. After the way in
the system is in the base's place with its camera current and the HUD's base parts hidden; the way
out gives the base and its HUD back at once, and at its end exactly as they were (the camera's size
and focus and its being current, the base's view, the world's input, the HUD's base parts, the base's
light), the map no longer processing; after each the overlay is hidden with no still picture or its
viewport kept. Rendered, a second way in and out read every frame back for its mean brightness, at
least 0.1 (`DARK_FLOOR`; logged, about 0.17 at the darkest; the HUD's ink all over is 0.064), and a
third is shot as two strips. A toast up as either way starts never shows live during it (the
picture carries it) and shows after. A touch halfway in skips to the system and one halfway out
to the base, each pressing nothing under it (where Scan sits on the way in, no scan; where Build sits
on the way out, the build panel shut); rendered, a resize of the window during either cuts it short;
`instant` opens and leaves at once with no star map; the device's back on the way in turns it back
to the base, in less than a way out; forty ways in and out, each skipped part way (after two to warm
up), leave the object count within 12 in all (one object left a way would be forty) and the orphan
nodes where they were; then `instant`. At the whole system, on
16:9, 20:9 (a 1600×720 window, rendered only) and a notch-like safe area, and after a scan and
under the hint: every planet on screen clear of the header, the planets spanning at least 80 % of the
room along its tighter side (logged), no label over another, a planet, the header, the hint or the
sheet, no near label wider than 280 px, nothing on a label under 17 px; a tap just inside the 72 px
target beside a small planet picks it; the scene's draw calls and primitives (the viewport's own)
within 40 and the planets' worst case, rendered: every target the catalog may show at 2,200
triangles and the home planet at 3,000, each twice for its outline, and 2,000 more (38,800 with the
seven targets the shipped data may show; logged: 21 and about 22,000); a tap on the title's slab picks nothing behind
it. The closest zoom (the home planet half
the screen's height), the widest (the whole system's), a pinch about the smallest planet (it stays
within 2 px under the fingers), a fling to each edge (it glides on, stops inside the bounds, a planet
still on screen). A two-finger pan followed by a drag held still does not fling the view (the
pinch's pans never count toward the drag's speed); a pinch stops a glide; a two-finger pan ends an
ease. A real tap on a target selects it (`field_open`); another target selected through
`select` shows its sheet waiting, then its field; the sheet docked at the right, the planet framed in
the room it leaves, its label hidden, its reach inside that room and its body at least 40 % of the
room's tighter side across (a moon's orbit, out to 2.2 radii, keeps it under half), the selection marker round it (also at 20:9 and on the notched safe
area); Back hides the marker (it fades out, `FADE_OUT`), and once the camera has eased back it is inside its own limits again
(its closest zoom and the pan's bounds as before the selection), and no selection leaves them
widened after a pinch during the relax, after `close()` with the selection standing and the quick
reopen, or after a way out skipped by a tap and a reopen; the sheet whole, every part of it inside what its scroll shows and nothing to
scroll (`_check_sheet`, here, for a cleared target, at 20:9 and on the notched safe area open and
cleared, each part's lowest edge and the minimap's side logged), the band on the minimap's strip
or, with the minimap under 130 px (on the notched safe area open and cleared), on the tag in the name's row; a tap
and a real drag on the sheet reach nothing under it; Attack (the Hangars empty) carries the target's
index and its laid-out field and main refuses it with its toast, clear of the header; Back, a tap on
empty space and a real touch down on a planet and up off it leave nothing selected. A cleared target wears its stamp and is
selected into the sheet's cleared state. A scan changes the planets over (`scan` heard; timed
headless, a strip rendered). The home planet's real tap leaves the map the real way; a quick open
(back from a battle) goes straight into the system and `close()` gives the base back; left within
the quick open's fade, the leave waits for the fade, then the way out runs on a clean picture of the
system (its mean brightness at least 0.1, rendered) and gives the base back; the device's back
(`NOTIFICATION_WM_GO_BACK_REQUEST`) on the way out ends it, and when open leaves the map, the game
quitting on back again after.
Screenshots: the way in and the way out (strips), the whole system, the closest zoom, the pinch, a fling to each
edge, the selection, a cleared target and its sheet, the scan (a strip), the hint, 20:9 and its
sheet, the narrow safe area, its sheet open and cleared, back on the base, the quick open (a strip).

`scenarios/system_labels.gd` drives the system map's labels through the gestures a player makes
(`docs/reference/hud.md`, **System map**, **Labels**) on the Template base, sector seed 20261222,
held at 60 frames a second (`Engine.max_fps`, put back after; a hidden rendered run otherwise draws
a thousand). Each phase drives the map's `WorldInput` signals a frame at a time, starting and ending
with everything at rest: a slow pan round a path zoomed in 1.7 times, slow pans zoomed in 2.2 times
that carry labels off each edge and back, a slow zoom in through the near/far threshold and out, a quick pinch about
a planet, three flings caught by their glides, a selection, another and a deselection through the
camera's eases. At the start of every frame (what the frame before drew) it samples, per label, its
alpha as drawn (its root's modulate, 0 hidden), its center less its planet's center as the camera
projects it that frame (`Camera3D.unproject_position`), its side, its look and whether it shows,
and the marker's alpha and center. Per phase it checks: no jump (no frame's step of a label's offset
over 6 px is more than half of what it moves over the 6 frames either side; the marker's, how far it
moved; a step within 6 frames of the phase's start or end, or of a frame the label was not seen in,
is not judged), no
pop (the same of its alpha and the marker's, over 0.1), no chatter (no label changes twice within
0.35 s, its side, its look where seen and its showing counted together), no lag (every planet's
center in the map's layout within 0.5 px of the camera's projection that frame), and once the phase
has settled (its last settle waits up to 60 frames more for it) no label left held or part faded,
logging the frames, the changes, the largest step's share and the worst lag; in the two pans also that no
label showing is drawn (scaled as drawn) more than 3 px outside the labels' room (`label_room()`), one
fading out no farther than that and its planet's travel since it last showed, and that none hides
under 0.3 s after it showed (the farthest out and the shortest showing logged). Over the whole run
it also counts every engine error and warning logged (a `Logger` on `OS.add_logger`, which sees the
engine's own `ERROR:` lines that `run.sh`'s grep for `SCRIPT ERROR` does not) and checks there are
none, quoting the first few. The phases run with the game's targets (its epoch's five to seven) and with eight (the catalog's bands given 3,
3 and 2 fields, the sector's seed moved, then put back), headless (whose window is 1280×1280, its
planets always near) and rendered on 16:9 and 20:9. Rendered, with the checks off (a capture's long
frame is a jump of its own), strips of a slow pan, pans carrying labels off the right and left
edges and off the bottom and top and back (`edges-x`, `edges-y`), the near/far switch and a label
giving way to the sheet and coming back, with the game's count and eight targets on both shapes. The checks fail on the
labels as they were before they eased (`7cd9eca`). About a minute and a half headless, four rendered (inside the 300 s watchdog).

`scenarios/system_labels_sweep.gd` extends `system_labels.gd` and runs its sampling and checks (no
jump, no pop, no chatter, no lag, none drawn outside the labels' room, none hiding under 0.3 s after it
showed, no engine error or warning) over 24 systems instead of its gestures: sector seeds from
1801000000 in steps of 7919, every fourth given eight targets (the catalog's total 8, its bands 3, 3
and 2), the rest the five to seven their seed deals; in each, every target is selected in turn, the
next six frames after the camera's ease to the last has ended (the quickest a player taps through
them), then the last deselected and the relax waited out. It checks that the sweep met five, six,
seven and eight targets, and logs the least time between any two changes of one label over
the sweep (0.40 s, against the 0.35 s window). A fading label may fade under the sheet that opened
over it, out to the screen's right edge (the sheet's 16 px margin shows a sliver of it for the
fade's 0.12 s). About two and a half minutes headless or rendered, at 60 frames a second, one shape.

`scenarios/raid_targets.gd` checks the raid targets and their places in the planetary system
(`docs/reference/hud.md`, **Raid targets**), which game-layer code has no unit tests for. On the
game's new base, the system map's labels show each target's name, Command Center and band's skulls.
On a copy, for 500 sector seeds at epochs 0 to 19 (10,000 systems of five to seven fields, every
count among them), and on catalogs made from the real one with exactly four and exactly eight fields
an epoch (1,000 systems each): each target an outpost in field-index order with its id and owner, its colony's
name two parts of the word lists and no two of a system the same; its radius its planet's (or the
smallest size where nothing had room); every planet's reach (its rings and moons) at least
`RaidTargets.GAP` from every other's and the home planet's; inside the system's ellipse; the same
inputs placing it again the same, and the next epoch elsewhere; and, on the real data, the
silhouettes varied: the widest empty angle about the home planet under 90 degrees in at least 5% of the systems and over
150 in at least 5%. It logs the counts, the worst gap, the bounding box, the spread of the widest
empty angles, each band's mean distance, how many targets left their band's range or shrank, the
names seen and those stepped on from a clash, and the average cost of one `RaidTargets.of` call
(about 1.2 ms on the development Mac). A catalog with no expedition gives no targets; catalogs of
12, 48 and 72 fields still place every one with the gaps held, over 10 seeds each, and log how many
shrank or went past `SYSTEM_RADIUS`; eight of the widest planets (from 20,000 seeds) placed 200
times keep the gaps, and it logs how often they fit inside the bound at their own size; another
sector seed at the same epoch with the same count, on the open map, builds every planet anew from
the new targets' seeds (the ids carry the seed). Last,
twelve scans of the game's sector, five to seven fields each (four of each count), are opened on the system map: the
whole-system framing must keep every planet's reach inside the room under the header; it logs each
target's body across at that framing and the smallest target's when selected beside its sheet, and,
rendered, shoots each (`scan-<n>-<count>`) and runs the pass again on a 20:9 window
(`wide-scan-<n>-<count>`; 1280x720 and 1600x720 frame the same, the system bound by the room's
height: bodies 46 to 139 px across, 81 on average, the smallest selected 274 to 330). The sector
is put back after. About a minute headless.

`scenarios/player_targets.gd` checks the players on the system map (`docs/reference/hud.md`,
**Players**) on the Template base, from cards made in the scenario and generated outposts' layouts,
their hidden types left out, for bases. The merge, over 200 sector seeds at five epochs with none,
one and three players: every outpost's id, place, radius and seed what it is without them, every
reach `RaidTargets.GAP` apart and inside the bound, the same cards in another order the same
system, no hue in the home planet's violet and each the player's own whatever the scan and whoever
else is there, every player placed. Cards and bases as a network may send them (keys missing, values
of every wrong type, not a list at all): none raises, a bad card is skipped with the rest shown, a bad
base refused with no loot, a level the catalog lacks or a tier or points past their bounds among them;
nine cards show the same three in either order, two of one player show one, a
name is one line. Every code of the online rules has its line on the sheet. A player's planet at every
level, 40 seeds each, within 1,400 triangles, two draws and its reach. On the open map: three players
arrive, among them one with a long name, and every outpost keeps its planet's node and place and the sky
its far features; every player has a label and none lies over another; a player selected asks for one
scout and waits, an answer for another changes nothing, and answered the sheet shows the loot the sim
itself counts, the tiles, the league and the points, and Attack emits the player's id alone; buildings
under their first construction are neither counted nor drawn, as the battle lays none out; a scout that
fails, with a code, none or something that is no string, says so with no Attack, still does after the cards change, and is asked
again on the next selection; every bad base fails the scout and a good one after it shows; an outpost's
sheet and Attack are as they were; the cards replaced under a selected player keep the sheet, and
without them close it; six cards show three players, and then none, the view staying on the whole system; cards set
while the map is closed; an answer inside the request; a scan, and one that comes as players leave;
twenty changes of the cards, each while the planets before still pop in, after which the view keeps no
tween; twelve scans with three
players, none without a label and no outpost's across a player's orbit; rendered, eight nearer views of
two players near each other, no label across another's orbit; and the sheet whole on the notched safe area, ready, with the largest
figures a card may say, and failed. The scene's budget on the heaviest of 1,500 scans at Command Center
10, their planets' triangles counted: within 30,000 primitives without players and 36,000 with three at
Command Center 10; rendered, the three heaviest are drawn, each what was counted, within 40 draw calls.
Rendered it shoots the whole system (none, three, three at levels 1, 2 and 3, three at level 10 on the
heaviest scan), a player's planet at levels 1, 2, 3, 4, 7 and 10 beside the nearest outpost and alone, two
players near each other, three players arriving and leaving (strips), and every state of the sheet. About two and a half minutes.

`scenarios/raid_terrain.gd` checks a raid's landscape on its target planet (`docs/reference/art-style.md`,
**A planet's ground** and **A planet's land**) on the Template base, the sector seed 20261024 scanned
once. Headless too: the base's landscape and a practice raid's are in the home's colors on the kit's
shared terrain material, on the home's land with no liquid (their landscapes' hashes logged, to compare
against an earlier build); over 3,000 planets' palettes the rule keeps the field readable (every ground
role at least 0.08 under the hulls' OK-HSL lightness and 0.12 over the ink's, the deploy mask's
contrast, its red's sRGB distance from the field's dust times the palette's `mask_boost`, at least 0.35
of the home's; the range and the worst logged), and a gray planet color keeps the home's hues; no
kind but rock and shattered has a bowl, ring or pit in its atlas (`_check_atlases`: points where the
lean, 6 pixels either side, falls by over 0.5 along both x and y, which the home's field texture has);
the same
target's landscape built twice is the same, colors included, another target's differs in shape and
color, and the base's is left as it was; for each of the ten kinds, its first 24 seeds' land
(`_check_kinds`): the biome the planet's kind, within 20 % of the home's triangles, no rock, outcrop or
liquid or prop vertex inside the curb's outer face, the ground exactly flat 0.95 `TERRAIN_FLAT` out all
round, at least 80 % of its props standing, its animated props' parts in at least 12 phases between
them (a phase each copy, merged), and no landmark or mid prop in the field's corner nearest
the camera within `NEAR_CORNER`, and two planets of a kind on different land, each one's triangles,
props and build time logged; the first
field's battle opened as a rival colony stands on its planet's palette and kind on a terrain material
of its own; and a planet's land builds about as fast as the home's (four home landscapes and one of each
kind in turn, `BaseView.setup` timed, the medians compared; the battles' opening times are logged).
Then, after the home's tile (the same field as a practice raid), each kind's first two seeds and the
extreme palettes over the 3,000 (the reddest ground, the palest, the darkest, the most saturated, the
greenest): the first field's outpost on that planet as a rival colony, a few units deployed and four
Rangers kept so the deploy mask stays up, run to tick 70 and paused; rendered, its frame's draw calls
and primitives against the home's tile's (within 15 calls and 10 %), then the planet as the system
screen draws it inset at the left, and the shot `planet-<n>-<what>`; for the home and each kind's first
planet, the land wide with no HUD, `land-<kind>`, and the field's ground close at its far corner,
`field-<kind>`; last `sheet.png`, `land.png` and `field.png`, every shot at half size, four to a row. About two minutes headless, four rendered.

`scenarios/raid_liquids.gd` shows a planet's liquids (`docs/reference/art-style.md`, **Liquids**): the
water round an ocean world's island, a jungle's streams, a fungal world's spore pools, and a gas
giant's cloud sea, each land built as a battle on its planet builds it in the base's place, the HUD
hidden. Headless too: every liquid is one surface on the liquid shader with the water's marks, the
base has none; a giant stands a cloud sea (the catalog's sheet at its size, the sea's picture
half-float, its walk's shader reading eight textures at most, since a ninth is silently left
unbound); no other land has one. Rendered, at seeds 7, 8 (oceans), 13, 30 (giants), 11 (jungle), 6 (fungal) and the most orange
sea, the pinkest, the darkest and the palest giant over 600 seeds, the animation clock held, the
camera's scene bottom the land's: the land at the game's widest view, the camera's widest zoom (44)
at the corner of its bounds away from it (`wide-<kind>-<seed>`), at that zoom over the field
(`normal-…`) and close on the nearest wet ground or, on a giant, on the sea 10 past the shelf's edge,
the camera's bounds let out for it (`close-…`); on a giant the wide view is compared with the same
view with the sea hidden (the sea changes at least 20 % of the screen, and at least 2 % of the screen
is the top clouds' lit tone: so the sea draws, and in the palette's colors), and its top clouds'
layout is read back: the cloud covers 40 % to 60 % of the sea (logged), and no top stands over the
land's level; then, the clock
running, a strip of eight frames 0.3 s apart on the first ocean's and the first giant's last close
view (`strip-…`), the giant's of its clouds sliding; a giant's sea is then freed and the video
memory it gives back counted (80 MB at most by the engine's count; 66 as built). A headless run draws nothing, so it checks none
of the sea but that it is built. In each of those views, and at the widest zoom at each corner of the bounds, the sky
is swapped for magenta for a frame and its pixels counted: any shows the void through the land, and
fails the run. Then the budget, after the shots: at the widest view with vsync off, the home's, the
first ocean's and each giant's draw calls, primitives and frame time (seven rounds of a 120-frame
window each in turn, each one's median window) logged: a giant within 6 draw calls of
the ocean, its sea adding at most 2 draw calls and 8 primitives to its own frame (the frame with the
sea shown against hidden; the sea is one quad), and in a shown run (`--show`; a hidden
window's frames are never presented) its frame within 1.5 times the ocean's. Comparing its shots
with another build's: `frame_world` leaves float residue that depends on where the camera stood
before, so a shot can differ by a few hundred pixels with the run's order alone (474 and 920 on jungle
11 with no giant in the run); compare a land alone, framed straight from the start, before chasing it.
About a minute rendered.

`scenarios/battle_view.gd` drives the battle view and its attack HUD
(`docs/reference/battle-view.md`, `docs/reference/hud.md`, **Battle HUD**) on the debug build's
Practice raid: the Practice raid button with the Hangars empty is refused with its toast; then the
practice setup on the template base, given the battle scenario's army at its top levels and a seed
other than the base's (the field checked to stand in another landscape), is opened through
`main.open_battle` (the base's view and input out of the tree, its HUD hidden, the `BattleHud` shown
with the first card selected and the red zone up, its deploy tray across the screen's whole width on
its bottom edge with no card cut without the strip's fade; its army brings no charging unit, so it is
checked to make no drawn outlines, `BattleUnits.prepare_outlines`, and the later battle with one of
every type logs what they cost, the walls' pass apart). Through the HUD: the Ranger's card, a tap
deploying one, a tap in the zone refused with "Can't deploy there", a drag over four cells deploying
one a tick. The rest of the army goes down in the battle scenario's three groups from tick 60, each
spread over the deploy cells within two of its point, sent live through `script_commands`; once it
is down, every type deployed to the last shows its card spent ("×0", gray) and the Ranger's not. Rendered
only, once the whole army is down, the battle is paused (`speed` 0) and measured at the widest zoom
in a 1600×900 window, as `template_base` measures the base: the draw calls, primitives and render
CPU a frame against the same ceilings (1,600, 2.1 million, 6 ms), with the slowest frame's process
time, the frame rate and the units drawn. At tick 200, shot at the play camera (size 24, as tick 0
and the abilities are) with, rendered, a strip of the fight there (12 frames, 50 ms of battle apart
on the battle's clock, `frame_step`), then through the tray's ability cards (two of each
ability brought): the orbital strike cast on the nearest defense (its marker, its blast, the
defense's hull down after it lands), an EMP burst on the standing defense farthest from the army
(disabled in the sim and dimmed), a repair swarm on a living unit (its dome), the cards counting
down. Then the top bar checked against
the sim, the speed button to 2x, at tick 1,000 End, Keep fighting, End again and End battle, the
result in the tray's place (a defeat: "DEFEAT", "LOOT KEPT", a tile per type and per ability used),
and Return. Screenshots: tick 0 (the first card selected, the Ranger's then), the smear, tick 200
(the spent cards), the strike's marker and blast, the EMP, the swarm, tick 1,000, the confirmation,
the result and the base after it. Then a practice battle with one of every unit type and ability
brought: the tray scrolls, spans the screen and cuts no card nor any card's name past its room
without the fade, at the strip's start and at its far end (shots `every-type`, `every-type-end`);
one of each deployed and each ability cast, End, and the result showing a tile for each and only
"No loot", with no loot heading (shot `result-every-type`). Every result shown (this one, the
first battle's and the victory's) is checked on the dim over the whole screen, its panel inside the
safe area and no taller than 720 px with Return inside it: a headless run's viewport is 1280×1280,
so the 720 px is checked as a number there, and on the screen in the rendered run. Last, a victory with one unit type: the practice setup's defense cut to its
Command Center, thirty Hover Tanks deployed beside it at 2x, which knock it down for three stars;
the result "VICTORY" with "LOOT" and one tile, checked as the last (shot `result-victory`). It
checks the sim's step under 5 ms on average and logs its longest and the tick
it fell on; the result against a headless `BattleSim.run` of the setup with the commands the view
sent (equal text, hash included); every unit deployed; the result's abilities used; something
fallen; the base back with the toast "Practice: nothing applied", the camera where it was and its
save as it was but for its clock. About a minute headless, under two rendered.

`scenarios/model_gallery.gd` shows every building model: one `BuildingView` per type and level
in the catalog, laid out on the grid in rows by category (`"core"`, then
`catalog.categories`), under a node of its own, with the base's own views hidden. The roster
does not fit on the grid at once, so rows that do not fit start a new page. Each page gets an
overview screenshot (at the widest zoom, held for 2.1 seconds so that the frame rate, which
counts the last whole second, covers one with the page already set up, after which it says the
draw calls, the frame rate and the render thread's CPU time for the frame there), each row a
close-up at camera size 20, in even parts no wider than 20 cells (`ROW_PART_CELLS`; a part holds
the models whose centers fall in it), and each row's first building a detail shot at the closest
zoom (camera size 10), where outlines, bands and textures can be read; all are framed through
`camera.zoom_at` and `camera.pan`. Each close-up and detail shot checks, in both modes, that
every model in it has its footprint's corners and its top on the screen and outside the Build
button. The frame rate is only meaningful when
nothing else is loading the machine. After the pages, the levels of each core, resource, army,
defense and trap type (the wall aside) stand on the field alone, five to a row, three cells apart,
so no model hides another, shot at the play camera (size 24) as `<type>-levels` (the core's and the
resources' framed 0.4 of their tallest model higher, so the far levels clear the top bar; the
army's, too big for one shot, a row of five at a time, three for a footprint of 4 or more, with the
HUD hidden, as `<type>-levels`, `<type>-levels-2` and on, framed 0.4 of their tallest model
higher, each model checked whole on the screen); each trap
at its first, middle and top level close up (camera size 2.2 a cell of footprint, closer than a
player zooms) as `<type>-<level>-close`; and each core and resource type's rows again at the widest
zoom (size 44) as `<type>-levels-wide`, and every one of its levels alone (the others hidden),
whole and centered on its middle height at 2.4 a cell of footprint or 1.25 times its top, whichever
is larger, as `<type>-<level>-close`, each checked on the screen and clear of the Build button.
In both modes it checks every model, built for its level's tier (`BuildingModels.tier_of`): one
body `MeshInstance3D` and up to `Parts.max_moving(tier)` more (the moving parts that stay nodes:
three at most, four at Crown; the folded ones are in the body), each with an outline instance beside it on `MaterialKit.ink()` that casts
no shadow, unless every vertex of it carries a flag that is never outlined (`Surf.NO_OUTLINE`:
FLICKER, JITTER, HOLO); no vertex's kit layer (`UV2.x`) beyond the kit's last; the body
triangles, every surface counted, within the budget for its footprint and tier
(`docs/reference/art-style.md`, **Budgets**: at Base and Gold 600 for 1x1, 2,000 for 2x2, 3,000
for 3x3, 5,000 for 4x4 and 5x5, 250 for a wall piece, rising at Chrome, Obsidian and Crown); its
reach in x and z within half its footprint plus
0.15 units (`EXTENT_SLACK`): the static body's bounds, and each moving part's reach over its
whole motion, at the model's scale, a part folded into the body read back from its vertices'
`CUSTOM0` and `CUSTOM3` (`Motion.from_channels`). A SPIN part's vertices sweep circles about its axis (each
reaches its circle's center's offset plus its radius from the pivot, so the part reaches the
pivot's x plus that in x and the pivot's z plus that in z);
a SWING part's vertices are turned every 5 degrees from -amplitude to +amplitude, both ends
included, plus what a vertex can move between two steps (its radius about the axis times 1 - cos
2.5 degrees), never its bounds' corners, which stand further from the axis than any vertex and
would over-count a part off it; a SLIDE part's bounds are shifted to both ends. A failure says by
how much it reaches over. And its top within its height cap, 7 units for the Command Center and 5
for every other type: the body's bounds, and each moving part's highest point over its whole
motion (a SPIN vertex's circle's top, a SWING's vertices posed as for the reach, a SLIDE's bounds
at its ends). Both are
measured on the static body's own vertices, the folded parts split out of it by their `CUSTOM0` and
`CUSTOM3`, and a model whose static body measures no vertex fails, so the checks never pass on an
empty measure (from the fold to this fix they did: a lost append left the static body and every
folded part empty). Each model's line names its tier, its budget, the static vertices measured and
its top. For the Command Center it also checks that the dome with its gold ring,
and from L8 the ring hovering over it, reach no further out than the lip of the story they ride
(`CoreModels.dome_fit`), its line saying the three radii.

`scenarios/model_clash.gd` is the clash rule's check (`docs/reference/art-style.md`, **The clash
rule**), headless, with no screenshots. For every type and level in the catalog, built for its
level's tier as the gallery builds it, and for every unit type at Base and at Crown
(`UnitModels.create`, as `unit_gallery` builds it), it reads back the static body and each moving part (each
node carrying `BuildingModels.MOVE_META`, and each part of the body that moves in the shaders,
`Surf.MOVE`, as a part moving about its pivot as `Motion.from_channels` decodes it from `CUSTOM0` and
`CUSTOM3`: a building's idle parts folded into its body, the gunship's rotors), every surface, holograms included, and tests whether
an edge of one's triangles crosses a triangle of the other (`Geometry3D.segment_intersects_triangle`),
only inside the overlap of their posed bounds and through a spatial hash of 0.25-unit cells. Every
pair of moving parts is posed together on the clock, as `BuildingView` poses them
(`Motion.transform_at`): sampled at the smaller step of the two (a SPIN every 10 degrees, a
SWING's period over 16, a SLIDE's over 8) over the longer cycle, or the turn of one SPIN
against another about a parallel axis, at most 60 seconds; any crossing fails the model, its
line naming the pair, the time and the point. Each moving part is also posed against the body,
a SPIN every 10 degrees, a SWING at nine poses and a SLIDE at five from -amplitude to
+amplitude, and the poses at which it touches the body are counted on its line but never
failed: a built-in mount, a pivot sunk in the body, is allowed contact, and telling a mount
from a clash is the review's call. A second pass applies BOB wherever either side has it, each
flagged vertex lifted along Y as `effects.gdshaderinc` lifts it (0.08 times the sine of the
2.4-second period plus its phase), on the clock with the parts' poses, at least eight samples a
BOB period: a pair crossing there fails too, and the body's are counted. A moving part that rides
another (`BuildingModels.RIDES_META`, `Parts.riding`) is posed on the clock carried by it, as
`BuildingView` carries it, and is not paired with it: its poses touching it are counted ("on its
carrier"), as a mount's with the body. An aiming part (one with a `muzzle` socket) is also turned
through a whole turn about +Y, every 10 degrees, about its pivot or the pivot of the part it
rides (which turns it), and, when it pitches (a `trunnion` socket), at every 10 degrees of its
travel (`BattleView.PITCH_LIMITS` or `LOB_ELEVATION`), both ends included, at each, against the
body, its touching poses counted as its "aim sweep", never failed: battle turns it anywhere. A
pitching part's poses across its travel are also tested against the part that turns it (turned
with it) and every other moving part (one riding the same carrier turned with it, any other at rest; one riding the
pitching part moves with it and is left out), counted per part as its "pitch sweep": the laser
turret's and the flak cannon's barrels against their head, which they are mounted in, touch at
every pose; the barrels against the flak cannon's radar, the railgun's rails against its ring and
the mortar's barrel against its loader arm, and the orbital cannon's gun against its mount and the
spire turning with it, are what the review reads. The last line says the
models, moving parts and pairs and how many pairs crossed: every model of the roster passes, with
no pair crossing. The whole roster takes about half a minute.

`scenarios/model_audit.gd` lists geometric defects and triangles never seen, for a fix pass; its
checks are informational, so it fails only on a script error. Headless, it builds every building
type at every level for its level's tier, every unit type at every tier near and far
(`UnitModels.build` at detail 1 and `UnitModels.FAR_DETAIL`), and the colonist and the automaton at
stance, reads back the body and each moving part, and splits each into parts: triangles joined
across an edge exactly two triangles of one surface share, so a part stacked flush on another stays
apart. The probes cast rays through a physics space of the model's own (`PhysicsServer3D`): parts
crossing each other (each edge, shrunk 0.0005 at its ends, cast against the body; the length of each
part's edges inside the other, sampled every 0.02, inside meaning rays along +X and +Z both cross it
an odd number of times), piercing (an edge through the other part and out of its far side) and
poking (a piercing end sticking out under 0.03); faces sharing a plane with another part's, facing
the same way (`zfight`, or `projection` where either part is a hologram or a spark); parts floating (lowest point over 0.02 up, bounds grown 0.02 meeting no
other part's; tagged `bob` or `holo` when meant to) or under the ground (below -0.01); parts never
seen (`hidden`); duplicate (same corners, same winding) and degenerate triangles; each moving part
against the body, its edges cast against the body, the body's edges against it and a corner of each
body part near it tested for being inside it (`brush` when it touches only in motion, `mount` when
it touches at rest within 0.15 of its axis, `seat` otherwise, and `projection`, listed but never
flagged, whatever its poses, when either part is a hologram or a spark, FLICKER or JITTER: anything
may pass through one); an aiming part's pitch sweep against
the other moving parts, counted by `model_clash`'s own sweep (`aim`; the part that turns it is left
out, it carries it); and round parts, a part swept over an arc included (its axis through the
circumcenter of three corners of one level, else their mean; levels and rings grouped where
neighbors lie within 0.002), with more sides than their radius needs on a 1080-pixel-high screen
(chords within half a pixel, at least 10 sides for a smooth-shaded part and 8 for a flat one,
an even count, as `LowPolyMesh` caps them) at the closest zoom the model is drawn at (`play=`: a
building, a unit's near version and a figure at the base camera's closest, size 10; a unit's far
version at 20, where the battle swaps it in) and at the widest, 44 (`wide=`). A part swept over an
arc reports the sides a whole turn would have at its spacing (so 13, 15, 17 or 25 mean an arc), and
an arc with fewer than six corners on a ring is never judged round. The moving parts are
posed as `Motion.transform_at` poses them, turned or shifted rather than sampled on the clock: at
rest and every 10 degrees of a spin's turn or a swing's range, both ends, a slide at five poses. A
rider is posed only with its carrier at rest, BOB is not applied, and a part that moves in the
shaders (`Surf.MOVE`: a building's idle part folded into its body, the gunship's rotors) is read
back as a moving part of its own, its pivot and Motion decoded from `CUSTOM0` and `CUSTOM3`: the pairs of
moving parts, BOB and riders carried are `model_clash`'s. A triangle is seen when, from one of
sixteen headings at the camera's pitch, it faces the camera and a ray from one of four points on it
toward the camera meets nothing opaque; the unseen ones are counted by kind (`ground`, `onpart`,
`air` for faces that face down at every heading; `inner`, `buried`, `occluded`), and `fixed=` counts
those unseen from the base camera's one heading. The log is the list: a `MODEL` line per model, a
`FIND` line per finding, both `key=value` (`kind=`, part `a=` and `b=` named by soup, index, bounds'
center and size, triangles and kit layer, `count=`, `tris=`, `at=` the point), `KNOWN` for contacts
on record (matter on matter and meant, by model or by type: the hangar's door in its hood, the
heavy fabricator's heads on their anvils, the drydock's welds on its hull, the crystal harvester's beams in its crystals), and `SUMMARY` lines: totals, the top twenty models by waste (unseen, duplicate and
degenerate triangles and the rounds' surplus) and the top ten by triangles. The thresholds are
constants at the top of the scenario. The whole roster takes about three minutes headless. A
headless run writes the flagged models (brush, aim, below, float but not bob or holo, zfight, dup,
seat), with each finding's point, to `out/model_audit.flags`, stamped with the MD5s of the sources
its findings depend on (`src/game/models/`, `low_poly_mesh.gd`, `unit_models.gd`,
`building_models.gd`, `surf.gd`, `motion.gd`, `battle_view.gd`, `data/buildings.json`,
`data/units.json`, this scenario and `model_clash.gd`); a rendered run reads it, or audits first
when it is missing or its stamp differs, saying so in the log, and writes it, and shoots the
highest-scoring flagged model of each type close at four headings,
`<type>-<level>-<tier>-h<degrees>`, a marker over each finding drawn through the geometry in its
kind's color (red brush and aim, orange seat, cyan zfight, magenta float and below, yellow dup).
Run the headless pass first, so the rendered one holds the display only for the shots.

`scenarios/effects.gd` is the animation rig (`docs/reference/art-style.md`, **Animation**): a
test part for each surface effect and each kind of moving part, built with `LowPolyMesh` and
`Parts` and assembled by `BuildingModels.instantiate`, in two rows across the screen with the
base's own views hidden. The first row: a PULSE orb, eight BLINK lamps round a ring at phases
k/8, FLICKER sparks, a FLOW pipe on the pipe layer, a FLOW_U disc on the hazard layer, a BOB orb,
an arc of UNLIT, FLICKER and JITTER strips between two posts, and a HOLO prism on a pedestal,
plain and with the pedestal ghost-tinted. The second row: moving parts that SPIN about Y, SWING
about X (SMOOTH), SLIDE along X (HAMMER) and along Z (RECOIL), and a turning cluster of FLICKER
sparks, which has no outline. Each moves on the clock alone, so each is folded into its body and
outline and the shaders move it (`docs/reference/art-style.md`, **Folded parts**). In both modes it checks each part's surface count
(two for a hologram, its second on `MaterialKit.holo()` and never overridden), the flag bits on
every vertex, UV2 stored uncompressed, at most eight instances, the outlines (the BOB orb's
carries UV2 and color, the arc's holds its posts only, the spark cluster has none), that a
phase read back from the mesh decodes as the shaders do (0.5 exactly, every k/8 within half a
1/254 step), and that every moving part is folded: no node of its own, `FOLDS_META` on its root,
its kind and easing on its body's vertices and, but for the sparks, its outline's. Rendered, it frames the rig at camera size 10, waits half
a second and ten frames, screenshots it at 0.0, 0.3 and 0.9 seconds, and checks that each part's
region of the screen (1.5 units square round it) changed between the first two shots, or between
any two for the flickering parts, which can be off in two shots, and for the PULSE orb, whose
real-time 1.6 s pulse can read the same in two shots 0.3 s apart that straddle its peak.

`scenarios/kit_swatches.gd` is the tiers' reference (`docs/reference/art-style.md`, **Tiers**): on
the field, the base's own views hidden, a row of ten swatches across the screen, each a chamfered
cube and a drum beside it (the surface's smooth version where it has one), in the order Base
hull-light, plate, gunmetal, gold trim, chrome, cyan strip, obsidian, veins, filigree, core glow,
and before them a 3x3 pad with the four escorts (`Parts.escort_drone`, `escort_skiff`,
`escort_troopers`, `escort_guard`) orbiting it, folded into the pad's body and moved by the shaders,
and left of the pad the shared effects: a lightning arc between two posts on `Parts.spark`
(the slow LIGHTNING crackle) beside a cluster of point sparks on plain FLICKER (the fast one), and
right of it a stack with `Parts.puffs` rising from its mouth. It logs each swatch by index with
its layer and flags and checks that every swatch's layer is within the kit, that each escort is at
most 300 body triangles (the troopers, two colonists, 3,000) and reaches no further round the pad
than its extent (1.65), and that the escorts are folded (no node of their own, one motion each on
the pad body's vertices). Rendered, it frames the row and the pad at the
closest zoom (camera size 10) and screenshots them, then again 0.3 and 1.0 seconds later, so FLOW,
PULSE, the flickers and the orbits show.

`scenarios/model_preview.gd` checks that every card picture is its own model's, framed, however the
requests interleave and however the frames are drawn (`docs/reference/hud.md`, **Pictures**).
Rendered only (a headless run draws no picture). Right after boot it starts the base's prerender,
asks at once for every unit's picture and three buildings at a level (the battle's deploy cards' and
the info panel's requests), turns the prerender off and on as a battle opening and closing does, and
waits for them all, while the engine's own drawing is off (`RenderingServer.render_loop_enabled`)
and a node draws every other frame from inside the frame (`force_draw`), as a rendered run's window
that cannot draw is drawn by the driver's `Drawer`. Then a second `ModelPreview` renders each key
alone, in the reverse order, with the engine drawing again, as the reference, and every picture's
silhouette (alpha over a half) must overlap its reference's, laid over it by their bounds' centers
(a hovering unit bobs), by 0.85 of their union; the sticker's edge each picture carries, the same
round any model, is eroded off both first (by its reach, `ModelPreview.KEYLINE` and `EDGE_INK`), so
the measure is the model's. It also checks every picture carries its paper keyline (200 opaque
paper pixels at least). On the base commit before the fix it fails: the pictures were the model
before, blank, or misframed with their moved parts astray.

`scenarios/icon_sheet.gd` is the HUD icons' sheet (`docs/reference/hud.md`, **Icons**): over the
game, a page per background, the panel's and the paper's (a build card's), each with every `HudIcon`
kind of the set, then the marks the HUD prints in one color for their role (the star off in the
trough's violet and unwon in the result's, the cross and the muted speaker in paper, the gear and the
speaker in ink, the padlock in paper) and the count's starburst, in two columns, eighteen a page (three
pages per background), a row per kind with its name in `InfoTitle` (in ink on the paper), the kind
large at 64, 48 and 36 px, small at 32, 24 and 20, then grayed by the locked cards' shader at 48 and
24; then every kind at 112 px on the panel, its name under it, the large drawing to lay beside its
`tools/harness/out/ui-icons/svg/A-<name>.svg` (two shots). In both modes it paints every kind into a
`HudIcon.Pen` of its own and checks that it adds triangles (`Pen.triangle_count()`), that no kind but
the fallback draws the fallback's gem, and that the large drawing (its keyline and shadow) adds to
the small one; an emblem (the resources', the drones', the abilities' and the league's badges: pictures, not drawings) paints its
picture's two triangles at either size. Then the emblems' page: each emblem but the badges at 128 px on the panel, on a
meter as the top bar shows it, and at 34, 28, 24 and 20 px on paper, on the trough's dark and on the
panel; then the three resources side by side at 34, 24 and 20 px on paper and on the trough's dark; then the league's
six badges side by side at 84, 60, 32 and 28 px on the panel and on paper.
Rendered, it shoots the pages (`sheet-panel`, `sheet-panel-2`, `sheet-panel-3`, `sheet-paper`
and its two), the blocks (`block`, `block-2`) and the emblems' pages (`emblems`, `resources-together`, `badges`), and checks that a row
of every icon costs at most a draw call each (the draw calls with the row shown and hidden).
Before the pages, in both modes, it checks the emblems' sheet against HudIcon's layout: the texture is
`EMBLEM_SHEET_SIZE`, and every tier's cells lie inside it, apart from each other and from the white
block (shown failing with the size constant set back to round 2's 1024x296); and the tier each of 20, 24, 28, 34, 52
and 128 canvas units picks at canvas scales 1, 1.625 (a 2532x1170 phone) and 2.133 (a 1536-tall
tablet): its build follows the size, and its picture is at least the pixels it covers unless it is the
build's largest, shrunk by at most 1.6; a badge picks the same. It also checks that the shipped league (`data/online.json`)
has no more tiers than there are badges.

`scenarios/bake_emblems.gd` is the emblems' generator (`docs/reference/hud.md`, **Icons**;
`docs/reference/art-style.md`, **Emblems**), run by hand when an emblem's model or its look changes:
`tools/harness/run.sh bake_emblems --rendered` renders each emblem model in each of the sheet's tiers
that holds it (the small build in the three small ones; the abilities also in their own 224 px tier,
and with the troop pictures' lighter edge from 104 px; four times over, MSAA, shrunk, the sticker's
edge added, sharpened, any gap the model encloses filled with ink so the paper keyline runs round the
outer silhouette only; for the abilities the silhouette also closed first, stray ink shells past the
ink line's width dropped and the silhouette's ink line drawn in the edge pass; a league's badge has all its ink drawn there,
round its silhouette and, from a second render that numbers its parts, round each where it passes in front of another and along the seams of a stack of chevrons) and writes the sheet over
`assets/textures/emblems.png`, with a copy and a doubled view on the panel's color
(`emblems-on-panel-2x.png`) in its output directory, and the models' fingerprint beside the sheet,
`assets/textures/emblems_fingerprint.txt` (per emblem and build its triangles and an MD5 of its meshes'
arrays rounded to a ten-thousandth, then an MD5 of the poses, the tiers and the looks); commit both (the
sheet's `.import` keeps mipmaps on). The bake depends on the GPU and its driver, so a rebake on another
machine gives a slightly different PNG: rebake only when an emblem changes. In both modes it checks
that each emblem's model is within 600 triangles; headless it writes nothing and checks the
fingerprint against the committed one, so an edit to `emblems.gd` or `league_badges.gd`, a pose, a tier or a look without a
rebake fails it (shown: a shard's height changed fails it until the rebake).

`scenarios/bake_clouds.gd` is the generator of the catalog a gas giant's top clouds are laid out
from (`docs/reference/art-style.md`, **Liquids**), run only when the catalog changes:
`tools/harness/run.sh bake_clouds --rendered` draws its twenty-six pieces (its `PIECES`: each one's
place in the mock-up's sea, its window's size, turn and edge) with `cloud_piece.gdshader` and writes
`assets/textures/cloud_pieces.png`, with a copy and a picture of the tops as light
(`cloud_pieces-tops.png`) in the output directory; the sheet is committed with its `.import` (kept
as it is: no mipmaps, no compression, no border fix), so the game never draws one. Checked: every
piece holds cloud and stands clear of its cell's edge, and no top stands over 0; each piece's
tallest top and cover are logged. Headless it only checks that the sheet is there. Import the
project after a bake before running the game on it.

`scenarios/bake_sky_features.gd` is the generator of the system sky's far features' sheet
(`docs/reference/art-style.md`, **Planets**: the far features), run by hand when a feature's model
changes, as `bake_emblems` is: `tools/harness/run.sh bake_sky_features --rendered` renders each ringed
world and galaxy of `src/game/models/sky_features.gd` (the comets are not models: `tools/gen_comets.gd`
works their pictures out, and a bake carries their cells over from the sheet as it stands) from the system camera's angle under the system's light into its cell (four times over, MSAA, its ink line 2.6 px, a far world's faded, shrunk,
turned to straight alpha, its edge colors bled into its clear texels), the animation clock held at
`BAKE_CLOCK` so the worlds' spin is photographed at the same phase every time, and writes the sheet
over `assets/textures/sky_features.png`, with a copy and a view over the sky's color
(`sky_features-on-space.png`) in its output directory, and the models' fingerprint beside it,
`assets/textures/sky_features_fingerprint.txt` (per picture its triangles and an MD5 of its arrays
rounded to a ten-thousandth, then an MD5 of the framing and the look); commit both (the sheet's
`.import` keeps mipmaps on). In both modes it checks each model is within 3,000 triangles (the models are drawn only into the sheet, so they cost the game nothing) and the
committed sheet is the layout's size, every cell holding its picture (none touching the cell's
border) and nothing drawn outside the cells, and that it holds straight alpha (its edge texels, alpha a
quarter to two thirds, at a median of at least 0.75 of their opaque neighbors' light; measured 0.94,
round 1's premultiplied sheet 0.41); headless it writes nothing and checks the fingerprint, so
an edit to `sky_features.gd`, a world's planet or the framing without a rebake fails it.

`scenarios/hud_emblems.gd` checks the top bar's emblems from the first frame: on the first frame the
HUD draws (waited for as a draw, not a frame: a hidden window's frame can pass undrawn, and more so
while a second rendered run shares the machine, when reading the frame after it once found the meters'
region not yet drawn), every meter shown (a fresh base's metal and crystal and the drone meter) carries its emblem,
and, rendered, the picture is on the screen in that frame (at least 60 texels of its paper keyline
inside what the icon covers); then on the first frame after Template base, the antimatter meter too.
Then the abilities' pictures, the same emblems: the Nanite Foundry's making page opened through its
Make, every make card carrying its ability's effect's emblem on the frame after (the page slides in,
so the pictures' pixels are checked once it is open: hiding them for a frame changes at least 300
texels each); and the practice raid opened with every ability in stock, every deploy card carrying its
picture, drawn, on the battle's first frame; last, one ability cast, its last in stock, and its card
spent (`tray-spent`). With the emblem's picture left out of the pen it fails on
every meter (0 keyline texels) and every ability card (0 texels); with a meter's kind changed it fails
on that meter.

`scenarios/figures.gd` is the humanoid design study (`docs/reference/art-style.md`, **Figures**):
on the field, the base's own views hidden, a row of figures (`Figures`), each on a small concrete
pad and turned 25 degrees off the camera, the striding ones in profile, walking toward the
screen's left, so the stride shows: the colonist at 3, 3.5 and 4.25 heads in the stance, the
3.5-head colonist mid-stride, the automaton in the stance and mid-stride, and at the end of the
row a level 1 Cadet Academy for scale. It logs each figure's body triangles, its top and its
lowest point over its pad, and checks that every figure is within the study budget (1,500), that
its lowest point is on its pad (within 0.005, so no foot sinks or floats) and that each stance
figure stands its height (0.8 for the colonist, 0.9 for the automaton to its head with the antenna
above). It reads the ink factor every outline vertex carries back from the outline meshes (1 -
UV.x) and checks it on each figure's outline, its pad's and the academy's. Rendered, it shoots the row at camera size 24 (the gameplay view) and 10, the primary
colonist and the automaton at size 4 (set directly, under the camera's closest zoom), and the row
at size 10 with every figure turned 180 degrees so the backs show.

`scenarios/unit_gallery.gd` is the unit models' gallery (`docs/reference/art-style.md`,
**Units**): on the field, the base's own views hidden, every unit type in the catalog's order, each
on a concrete pad and turned 25 degrees off the camera, in five rows, one per tier, Base nearest the
screen's bottom, a level 1 Cadet Academy at the end of each row for scale; the gunship's rotors are
spun by the shaders (`LowPolyMesh.set_motion`), and any moving part it turns itself each frame, as the
effects rig does. It logs a seated colonist's triangles with and
without its legs (the pilots'). In both modes it checks every type at every tier: the triangles of the body and the moving parts within the unit's budget, at most
`UnitModels.MAX_MOVING` moving parts and one body instance, each with an outline on
`MaterialKit.ink()` casting no shadow, every vertex's kit layer within the kit, the height, width
and length (a spinning part's whole round included, a spin tag's about its pivot) within 20% of the size table, a flying unit's
lowest point within 20% of its hover height, and that no point, BOB's lift taken off where it bobs,
dips below its pad; each unit's line says its triangles, instances and extent. Each shot recenters
the camera on the units showing, a little left of and below the screen's middle (never so far left
that the first unit comes within 8 px of the screen's left edge), and checks in both
modes that every unit showing is on the screen and clear of the HUD's Build, Template base and Reset
base buttons. Rendered, it shoots the five rows at camera size 24 (the silhouettes and the tiers
side by side), each tier's row alone at size 10 in two halves (the seven smaller units, then the
four big machines), each unit alone at size 4 at every tier (set directly, under the camera's
closest zoom; a unit whose height is over half the size, the titan, at the size that fits it,
5, named for it, so it stands clear of the HUD's DEV row), the breacher, the siege walker and the
titan at Base and Crown with the clock held in their lamps' BLINK on phase (`lamps-lit-<type>-<tier>`),
every tier's row at size 10 in two halves with every unit turned 180 degrees (`backs-<tier>-10-N`,
an attacker's usual view), and the far versions (`UnitModels.meshes(type, tier, true)`, what the
battle draws from size 20 out) of the Base and the Crown row on the bare field, without pads, at
size 20 and 44 (`far-<tier>-20`, `-44`). Every shot, the far rows' included, goes through the same
on-screen and clear-of-the-HUD check. No rival tint is shot: no unit is drawn tinted for a rival
(the rival colonies field no units).

`scenarios/troop_gallery.gd` is the human troops' gallery (`docs/reference/art-style.md`,
**Figures** and **Units**), quick to iterate on (about fifteen seconds rendered): the ranger, the
breacher and the jet trooper alone on the bare field, the base's own views hidden, the clock held
in a lamp's BLINK on phase throughout so the breacher's fuse shows lit. In both modes it logs each
troop's body triangles near and far (`UnitModels.build` at `FAR_DETAIL`) at every tier, checks them
against the troops' budgets (2,000 near, 1,150 far) and checks that every unit of each shot is on
the screen, each shot widened where the window is too narrow for its row (a headless run's window
is square). Rendered, it shoots each troop at all five tiers in a row, Base on the left, at camera size
4 (set directly) from the front three-quarter, from behind and in profile
(`<type>-front-4`, `-back-4`, `-side-4`); the readability shot, the three troops at Base with a dune
runner and a hover tank beside them and a row of the same at Crown behind, at size 10 and 24 from
the front and from behind (`mix-front-10`, `mix-back-10`, `mix-front-24`, `mix-back-24`); and the
same two rows from the far meshes at size 24 (`far-front-24`, `far-back-24`); and the other
colonists, which share the troops' figure, each alone at size 3: the dune runner's driver
(`pilot-dune_runner-3`), the level 1 hangar's patrol (`patrol-hangar-3`), the level 1 Cadet
Academy's hologram cadet (`cadet-academy-3`) and a pair of escort troopers (`Parts.escort_troopers`,
`troopers-3`).

`scenarios/outpost_gallery.gd` shows the expedition outposts as the player sees them
(`docs/reference/expeditions.md`, **The designs**), about five minutes rendered: the first field of
each band of sector seeds 1 and 2 for a player of Command Center 3, 5 and 10, then one field of
each variant of each design side by side, in design order (the first found for a player of Command
Center 8, then 10, in seeds 1 to 60), then one of each of the compact's variants (the first found at
Command Center 3, then 4), then the easy band's first field of seed 1 at Command Center 7, each laid
out on the shipped data, opened in the battle view as a rival colony (a practice, nothing applied),
framed on the whole field from the battle's camera and shot, then surrendered. It logs each field's
band, design, variant and counts and checks that each drops nothing, opens, and that every variant
is found. It reads the designs and the variants by name, so it runs on a generator from before them
too (for before-and-after sheets, which then have no design shots). Screenshots:
`cc<level>-s<seed>-<band>`, `design-<name>-<variant>`, `compact-<variant>`.

`scenarios/scenery_gallery.gd` is the scenery's study (`docs/reference/art-style.md`, **Scenery**),
about a minute rendered: `SceneryModels`' props away from the base (its views and the HUD hidden),
under the game's own camera and key light, the clock held. In both modes it builds every prop in
every variant for 300 planets of its kind (about 36,000 builds, half a minute headless) and checks
each under its role's triangle budget, no lower than `SINK` under its origin, within the radius and
height its `INFO` states, stamped `Surf.SPREAD` on every vertex when anything of it bobs, pulses or
flows, its variants different from each other and two planets' seeds different; it checks each prop
the same twice (vertices, colors and flags) on two planets a kind, that a scale scales it, that the
kinds are the planets' bodies, that two planets of a kind give different colors, and that six
floating props in one MultiMesh stand on six spread buckets; it logs each prop's triangles, radius
and height. Screenshots:
`kind-<name>`, a kind's two planets side by side at the battle's zoom (camera size 24), each on a
ground patch in its landscape's terrain color with its planet inset over it, a row per prop
(landmark at the back) and a column per variant, a Cadet Academy and three units beside it for
scale, and on the rock and shattered sheets two fallen buildings' heaps right of the small and low
rows; `kind-<name>-<k>`, each planet's block closer (17); `overview`, the ten kinds, two rows of
five, at each first planet's first variant; `batch-bob`, a strip of the six batched floating props
with the clock running.

`scenarios/planet_gallery.gd` is the planets' look study (`docs/reference/art-style.md`,
**Planets**), about two minutes rendered: `PlanetModels`' home planet and target planets and
`SpaceBackdrop`'s backdrop away from the base (its views and the HUD hidden), under a camera of the scenario's own looking 60
degrees down from +Z (orthographic, or perspective at a 30 degree field) and the base's key light
turned along `PlanetModels.SUN`, the clock held but for the moon strip. It first calls
`SpaceBackdrop.warm` on its camera and logs the two frames after against two without. In both modes
it logs each planet's body triangles, draws (its body's surfaces and its outline) and reach and
checks them against the budgets (3,000 for the home planet, 2,200 for a target, four draws a planet,
two for the backdrop) and the reach against its cap (`PlanetModels.HOME_REACH`, `target_reach` for a
target), checks the backdrop's cloud tones out of the home planet's violet (and dark), checks `PlanetModels`' home radius and reach equal to `RaidTargets`', its
`TARGET_SIZES` the bodies' and its `BOB_HEIGHT` equal to `effects.gdshaderinc`'s, checks that every
body's first seed builds the same planet twice, cleared and live, in every array of every surface, its
reach and its tilt (and the home planet likewise), logs the composed system's build time (each
planet's arrays on one thread, the main thread's meshes and nodes, which it checks under 20 ms, and
the arrays of all seven on the `WorkerThreadPool`, which it checks all came back) and checks that
every planet a shot frames is on the screen (its center and its reach across the view; a contact
sheet's, whose moons may run into the next cell, its center), each shot's frame its own, chosen for a
16:9 window and widened by the window's shape alone where it is narrower. It checks that every period
a planet's part moves on divides the animation clock's hour: the shader's `BOB_PERIOD` and every
spin read back from the motion channels of the home planet at all ten levels and of eight seeds of
each body, live and cleared (all logged). Its **variety check** reads
2,000 plans (`PlanetModels.Builders.plan`): every body at about a tenth and every modifier at its odds
(rings, belts, no, one and two moons within 0.03; clouds and caps on the bodies that may have them
within 0.06), every body with and without a ring and with none, one and two moons (but a shattered world
with a ring and two, which the plans never make), the base hues in
twelve bins (every bin outside the home planet's violet used, none over a quarter), every color of
every plan fair (out of the violet unless pale, never gray or grim), every body's base color at
least `LIT_LEAST` (0.3) in luminance and every molten world's lava 0.25 brighter than its crust (the
darkest base by body logged), the radii (0.45 to 1.25, the mean
near 0.8), the tilts, the moons' nearest orbit (1.5 radii) and the reaches (2.2 radii), and over seeds
1 to 200 how many pairs share body, family, ring bands, moons and a radius within 5 %, against what
chance gives for those shares (logged both; it fails at twice chance plus its spread). The planets'
triangle budgets across many seeds are `planet_budget`'s. Rendered, it shoots the home planet at
Command Center 1 to 10 in two rows (`home-ladder`) and each level alone, close (`home-<cc>`); seeds 1
to 48 at their own sizes, twelve a sheet in four columns and three rows, each logged with its body,
family, rings, moons, clouds, caps, tilt and hue (`contact-1` to `contact-4`); each body's first six
seeds (`body-<name>`); one planet with each modifier, one ring band, two, a belt, one moon, two,
clouds, caps and the steepest tilt (`modifiers`); a hard, an even and an easy target live and cleared
(`cleared`); real targets, the fields of a sector of the shipped catalog
(`OutpostGenerator.summary`) laid out against a colony at Command Center 3, 6 and 10 with every storage
it may have, a row each, each logged and each row checked for more than one body (`real-targets`);
the home planet and six targets of six bodies placed by `RaidTargets.place_all` over the backdrop,
framed on the home planet and the easy targets, orthographic and perspective (`system-ortho`,
`system-persp`), and the whole system with a radius 0.8 target about 60 px across (`system-far`); the
system and a close trio in each of `PlanetModels.Look`'s three looks (`look-<look>`,
`look-<look>-close`; the chosen look's system shot is `system-ortho` again and may repeat); and a
target with two moons alone (`moon-start`), then, the clock running, a strip of eight frames 2.5 s
apart of its moons orbiting (`moon-orbit`).

`scenarios/planet_budget.gd` sweeps the planets' budget and reach (`docs/reference/art-style.md`,
**Planets**), headless, no shots, run with `--timeout 1800` (about six minutes):
`PlanetModels.target_data` for seeds 1 to 5,000 (about a tenth of them each body), each at its own
radius, at every band, cleared and live, in the chosen look, the hard band on 1,000 seeds in the two
other looks, the hard and cleared band on 400 at the radius's ends (0.4, 1.3), and `home_data` at all
ten levels in all three looks. Each set logs its most triangles by body and the seed that gave it, its
most draws, how close the reach came to `target_reach` and how far `target_reach` went as a share of
the radius; it checks every target within 2,200 triangles and four draws and every home planet within
3,000, counting every seed over, every node's reach within `target_reach` for its seed and radius and
`target_reach` within `MAX_TARGET_REACH` (2.2) times the radius (`HOME_REACH` for the home planet), and
on every 25th seed and every home planet that no vertex of any surface, the outline's included, lies
beyond the reach posed at its motion's extreme (every motion a spin about the center, a bobbing part
risen its height) and that the culling box (`PlanetModels.bounds_of`) holds it. Last, over 5,000
seeds, each body's own features (built without the colony, the orbiters and the clouds) within its
`BODY_TOP`, where rings, belts, moons and clouds start.

`scenarios/rig.gd` first checks the troops' tables in `effects.gdshaderinc` (between its `BEGIN`
and `END TROOP TABLES` lines) against `Rig`'s numbers (`docs/reference/art-style.md`, **The troops'
rig**). It proves the part rig, sockets and defense aim (`docs/reference/art-style.md`,
**Rig** and **Sockets**; `docs/reference/battle-view.md`, **Aim and muzzles**) on the ranger and
the laser turret. First a row of rangers on the field, the base's own views hidden, each an instance
of one MultiMesh (the shaders read a pose from `INSTANCE_CUSTOM` only there) in a fixed state:
standing, walking at three phases, aiming half and fully raised, and a shot's kick at two moments,
in profile, in battle (persona 1). In both modes it poses every vertex of the ranger's mesh on the
CPU through `Rig` (the shaders' mirror, its four joints a vertex) and checks that the forward leg is
the one each walking phase says, that no point dips far below the ground (the battle lifts a troop
onto its soles), that the muzzle socket points up across the chest as built (port arms, on the gun
hand's wrist under the elbow, the shoulder and the torso), level when aimed and up at a kick, and
that fully aimed and at the kick the left glove stays on the blaster (within 0.07 of its line). It also poses every unit type's model through `Rig` at walking (but
for a hovering type, whose x is its bank), aimed, kicked on either side's turn, punching and banked
states, and checks that a ground type stays above the ground (within a stepping foot's slack) and
that every socket stays on its part, a slide's socket kicked back on its own side's turn only.
Then a battle (`main.open_battle`, practice): a level 3 laser turret
and the Command Center against six rangers deployed by script. At the start of each frame it reads
the projectile started last frame (`BattleEffects.bolts_fired`, `last_bolt_from`, `last_bolt_color`) and
checks that a turret's starts at one of its muzzle sockets (within the hit shake), alternating
between the two, with the head facing its target within 10 degrees, and that a ranger's starts in
front of its ranger, toward the building it attacks, at its rifle and away from its middle.
Rendered, it shoots the row at camera size 24, 8 and 4, the rangers walking in at 24 and 10, the
battle paused a frame after a turret shot at 24 and 10 (the head turned, the flash at a barrel
tip), and a ranger close at size 6 after its shot.

`scenarios/view_states.gd` checks the comic style's view states on a fresh base, each with a
close-up screenshot: the selected Command Center's outlines in gold (and the override cleared on
deselecting), the placement ghost's body tinted valid on a free spot and invalid on the Command
Center with its outline left plain ink (a body whose surface 0 is a hologram passes with no
override, since a ghost leaves holograms alone), and a new building's scaffold; the cell grid hidden
with the selection, shown with the ghost and hidden again once it is placed. It first says the fresh
base's draw calls and frame rate.

`scenarios/environment.gd` checks the ground and the scenery on a fresh base
(`docs/reference/art-style.md`, **Environment**): the terrain, the perimeter, the rocks and the
crystal outcrops are each a body with an ink outline on `MaterialKit.ink()` that casts no shadow,
the terrain's body casting none either; the perimeter's body casts a shadow and is two surfaces,
the toon's and the holograms' (its fence); the background is a sky (`BG_SKY`) drawn by a
`ShaderMaterial`; no vertex of a rock or of the rubble lies within the perimeter's reach out of the
field (its own vertices' farthest, beside the sides and in the corners' quadrants, the corner
pylons' footings included), which the rocks' placement rule does not ensure; the terrain's
triangles are within 40,000; no
vertex of an outcrop lies within 4 units of the field; along each side of the field, 3.8 units out,
at 40 evenly spaced points, the terrain's heights spread by more than 0.1 (the ground is uneven)
and never pass 0.4 (it stays low by the curb), and the distance out at which its relief is full
(`BaseView.blend_end`) spreads by more than 3 units (the edge wanders; the terrain before the
wandering edge fails both, its ground there 0.83 to 0.88 high and its relief full 3 out
everywhere); and at the widest zoom, in a 1560x720 window (a 19.5:9 phone) and with the focus at
each corner of its bounds, the ray from every corner of the screen meets the terrain, so the sky
never shows: marched in half-unit steps over `BaseView.terrain_height`, it must enter the
terrain's extent above the ground (not under its raised outer edge) and meet the ground before it
leaves; and in a 1400x400 window (3.5:1), focused on the field's nearest corner, it does not, so
that view shows the sky. Those checks are worked out from `BaseView` and the camera's transform, so they hold
headless. One check runs rendered only (headless it logs that it skipped): on the widest shot in
the 1560x720 window, the average color of an 80x40 pixel box round the center of each of the
field's four quarters (clear of the buildings) and round two flat stretches of the ring agree
within 0.01 in HSL lightness and 0.02 in saturation, so the field renders in the ring's shade
(**Color**); it prints both. It screenshots the start zoom, the two far sides at the start zoom
(`far-sides`, focused 20 in from the field's far corner, the frame the edge-step check reads), the closest zoom on the field (its marks; the grid is hidden),
the closest zoom on a point where four of the field texture's tiles meet (`tile-corner`, where
nothing should show the tiles' edges), a wider stretch of the field at camera size 12 (`tiles`),
the perimeter at the middle of each side of the field at size 16 (`edge-top-left`, `edge-top-right`,
`edge-bottom-right`, `edge-bottom-left`, by the screen corner each side faces), the middle of the
+z side and the +x +z corner of the perimeter at the closest zoom (`perimeter-side`,
`perimeter-corner`), the widest zoom in the wide window and in the 3.5:1 one on the nearest
corner (`widest-wider`: stars beyond the ring, no bare color), the widest zoom in a 1600x400
window on the field's left corner (`widest-haze`: the sky's haze band beyond the ring's lower
left), a crater and an outcrop each centered,
the first mesa's wall where it faces the camera at the closest zoom (`mesa`, its foot and its rim)
and the mesa at size 24 (`mesas`); for the perimeter, the crater, the outcrop and the mesa it
widens the camera's bounds to the terrain's, since the player cannot center the view off the
field.

`scenarios/hud_menu.gd` checks the HUD on a fresh base. The top bar: antimatter hidden, each
meter's fill as wide as its track times amount over capacity (to a pixel) and the drone meter's
free and total drones. The build panel: closed at start with Build showing, and a tap where it
opens reaching the world; Build opens it on the first tab, and Build and Expedition hide under it;
a tap on each tab shows exactly that category's cards; a locked card is disabled with its "Needs
Command Center N"; taps on the panel's empty top row, on a meter, on the drone meter and on the close
button reach nothing behind them, and the close button closes the panel, Build and Expedition
coming back. A card: Metal Extractor reads "0 / 2"; a finger on it shows
it pressed, and lifting it closes the panel and begins placing, with the place bar in place of
Build, which comes back on canceling. A purchase (Crystal Harvester, through the menu, confirmed)
lowers the metal fill and busies the drone meter's one drone, both checked as at the start. Last, Build
over the new building's info panel clears the selection and opens the panel, and in a 1560x720
window the close button stays on screen. It screenshots the closed HUD, the open panel on each
tab, the card pressed, the place bar, the purchase (the meters after it, the busy drone meter and the new
building's info panel), and the open panel in the wide window. Where a check is about touch
routing, a scenario sends real events with `Input.parse_input_event` (`InputEventScreenTouch`,
`InputEventScreenDrag`): they arrive in window pixels, so map a HUD point through
`get_viewport().get_final_transform()`. They are delivered headless too, so those checks run in
both modes.

`scenarios/hud_directions.gd` is the HUD's gallery (`docs/reference/hud.md`), rendered: the debug
build's Template base with the build panel closed (`top`, the meters at their caps, each checked
to show its full state exactly when it is at its cap); the info panel on its Command Center at level
10, the top (`info-max`: "MAX LEVEL" in the upgrade's place, the picture at level 10, checked to come),
and on a Laser Turret (`info-defense`, every row a defense has, the panel checked as wide), and on a
Cadet Academy set to level 4 for the shot (`info-producer`: its three-cost upgrade beside Train, the
upgrade's content checked inside the button); the build panel on the Army tab with its
pictures made (`build-army`); the Cadet Academy's training page with two Rangers queued
(`training`); then, on a fresh base (Reset base, as every card on the template is maxed and
disabled), the Hangar's card held down by a real touch (`pressed`: its content sunk 7 px onto its shadow, checked
in a rendered run, as a headless one never draws the press) and the Resources tab with its locked
cards (`locked`, checked disabled with their "Needs Command Center" state). On the template and again on the
fresh base it walks every build card, tab by tab, and checks that its cost row lies inside the
card's ink border (`Hud.entry_cost_row`). Eight shots; headless
it checks the wiring and the full states.

`scenarios/hud_layout.gd` checks the HUD's layout on a fresh base. The top bar's row holds the
resource meters and then the drone meter, and nothing else. Under a notch-like safe-area
inset (48 at the sides, 44 at the top, 34 at the bottom) with the build panel open on the
defense tab, the top bar, the Build button, the tabs and the first card keep inside the inset
less `Hud.MARGIN` (Build hidden under the open panel), while the panel reaches the screen's sides
and bottom edge; it screenshots
that. Back on the whole screen, a real one-finger drag across the card strip scrolls it and
presses nothing. Then at the whole screen and under the inset it selects the Command Center: its info
panel is centered, and Expedition, Build and Train all show beside it, inside the inset, none of them
touching the panel or its hard shadow (Build and Train compact at both; `info-1280`, `info-1184`).
Last, it presses Build, resizes the window to 1280x900 two frames into the
opening slide, and checks that the panel ends open on the new bottom edge, and screenshots it. On
the fresh base it also checks each resource meter's icon, its sticker's edge and shadow included
(`HudIcon.drawn_rect()`), ends before its amount's digits, at the amount shown and at "9.9M / 9.9M".

`scenarios/drone_meter.gd` shows the top bar's drone meter (`docs/reference/hud.md`, **Drone
meter**); run it `--rendered`. On a fresh base it sets the real meter to 0/1, 1/1, 1/3, 3/3, 2/5,
0/5 and 5/5 drones free in turn and screenshots each beside the resource meters (`0of1` ..
`5of5`), checking the counts it shows, its text ("2 / 5"), that it ends the top bar's row and that
its count is clear of its slots: the count's rectangle (`count_rect()`, the text with its outline)
meets no slot's (`slot_rects()`, each with its slant and border) and both lie inside the trough
(`trough_rect()`, inside its border and its slanted sides), and what the drone icon draws, its
sticker's edge and shadow included (`icon_rect()`), meets neither. The most drones the data allows
(`DroneRing.most_drones`) are shot the same, all free and all busy, when the list does not hold
them, and before the shots every count up to the most is checked clear, unshot. Then every count
again at 2x on the panel color, in two columns (`2x`). The game's tick is held
(`main` set to `PROCESS_MODE_DISABLED`) while the meter shows counts the base does not have, so
the HUD's refresh does not put the real ones back, and the clock is fixed so the resource meters'
glint stands still.

`scenarios/train_units.gd` checks the training and research HUD (`docs/reference/hud.md`,
**Army panel**) on the debug build's Template base, pressed through its button, so every
producer and the Research Lab are at their top level and the Hangars are built. It centers a Cadet
Academy above where the panel opens, selects it with `tap_cell`, and checks that its info panel
reads "Housing 0 / capacity" and offers Train, which opens the training panel on the screen's
bottom edge, titled with the academy's name and level, its header's housing meter reading the
base's housing with its fill to match, and showing exactly its units' cards with an empty
queue. It queues two Rangers and a Breacher from the cards, the first by a real
touch, and checks the queue in `BaseState` and in the queue column, the crystal paid and the head's
time left, Build and Expedition hidden, every entry's cancel a 56 px touch target or more, and every
training card's cost row inside its border; cancels with the column's second entry's cancel, which removes the newest Ranger, and checks the queue,
the refund and the "Refunded" toast, as information; advances two seconds and, after the game's one-second tick,
checks the head's countdown (the HUD's tick path, with no state change); advances until the head
trains and checks the army, the header's
housing meter and the Ranger card's count, "Housed 1". Then it selects the Research Lab, which closes the
training panel, opens Research and checks the progress line, that exactly the unlocked units'
cards show, each with its cost row inside its border, the Ranger card's lines, a research of the Ranger paid for and named on the progress
line and its card, a second research refused with "Research already running" (a refusal's toast)
and nothing paid, the progress bar half filled halfway through, and the level reached once the research finishes. Last, a real tap on the panel's header reaches
nothing behind it, and a real tap on a building above the panel selects it and closes the panel;
then a tap selects a Hangar, whose info panel reads "Army housed used / capacity".
Then it presses Reset base, places a Cadet Academy and finishes it at level 1: with no Hangar its
info panel and the training header both read "No Hangar: build one to house units", the header
with no bar; the Breacher's card is disabled reading "Needs Cadet Academy 2", and a real touch on
it queues nothing; a Ranger is refused with "Not enough room in the Hangars"; the panel's
close button shows the info panel again with the academy still selected, Build and Expedition back;
and with the panel reopened each time, a deselection, another building selected and placing begun
(then canceled) each close it with Build and Expedition back (hidden while placing). No tap on the panels
reaches the world (a counter on `WorldInput.tapped`). It screenshots the academy's info panel with
Train, the training panel with the queue, after the first unit trained, the research panel with a
research running, the building selected outside, the Hangar's info panel, and the level 1
academy's locked cards.

`scenarios/train_menu.gd` checks the Train button and the Train panel (`docs/reference/hud.md`,
**Train panel**). On a fresh base: Train and Build inside the safe area at their sizes, Build left of
Train 16 px apart, both clear of Expedition, Train's burst inside the safe area; both hidden while
placing and under the build panel; Train opening the Train panel (`ui_tap`, `ui_open`) on the Cadet
Academy's tab with Build, Train and Expedition hidden, every tab locked, the tab's notice "Build a
Cadet Academy", no building acted on or selected, the Ranger's card locked; the Drydock's tab
(`ui_tab`) reading "Needs Command Center 5" with its own cards locked, a real touch on one buzzing and
queuing nothing; the close (`ui_close`) bringing the buttons back. A Cadet Academy placed and not
finished: Train opens on it, its chip "Lv 1, Building…", its cards locked; finished, "Lv 1, Idle". The
Command Center upgraded and a Hangar built (the stock set high enough, as `construction_drone` does),
Train touched beside the academy's info panel, a Ranger queued and the academy's upgrade started: its
chip reads "Lv 1, Upgrading · 1 queued" and the head "Paused"; the chosen chip's state line is in ink
and "Upgrading · 99 queued" fits the chip. Then the Drydock's locked tab open and Template base pressed:
the panel closes. On the Template base: the tab last used kept; the academy's tab on the academy that would finish
soonest (worked out independently from `queue_of` and `training_seconds_left`), selected in the world
(`placement.selected_id`, `base_view.selected_id`), the chooser listing every academy, the housing
meter in the queue's heading; a Ranger trained by a real touch from the Train panel, in `BaseState`
and the queue, its chip "1 queued", Train's badge "1" once closed; the academy's own panel (its info
panel's Train) showing the Ranger, a Breacher trained there; Train pressed with the academy selected
opening on it, showing both (Train touched beside the info panel, both shown with it); the Breacher
canceled from the Train panel; another academy chosen by its chip, then the close selecting the first
academy again with its info panel back; the Breacher gone from the academy's own panel; the Ranger trained while the Train panel shows it (its card's count, its chip "Idle"). The
Foundry's tab the same for an ability: made from the Train panel, seen and canceled in the Foundry's
own panel, gone from the Train panel. The chooser: two Rangers at one academy move the default to an
idle one (the close of a panel opened with nothing selected selecting nothing); its chip chooses the
first again, selected in the world, its queue shown. Then at 16:9, under a notch-like inset and in a
window widened to 19.5:9: Build and Train compact at the first two and full at the last; the info panel
of the Command Center, an academy and a turret centered at the width the rule gives, clear of
Expedition, Build and Train and its shadow clear of Build; Build and Train shown once deselected; the Train panel's tabs, close and chips inside the inset and at the touch floor. Last the
cost against the build panel's, once every picture is made: the press's own time and, rendered, the
draw calls once open (the Train panel's at most 1.5 times the build panel's), and no object made while
it rests through a tick and 30 frames. It screenshots the bottom bar, the locked tab, the academy being
built, the academy upgrading, the academy's tab with a Ranger queued, the badge, the Foundry's tab,
the chooser on another academy, and the info panel and the Train panel at each of the three sizes.

`scenarios/paint_walls.gd` checks wall painting and the edge scroll on a fresh base: Barrier Wall
from the menu enters paint mode with Done on the place bar; a drag along a row of twelve cells
places twelve walls at level 1's cost, drawn as one merged wall mesh whose triangles are its twelve
pieces' (an end piece at each end, ten joined both ways), with an outline instance that casts no
shadow; a tap places one and a tap on a wall nothing; a fast drag across the row fills the cells it
jumped and skips the wall; with no metal a drag places nothing and shows one toast; the brush is
VALID on the wall it just placed and INVALID with no metal; a drag held at the right edge scrolls
the camera and paints under the finger; a drag past the count limit stops there with one toast; Done
ends the mode with the walls kept. The cell grid shows with the brush and is hidden after Done. Then
the ghost of a 3x3 type and the selected drone bay are each held near the right edge: the camera
scrolls right, each stays under the finger, and the bay drops there; the grid is hidden with the bay
selected, shown while it is dragged and hidden once it drops. Last, a drag of the bay that a second
finger interrupts by pressing Close, then Reset base, ends at once (the grid hidden) and moves
nothing, on the old base or the new one. It screenshots the brush, the painted row and a close-up of
it at the closest zoom, the place bar with Done, the field after Done (`after-done`), and the ghost
and the bay at the edge. A held drag scrolls for a number of frames, so how far depends on the frame
rate; the checks hold at any distance.

`scenarios/wall_junctions.gd` checks walls that connect. It grows a fresh base to Command
Center 10, paints a straight run, a corner, a T, a cross, a ramp (a run whose walls end at
levels 1 to 10) and a two-level L and T (arms that stop at level 1, 2 or 3) by tapping, and
upgrades them together a level at a time to level 10. At each level it checks the merged wall mesh: every
wall view hides its model, the mask of a named cell in each shape (`WallMesh.mask_at`), every
wall's mask against the rule (four-connected, any levels), the mesh's triangles against the sum
of its pieces', and the outline's triangles against the sum of its pieces' outlines, each
outlining its steps down to neighbors whose solid segment is lower (by height: a level 5
wall's low slab is the lowest); at levels 3, 5, 7 and 10 named walls of the two-level shapes
show, or do not show, those steps' extra ink triangles, an L3 beside an L5 inking and the L5
not; and at level 10 every ramp wall's steps are the ones `RAMP_STEPS` names (each level steps
down to the one below it, but level 1 and level 5, and level 4 to both sides), each pair of
adjacent levels logged with its two solid tops. It
checks every piece's body is the same whatever its lower mask. It screenshots the pattern at the closest
zoom (level 1 also with the paint brush beside it). It checks that a wall's own model,
which the brush and the gallery show, is the lone post (its triangles logged), and that every
piece of every level and mask is within its level's tier's budget for a wall piece (250 at Base
and Gold, 300 at Chrome, 350 at Obsidian, 400 at Crown; the largest logged per level). Last, it selects the cross's center,
which stays merged with no gold outline (its own model, whose outlines turn gold, stays hidden),
and lifts it: the mesh drops it and its neighbors' joints, its own post shows, and carried back
and dropped it rejoins the cross; screenshots show it selected and in the air.

`scenarios/construction_drone.gd` checks the builder drone (`docs/reference/art-style.md`,
**Construction drone**) on the real build times. A Metal Silo placed on a fresh base gets a
drone of four instances over its scaffold and its view processes; the drone descends on arrival
(its height half a second apart), moves on round the site, and fires within ten seconds, the
beam running from the drone down to a point on the site within the footprint (plus the models'
0.15 slack) and the work band, its lowest point clearing the site's top by `CLEARANCE`, and the
timer label above the drone and `LABEL_OVER_DRONE` above the highest point it reaches. Advanced
past completion and synced, the finished silo's new view has no drone and processes only for its
moving parts (the plunger pump), while the old drone leaves under the base view, starting clear of the finished model, climbs and
frees itself. Then, with the metal and the crystal topped up by the scenario (the start's
amounts and caps do not cover both), the Command Center goes to level 2 and an upgrade of the
silo gets a drone again, clear of the model on its orbit a second in and firing at it with the
same checks, the label's included. Last, with the upgrade finished, a Metal Extractor is placed
(its cost topped up) and selected, a drag on it begins through `WorldInput`'s signals, and it
finishes while the drag holds: synced, the dragged view is kept and shows the finished model,
and its drone leaves, starting clear of that model's top (`site_height()`, which includes the
drag's lift); dropped one cell along x, the new view has no drone, the building and its view are
at the drop cell, and the grid's occupancy matches every footprint. Last, a view of the first
type whose level 1 has no moving part, finished, does not process. It screenshots the drone
arriving, firing at the scaffold (twice, a fifth of a second apart, to compare the sparks, the
rotors and the beam's flow), leaving, firing at the upgrading silo, and leaving the dragged
extractor, at camera size 10.

`scenarios/template_base.gd` checks the debug build's Template base (`TemplateBase`,
`docs/reference/input-camera.md`): it presses the HUD's button (`template_button()`) and checks
that every type is there at its count for the top Command Center level (`max_count` at
`max_cc_level()`), all at their top level and finished; that no two footprints overlap and all
lie inside the grid (on a `BaseGrid` of its own); that every wall has another wall beside it;
the design (`docs/reference/input-camera.md`, **The template base**): flood-filled four ways through
every cell but the walls', the walls close nine rooms (a region that reaches the field's edge is
the outside), the Command Center, the storages, the defenses, the Alliance Beacon and the Drone
Bays stand in rooms and the collectors and the other army buildings outside, no footprint across
two regions, no wall of the Command Center's room has the outside on its other side, no two
defenses of a type stand within a cell of each other, no Orbital Strike or EMP Burst, its point
on any half cell of the field, takes more than two of the key defenses (`KEYS`: the Plasma
Mortars, the Orbital Cannon, the Railguns, the Ion Beams, the EMP Towers, the Gravity Wells, the
Shield Generators; a strike by footprint within its radius, a burst by center, as the sim counts
them), and every edge of the field has open ground for deploys (`BattleSim.is_deploy_cell` on a probe of the layout); that every resource is at its cap; that every drone is free, on
the drone meter too; that the base was saved to the run's own file while `user://base.json`'s
modification time stayed the same, and took the place of what a killed write had left beside it
(`AtomicFile`); that every moving part of every model that is a node (carrying
`BuildingModels.MOVE_META`) moves: sampled every four frames for 1.5 seconds, a part
passes once any sample differs from its first pose, so a hammer's hold or a period that divides
the gap cannot hide it, but for the aiming parts that are still at idle by design (an idle Motion
of a zero swing, slide or spin, carried by none that moves: the railgun's rails, the orbital
cannon's mount and the tower riding it), which move only as they aim in battle; and that no model's
folded parts are held (`BuildingModels.held_at`) and each carries a motion that moves (its spin's rate
or its swing's or slide's amplitude, decoded with `Motion.from_channels`). Once the "Template base" toast has faded (2.5 seconds after the press),
rendered only (headless it logs that it skipped), it measures the whole base in a 1600x900
window at the widest zoom (camera size 44) and at the start zoom (24), each held 2.1 seconds and
then sampled every frame for three seconds through `Performance.get_monitor`: the most draw
calls (`RENDER_TOTAL_DRAW_CALLS_IN_FRAME`) and primitives (`RENDER_TOTAL_PRIMITIVES_IN_FRAME`) in
a frame and the render thread's CPU time a frame on average (measured on the root viewport, as
`model_gallery` does), each checked against a ceiling (1,600, 2.1 million, 6 ms) set well over
the measured figures (`docs/reference/art-style.md`, **Cost**), and the slowest frame's process
time (`TIME_PROCESS`, the slowest of the last second) and the frame rate (`TIME_FPS`), logged
only, since they are only as good as the machine is quiet. Then
it screenshots the whole base at the widest zoom in a 1560x720 window, then the plan: the field
straight from above in a 1000x1000 window with the HUD hidden (the camera set by hand, given its
own angle back after), then the field in three by three parts of 16 cells, each part centered and at camera
size 16 or as far out as it takes for the part, as tall as the tallest model standing on it (each
view's `site_height()`, said in the log), to fill no more
than 70% of the screen, so none runs under the HUD or off the screen; each part again a second
later where a part turns in it, to compare the two.

`scenarios/sounds.gd` checks the sounds (`docs/reference/audio.md`), headless or rendered (aloud with `--audible`):
every key in `Sounds.TABLE` loads as a 16-bit 44.1 kHz mono stream inside its category's length
bounds, looping as its recipe says; SFX, UI and Music send to Master, which has its limiter; every
one-shot plays once and shows in `recent_plays()`; 100 plays of one key in a frame sound once; a
flood of every one-shot, 50 ms apart, fills the 24 voices and no more, and a sting still takes one;
a loop sounds past its file's length and `stop()` frees its voice; a loop fading in, silenced,
leaves the next sound on its voice at its own level; three plays scheduled 0.1, 0.2 and 0.3 s
ahead sound in order within 50 ms of their time, and the drain turns off after; a play due soon
behind one due later is retired when it plays; the base's music plays from boot; a missing music
track is refused and `music(&"base")` starts the base's track again; a volume is kept
in the run's own `settings.cfg`; idle, no `_process` runs and no voice sounds. Every one-shot is
played in batches of eight with the pool gone quiet between, so a table of any size passes. Before those, the
boot: its sting once, and the base's ambience looping, faded in, ducked 8 dB under the open build
panel and back (it is then silenced, since the checks count voices). Then Build and Close tapped
(`ui_tap`, `ui_open`, `ui_tap_soft`, `ui_close`); each toast kind's sound, and a disabled card's lift
with a refusal's toast in one frame buzzing once, a drag off it not at all; the gear's settings
panel: its sliders setting Music, SFX and UI as they move, kept in the settings file when let go
(the Sound slider's tap), the mute and back, the panel opening again on what was set; the Command
Center tapped (its category's voice) and tapped again (nothing); a metal extractor placed on the
real numbers (`place_ok`), its drone firing within 8 s (`laser_work`), built and left to fill the
metal meter (`meter_full`); with the dev cheats on, the Command Center's upgrade (`build_start`)
finished (`build_done`); another construction finishing while a practice battle runs (nothing; its
drone, released out of the tree, still over the site), the ambience off in the battle and back after
it, a training panel open as the battle opens closing unheard, and the metal meter filling behind
the battle unheard; and that battle at 2x
against the template base's laser turrets, plasma mortars, missile batteries and Command Center alone, 40
Rangers and 5 Hover Tanks deployed as near the turrets as the zone allows (in the whole template
they sit deep inside and seldom fire): the turrets' shots and hits sound, a mortar's or missile's
landing does, Audio's cost a frame is logged, and the surrender plays one sting. The battle opens
on the combat track, and once it is left the base's track plays again.

`scenarios/sounds_battle.gd` checks the battle's sounds (`docs/reference/audio.md`, **Battle**),
headless or rendered. First the coverage from the tables: every `Weapons` type's shot and landing a
key or `&""`, every `Weapons.Kind`, `Impact`, `Death` and trap kind and every `BattleEvents` kind in
`Sounds`' maps, every key they name in the table. Then a practice battle against the template base
trimmed to one of each defense and trap, the Command Center, the buildings under the shield
generator's bubble and the walls within two cells of them, the traps moved beside the railgun (the
proximity mine), the laser turret (the grav trap and the mega mine) and the missile battery (the
flak mine), raided by every unit type with two of each
ability; it checks the opening's `battle_start`, the bed and the shield's hum held from the start,
the speed toggled to 2x (`speed_toggle`), End asked and kept (`confirm_open`), a deploy refused on a
defense's cell (`ui_denied`), the deploys of both classes, the strike, EMP and swarm cast (a
second strike on the shield generator and EMP on the orbital cannon after tick 300); then runs until
every wanted key has played (each kept defense's shot and landing, each unit's shot or, silent, its
landing, every death and its blast, each trap's, the hits, falls, shield, EMP, ability and loot
sounds) and every loop was held (`BattleView.loop_starts`), with a star won, or `BATTLE_WAIT`; that
every trap sprang; the mega mine's blast `TRAP_POP` (at 2x) after it sprang, which happened between
the frame it is seen gone and the one before (from `recent_times()`, within 40 ms; a long frame, as
a rendered run's first battle frames are, widens that span); surrenders; one sting with the result,
a chime for each star won (counted once the last has had its 0.15 s), only the bed held; and after
Return no voice sounding but the base's own ambience (`main.ambience()`) and nothing scheduled.
Then a second practice battle: a strike cast and, once the step that takes it has scheduled its
whine (more than nothing waiting), a surrender; on the result panel nothing waits and no
`strike_bolt` two seconds on, past its time, nor after Return (the surrender drops it). Audio's
cost a frame over the battle is logged; the rendered run shoots the battle at tick 200 and the
result.

`scenarios/profile.gd` is the performance profile, to re-run after every change made for cost: the
Template base idle at camera sizes 44, 24 and 10, again at 44 with the sun's shadow off, the
system map open (its way in completed at once, its sector seed fixed at 20261222 as `system_map`'s, so its targets and how many of their labels are near, and the whole frame's draw calls, repeat from run to run), the training panel open, and the Practice raid on it with the battle scenario's
army at every type's top level, deployed in three groups from tick 1 and sampled live at sizes 44
and 24 round ticks 200 and 1,000, again at 44 with the shadow off. Rendered, each sample is a
1600×900 window with vsync off, held a second (three after the shadow goes off), then sampled every
frame for three seconds: the frame's interval split into the main thread's part, the drawing and
the wait after it (`RenderingServer.frame_pre_draw` and `frame_post_draw`), the `Performance`
monitors, the shadow pass's primitives (`viewport_get_render_info`; the Compatibility renderer
counts its draw calls as 0, so the shadow's draws are the difference the shadow-off sample makes),
the render thread's CPU time (its GPU time reads 0 on this renderer), and the CPU time a frame of
each system `Profile` times (`src/game/profile.gd`: a static `enabled` flag only this scenario sets,
each timed entry point adding its microseconds under its key: `BuildingView._process` over every
view, `BattleView._process` by section, the sim's step, `BattleUnits`' buffer uploads,
`BattleEffects.draw` by list group). It also times `Hud.refresh`, `BaseView.sync`, the whole
`changed` chain and a second's production paid, the save's JSON, the system map's outposts and
MultiMesh buffer uploads, and logs the triangles and draws a frame by source (the buildings' bodies,
outlines and moving parts, the walls, the scenery; the units, each effect list, the rubble) and
each battle tick's alpha-blended fill (the effects' and the holograms' projected triangles, in
screens' worth); the meshes it counts are let go after each split and fill, so one the battle has
since replaced (the merged walls', rebuilt as walls fall) is not kept alive in the video memory it
reads. The log ends with a table, one row a sample, and a note on the nested systems:
`battle_view` holds `battle_steps` (which holds `sim_step`), `units_draw` (which holds
`units_upload`), `deaths`, `aim_defenses`, `draw_buildings`, `bars_upload`, `effects_draw` (which
holds every `fx_*`) and `walls_mask`, so the columns are not summed; `building_views` is apart;
`audio` (every `Audio.play`) is counted again inside whatever played it.
Each rendered sample checks that the window drew at least 99% of its frames (`frame_post_draw`
fired between one process and the next; in a hidden run the driver's forced draws count, as they
draw the frame), so frames that stop being drawn fail the run, and the
effect lists' member names it reads through `get()` are checked to resolve. Headless it skips the
samples and checks the wiring. Last the largest battle there can be, the same raid with 40 Rangers lent to the attacker against 40
given to the base (`docs/reference/battle.md`, **The garrison**): the most draw calls and primitives of any frame before the first of these is out, logged, and from
then until they are all out, checked against the ceilings of `art-style.md`, **Cost**, then two samples. No other cost is checked: the numbers are read.

The `anim_*` scenarios shoot every moving thing in the game as frame strips, the evidence for
the animation audit; each frame is framed with `frame_world` and every strip's line in the log
names its camera size. Their checks only make sure each subject did what its strip is meant to
hold; the strips are read by eye. The battles are practice battles opened through
`main.open_battle` with a hand-made setup (`docs/reference/battle.md`, **The setup and the
commands**), the battle HUD hidden and no unit selected, units deployed and abilities cast
through `BattleView.deploy` and `cast` or `script_commands`, never a touch; each army brings one
unit more than the scenario deploys, so a battle never ends and opens its result panel during a
strip. Each battle is surrendered and left before the next.

- `scenarios/anim_troops.gd`, the human troops' quick subset of `anim_units` (built on its battles
  and helpers; about a minute and a half rendered), every strip on the battle's clock
  (`BattleView.frame_step`, 1/60 s a frame, so the capture's pace never shows, the animation clock
  held in step with it and checked to have kept step through each strip) and cropped to the
  window's center half: for the ranger, the breacher and the jet trooper, from anim_units' side
  deploy, "<unit>-close-turn" (the jet's "-close-bank", checked to bank), "<unit>-close-walk" (two
  whole gait cycles, framed wider on the middle of its path), "<unit>-close-stop" and
  "<unit>-close-fire" (the breacher's "-close-charge": its run-in, crouch, leap and blast); then
  deployed down the screen of the silo, running up it as the player sees an attack,
  "<unit>-play-walk-24" and "-10" and "<unit>-play-fire-24" and "-10" (the breacher's
  "-play-charge-10"); then deployed up the screen of the silo, running at the camera so its face
  shows, "<unit>-front-run" (close) and "<unit>-front-run-10"; then "<unit>-hit" and
  "<unit>-deaths" (three of it two cells apart, killed at once in the view: three deaths); then the
  breacher slamming from three directions onto the silo (round) and onto a line of four walls
  (square), "breacher-slam-silo-0" and "-1" and "breacher-slam-wall-0" and "-1" its contact from the
  first two, and once more on the silo with its outlines dropped (its footprint's square in their
  place: its dive must stay out of the drawn wall and stop under a cell short); and last
  the squad, eight rangers, three breachers, three jet troopers, a dune runner and a hover tank on
  the defended silo: "squad-walk-24", "-10", "squad-fight-24", "-10" and "squad-deaths-24". Checks:
  each troop moved, banked (the jet), fired (the silo's hull drops) or charged; through its walk
  strip, posing its soles on the CPU as it was drawn, its soles never more than 0.02 under the
  ground and off it only in a stride's flight (0.06 at most), and its weight-bearing foot within 0.05
  of where it came down while it runs straight (the rest is the heel rolling in and the toe pushing
  off); each bolt leaves on the frame its shot is drawn (the troop drawn aiming at the start of its
  fire phase: kicked, its flash open); the breacher's body, posed as its blow lands, on the silo's
  drawn wall: no further than 0.05 into it and no more than 0.12 short of it, measured apart from the
  dive's own outline by rays cast along its line in, at four heights and its body's half width
  either side, against the building's drawn triangles (its view's, or the merged walls'), there and
  in each of the six slams; the three deaths three different ones, each played out, each troop's
  travel as it falls (its feet; a jet trooper's middle) logged a frame and checked to start near
  rest (but the jet trooper's, which carries its flight on), never drop by more than a quarter of
  its peak in a frame and end at rest; a ranger and a breacher deployed between the silo and a
  railgun on each side along the screen's width and killed by it, each falling away from it; the
  squad deployed and fighting.
- `scenarios/anim_units.gd` (long: `--timeout 900`): first every effect a unit's shot, landing or
  death draws is drawn once off the screen, so their shaders are compiled before any strip (a first
  blast compiled inside a strip held a frame 300 ms). Then every unit type at level 1 against a
  level 10 Metal Silo (its sturdiest, so it stands through every strip), deployed on the screen's
  right (the brawler, which closes in, on the lit side to the screen's left, out of the silo's
  shadow), beyond its reach by 4,000 field units or five seconds of its speed, whichever is more,
  so it is still on its way through every strip of its approach: `<unit>-close-bank` for a
  hovering type and `<unit>-close-turn` for any other (12 frames, 60 ms) from its deploy, turning
  about 90 degrees onto its course; `<unit>-close-move` (12 frames over two of its steps, 60 to 250
  ms a frame); `<unit>-move` (8, 100 ms) framed close on the unit (camera size 4 to 7 by its size;
  the four infantry cropped at size 5); `<unit>-close-stop` (20, 100 ms), the move-to-fire
  transition, from 0.6 s of its speed before it reaches its reach to after its first shot (for the
  breacher `breacher-close-charge`, 16 at 50 ms: its run-in, its dive and its blast); `<unit>-fire`
  (8, 50 ms) framed with `frame_span` on the unit and the silo (cropped for the infantry) from just
  before its second shot. The close strips are cropped, at 2.4 times the model's height (camera size
  3 to 6). After the fire strip, `<unit>-close-fire` (16 frames over two shots, 320 ms a frame at
  most; for the ranger, the siege walker, the hover tank and the titan, whose guns kick, 12 at 70 ms
  over one shot, so the kick and the return show), and `<unit>-close-death` (12, 70 ms), staged on
  the unit attacking in place through `BattleUnits.die`, framed lower and wider by its lowest
  point's height as drawn so a falling aircraft stays in the tile. Then, for every type,
  `<unit>-impact` (14, 70 ms), close (camera size 6, cropped) on the near side of the silo from
  just before its second shot (the breacher's charge as it reaches the silo): its projectile
  arriving and its impact. Then `<unit>-close-twin` for the dune runner, the siege walker, the titan
  and the gunship (16 frames over two shots): each deployed up the screen of the silo, so it fires
  three-quarters toward the camera and both its guns show. Then `<unit>-hit` (16, 40 ms) close on
  the unit attacking a level 1 Railgun, from just after its first hit, so a hit it survives shows;
  and `<unit>-death` (16, 80 ms, close on the unit, cropped) from when one shot is left in it and
  a railgun has it as its target, two level 7 Railguns shooting it down (the sim's death, so its
  effects show), the battle run at speed 2 while it waits, the ticks the strip ran over logged
  beside the tick it died by; and a skimmer killed in the view on the frame its shot is held (its
  hit and its death on one tick), the battle stepped 1/60 s a frame, checked to draw no beam after
  and its hit on the silo still heard (`building_hit`). Then one type of each class above the Base tier at its top level (the
  ranger at 8, the titan at 4, the hover tank and the gunship at 6): `<unit>-L<level>-close-move`
  and `-close-fire`. Last the play camera: a squad of every type (six rangers, three brawlers, two of
  the breachers, jet troopers, dune runners and skimmers, one of each machine and aircraft) deployed
  along a row on a silo guarded by two level 3 laser turrets and a level 3 railgun, framed on its
  middle: `squad-walk-24`, `squad-fight-24` and `squad-deaths-24` at the start zoom and
  `squad-walk-10` and `squad-fight-10` at the closest a player zooms (12, 100 ms), each cropped to
  the center half of the window, so a unit is as many pixels tall as the player sees it. It checks
  that each hovering type banks into its turn and each other type turns, that every type that
  fires has fired by the end of its stop strip and the breacher is gone after its charge, that the
  brawler's, the siege walker's and the titan's blows alternate sides (their drawn state's parity)
  and every twin strip's shots leave both muzzles, that each unit is hit in its hit strip, that a
  staged death plays out in `death_seconds`, and that the squad deploys and fights. It also measures
  each turn strip's time to 80% of its turn and checks the titan takes at least twice the ranger's;
  shoots the ranger, the dune runner and the gunship firing as the
  player sees them, from down the screen, `<unit>-play-24` and `-play-10` (16, 40 ms, cropped to the
  player's pixels); and runs eight breachers a tick apart on a three-cell barrier wall with a laser
  turret by it, the battle stepped a fixed 1/60 s a frame (`frame_step`, the phone's frame rate),
  so every run, headless or rendered, sees the same frames, `breacher-bunch` (24, 60 ms of battle,
  from the first dive), checking every frame that no walking breacher is drawn pitched longer than
  a dive, its wait and its rise (one whose wall another's charge took gives its dive up and gets
  back up), that every breacher that dies without its own charge plays its death, that every charge
  that goes off was drawn at its dive's end as its blow came, not upright, and, killing the first
  two breachers it sees getting up from a given-up dive (`BattleUnits.die` and the view's death:
  two in every run), that each plays its death and throws its dust (the view's mark that it threw
  it, and `Weapons.DUST` puffs over the body); then the bunch again at steps of 1/30, 1/90, 1/120,
  1/144 and 1/240 s, with a 200 ms hitch every 50 frames of 1/60 s, and at uneven steps (16, 60,
  16, 70, 16, 80 ms), and the breachers' crowd (forty one a tick on a wall three silos long with two
  laser turrets and a grav trap, where some stand at a face with no blow to come) at 1/60 s, with
  the hitch and at uneven steps, all with no strip, checking the charges, the pitched walkers and
  the deaths at each, and in every run that no breacher dives again from its rise on the target it
  gave a dive up on.
- `scenarios/anim_defenses.gd`: every type with a targets class (the guns and the traps) at
  level 1 and at its top level beside a level 1 Metal Silo, a Brawler (a Jet Trooper for an air
  defense: neither throws a shot that could be taken for the defense's) deployed by the silo, two
  cells from the defense, every strip on the battle's clock (`frame_step`). Per defense and level:
  `<type>-<level>-fire` (16 frames, 33 ms of battle; the plasma mortar 12 at 120 ms, the orbital
  cannon 16 at 150 ms, the gravity well, at level 5 for its level 1 so it holds 2.5 s, 24 at 100
  ms), framed with `frame_span` on the defense's head and the unit and cropped, from the tick it
  takes the unit as its target, so it holds the turn, the shot and its landing; and
  `<type>-<level>-play`, the same in a battle of its own at the play camera (size 24, uncropped).
  A trap: `<trap>-1-fire` (close, cropped) and `<trap>-<top>-play` (size 24), 16 at 50 ms from the
  deploy that springs it (the flak mine's two cells off it, so its canister's flight shows); the arc
  tower's fire strips at 20 ms a frame, so its lightning's re-jags show. At level 1 a defense also gets `<type>-impact` (8, 50 ms; the missile
  battery 10 at 60 ms, the plasma mortar 10 at 120 ms, the orbital cannon 12 at 150 ms, the
  gravity well 8 at 150 ms), close on the unit (camera size 6, cropped) from its next shot (a new
  projectile in the defense's color): the projectile arriving and its impact; and the gravity
  well `gravity_well-release` (8, 80 ms, from 6 ticks before its hold ends: the vortex fading
  out), and later `gravity_well-three` (16, 100 ms: the well holding three gunships at once, a
  vortex to each and its glow and swirl once; it checks all three are held). Then
  `building-fall` (12, 100 ms, from 250 ms before a Hover Tank's last shot on a Drone Bay: the
  collapse, the rubble popping up, debris and smoke), then every heap a battle can leave laid
  beside it, a row per accent and a heap per footprint 1 to 5, in the variants and quarter turns the
  battle view gives them, `rubble-heaps-24-1` and `-2` (camera size 24) and `rubble-heaps-12-1` to
  `-3` (size 12), `fall-<type>` for the bigger footprints (16,
  80 ms, camera size 9: a level 1 Metal Silo, Command Center and Hangar, 3x3 to 5x5, each felled by
  a top-level Titan, from 250 ms before its last shot, the battle stepped a tick a frame while it
  waits) and `wall-break` (12, 50 ms: a level 4 Breacher on a Barrier Wall; again at size 24,
  `wall-break-play`); last
  `unit-<unit>-play` (12, 33 ms, size 24): every unit type at level 1 firing on a level 10 silo
  from just before a shot (the breacher's charge as it reaches it), and `death-hover_tank-play` and
  `death-gunship-play` (20, 80 ms, size 24): each shot down by two level 7 Railguns, its wreck and
  its crash. It first checks that every
  armed type (one that targets, holds, throws or shields) and every unit has a weapon record of
  its own (`Weapons.has`). About eight minutes rendered: run it with `--timeout 900`.
- `scenarios/anim_aim.gd`: every defense that aims, at level 1 (and the plasma mortar, flak
  cannon, ion beam and orbital cannon at their top level), with a Metal Silo off to its upper
  right and a level 7 Dune Runner (a Gunship for the flak cannon) deployed off to its upper left,
  crossing its arc on the way to the silo (the next one deployed whenever the last falls):
  `<type>-<level>-aim` (16, 200 ms, camera size 9, cropped) from the deploy, the head turning
  toward the unit, checked to turn at least 25 degrees and face it within `AIM_READY`, and not
  to kick before its first shot; `<type>-<level>-fire` (12, 50 ms, size 7, cropped) from 100 ms
  before its next shot, checked to kick back at least 0.3 of its travel and no more often than
  it fires. Then `emp-freeze` (16, 250 ms): a level 6 missile battery aiming when an EMP Burst
  lands on it, checked that no moving part moves while it is disabled and that they move again
  once it wakes (the launcher's muzzle socket, and its radar, folded into the body, by the clock it
  is drawn at: the body's hold while set, else the clock); and `reveal` (8, 60 ms): a cloaked sentry as the unit comes within its range,
  checked to show every step of its fade in and end as itself. Before those, per pitching
  defense (at level 1, and the laser turret, flak cannon and ion beam at their top level too),
  `<type>-<level>-pitch` (16, 300 ms; the two lobbing guns' 1,000 ms; size 9, cropped): a unit
  deployed off to the screen's right comes at it (a Bomber for the guns that shoot at the air, a
  Brawler for the laser turret, the cloaked sentry and the plasma mortar, a Hover Tank from far
  off for the orbital cannon; the two lobbing guns' from the edge of their reach, so the barrels
  climb from their far elevation to their foot), checked that the barrels' elevation sweeps at least 15 degrees (or
  0.9 of the way to the elevation they want at the end, if that is less) and ends within
  `AIM_READY` of it; against the Bomber, that the elevation they want rises at least 5 degrees as
  it closes and that they never point lower than 5 degrees at it. Headless, each strip still takes
  its time, so the checks read the battle it would have shown.
- `scenarios/construction_drone.gd` also shoots the site's life as strips (8 frames): `site-arrive`
  at the play camera (size 24, cropped) as the drone comes in, then at a quarter, a half and three
  quarters of the build (the clock advanced, the reveal given 1.5 s to ease) `site-<percent>` close
  (size 10, cropped, the base's other views hidden) and `site-<percent>-play` at the play camera,
  the Command Center's upgrade in place at 10, 50 and 95 % (`upgrade-cc-<percent>`,
  `upgrade-cc-finish`) and the silo's at half (`upgrade-50`, `upgrade-50-play`). Checks the site
  shows the model under its hologram (at an upgrade the next level's over the standing model), and,
  at 10 to 90 % of the silo's build, that each new shot hits within 0.06 of the reveal line. It logs
  the draw calls with each site and after it.
  `site-finish` and `upgrade-finish` (8 frames, 70 ms, close) run from two frames before the build
  is done through the finish and the drone peeling away; checks the finished view plays its finish
  and then wears its own materials, and the old drone dips and climbs clear; a building finished
  while dragged plays the finish on its kept view and, dropped at once while the drone still
  leaves, not again on its new view. The drone's body is one opaque surface, its rotors unlit discs.
- `scenarios/view_states.gd` also shoots the Command Center lifted as it is dragged (checked raised,
  its folded parts held) as `lifted`, checks the invalid ghost's body and outline are on the
  lifted ghost shaders and its tile is the no-depth-test tile, and shoots the build panel with its
  locked cards as `locked`.
- `scenarios/anim_base.gd`: the construction drone over a Metal Silo placed on the fresh base,
  `drone-arrive` and `drone-laser` (8, 150 ms, camera size 6), then at its next shots
  `drone-beam` (framed on the beam at camera size 10, cropped) and `drone-sparks` (on the work
  point at size 4, cropped); then every type but the walls and the traps at level 1, its middle
  level and its top level, each a view of the scenario's own alone at the field's middle (the
  base's views hidden), `<type>-<level>` (8, 150 ms, cropped), framed on the moving part its
  idle reads by at that level at the camera size its `FOCUS` entry gives (by level band, 4.5 to
  16; a type without one, the other defenses, on its middle at 2.6 a cell; the Command Center
  from level 6, the hangar from level 6, the gravity well, the ion beam and the orbital cannon
  framed whole). Checks: the drone fires three times, and every view shot showed its model.
- `scenarios/anim_cycles.gd` (long: `--timeout 1200`): the idles over whole cycles and at the play
  camera, the base's views hidden. Every type but the walls and the traps: `<type>-play`, its
  level 1 and its top level side by side at the start zoom (size 24, cropped, so the pixels are the
  player's), and `<type>-<top>-cycle`, the top level framed whole, cropped; both 8 frames spanning
  the type's longest cycle (the slowest moving part of either level, 1.6 to 9 s), so the last
  frame is one cycle after the first and a loop's seam shows between them. Then `row-<type>`, six
  of the missile battery, the crystal harvester and the metal extractor at the top level in a row,
  at size 24 uncropped (8 frames over 3.5 s): identical buildings must not move in lockstep.
  Checks: every view showed its model; the six in each row run on six different clocks
  (`Motion.offset_at`); and, sampled every frame, every moving part's node carries its own
  building's bucket of the spread (`Motion.mark`, read back with `Motion.marked`) wherever its origin
  stands, so riders and marching figures run on their building's clock.
- `scenarios/anim_effects.gd`, every strip on the battle's clock (`frame_step`): `swarm-dome` (10,
  200 ms), `emp-ring` (8, 50 ms) and `emp-gray` (20, 200 ms: the stun and the waking), `emp-wake`
  (8, 50 ms, camera size 4, from two ticks before the turret wakes from a second burst: its wake
  flash), `strike-marker` (8, 100 ms), `strike-land` (16, 50 ms, from 12 ticks before it lands)
  and `strike-smoke` (8, 150 ms), close (camera size 6 to 8); then the same again but the wake in
  a battle of its own at the play camera (size 24), each name ending `-play`; `shield-hit` and
  `shield-drop` (8, 100 ms) on a shield generator's pool, and both again at size 24 (`-play`); `rubble-settle` (12, 100 ms) from a Drone
  Bay's fall and `smoke-column` (8, 150 ms) two seconds later. Then the crowds, the ground rings'
  pool (128) and the beams' (64) under the battle's own events. First the legal worst case at the
  top Command Center level, built from the catalog: every defense at its maximum count packed in a
  block, the plasma mortars and the orbital cannon on its east face firing at hover tanks deployed
  beside it before the window opens; every trap at its maximum count, each sprung by a unit deployed
  on it (a gunship on an air trap); and the Foundry's six abilities, Orbital Strikes and EMP Bursts
  (each EMP cast where it disables the most defenses), all in one frame, at every mix from six
  strikes to six EMPs (`crowd-legal-<s>s-<e>e-play`), checked to refuse no ground ring and no beam,
  the worst mix logged (six strikes: 67 rings and 12 beams at most). Then past the limit, beyond any
  legal attack: six EMP Bursts over sixteen laser turrets and three shield generators, six grav
  traps and two mega mines, and sixteen Orbital Strikes (eight rings each, reserved at the cast) in
  the same frame (`crowd-emp-play`), checked: the pool fills and overflows with no error; a full
  pool keeps its oldest rings and refuses the newest (`Timed.add`, counted in `Timed.dropped`: the
  first strike keeps all eight, the last's are refused); it frees as the strikes land and takes new
  rings. Each crowd is held 60 ticks at size 24 and shot just after its peak; every one is checked
  that no stun crackle is dropped, every trap springs and any bursts disable some of the block, and,
  rendered, that the most draw calls and primitives a frame over the hold and its render CPU a frame
  on average (the frames round the screenshot left out) stay under the Cost ceilings (1,600, 2.1 M,
  6 ms), with at most one frame over 6 ms, the first-use compile frame. Logged: the defenses
  disabled, the most rings and beams live and how many refused, every Timed list's refusals, and the
  frame's cost at the peak and at most. Last the pull: a hundred rangers caught by one grav trap
  beside two ion beams and three railguns, checked that it draws at most `MAX_PULLS` (24) pulls and
  the beam pool refuses no shot.
- `scenarios/anim_identity.gd`: the models' poses at fixed clocks (`fix_clock`), for comparing
  two trees' animation shot for shot: every type but the wall at level 1, its middle level and its
  top level, each alone at the field's middle (the base's views hidden), framed on its middle at
  2.6 a cell, and the gunship at Base and at Crown, each a screenshot `<type>-<level>-<k>` at the
  clocks 0.37, 2.9 and 7.41 seconds (repeats allowed). Run it rendered on each tree into its own
  `--out` and compare the shots of the same name (`Image.compute_image_metrics`): a part moved
  differently shows as a difference at a known clock. Checks: every view showed its model.

Each runs in about one to four minutes rendered, inside the watchdog's 300 seconds, but for
`anim_units` and `anim_cycles`, which take longer and are run with the `--timeout` they name.
