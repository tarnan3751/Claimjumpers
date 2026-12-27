extends HarnessScenario
## The Battle log and a raid's replay (docs/reference/hud.md, **Battle log**; battle-view.md,
## **Replays**) on the debug build's Template base, pressed by real taps.
##
## The Log button shows under the gear, a touch high, clear of every other control, on the whole
## screen and under a phone's safe area; it opens the log, which says there is no battle yet. Then a
## raid on an easy field, fought by a scripted attack with an ability cast through the system map's
## Attack as the player's is, is kept with the battle's and the generator's stamps. Two more are
## planted in the base's raids as they would be saved: a defeat with no stamp and a victory with the
## battle's alone. The log shows the three,
## newest first, each with its colony, its stars, its destruction, its loot and how long ago; only the
## first can be replayed, and a tap on a refused Replay buzzes. A building selected closes the log.
##
## Replay opens the battle again: no deploy tray, a plate that says so, Exit in End's place; a tap on
## the field deploys nothing and a drag pans. Run to its end, the sim's state hash is the stored
## result's, and the result shows with the plate and one button, Back, which returns to the base with
## the log still open and the whole base, its raids and resources included, as it was saved before.
## A second replay is left by Exit before its end, with the same. A raid that cannot be replayed, by
## its stamps or by what it holds, is refused with a toast even when its card's button is passed by.
## A replay that ends on another hash than its battle's says so on its result, whose tallest card,
## two rows of tiles, still lies inside a phone's safe area.
##
## Rendered, it saves the HUD with the button, the log empty and full, the replay in mid-battle and
## its result, and the HUD and the log on a wide phone's screen with a notch.

const SECTOR_SEED := 20261224
const BAND := "easy"
const ARMY := {"ranger": 60, "brawler": 20, "hover_tank": 12, "gunship": 6, "titan": 3}
const LEVEL := 10
const ABILITY := "orbital_strike"
const ATTACK_SEED := 7
## Seconds of battle a frame shows, at speed 2: four ticks, the most one frame steps.
const FRAME_STEP := 0.1
## The replay's ticks at its shot and at the early Exit.
const SHOT_TICK := 260
const EXIT_TICK := 60
## A 19.5:9 phone's window and its safe area's insets (hud_layout's notch).
const WIDE := Vector2i(1560, 720)
const NOTCH_SIDE := 48
const NOTCH_BOTTOM := 34

var _world_taps: int = 0


func run(main: MainScript) -> void:
	var hud: Hud = main.hud
	main.system_map.instant = true
	hud.template_button().pressed.emit()
	await frames(2)
	var state: BaseState = main.state
	state.sector.sector_seed = SECTOR_SEED
	state.changed.emit()
	main.world_input.tapped.connect(func(_at: Vector2) -> void: _world_taps += 1)
	await wait_seconds(main, 2.5)

	_check_button(main, main.get_viewport().get_visible_rect(), "the whole screen")
	await screenshot("hud")
	var heard := heard_counts(main)
	await _open_log(main)
	check_heard(main, heard, &"ui_tap", 1, "Log tapped")
	check_heard(main, heard, &"ui_open", 1, "Log tapped")
	check(hud.battle_log().is_empty() and hud.battle_log().rows().is_empty(), "with no raid kept the log says so")
	check(not hud.build_button().visible and not hud.train_button().visible and not hud.expedition_button().visible
		and not hud.log_button().visible, "the log owns the bottom edge: the buttons hide")
	await screenshot("log-empty")
	await tap_screen(main, hud.battle_log().close_button().get_global_rect().get_center())
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(not hud.is_log_open() and not hud.battle_log().visible and hud.log_button().visible and hud.build_button().visible,
		"its close button closed it, and the buttons are back")

	await _raid(main)
	check(state.raids.size() == 1, "the raid was kept")
	if state.raids.is_empty():
		return
	var kept := state.raids[0]
	check(main.battle_rules == BattleSim.rules_stamp(main.catalog)
		and str(kept.get("battle_rules", "")) == main.battle_rules + "+" + OutpostGenerator.rules_stamp(main.catalog),
		"it carries the battle's stamp and the generator's: %s" % kept.get("battle_rules", ""))
	_plant(main)
	await _check_log(main)
	await _check_replay(main)
	await _check_exit(main)
	await _check_refusals(main)
	await _check_differs(main)
	await _check_phone(main)
	check(_world_taps == 1, "one tap reached the world, the one meant for it (%d did)" % _world_taps)


## The Log button inside `area` (the safe area), a touch high, clear of every other control.
func _check_button(main: MainScript, area: Rect2, what: String) -> void:
	var hud: Hud = main.hud
	var button := hud.log_button().get_global_rect()
	var clear := hud.log_button().is_visible_in_tree() and button.size.y >= 56.0 and button.size.x >= 56.0 \
		and area.grow(0.5 - Hud.MARGIN).encloses(button)
	var others: Array[Control] = [hud.gear_button(), hud.build_button(), hud.train_button(), hud.expedition_button(),
		hud.drones_panel(), hud.reset_button()]
	for res: String in main.catalog.resources:
		others.append(hud.resource_panel(res))
	for other: Control in others:
		clear = clear and not other.get_global_rect().grow(8.0).intersects(button)
	check(clear, "on %s the Log button %s lies inside the margin, clear of every other control" % [what, button])


func _open_log(main: MainScript) -> void:
	await tap_screen(main, main.hud.log_button().get_global_rect().get_center())
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(main.hud.is_log_open() and main.hud.battle_log().is_visible_in_tree(), "the Log button opened the log")


## An easy field raided through the system map, from Attack to the result's Return, and the map left.
func _raid(main: MainScript) -> void:
	var state: BaseState = main.state
	var map: SystemMap = main.system_map
	for unit: String in ARMY:
		state.army[unit] = int(ARMY[unit])
		state.unit_levels[unit] = mini(LEVEL, main.catalog.unit_max_level(unit))
	state.ability_stock[ABILITY] = 1
	for res: String in main.catalog.resources:
		state.resources[res] = state.capacity(res) / 2
	main.hud.expedition_button().pressed.emit()
	await frames(3)
	while map.view().is_changing():
		await frames(1)
	for i: int in map.view().targets.size():
		if map.view().targets[i].band == BAND:
			map.select(i)
			break
	while map.sheet().is_waiting():
		await frames(1)
	map.sheet().attack_button().pressed.emit()
	await frames(2)
	var view: BattleView = main.battle
	check(view != null and view.mode == BattleView.Mode.EXPEDITION, "Attack opened an expedition's battle")
	if view == null:
		return
	check(main.battle_hud.replay_plate() == null and main.battle_hud.deploy_bar().visible
		and main.battle_hud.end_button().text == "End", "an expedition's HUD has its tray and End, and no replay plate")
	var attack: Array[Dictionary] = []
	attack.assign(ScriptedAttack.commands(main.catalog, view.battle_setup, "edge", ATTACK_SEED))
	view.script_commands(attack)
	await _to_result(main)
	main.battle_hud.return_button().pressed.emit()
	await frames(3)
	map.close_button().pressed.emit()
	await wait_seconds(main, 2.5)


## Runs the battle open to its result, four ticks a frame.
func _to_result(main: MainScript) -> void:
	main.battle.speed = 2
	main.battle.frame_step = FRAME_STEP
	while not main.battle_hud.is_result_open():
		await frames(1)


## Two raids before the one fought, as a save would hold them: one with no stamp, lost, 26 hours ago, and
## one won three hours ago kept with the battle's stamp alone; the one fought is five minutes old.
func _plant(main: MainScript) -> void:
	var state: BaseState = main.state
	var lost := state.raids[0].duplicate(true)
	lost.erase("battle_rules")
	lost["at"] = state.now - 26 * 3600
	(lost["result"] as Dictionary).merge({"stars": 0, "destruction": 23,
		"loot": {"metal": 0, "crystal": 0, "antimatter": 0}}, true)
	lost["battle"]["seed"] = 11
	var other := state.raids[0].duplicate(true)
	other["battle_rules"] = main.battle_rules
	other["at"] = state.now - 3 * 3600
	(other["result"] as Dictionary).merge({"stars": 3, "destruction": 100}, true)
	other["battle"]["seed"] = 12
	state.raids[0]["at"] = state.now - 300
	state.raids.push_front(other)
	state.raids.push_front(lost)
	state.changed.emit()


func _check_log(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var panel := hud.battle_log()
	await _open_log(main)
	var rows := panel.rows()
	check(rows.size() == 3 and rows[0].index == 2 and rows[1].index == 1 and rows[2].index == 0,
		"the log shows the three raids, newest first")
	for i: int in rows.size():
		say("replay_view: card %d: %s" % [i, " | ".join(panel.card_lines(i)).replace("\n", " ")])
	var result: Dictionary = state.raids[2]["result"]
	var lines := panel.card_lines(0)
	var expected := PackedStringArray(["%d%%" % int(result["destruction"]), "destroyed",
		RaidTargets.colony_name(int(state.raids[2]["battle"]["seed"]))])
	check(lines.slice(0, 3) == expected and lines[3].begins_with("Rival colony · CC ") and lines[4] == "5m ago",
		"the newest card reads its raid: %s" % ", ".join(lines.slice(0, 5)))
	check(rows[0].stars == int(result["stars"]) and rows[0].loot["metal"] == int(result["loot"]["metal"]),
		"with its %d stars and its loot %s" % [rows[0].stars, rows[0].loot])
	check(panel.card_lines(1)[4] == "3h ago" and panel.card_lines(2)[4] == "1d ago"
		and panel.card_lines(2).has("No loot"), "the others say how long ago, and one that it took nothing")
	check(not panel.replay_button(0).disabled and panel.replay_button(1).disabled and panel.replay_button(2).disabled
		and panel.card_lines(1).has(BattleLogRow.OLDER_RULES) and panel.card_lines(2).has(BattleLogRow.OLDER_RULES)
		and not panel.card_lines(0).has(BattleLogRow.OLDER_RULES),
		"only the raid fought under today's rules can be replayed; the others say why not")
	_check_cards(main, "the log")
	await screenshot("log")
	var heard := heard_counts(main)
	await tap_screen(main, panel.replay_button(1).get_global_rect().get_center())
	check(main.battle == null, "a refused Replay opens nothing")
	check_heard(main, heard, &"ui_denied", 1, "a refused Replay tapped")
	# The rows stay as built while nothing changed, and only their words move with the time.
	var card := panel.card(0)
	advance(60)
	# The game's one-second tick brings it.
	await wait_seconds(main, 1.2)
	check(panel.card(0) == card and panel.card_lines(0)[4] == "6m ago", "a minute on, the same card reads %s"
		% panel.card_lines(0)[4])
	# A building tapped in the world closes the log, as it does the build panel.
	var taps := _world_taps
	var tapped := main.camera.unproject_position(main.base_view.cell_to_world(state.buildings[1].cell, 4))
	if tapped.y < panel.get_global_rect().position.y - 10.0:
		await tap_screen(main, tapped)
	else:
		main.placement.select(1)
		_world_taps += 1
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(_world_taps == taps + 1 and not hud.is_log_open() and hud.info_panel().visible,
		"a building selected closed the log and shows its info panel")
	await _open_log(main)
	check(main.placement.selected_id == 0 and not hud.info_panel().visible, "Log lets the building go")


## Every card's texts and button lie inside it, and the button is a touch high.
func _check_cards(main: MainScript, what: String) -> void:
	var panel := main.hud.battle_log()
	var bad := PackedStringArray()
	for i: int in panel.rows().size():
		var box := panel.card(i).get_global_rect()
		for node: Node in panel.card(i).find_children("*", "", true, false):
			if (node is Label or node is Button) and not box.grow(3.0).encloses((node as Control).get_global_rect()):
				bad.append("%d %s %s" % [i, (node as Control).get("text"), (node as Control).get_global_rect()])
		if panel.replay_button(i).size.y < 56.0 or box.end.y > main.get_viewport().get_visible_rect().end.y:
			bad.append("%d's button or foot" % i)
	check(bad.is_empty(), "%s: every card's words and button lie inside it (outside: %s)" % [what, ", ".join(bad)])


func _check_replay(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var before := JSON.stringify(state.to_dict())
	var stored: Dictionary = state.raids[2]["result"]
	await tap_screen(main, hud.battle_log().replay_button(0).get_global_rect().get_center())
	await frames(2)
	var view: BattleView = main.battle
	check(view != null and view.mode == BattleView.Mode.REPLAY and view.rival and not hud.visible,
		"Replay opened the raid again, as a rival colony")
	if view == null:
		return
	var battle_hud: BattleHud = main.battle_hud
	check(battle_hud.deploy_bar() == null and battle_hud.replay_plate().is_visible_in_tree()
		and battle_hud.end_button().text == "Exit" and view.deploy_unit == "" and view.cast_ability == "",
		"no deploy tray, the plate up, Exit in End's place, nothing selected")
	check(view.field.scenery_seed == int(state.raids[2]["battle"]["seed"]), "on the same land")
	view.speed = 2
	view.frame_step = FRAME_STEP
	while view.sim.tick < 40:
		await frames(1)
	# A tap on the ground, and a drag across it, in the open middle of the screen.
	var deployed := view.sim.unit_count()
	var tick := view.sim.tick
	view.speed = 0
	var middle := main.get_viewport().get_visible_rect().size * Vector2(0.5, 0.5)
	await tap_screen(main, middle)
	check(view.sim.unit_count() == deployed and view.sim.tick == tick, "a tap on the field deploys nothing")
	var focus := main.camera.focus
	view.input.drag_started.emit(middle)
	view.input.dragged.emit(middle + Vector2(60, 0), Vector2(60, 0))
	view.input.drag_ended.emit(middle + Vector2(60, 0))
	check(not main.camera.focus.is_equal_approx(focus), "a drag pans")
	main.camera.focus = focus
	view.speed = 2
	while view.sim.tick < SHOT_TICK and not view.sim.is_over():
		await frames(1)
	check(not view.sim.is_over() and battle_hud.timer_text() != "", "in mid-battle at tick %d: %s left, %s, %d stars"
		% [view.sim.tick, battle_hud.timer_text(), battle_hud.destruction_text(), battle_hud.stars_lit()])
	await screenshot("replay")
	await _to_result(main)
	await frames(2)
	check(view.sim.state_hash() == int(stored["hash"]) and view.sim.tick == int(stored["ticks"]),
		"it ended as it was fought: hash %d (stored %d), tick %d" % [view.sim.state_hash(), int(stored["hash"]), view.sim.tick])
	var lines := battle_hud.result_lines()
	check(not lines.has(BattleHud.DIFFERS_TEXT), "and does not say it differs")
	check(lines[0] == ("VICTORY" if int(stored["stars"]) > 0 else "DEFEAT") and lines.has("%d%%" % int(stored["destruction"]))
		and battle_hud.return_button().text == "Back", "the result shows, with one button back: %s" % ", ".join(lines))
	await wait_seconds(main, 0.5)
	await screenshot("replay-end")
	await tap_screen(main, battle_hud.return_button().get_global_rect().get_center())
	await frames(2)
	await _check_back(main, before, "Back")


## Left before its end by Exit.
func _check_exit(main: MainScript) -> void:
	var before := JSON.stringify(main.state.to_dict())
	await tap_screen(main, main.hud.battle_log().replay_button(0).get_global_rect().get_center())
	await frames(2)
	check(main.battle != null, "Replay opened it again")
	if main.battle == null:
		return
	while main.battle.sim.tick < EXIT_TICK:
		await frames(1)
	check(not main.battle.sim.is_over(), "still being fought")
	await tap_screen(main, main.battle_hud.end_button().get_global_rect().get_center())
	await frames(2)
	await _check_back(main, before, "Exit")


## Replay asked for on raids that cannot be replayed, by the signal a card's button sends, whatever the
## card shows: each opens nothing and says so.
func _check_refusals(main: MainScript) -> void:
	var state: BaseState = main.state
	var good := state.raids[2]
	var whole := good.duplicate(true)
	whole["battle"] = state.raid_setup(2)
	var cases := {
		"other stamps": func(raid: Dictionary) -> void: raid["battle_rules"] = "1-0000000000000000",
		"no stamp": func(raid: Dictionary) -> void: raid.erase("battle_rules"),
		"an expedition's with the battle's stamp alone": func(raid: Dictionary) -> void:
			raid["battle_rules"] = main.battle_rules,
		"a bare raid with an expedition's stamps": func(raid: Dictionary) -> void: raid.erase("expedition"),
		"an expedition that is not an object": func(raid: Dictionary) -> void: raid["expedition"] = 3,
		"that under the battle's stamp alone": func(raid: Dictionary) -> void:
			raid["expedition"] = 3
			raid["battle_rules"] = main.battle_rules,
		"a defender that is not an object": func(raid: Dictionary) -> void: raid["battle"]["defender"] = 3,
		"an attacker that is not an object": func(raid: Dictionary) -> void: raid["battle"]["attacker"] = "x",
		"a result that is not an object": func(raid: Dictionary) -> void: raid["result"] = [],
		"a result with no hash": func(raid: Dictionary) -> void: raid["result"].erase("hash"),
	}
	var row := BattleLogRow.new()
	row.index = 2
	for name: String in cases:
		var raid := whole.duplicate(true)
		(cases[name] as Callable).call(raid)
		state.raids[2] = raid
		await _refused(main, row, name)
	state.raids[2] = good
	row.index = 7
	await _refused(main, row, "no such raid")
	state.changed.emit()
	await frames(2)


func _refused(main: MainScript, row: BattleLogRow, name: String) -> void:
	main.hud.show_message("")
	main.hud.replay_pressed.emit(row)
	check(main.battle == null and main.hud.toast_text() == "That battle can't be replayed"
		and main.hud.toast_kind() == Hud.ToastKind.REFUSAL, "%s: refused, '%s'" % [name, main.hud.toast_text()])
	await frames(1)


## A replay that ends on another hash than the one it is held to says so on its result.
func _check_differs(main: MainScript) -> void:
	var before := JSON.stringify(main.state.to_dict())
	var raid := main.state.raids[2]
	var stored := int(raid["result"]["hash"])
	raid["result"]["hash"] = stored + 1
	main.hud.replay_pressed.emit(main.hud.battle_log().rows()[0])
	raid["result"]["hash"] = stored
	await frames(2)
	check(main.battle != null, "the raid with another hash stored opened")
	if main.battle == null:
		return
	await _to_result(main)
	await wait_seconds(main, 0.5)
	var panel := main.battle_hud.result_panel().get_global_rect()
	check(main.battle_hud.result_lines().has(BattleHud.DIFFERS_TEXT)
		and main.get_viewport().get_visible_rect().encloses(panel),
		"its result says it differs, and fits the screen (y %.0f to %.0f)" % [panel.position.y, panel.end.y])
	await screenshot("replay-differs")
	main.battle_hud.return_button().pressed.emit()
	await frames(2)
	await _check_tallest(main)
	# The last refusal's toast, its time held under the battle, fades first.
	await wait_seconds(main, 2.6)
	await _check_back(main, before, "Back")


## The tallest result: a replay that differs, every unit type deployed and every ability used, so two
## rows of tiles, with loot; whole inside a phone's safe area.
func _check_tallest(main: MainScript) -> void:
	var setup := main.state.raid_setup(2)
	var army := {}
	for unit: String in main.catalog.unit_types():
		army[unit] = 8
	var stock := {}
	for ability: String in main.catalog.ability_types():
		stock[ability] = 1
	setup["attacker"] = {"army": army, "unit_levels": {}, "abilities": stock, "ability_levels": {}}
	setup["commands"] = ScriptedAttack.commands(main.catalog, setup, "edge", ATTACK_SEED)
	var error := main.open_battle(setup, BattleView.Mode.REPLAY, main.state.raids[2]["expedition"], 1)
	check(error == "", "a replay of every type opens: '%s'" % error)
	if error != "":
		return
	var full := main.get_viewport().get_visible_rect()
	var area := full.grow_individual(-NOTCH_SIDE, 0, -NOTCH_SIDE, -NOTCH_BOTTOM)
	main.battle_hud.apply_safe_area(area)
	await _to_result(main)
	await wait_seconds(main, 0.5)
	var hud: BattleHud = main.battle_hud
	var panel := hud.result_panel().get_global_rect()
	check(hud.result_tiles().size() == army.size() + stock.size() and hud.result_lines().has(BattleHud.DIFFERS_TEXT)
		and not hud.result_lines().has("No loot"), "every type's tile, the loot and the line that it differs show")
	check(area.encloses(panel) and panel.encloses(hud.return_button().get_global_rect()),
		"the tallest result (y %.0f to %.0f, %.0f tall) lies inside a phone's safe area (to %.0f)"
		% [panel.position.y, panel.end.y, panel.size.y, area.end.y])
	await screenshot("replay-differs-tallest")
	hud.return_button().pressed.emit()


## The base is back with the log open, and nothing about it changed.
func _check_back(main: MainScript, before: String, how: String) -> void:
	check(main.battle == null and main.battle_hud == null and main.base_view.is_inside_tree()
		and main.world_input.is_inside_tree() and main.hud.visible, "%s returned to the base" % how)
	check(main.hud.is_log_open() and main.hud.battle_log().is_visible_in_tree() and not main.system_map.is_open(),
		"with the log it was opened from still open")
	check(JSON.stringify(main.state.to_dict()) == before,
		"the replay changed nothing: the resources, the army, the stock, the sector and the raids are as they were")
	check(main.hud.toast_text() == "", "and says nothing")


## The HUD and the log on a wide phone's screen, its safe area in from the sides and the bottom.
func _check_phone(main: MainScript) -> void:
	var hud: Hud = main.hud
	main.get_window().size = WIDE
	await frames(4)
	var full := main.get_viewport().get_visible_rect()
	var inset := full.grow_individual(-NOTCH_SIDE, 0, -NOTCH_SIDE, -NOTCH_BOTTOM)
	hud.apply_safe_area(inset)
	await frames(3)
	var panel := hud.battle_log()
	check(absf(panel.get_global_rect().end.y - full.end.y) < 1.0 and inset.encloses(panel.close_button().get_global_rect())
		and panel.card(0).get_global_rect().position.x >= inset.position.x
		and panel.card(0).get_global_rect().end.y <= inset.end.y + 1.0,
		"on a wide phone the log rests on the bottom edge, its content inside the safe area")
	_check_cards(main, "the phone's log")
	await screenshot("phone-log")
	panel.close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	_check_button(main, inset, "a wide phone")
	await screenshot("phone-hud")
