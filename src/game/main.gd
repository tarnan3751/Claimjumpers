extends Node3D
## Root of the base screen. Owns the BaseState, builds the scene in code, and wires
## the camera, input, views and HUD together. See CLAUDE.md for the layering rules.
##
## Saving is local for now (user://base.json). When the server exists, the base comes
## from the server instead and commands are sent there; nothing below main.gd changes.
##
## The players on the system map are the client's (_show_players): they are asked for as the map opens
## and handed over whenever the client says they changed, so nothing here waits for an answer.
##
## The time comes from one TimeSource, and everything online goes through one OnlineClient
## (docs/reference/online.md). A debug build runs its client on the in-process fake (LocalBackend);
## a release build has no backend until there is a server. A `--backend=local`, `--backend=off` or, in a
## debug build, `--backend=ws://127.0.0.1:<port>` (a loopback server's, LoopbackBackend) user argument
## says otherwise, and `--backend-faults=<plan>` (FaultPlan.parse) sets what goes wrong on either. The
## fake's file (backend.json) and the device's (device.json) lie beside the save.
##
## A `--save-path=<file>` user argument (after `--` on the command line) replaces the
## save file, so the harness and the gates never touch the real one.
##
## main owns quitting: a window's close request saves, silences the sounds and waits
## QUIT_SETTLE_SECONDS for the mixer to let go of them before it quits, or the engine reports
## the playing music as leaked at exit. A `--quit-frames=<n>` user argument takes the same quiet
## path after n frames and says so in the log; the gate's boot uses it instead of `--quit-after`.
##
## A debug build (every run from the editor binary) applies the dev cheats
## (Catalog.apply_dev_cheats: every level free and built in one second at most) and the HUD
## shows the resources as infinite. A `--no-cheats` user argument keeps the real numbers; the
## harness passes it.
##
## A battle (BattleView) takes the base's place while it runs: open_battle() takes the base's view
## and input out of the tree, hides the HUD and adds the battle and its attack HUD (BattleHud) in
## their place; when it finishes (the result panel's Return), the base comes back. An expedition
## starts from the system map (SystemMap, its planetary system's scene, SystemView, swapped into the
## base's place while it is open, the world's input out of the tree and the HUD's base parts
## hidden): the chosen target's outpost (OutpostGenerator) raided by the army in the Hangars, drawn
## as a rival colony; its result is applied through PlacementController.raid_result, and the map
## opens again, straight into the system. An attack on another player begins there too, asked of the
## online client, is fought on the setup the server froze, and applies nothing itself (**An attack on
## another player**, below). The debug build's Practice raid (practice_setup) raids the
## template base instead, and its result is never applied, so the save and the real base are
## untouched by it. The HUD's Battle log plays a kept raid again (_on_replay_pressed) in the battle
## view's replay mode, which applies nothing either; the log is still open when it is left.
##
## The sounds (Audio, main.audio) are wired in _wire_audio: the base's events through their
## signals, the HUD and the system map by handing them the node, which their buttons play their
## taps on; the attack HUD's buttons through Audio.tap_buttons, and the battle's sounds by
## handing the node to the battle view (its opening's stab in open_battle). main plays the boot's
## sting, hears the base's completions by counting (_hear_completions) and keeps the base's
## ambience (_set_bed).

const DEFAULT_SAVE_PATH := "user://base.json"
## Between the two stamps of expedition_rules; neither holds one.
const RULES_SEPARATOR := "+"
const SAVE_PATH_ARG := "--save-path="
const NO_CHEATS_ARG := "--no-cheats"
const QUIT_FRAMES_ARG := "--quit-frames="
const BACKEND_ARG := "--backend="
const FAULTS_ARG := "--backend-faults="
const BACKEND_LOCAL := "local"
const BACKEND_OFF := "off"
## How long a quit waits after silencing the sounds, frames running: the mixer, on its own thread,
## lets go of a stopped sound after its next mix, and a frame after that frees it, so a count of
## frames is not enough (they can all pass inside one mix headless). 0.3 s, not 0.1: the Dummy
## driver mixes in large buffers (about 90 ms) and AudioServer.update() collects the released
## playback on a later frame, so 0.1 s leaked in rendered runs. As the harness driver waits.
const QUIT_SETTLE_SECONDS := 0.3
const SAVE_EVERY_TICKS := 10
## Seconds until players are asked for again, the system map open, when an answer brought none and named no
## time (_wait_for_players).
const PLAYERS_RETRY := 30
## No card of the player's, the same one each time (Hud.set_league).
const NO_PLAYER := {}
## The base's ambience (base_bed): how far a panel or the system map ducks it (dB), and how long its
## fades take (seconds).
const BED_DUCK_DB := -8.0
const BED_FADE := 0.6
## The HUD's pictures start rendering in idle frames this long after boot.
const PRERENDER_AFTER := 1.0

## How the base's ambience plays: not at all (in a battle), ducked under a panel or the system
## map, or full.
enum Bed { OFF, DUCKED, FULL }

## Where this run loads and saves the base.
var save_path: String = DEFAULT_SAVE_PATH
## Whether this run's catalog has the dev cheats applied.
var cheats: bool = false

## The game's clock. The harness sets its override before main enters the tree.
var time_source: TimeSource = TimeSource.new()
## What goes wrong on the backend; the harness sets it before main enters the tree. Null takes
## --backend-faults, or without it a phone's connection on the fake and nothing on a real socket.
var faults: FaultPlan
## Everything online; OFF without a backend.
var online: OnlineClient
## The alliance's part of the HUD, on that client.
var alliances: AllianceLink

var catalog: Catalog
## The stamp of the rules this run's battles are played by (BattleSim.rules_stamp), worked out once,
## as the catalog never changes: what a server is sent, and what a raid kept with its defender carries.
var battle_rules: String = ""
## An expedition raid's: battle_rules, RULES_SEPARATOR and the stamp of the rules its field is laid out
## by (OutpostGenerator.rules_stamp), as the raid is kept without its defender. A raid kept under
## another string than today's for its kind cannot be replayed.
var expedition_rules: String = ""
var state: BaseState
var base_view: BaseView
var camera: IsoCamera
var world_input: WorldInput
var placement: PlacementController
var hud: Hud
## The raid selection screen, its planetary system in the base's place while it is open.
var system_map: SystemMap
## The battle running in the base's place and its HUD; null when there is none.
var battle: BattleView
var battle_hud: BattleHud
## Plays the sounds.
var audio: Audio
## The base's key light, off while the system map's scene, with its own, is in the base's place.
var _sun: DirectionalLight3D
var _ticks: int = 0
## What a state change or the tick left to redraw, serviced once at the end of the frame's
## _process: the base's view, the ghost and the HUD; and the system map while it is open.
var _dirty: bool = false
var _sector_dirty: bool = false
## When players are asked for next while none are offered (unix; _wait_for_players).
var _players_due: int = 0
## The player an attack on is being begun, their target's id, "" for none: no other battle opens meanwhile.
var _setting_off: String = ""
## What the last attack to be settled added to the stores, as far as they had room: {"attack_id", "loot"}.
var _gained: Dictionary = {}
## The attack whose battle is being fetched to be shown again, its id, "" for none, and whether it is one of a war's, asked for
## on its page and not in the Battle log.
var _fetching: String = ""
var _is_fetching_war: bool = false
## The player aimed at by name (docs/reference/online.md, **In the game**): {} for none, or {"attack_id": the defense to be
## avenged, or "war_id": the war their base is of, "user_id", "card": theirs once looked at, {} until then}. It is on until
## the map it opens closes.
var _aimed: Dictionary = {}
## The attacks settled with nobody looking at the result, oldest first, until the log names whom each was on
## (_tell_outcome): {"outcome", "gained"} each.
var _untold: Array[Dictionary] = []
## Seconds since boot, counted up to PRERENDER_AFTER; and whether the HUD's pictures are rendering
## in the base's idle frames (Hud.prerender).
var _booted: float = 0.0
var _prerendering: bool = false
## The spread last handed to the shaders as anim_spread (Motion.spread()), -1 before the first.
var _spread: float = -1.0
## The frames to quit after (--quit-frames, 0 for none), the frames run, and whether a quit is under way.
var _quit_frames: int = 0
var _frames: int = 0
var _quitting: bool = false
## Where the camera looked at the base, and its zoom, when a battle opened: put back after it.
var _base_focus: Vector3 = Vector3.ZERO
var _base_zoom: float = IsoCamera.START_ZOOM_SIZE
## The base's ambience: how it plays, and its loop's id (0 while it is off).
var _bed: Bed = Bed.OFF
var _bed_id: int = 0
## Whether loading the save's offline catch-up finished anything (the boot's welcome).
var _caught_up: bool = false
## What the base held at the last change, counted for the completions it hears
## (_hear_completions): units in the army, abilities in stock, research levels, and the producers
## whose trained head waits for room.
var _trained: int = 0
var _made: int = 0
var _researched: int = 0
var _waiting: int = 0


func _ready() -> void:
	save_path = _save_path_from_args()
	get_tree().auto_accept_quit = false
	_quit_frames = _quit_frames_from_args()
	catalog = Catalog.load_default()
	if catalog.load_error != "":
		push_error("Game data is invalid: " + catalog.load_error)
		return
	cheats = OS.is_debug_build() and not OS.get_cmdline_user_args().has(NO_CHEATS_ARG)
	if cheats:
		catalog.apply_dev_cheats()
	battle_rules = BattleSim.rules_stamp(catalog)
	expedition_rules = battle_rules + RULES_SEPARATOR + OutpostGenerator.rules_stamp(catalog)

	_build_environment()

	audio = Audio.new()
	# A run with its own save keeps its own settings beside it.
	if save_path != DEFAULT_SAVE_PATH:
		audio.settings_path = _beside_save("settings.cfg")
	add_child(audio)

	base_view = BaseView.new()
	add_child(base_view)
	base_view.setup(catalog.grid_size)

	camera = IsoCamera.new()
	add_child(camera)
	camera.setup(base_view.area())
	camera.make_current()

	world_input = WorldInput.new()
	add_child(world_input)

	hud = Hud.new()
	hud.cheats = cheats
	hud.battle_rules = battle_rules
	hud.expedition_rules = expedition_rules
	add_child(hud)
	hud.setup(catalog)
	system_map = SystemMap.new()
	system_map.base_camera = camera
	system_map.setup(catalog)
	hud.add_screen(system_map)

	placement = PlacementController.new()
	placement.base_view = base_view
	placement.camera = camera
	placement.clock = time_source.now
	placement.expedition_rules = expedition_rules
	add_child(placement)
	placement.connect_input(world_input)

	hud.build_pressed.connect(placement.begin_place)
	hud.confirm_pressed.connect(placement.confirm_place)
	hud.cancel_pressed.connect(placement.cancel_place)
	hud.upgrade_pressed.connect(placement.upgrade_selected)
	hud.close_pressed.connect(func() -> void: placement.select(0))
	hud.reset_pressed.connect(_reset_base)
	hud.template_pressed.connect(_template_base)
	hud.practice_pressed.connect(_practice_raid)
	hud.raid_pressed.connect(func() -> void: online.raid_me())
	hud.skip_war_pressed.connect(func() -> void: online.wars.skip())
	hud.train_pressed.connect(_on_train_pressed)
	hud.cancel_training_pressed.connect(_on_cancel_training_pressed)
	hud.research_pressed.connect(_on_research_pressed)
	hud.make_pressed.connect(_on_make_pressed)
	hud.cancel_making_pressed.connect(_on_cancel_making_pressed)
	hud.research_ability_pressed.connect(_on_research_ability_pressed)
	hud.expedition_pressed.connect(open_system_map)
	hud.select_pressed.connect(placement.select)
	hud.replay_pressed.connect(_on_replay_pressed)
	hud.revenge_pressed.connect(_on_revenge_pressed)
	hud.alliance().base_pressed.connect(_on_war_base_pressed)
	hud.alliance().replay_pressed.connect(_on_war_replay_pressed)
	hud.league_asked.connect(func() -> void: online.refresh_board())
	system_map.closed.connect(_on_system_map_closed)
	system_map.world_swapped.connect(_show_system)
	system_map.scan_pressed.connect(_on_scan_pressed)
	system_map.attack_pressed.connect(_on_attack_pressed)
	system_map.player_attack_pressed.connect(_on_player_attack_pressed)
	system_map.scout_requested.connect(_on_scout_requested)
	placement.selection_changed.connect(_refresh_hud)
	placement.placing_changed.connect(_on_placing_changed)
	placement.command_failed.connect(hud.show_error)
	_wire_audio()

	_set_state(_load_or_create())
	# A new base is on disk before a server hears of it: one made anew at the next start, the game killed
	# in between, would be another base to it.
	if not FileAccess.file_exists(save_path):
		_save()
	time_source.start_from(state.now)
	time_source.rebase_needed.connect(_on_rebase_needed)
	start_online(_make_backend())
	audio.sting(&"offline_boot" if _caught_up else &"boot_sting")

	var tick := Timer.new()
	tick.wait_time = 1.0
	tick.autostart = true
	tick.timeout.connect(_on_tick)
	add_child(tick)
	audio.music(&"base")
	# The planets' one new shader compiled now, in the boot's slow frames, not as the map opens.
	system_map.warm()


## The sounds of the base and its HUD (docs/reference/audio.md, **Hooks**): a building tapped and
## a construction started (PlacementController), finished (BaseView); the HUD and the system map
## play their own (their buttons' taps, the panels).
func _wire_audio() -> void:
	hud.audio = audio
	system_map.audio = audio
	placement.sound = _base_sound
	base_view.sound = _base_sound
	base_view.building_finished.connect(func(_id: int) -> void: _base_sound(&"build_done", 0.0))


## The base's ambience's loop (Audio.loop), 0 while it is off: for the harness.
func ambience() -> int:
	return _bed_id


## The base's ambience to `bed`: started (faded in) from the first frame, ducked under a panel or the
## system map, stopped while a battle runs in the base's place and started again after it.
func _set_bed(bed: Bed) -> void:
	_bed = bed
	if bed == Bed.OFF:
		audio.stop(_bed_id, BED_FADE)
		_bed_id = 0
		return
	if _bed_id == 0:
		_bed_id = audio.loop(&"base_bed", BED_FADE)
	audio.set_loop_volume(_bed_id, BED_DUCK_DB if bed == Bed.DUCKED else 0.0, BED_FADE)


## Plays the base's sound `key` (its pitch varied up to `pitch_jitter`), `delay` seconds from now
## when it is given (Audio.schedule), unless a battle runs in the base's place (its view keeps
## syncing out of the tree, and a construction finishing then is not heard).
func _base_sound(key: StringName, pitch_jitter: float = 0.06, delay: float = 0.0) -> void:
	if battle != null:
		return
	if delay > 0.0:
		audio.schedule(key, delay, pitch_jitter)
	else:
		audio.play(key, pitch_jitter)


## The one animation clock, set before any view animates (main is their ancestor, so it
## processes first): Motion.clock() for the moving parts, anim_time for the shaders, and how far
## apart the buildings' clocks run (Motion.spread(), anim_spread). Then what the
## frame's state changes and the tick marked is redrawn, once however many there were: a command
## applied from input (which runs before _process) is drawn in the same frame.
func _process(delta: float) -> void:
	if _quit_frames > 0:
		_frames += 1
		if _frames == _quit_frames:
			print("main: quitting after %d frames" % _frames)
			_quit()
	RenderingServer.global_shader_parameter_set(&"anim_time", Motion.tick())
	if Motion.spread() != _spread:
		_spread = Motion.spread()
		RenderingServer.global_shader_parameter_set(&"anim_spread", _spread)
	if _booted < PRERENDER_AFTER:
		_booted += delta
	var idle := _booted >= PRERENDER_AFTER and state != null and battle == null and not system_map.is_open() \
		and not placement.is_placing() and not placement.is_dragging()
	if idle != _prerendering:
		_prerendering = idle
		hud.prerender(idle)
	var bed := Bed.OFF if battle != null else (Bed.DUCKED if system_map.is_open() or hud.is_panel_open()
		else Bed.FULL)
	if bed != _bed:
		_set_bed(bed)
	if _dirty:
		_dirty = false
		base_view.sync(state)
		placement.refresh()
		_refresh_hud()
	if _sector_dirty:
		_sector_dirty = false
		if system_map.is_open():
			system_map.refresh(state)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		time_source.paused()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		time_source.resumed()
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		_save()
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_quit()


## Quits quietly: the sounds shut down and QUIT_SETTLE_SECONDS waited, so nothing playing is
## left to the engine's exit. Phones never ask to close; the system ends the app.
func _quit() -> void:
	if _quitting:
		return
	_quitting = true
	if audio != null:
		audio.shut_down()
	await get_tree().create_timer(QUIT_SETTLE_SECONDS).timeout
	get_tree().quit()


## What the server did to the base, applied in its order and saved at once: the server lets go of an event
## the base has shown, and a new base that lost its tie to the account would be another one to it.
func _on_base_events(events: Array) -> void:
	# To now first, so that what an attack brings is told apart from what the base made meanwhile.
	state.advance_to(time_source.now())
	var losses := {}
	for event: Dictionary in events:
		var before := state.resources.duplicate()
		var error := placement.apply_online(event)
		if event["op"] == "attack_settled":
			var gained := {}
			for res: String in before:
				gained[res] = state.resources[res] - before[res]
			_gained = {"attack_id": event["attack_id"], "loot": gained}
		elif event["op"] == "defense_loss" and error == "":
			var lost := {}
			for res: String in before:
				lost[res] = before[res] - state.resources[res]
			losses[event["attack_id"]] = lost
		elif event["op"] == "war_reward" and error == "":
			var paid := {}
			for res: String in before:
				paid[res] = state.resources[res] - before[res]
			alliances.tell_reward(event["war_id"], event["reward"], paid)
		if error != "":
			push_warning("The base did not take the server's %s: %s" % [event["op"], error])
			break
	if not losses.is_empty():
		online.note_losses(losses)
	_save()


## The server's clock is far behind: the base's times go back by the difference, so that it does not
## stand still until the server catches up. A base not ahead of the server has none to move.
func _on_rebase_needed(server_time: int) -> void:
	if state.now > server_time:
		var error := placement.apply_online({"op": "rebase_clock", "to": server_time})
		if error != "":
			push_warning("The base's clock could not be set back: " + error)
			return
		online.mark_changed()
	time_source.rebased(server_time)


func _on_tick() -> void:
	state.advance_to(time_source.now())
	# Timer labels change every second even when nothing else did.
	_dirty = true
	hud.fit_safe_area()
	if system_map.is_open():
		system_map.tick(state)
		_tick_players()
	_ticks += 1
	if _ticks % SAVE_EVERY_TICKS == 0:
		_save()


## Marks the redraw _process does; production fires this every second on a producing base, and
## a command once per apply.
func _on_state_changed() -> void:
	_dirty = true
	_sector_dirty = true
	_hear_completions(false)


## What the base finished since the last change, heard (unless `quiet`): a research done, a unit
## trained, an ability made, a trained head left waiting for room in the Hangars. Core emits no
## event for them, so they are counted and compared, which allocates nothing; _set_state counts a
## new base quietly (the boot, Reset base, Template base).
func _hear_completions(quiet: bool) -> void:
	var trained := 0
	for unit: String in state.army:
		trained += state.army[unit]
	var researched := 0
	for unit: String in state.unit_levels:
		researched += state.unit_levels[unit]
	for ability: String in state.ability_levels:
		researched += state.ability_levels[ability]
	var waiting := 0
	for id: int in state.training:
		if state.training_status(id) == BaseState.TRAINING_WAITING:
			waiting += 1
	var made := state.stock_total()
	if not quiet:
		if researched > _researched:
			_base_sound(&"research_done", 0.0)
		if trained > _trained:
			_base_sound(&"train_done", 0.03)
		if made > _made:
			_base_sound(&"make_done", 0.04)
		if waiting > _waiting:
			_base_sound(&"housing_full", 0.0)
	_trained = trained
	_made = made
	_researched = researched
	_waiting = waiting


func _refresh_hud() -> void:
	if state == null:
		return
	hud.set_shield(_shield())
	hud.set_league(online.player if online != null and online.stopped == "" else NO_PLAYER)
	if alliances != null:
		alliances.refresh(state)
	hud.refresh(state, placement.selected_id, placement.is_placing(), placement.ghost_is_valid(),
		placement.is_painting())


## Fires on every move of the placement ghost, so the HUD updates only what a move changes.
func _on_placing_changed() -> void:
	hud.refresh_placing(state, placement.selected_id, placement.is_placing(), placement.ghost_is_valid(),
		placement.is_painting())


## A training card: one unit queued, or the reason it was not as a toast.
func _on_train_pressed(id: int, unit: String) -> void:
	var error := placement.train(id, unit)
	if error != "":
		hud.show_error(error)


## A queue entry: the newest of its unit canceled and refunded.
func _on_cancel_training_pressed(id: int, unit: String) -> void:
	var error := placement.cancel_training(id, unit)
	if error == "":
		hud.show_message("Refunded", Hud.ToastKind.INFO, &"queue_refund")
	else:
		hud.show_error(error)


## A research card: the research started, or the reason it was not as a toast.
func _on_research_pressed(unit: String) -> void:
	var error := placement.research(unit)
	if error != "":
		hud.show_message(Hud.research_error_text(error), Hud.ToastKind.REFUSAL)


## A making card: one ability queued, or the reason it was not as a toast.
func _on_make_pressed(id: int, ability: String) -> void:
	var error := placement.make(id, ability)
	if error != "":
		hud.show_error(error)


## A making queue entry: the newest of its ability canceled and refunded.
func _on_cancel_making_pressed(id: int, ability: String) -> void:
	var error := placement.cancel_making(id, ability)
	if error == "":
		hud.show_message("Refunded", Hud.ToastKind.INFO, &"queue_refund")
	else:
		hud.show_error(error)


## An ability's research card: the research started, or the reason it was not as a toast.
func _on_research_ability_pressed(ability: String) -> void:
	var error := placement.research_ability(ability)
	if error != "":
		hud.show_message(Hud.research_error_text(error), Hud.ToastKind.REFUSAL)


func _set_state(new_state: BaseState) -> void:
	if state != null and state.changed.is_connected(_on_state_changed):
		state.changed.disconnect(_on_state_changed)
	state = new_state
	state.changed.connect(_on_state_changed)
	_hear_completions(true)
	placement.state = state
	placement.cancel_place()
	placement.select(0)
	base_view.clear()
	base_view.sync(state)
	_refresh_hud()


func _reset_base() -> void:
	_replace_base(BaseState.create_new(catalog, time_source.now()))
	_save()
	hud.show_message("Base reset")


## Another base in the place of this one, tied to the same account where its events left off, and made
## the account's at the server too, whatever stood between the two.
func _replace_base(new_state: BaseState) -> void:
	var account := state.online_account
	var seq := state.online_seq
	_set_state(new_state)
	if account != "":
		placement.apply_online({"op": "link", "account": account, "seq": seq})
	online.take_over()
	_show_players()


## Debug builds only, like the reset: the base becomes the template, every type at its top
## level grouped by category (TemplateBase), and is saved at once.
func _template_base() -> void:
	_replace_base(BaseState.from_dict(catalog, TemplateBase.build(catalog, catalog.grid_size, time_source.now())))
	_save()
	hud.show_message("Template base")


## Debug builds only: raids the template base (TemplateBase, as the battle scenario builds it) with
## the army in the Hangars at its researched levels; nothing is applied when it ends.
func _practice_raid() -> void:
	if _is_setting_off():
		return
	var setup := practice_setup()
	if (setup["attacker"]["army"] as Dictionary).is_empty():
		hud.show_message("Train some units first", Hud.ToastKind.REFUSAL)
		return
	var error := open_battle(setup, BattleView.Mode.PRACTICE)
	if error != "":
		push_warning("The practice raid was refused: " + error)


## A practice raid's setup (docs/reference/battle.md): the template base's buildings and
## resources defending, the base's army at its levels attacking with the Foundry's stock at its
## levels, a seed from the clock (so each practice stands in a landscape of its own), no commands.
func practice_setup() -> Dictionary:
	var template := TemplateBase.build(catalog, catalog.grid_size, time_source.now())
	var army := {}
	var levels := {}
	for unit: String in catalog.unit_types():
		if state.army_count(unit) > 0:
			army[unit] = state.army_count(unit)
			levels[unit] = state.unit_level(unit)
	var abilities := {}
	var ability_levels := {}
	for ability: String in catalog.ability_types():
		if state.stock(ability) > 0:
			abilities[ability] = state.stock(ability)
			ability_levels[ability] = state.ability_level(ability)
	return {
		"seed": time_source.now() & SeededRng.MASK_32,
		"attacker": {"army": army, "unit_levels": levels, "abilities": abilities,
			"ability_levels": ability_levels},
		"defender": {"buildings": template["buildings"], "resources": template["resources"]},
		"commands": [],
	}


## The Battle log's Replay: the raid played again, or a toast that it cannot be. A battle on another player is
## the server's to give (_on_replay_ready).
func _on_replay_pressed(row: BattleLogRow) -> void:
	if _is_setting_off():
		return
	if row.attack_id != "":
		_fetch_replay(row.attack_id)
		online.fetch_replay(row.attack_id)
	elif not _open_replay(row.index):
		hud.show_message("Replay unavailable", Hud.ToastKind.REFUSAL)


## Plays kept raid `index` again from its setup (BaseState.raid_setup), an expedition's drawn as the
## rival colony it was; false when it cannot be. The raid itself decides, whatever its card shows: it
## must be current (BattleLogRow.is_current) and, as raids load unchecked, whole.
func _open_replay(index: int) -> bool:
	var setup := state.raid_setup(index)
	if setup.is_empty() or not BattleLogRow.is_current(state.raids[index], battle_rules, expedition_rules):
		return false
	var expedition: Variant = state.raids[index].get("expedition", {})
	var result: Variant = state.raids[index].get("result")
	if typeof(expedition) != TYPE_DICTIONARY or typeof(result) != TYPE_DICTIONARY:
		return false
	var fought_hash := BattleMath.whole((result as Dictionary).get("hash"))
	return fought_hash >= 0 and open_battle(setup, BattleView.Mode.REPLAY, expedition, fought_hash) == ""


## Opens the system map: the world's input out of the tree and the HUD's base parts hidden while it
## is open; nothing while a battle runs or a map is open. `quick` (back from a battle) goes straight
## into the system, without the star map switching on.
func open_system_map(quick: bool = false, wanted: String = "") -> void:
	if battle != null or system_map.is_open():
		return
	placement.cancel_place()
	placement.select(0)
	remove_child(world_input)
	hud.show_base(false)
	online.find_targets()
	system_map.open(state, quick, wanted)


## The system map's scene in the base's place, with its own light, or the base back with the HUD's
## base parts (the map's way out dims them live).
func _show_system(shown: bool) -> void:
	var view := system_map.view()
	if shown:
		remove_child(base_view)
		add_child(view)
	else:
		remove_child(view)
		add_child(base_view)
	_sun.visible = not shown
	hud.show_base(not shown)


func _on_system_map_closed() -> void:
	var is_war := false
	if _aimed.get("card", {}) != {}:
		is_war = _aimed.has("war_id")
		_aimed = {}
		_show_players()
	hud.show_base(true)
	if is_war:
		hud.alliance().open_war()
	if not world_input.is_inside_tree():
		add_child(world_input)


## The map's Scan: the next epoch with its sweep, or why not as a toast.
func _on_scan_pressed() -> void:
	var error := placement.scan()
	if error != "":
		hud.show_error(error)
	else:
		audio.play(&"scan", 0.0)


## What is left of `counts` (units or abilities) without those `out`, what an attack still to be settled has
## spent; only the types there are any of.
static func _left(counts: Dictionary[String, int], out: Dictionary) -> Dictionary:
	var left := {}
	for type: String in counts:
		if counts[type] > int(out.get(type, 0)):
			left[type] = counts[type] - int(out.get(type, 0))
	return left


## The detail's Attack on field `index` (laid out as `field`): the army in the Hangars and the
## abilities in stock, less those deployed and used in an attack on a player still to be settled, or on their way to
## another member of the alliance (_left: whether they are spent is the server's to say, so no time that passes here
## brings them back), and none of the units others gave, which fight players alone, at their
## levels, against the outpost, its field's seed the landscape's, the map closed for the battle. With no
## units it is refused with a toast.
func _on_attack_pressed(index: int, field: Dictionary) -> void:
	if _is_setting_off():
		return
	var out := online.committed()
	var army := _left(state.army, out["units"])
	if army.is_empty():
		var why := "Train some units first"
		if state.housing_used() > 0:
			why = "All units are busy\nStill confirming your last attack" if online.donations.on_their_way().is_empty() \
				else "All units are busy\nSending your donation..."
		hud.show_message(why, Hud.ToastKind.REFUSAL)
		return
	var abilities := _left(state.ability_stock, out["abilities"])
	var setup := OutpostGenerator.battle_setup(field, army, state.unit_levels, abilities, state.ability_levels)
	system_map.close()
	var error := open_battle(setup, BattleView.Mode.EXPEDITION, {"epoch": state.sector.epoch, "index": index})
	if error != "":
		hud.show_error(error)
		open_system_map(true)


## The army of the expedition being fought, {} for none: spent as it ends, so none of it is to give meanwhile
## (OnlineDonations.in_battle).
func _in_expedition() -> Dictionary:
	return battle.battle_setup["attacker"]["army"] if battle != null and battle.mode == BattleView.Mode.EXPEDITION else {}


## Runs the battle of `setup` in the base's place: "" or why the setup was refused. `mode`: what is
## done with its result (_on_battle_finished). `expedition` ({"epoch", "index"} of its field, empty
## for none): the defender is drawn as a rival colony, and an expedition's result is applied with the
## field's key. `fought_hash`: a replay's stored result's `hash`, which it should end on. `world_hue`: the
## defender is a player, drawn as a rival colony on their planet of that hue (RaidTargets.player_hue). `is_war`: it is a
## war's, on a base that holds nothing to take.
func open_battle(setup: Dictionary, mode: BattleView.Mode, expedition: Dictionary = {}, fought_hash: int = -1,
		world_hue: float = -1.0, is_war: bool = false) -> String:
	if battle != null:
		push_error("A battle is already open")
		return "a battle is already open"
	var view := BattleView.new()
	view.mode = mode
	view.fought_hash = fought_hash
	view.rival = not expedition.is_empty() or world_hue >= 0.0
	view.world_hue = world_hue
	view.war = is_war
	view.audio = audio
	var error := view.setup(catalog, setup, camera)
	if error != "":
		view.free()
		return error
	# The HUD hides first, so the panels the deselection closes slide away unheard.
	hud.visible = false
	placement.cancel_place()
	placement.select(0)
	remove_child(base_view)
	remove_child(world_input)
	battle = view
	add_child(battle)
	audio.music(&"combat", 1.5)
	audio.play(&"battle_start", 0.0)
	# The base is no longer idle: the prerender stops before the battle's HUD runs the preview for
	# its deploy cards, so the next frame's idle check leaves that run alone.
	if _prerendering:
		_prerendering = false
		hud.prerender(false)
	battle_hud = BattleHud.new()
	battle_hud.setup(catalog, hud.ui_theme(), hud.preview(), battle)
	add_child(battle_hud)
	audio.tap_buttons(battle_hud)
	_base_focus = camera.focus
	_base_zoom = camera.size
	camera.setup(battle.area(), battle.scene_bottom())
	battle.finished.connect(_on_battle_finished.bind(expedition))
	return ""


## The battle ended and was left: the base comes back as it was left. A practice applies nothing; an
## expedition's result is applied (_apply_expedition); an attack on a player went to the server as it
## ended (_on_attack_ready), and what comes of it comes as events, a war's leading back to the war; a replay, which may be left before its
## end, has nothing to apply and nothing to say.
func _on_battle_finished(setup: Dictionary, result: Dictionary, expedition: Dictionary) -> void:
	var mode := battle.mode
	var is_war := battle.war
	battle.queue_free()
	battle = null
	battle_hud.queue_free()
	battle_hud = null
	add_child(base_view)
	add_child(world_input)
	camera.setup(base_view.area())
	camera.size = _base_zoom
	camera.nudge(_base_focus - camera.focus)
	hud.visible = true
	audio.music(&"base", 2.0)
	_refresh_hud()
	match mode:
		BattleView.Mode.PRACTICE:
			hud.show_message("Practice: nothing applied")
		BattleView.Mode.EXPEDITION:
			_apply_expedition(setup, result, expedition)
		BattleView.Mode.PLAYER:
			if is_war:
				hud.alliance().open_war()
			else:
				open_system_map(true)
	_tell_outcome()


## An expedition's end applied with its field's key: a toast of the field cleared with its stars,
## or still open, and what came home (the loot up to storage), or the error; then the map again,
## the field stamped once cleared.
func _apply_expedition(setup: Dictionary, result: Dictionary, expedition: Dictionary) -> void:
	var before := state.resources.duplicate()
	var error := placement.raid_result(setup, result, expedition)
	if error != "":
		hud.show_error(error)
	else:
		var stars := int(result.get("stars", 0))
		var text := "Field still open"
		if stars >= 1:
			text = "Field cleared: %d %s" % [stars, "star" if stars == 1 else "stars"]
		var gains := PackedStringArray()
		for res: String in catalog.resources:
			var gained := state.resources[res] - int(before[res])
			if gained > 0:
				gains.append("+%s %s" % [Format.amount(gained), catalog.resource_name(res).to_lower()])
		if not gains.is_empty():
			text += "\n" + ", ".join(gains)
		# A field cleared, or anything brought home, is a reward.
		hud.show_message(text, Hud.ToastKind.REWARD if stars >= 1 or not gains.is_empty() else Hud.ToastKind.INFO)
	open_system_map(true)


# --- An attack on another player (docs/reference/online.md, **In the game**) --------------

## Whether an attack on a player is being begun, said in a toast: the server may freeze the army any
## moment, so no other battle begins with it.
func _is_setting_off() -> bool:
	if _setting_off != "":
		hud.show_message("Your attack is starting", Hud.ToastKind.REFUSAL)
	return _setting_off != ""


## The sheet's Attack on player `target_id`: the client is asked to begin it, and _on_attack_ready or
## _on_attack_failed follows. With no units it is refused at once, and so it is while another attack is
## still to be settled: the client makes its requests in turn and one attack at a time, so with none open as
## this one is asked for, a failure that comes before its answer can only be its own.
func _on_player_attack_pressed(target_id: String) -> void:
	if _is_setting_off():
		return
	if online.is_attacking():
		hud.show_message(OnlineText.reason(AttackRules.ERR_ATTACKING, ""), Hud.ToastKind.REFUSAL)
		return
	if state.housing_used() == 0 and state.reinforcements_used() == 0:
		hud.show_message("Train some units first", Hud.ToastKind.REFUSAL)
		return
	_set_setting_off(target_id)
	var user_id := RaidTargets.user_of(target_id)
	online.begin_attack(user_id, _defense_of(user_id), _war_of(user_id))


func _set_setting_off(target_id: String) -> void:
	_setting_off = target_id
	system_map.set_setting_off(target_id)


## The attack has begun, wherever the player has gone meanwhile: the battle opens on the setup the server
## froze. The client notes each command as it is given and has the result as it ends; nothing of it is
## applied here. A setup the sim refuses is given up, so that the attack does not stay open.
func _on_attack_ready(ticket: Dictionary) -> void:
	_set_setting_off("")
	system_map.close()
	var error := open_battle(ticket["setup"], BattleView.Mode.PLAYER, {}, -1, RaidTargets.player_hue(ticket["user_id"]), ticket.has("war"))
	if error != "":
		push_warning("The battle against another player was refused: " + error)
		online.give_up_attack()
		hud.show_message("Couldn't start the attack", Hud.ToastKind.REFUSAL)
		if not ticket.has("war"):
			open_system_map(true)
		return
	battle.commanded.connect(online.note_attack_command)
	battle.ended.connect(online.submit_attack)


## No attack, for `reason`: one never begun closes its sheet, and the players are asked for again, as
## something about them has changed, or, for a war's base, the war's page has the screen again, which says what has; one in battle or waiting to be settled is over and counts for nothing.
func _on_attack_failed(reason: String) -> void:
	if _setting_off != "":
		var is_war := _aimed.has("war_id")
		if is_war and _setting_off == RaidTargets.player_id(_aimed["user_id"]) and system_map.is_open():
			_set_setting_off("")
			system_map.close()
			hud.show_message(OnlineText.reason(reason, "Couldn't start the attack"), Hud.ToastKind.REFUSAL)
			return
		system_map.close_sheet_of(_setting_off)
		_set_setting_off("")
		if not is_war:
			_aimed = {}
		_show_players()
		hud.show_message(OnlineText.reason(reason, "Couldn't start the attack"), Hud.ToastKind.REFUSAL)
		if reason != Matchmaking.ERR_NOT_OFFERED:
			# After that one the client asks by itself.
			online.find_targets()
		return
	if battle != null and battle.mode == BattleView.Mode.PLAYER:
		battle_hud.call_off(OnlineText.not_counted(reason, ": "))
	else:
		hud.queue_message(OnlineText.not_counted(reason, "\n"), Hud.ToastKind.REFUSAL)


## What the server made of an attack, its events in the base already: on the result, or, with that no longer
## in view, in a toast.
func _on_attack_settled(outcome: Dictionary) -> void:
	if battle != null and battle.mode == BattleView.Mode.PLAYER:
		battle_hud.settle(outcome)
		return
	var gained: Dictionary = _gained["loot"] if _gained.get("attack_id") == outcome["attack_id"] else {}
	_untold.append({"outcome": outcome, "gained": gained})


## The attacks settled with their result no longer in view, or fought before the game was last closed, told
## in their order, a toast each after any other, once the log has their rows, which name the players, and no
## battle is on. One whose row has not come yet waits for it. A war's has no row, and names the player itself.
func _tell_outcome() -> void:
	if battle != null:
		return
	for told: Dictionary in _untold.duplicate():
		var outcome: Dictionary = told["outcome"]
		if outcome.has("war"):
			hud.queue_message(OnlineText.war_outcome(outcome), Hud.ToastKind.REWARD if int(outcome["war"]["gained"]) > 0 else Hud.ToastKind.INFO)
			_untold.erase(told)
			continue
		for entry: Dictionary in online.battle_log:
			if entry["attack_id"] == outcome["attack_id"]:
				hud.queue_message(OnlineText.outcome(catalog, str(entry["opponent_name"]), outcome, told["gained"]),
					Hud.ToastKind.REWARD if int(outcome["stars"]) > 0 else Hud.ToastKind.INFO)
				_untold.erase(told)
				break


## The attacks on the base that the player has not been told of, for the HUD to tell of once the base is in
## view: all of a time away together, so none while the server is still fighting its raids.
func _tell_defenses() -> void:
	if not online.is_raided():
		hud.set_defenses(online.untold_defenses())


## When the player's shield ends, as last heard; 0 while the base there is is not the one it covers.
func _shield() -> int:
	return online.shield_until if online != null and online.stopped == "" else 0


func _fetch_replay(attack_id: String, is_war: bool = false) -> void:
	_fetching = attack_id
	_is_fetching_war = is_war
	hud.battle_log().set_fetching(attack_id)
	hud.alliance().war().set_fetching(attack_id)


## The Replay of a defense in a war, which the server gives as it does any other's.
func _on_war_replay_pressed(defense: Dictionary) -> void:
	if not _is_setting_off():
		_fetch_replay(defense["attack_id"], true)
		online.fetch_replay(defense["attack_id"])


## The battle asked for last, on the planet it was fought on (a defense on the player's own base, in its own
## colors), unless the player has left the log, or the war's page, since; the map
## may have opened over either (_on_scouted). One
## fought by other rules than today's is refused, whatever its card showed.
func _on_replay_ready(replay: Dictionary) -> void:
	if replay["attack_id"] != _fetching:
		return
	var is_war := _is_fetching_war
	_fetch_replay("")
	if battle != null or system_map.is_open() or not (hud.alliance().is_on_war() if is_war else hud.is_log_open()):
		return
	if replay["battle_rules"] != battle_rules:
		hud.show_message("Replay is from an older version", Hud.ToastKind.REFUSAL)
		return
	var hue := -1.0 if replay["defender"] == state.online_account else RaidTargets.player_hue(replay["defender"])
	if open_battle(replay["setup"], BattleView.Mode.REPLAY, {}, replay["result"]["hash"], hue, is_war) != "":
		hud.show_message("Replay unavailable", Hud.ToastKind.REFUSAL)


## No replay, for `reason`. `not_found` gets the replay's own words, since OnlineText's speak of a player.
func _on_replay_failed(attack_id: String, reason: String) -> void:
	if attack_id == _fetching:
		_fetch_replay("")
		var why := "Replay unavailable"
		if reason != BackendResult.NOT_FOUND:
			why = OnlineText.reason(reason, why)
		hud.show_message(why, Hud.ToastKind.REFUSAL)


func _load_or_create() -> BaseState:
	if FileAccess.file_exists(save_path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		if typeof(data) == TYPE_DICTIONARY:
			var loaded := BaseState.from_dict(catalog, data)
			# Offline progress: finish timers and pay out production since the last save. Each
			# completion moves the revision, so the boot knows whether any came.
			var revision := loaded.buildings_revision
			loaded.advance_to(time_source.now())
			_caught_up = loaded.buildings_revision != revision
			return loaded
		push_warning("Save file unreadable, starting a new base")
	return BaseState.create_new(catalog, time_source.now())


func _save() -> void:
	if state == null:
		return
	var error := AtomicFile.write(save_path, JSON.stringify(state.to_dict(), "\t"))
	if error != OK:
		push_warning("Could not save the base: %s" % error_string(error))


## The online client on `backend` (null for none), on the base there is.
func start_online(backend: Backend) -> void:
	online = OnlineClient.new()
	online.setup(backend, time_source, _beside_save("device.json"))
	online.keep_base(func() -> BaseState: return state, battle_rules)
	online.donations.in_battle = _in_expedition
	online.base_events.connect(_on_base_events)
	placement.command_applied.connect(online.note_command)
	online.status_changed.connect(func(_status: OnlineClient.Status) -> void:
		_show_players()
		if online.is_online() and hud.league().is_failed():
			# It could not be had, and there is a server again.
			_ask_for_board())
	online.sync_stopped.connect(func(_reason: String) -> void:
		_show_players()
		_tell_defenses())
	online.targets_changed.connect(_show_players)
	online.scouted.connect(_on_scouted)
	online.attack_ready.connect(_on_attack_ready)
	online.attack_failed.connect(_on_attack_failed)
	online.attack_settled.connect(_on_attack_settled)
	online.log_changed.connect(func() -> void:
		hud.set_online_battles(online.battle_log)
		_tell_outcome()
		_tell_defenses())
	hud.defenses_shown.connect(online.told_defenses)
	online.raided.connect(func(reason: String) -> void:
		if reason != "":
			hud.show_message(OnlineText.reason(reason, "Raid failed"), Hud.ToastKind.REFUSAL))
	if hud.raid_button() != null:
		hud.raid_button().visible = backend is LocalBackend
		hud.skip_war_button().visible = backend is LocalBackend
	online.board_changed.connect(func() -> void: hud.league().show_board(online.board))
	online.board_failed.connect(func(reason: String) -> void: hud.league().show_failed(OnlineText.reason(reason, "")))
	online.replay_ready.connect(_on_replay_ready)
	online.replay_failed.connect(_on_replay_failed)
	online.scout_failed.connect(_on_scout_failed)
	add_child(online)
	if not catalog.online.is_empty():
		alliances = AllianceLink.new()
		online.add_child(alliances)
		alliances.setup(online, hud, catalog)
	_show_players()


## A player selected on the system map: the client's answer is the sheet's (scouted, scout_failed).
func _on_scout_requested(target_id: String) -> void:
	var user_id := RaidTargets.user_of(target_id)
	online.scout(user_id, _defense_of(user_id), _war_of(user_id))


## A player's base has been looked at: the raider's to be avenged on, or a war's, opens the map on their planet, whose sheet then
## asks for them anew as for anybody, since what a base holds changes; anybody else's is the sheet's.
func _on_scouted(user_id: String) -> void:
	if not _is_looking_at(user_id):
		system_map.set_scouted(RaidTargets.player_id(user_id), online.scouted_base(user_id).get("defender"))
		return
	var is_there := hud.alliance().is_on_war() if _aimed.has("war_id") else hud.is_log_open()
	_end_looking()
	if battle != null or system_map.is_open() or not is_there:
		# The player has gone elsewhere since.
		_aimed = {}
		return
	_aimed["card"] = online.scouted_base(user_id)["card"]
	_show_players()
	open_system_map(false, RaidTargets.player_id(user_id))


## The league's panel waits for a board again.
func _ask_for_board() -> void:
	hud.league().show_loading()
	online.refresh_board()


func _on_scout_failed(user_id: String, reason: String) -> void:
	if not _is_looking_at(user_id):
		system_map.set_scout_failed(RaidTargets.player_id(user_id), reason)
		return
	var otherwise := "Can't scout this base" if _aimed.has("war_id") else "Revenge unavailable"
	_end_looking()
	_aimed = {}
	hud.show_message(OnlineText.reason(reason, otherwise), Hud.ToastKind.REFUSAL)


func _end_looking() -> void:
	hud.battle_log().set_looking("")
	hud.alliance().war().set_looking("")


## The Battle log's Revenge: whoever made that attack is looked at first, and the map opens on them once the server
## says that they can be attacked (_on_scouted); else a toast says why not, and the revenge is left.
func _on_revenge_pressed(row: BattleLogRow) -> void:
	if _is_setting_off() or not _aimed.is_empty():
		return
	if online.is_attacking():
		hud.show_message(OnlineText.reason(AttackRules.ERR_ATTACKING, ""), Hud.ToastKind.REFUSAL)
		return
	_aimed = {"attack_id": row.attack_id, "user_id": row.opponent, "card": {}}
	hud.battle_log().set_looking(row.attack_id)
	online.scout(row.opponent, row.attack_id)


## Scout or Attack on a base of the other side's in a war: it is looked at first, as a raider is for a revenge, and the map
## opens on their planet, from whose sheet it is attacked.
func _on_war_base_pressed(base: Dictionary) -> void:
	if _is_setting_off() or not _aimed.is_empty():
		return
	var war_id: String = online.wars.state()["war"]["war_id"]
	_aimed = {"war_id": war_id, "user_id": base["user_id"], "card": {}}
	hud.alliance().war().set_looking(base["user_id"])
	online.scout(base["user_id"], "", war_id)


## Whether the look at `user_id` is the one Revenge or the war's page asked for, before there is a map.
func _is_looking_at(user_id: String) -> bool:
	return _aimed.get("user_id") == user_id and (_aimed["card"] as Dictionary).is_empty()


## The defense that an attack on `user_id` would avenge, "" for none.
func _defense_of(user_id: String) -> String:
	return _aimed.get("attack_id", "") if _aimed.get("user_id") == user_id else ""


## The war an attack on `user_id` is of, "" for none.
func _war_of(user_id: String) -> String:
	return _aimed.get("war_id", "") if _aimed.get("user_id") == user_id else ""


## The players the client was offered, on the system map while the base is in step with a server; none
## out of a session or once the sync has stopped, when none could be scouted or attacked. A raider to be avenged on, or a war's base,
## stands among them, in the place of one of them where the map would have one too many.
func _show_players() -> void:
	var can_attack := online.is_online() and online.stopped == ""
	var cards: Array = online.targets if can_attack else []
	var raider: Dictionary = _aimed.get("card", {})
	if can_attack and not raider.is_empty():
		cards = [raider] + cards.filter(func(card: Dictionary) -> bool:
			return card["user_id"] != raider["user_id"]).slice(0, RaidTargets.MAX_PLAYERS - 1)
	system_map.set_player_cards(cards)
	_show_status()
	_wait_for_players()


## With nobody offered, players are asked for again when the next set is due, which the client leaves to the
## game, or, with none awaited (nobody in reach, or a request refused), after PLAYERS_RETRY.
func _wait_for_players() -> void:
	var now := time_source.now()
	_players_due = online.targets_refresh_at if online.targets_refresh_at > now else now + PLAYERS_RETRY


## Why there are no players on the system map, on its status chip (OnlineText.no_players), and what attacking
## one costs the player's own shield, on the sheet; for a war's base, how the player stands to attack it.
func _show_status() -> void:
	var least: int = catalog.online["matchmaking"]["min_cc"]
	system_map.set_status(OnlineText.no_players(online, least if state.cc_level() < least else 0, time_source.now()))
	system_map.set_shield_cost(OnlineText.shield_cost(catalog, _shield(), time_source.now()))
	var aim := WarPage.aim_at(online.wars.state(), _aimed["war_id"], _aimed["user_id"], time_source.now()) if _aimed.has("war_id") else {"words": "", "can": false}
	system_map.set_war(RaidTargets.player_id(_aimed["user_id"]) if _aimed.has("war_id") else "", aim["words"], aim["can"])


## The open map each second: the wait on the chip counts down, and the next set of players is asked for
## when it is due. A request refused brings no answer, so the next wait begins as it is made.
func _tick_players() -> void:
	_show_status()
	if online.targets.is_empty() and time_source.now() >= _players_due:
		_wait_for_players()
		online.find_targets()


## The backend this run is to use, null for none.
func _make_backend() -> Backend:
	var choice := backend_choice(OS.get_cmdline_user_args(), OS.is_debug_build())
	if choice == BACKEND_OFF:
		return null
	var is_loopback := LoopbackWire.is_url(choice)
	if choice != BACKEND_LOCAL and not is_loopback:
		push_warning("No backend for '%s'; playing without one" % choice)
		return null
	if faults == null:
		faults = FaultPlan.new() if is_loopback else FaultPlan.played()
		for arg: String in OS.get_cmdline_user_args():
			if arg.begins_with(FAULTS_ARG):
				faults = FaultPlan.parse(arg.trim_prefix(FAULTS_ARG))
	if is_loopback:
		var loopback := LoopbackBackend.new()
		loopback.setup(choice, faults)
		return loopback
	var backend := LocalBackend.new()
	backend.setup(_beside_save("backend.json"), time_source.device_now, faults, catalog)
	return backend


## What --backend names, or the build's own: the fake for a debug build, none for a release one, so
## no player ever meets it as a server. A release build takes no loopback server either.
static func backend_choice(args: PackedStringArray, debug: bool) -> String:
	for arg: String in args:
		if arg.begins_with(BACKEND_ARG):
			var named := arg.trim_prefix(BACKEND_ARG)
			return named if debug or not named.begins_with("ws://") else BACKEND_OFF
	return BACKEND_LOCAL if debug else BACKEND_OFF


## A file of this run's own in the save's directory, so a run with its own save shares none.
func _beside_save(file_name: String) -> String:
	return save_path.get_base_dir().path_join(file_name)


static func _quit_frames_from_args() -> int:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(QUIT_FRAMES_ARG):
			return arg.trim_prefix(QUIT_FRAMES_ARG).to_int()
	return 0


static func _save_path_from_args() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(SAVE_PATH_ARG):
			return arg.trim_prefix(SAVE_PATH_ARG)
	return DEFAULT_SAVE_PATH


## The comic style's light (docs/reference/art-style.md, **Light and shading**): deep space
## behind, with stars and a nebula haze (sky.gdshader), a cool ambient for the sides the sun misses,
## and one warm key light whose filtered, single-split shadow the toon shader draws into its shadow
## band with a dotted edge. Linear tonemapping, so the accent colors come out as picked.
func _build_environment() -> void:
	var environment := Environment.new()
	# The sky is drawn on the view's plane, so it takes the camera's fixed angle. It lights
	# nothing: the ambient light is a color and there are no reflections.
	var sky_material := ShaderMaterial.new()
	sky_material.shader = preload("res://src/game/sky.gdshader")
	sky_material.set_shader_parameter("view_basis",
		Basis.from_euler(Vector3(deg_to_rad(IsoCamera.PITCH_DEG), deg_to_rad(IsoCamera.YAW_DEG), 0.0)))
	sky_material.set_shader_parameter("space", MaterialKit.SPACE)
	sky_material.set_shader_parameter("haze", MaterialKit.TERRAIN)
	sky_material.set_shader_parameter("star_tint", MaterialKit.ENERGY)
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = MaterialKit.AMBIENT
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)

	var sun := DirectionalLight3D.new()
	_sun = sun
	sun.rotation_degrees = Vector3(-55.0, -30.0, 0.0)
	sun.light_color = MaterialKit.SUN
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 80.0
	sun.shadow_normal_bias = 5.0
	sun.shadow_bias = 0.3
	add_child(sun)
