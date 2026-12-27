extends HarnessScenario
## The system map (docs/reference/hud.md, **System map**; input-camera.md, **SystemCamera**) on the
## debug build's Template base (Command Center 10), opened through the Expedition button.
##
## The way in and out, for real: Expedition switches the star map on over the base, the close button
## switches it off, every frame of each timed (the slowest under OPEN_BUDGET_MS rendered) and
## watched: the base's camera's size and focus never change, the system's camera never eases, the
## overlay shows; after each the overlay is hidden with no still picture kept, and after the way out
## the base is given back exactly as it was (the base's camera's size and focus and its being current,
## the base's view, the world's input and the HUD's base parts in place, the base's light on) and the
## map no longer processes. Rendered, a second way in and out sample every frame's mean brightness,
## at least DARK_FLOOR (no blink to black), and are shot as strips. A toast up as either way starts
## shows once: the live toast is held hidden at every frame of the way (the still picture carries it)
## and shows again after. A touch half way in and half way out skips it and presses nothing under it
## (a press where Scan sits on the way in starts no scan; one where Build sits on the way out leaves
## the build panel shut); rendered, a resize of the window during either cuts it short; `instant`
## completes both at once; the device's back on the way in turns it back to the base. CYCLES ways in
## and out, each skipped part way, leave no more than CYCLE_SLACK objects and no orphan nodes behind.
## From then on `instant`.
##
## The whole system: every planet on screen and clear of the header's controls, on a 16:9 window, a
## 20:9 one and under a narrow safe area; no label over another, over a planet or under the header,
## the hint or the sheet; nothing on a label under MIN_PX; a tap beside a small planet, inside the
## TAP_MIN target, picks it; the scene's draw calls and primitives (the viewport's own, the HUD
## apart) within budget; a tap on the title picks nothing. The zoom's two ends (the home planet
## filling half the screen's height at the closest), a still drag after a two-finger pan (no fling),
## a pinch catching a glide (it stops), a two-finger pan during an ease (it ends), a pinch about a
## planet (it stays under the fingers), a pan to each edge (the focus held at the bounds, the glide
## after a fling, a planet still on screen). A tap on a target (a real touch) selects it: the sheet
## docked at the right, the planet framed in the room it leaves, the field laid out; Back deselects
## and the camera eases back inside its own limits, as does a tap on empty space, and a real touch
## down on a planet and up off it selects nothing. Attack with the Hangars empty is refused by main
## with its toast, and carries the target's index and its laid-out field. The sheet shows at once,
## waiting, then ready once the field arrives; the selected planet's label gives way to it; the
## selected planet's reach lies in the free room, its body at least SELECT_LEAST of the room's
## tighter side across, the marker round it (here, at 20:9 and on the notched safe area); the sheet
## whole, its band on the minimap or, the minimap small, on its tag; a tap and a drag on the sheet
## reach nothing under it. A cleared target shows its stamp and is selected into the sheet's cleared
## state. A scan changes the planets over (timed, shot as a strip). The hint shows while the snapshot
## is below the base. The whole system spans at least FILL_SHARE of the room along its tighter side,
## and no near label is wider than NEAR_WIDEST. The home planet's tap (the real way out), a quick
## open (back from a battle: no star map) and leaving within its fade (the way out waits for the fade,
## then runs with a clean picture of the system, its brightness at least DARK_FLOOR rendered), the
## device's back on the way out and when open.

const SECTOR_SEED := 20261222
## The slowest frame allowed while the map opens or a scan changes over, rendered.
const OPEN_BUDGET_MS := 33.0
## The least mean brightness (0 to 1, the frame's channels averaged) of any frame of the way in or
## out, rendered: the darkest of either is about 0.17 on the Template base; the HUD's ink all over
## (the old iris shut) is 0.064.
const DARK_FLOOR := 0.1
## Ways in and out made to look for leaks, after a few to warm up, and the objects they may leave in
## all, however many the ways (tweens and timers in flight: the count wanders by up to about ten), so
## that one object left a way in and out (CYCLES in all) fails.
const WARM_CYCLES := 2
const CYCLES := 40
const CYCLE_SLACK := 12
## The scene's budget beyond the HUD's own (docs/plans/planetary-system.md §4): draw calls, and
## the primitives' allowance past its planets' worst case (_primitive_budget) for the backdrop and
## the rest.
const DRAW_BUDGET := 40
const PRIMITIVE_SLACK := 2000
## No text or icon on a label smaller than this; a planet's tap target at least this across.
const MIN_PX := 17.0
const TAP_MIN := 72.0
## A wide phone's window, and a notch-like safe area (hud_layout's).
const WIDE := Vector2i(1600, 720)
const NOTCH_TOP := 44
const NOTCH_BOTTOM := 34
const NOTCH_SIDE := 48
## A fling: its steps and each step's move.
const FLING_STEPS := 8
const FLING_STEP := 90.0
## The share of the room the whole system spans at least, along its tighter side; a near label's
## widest.
const FILL_SHARE := 0.8
const NEAR_WIDEST := 280.0
## The selected planet's least share of the free room's tighter side.
const SELECT_LEAST := 0.4

var _attacked: Array = []


func run(main: MainScript) -> void:
	leave_online(main)
	var hud: Hud = main.hud
	var map: SystemMap = main.system_map
	hud.template_button().pressed.emit()
	await frames(2)
	var state: BaseState = main.state
	state.sector.sector_seed = SECTOR_SEED
	map.attack_pressed.connect(func(index: int, field: Dictionary) -> void: _attacked = [index, field])
	var camera_size := main.camera.size
	var camera_focus := main.camera.focus

	# The way in, for real, timed and watched.
	var heard := heard_counts(main)
	hud.expedition_button().pressed.emit()
	check_heard(main, heard, &"map_open", 1, "Expedition pressed")
	check(map.is_open() and map.is_moving() and not main.world_input.is_inside_tree(),
		"Expedition starts the way in, the world's input out of the tree")
	var timed := await _watch_switch(main, map, camera_size, camera_focus, "the way in", false)
	check(timed.x <= 1.1, "the way in takes about %.1f s (%.2f s)" % [SystemMap.SWITCH_IN, timed.x])
	if not harness.headless:
		check(timed.y <= OPEN_BUDGET_MS, "no frame of the way in over %.0f ms (%.1f)" % [OPEN_BUDGET_MS, timed.y])
	check(map.phase() == SystemMap.Phase.OPEN and main.system_map.view().is_inside_tree()
		and not main.base_view.is_inside_tree() and map.view().camera.current and not hud.build_button().is_visible_in_tree(),
		"the system took the base's place, its camera current, the HUD's base parts hidden")
	await _check_switch_gone(map, "the way in")
	_check_whole(main, map, "16:9")
	check(map.status_text() == "" and map.view().targets.size() == state.sector.field_count(main.catalog),
		"with no backend the map has the outposts alone and no status chip")

	# The way out, for real, by the close button: the base exactly as it was.
	heard = heard_counts(main)
	map.close_button().pressed.emit()
	check_heard(main, heard, &"map_close", 1, "the close button pressed")
	check(map.is_moving() and main.base_view.is_inside_tree() and hud.build_button().is_visible_in_tree(),
		"the way out gives the base and its HUD back at once, live under the star map")
	timed = await _watch_switch(main, map, camera_size, camera_focus, "the way out", false)
	if not harness.headless:
		check(timed.y <= OPEN_BUDGET_MS, "no frame of the way out over %.0f ms (%.1f)" % [OPEN_BUDGET_MS, timed.y])
	_check_restored(main, camera_size, camera_focus, "the close button")
	await _check_switch_gone(map, "the way out")
	check(not map.is_processing(), "after the way out the map no longer processes")

	# Rendered, the way in and out again with every frame's brightness, then shot as strips.
	if not harness.headless:
		hud.expedition_button().pressed.emit()
		await _watch_switch(main, map, camera_size, camera_focus, "the way in", true)
		map.close_button().pressed.emit()
		await _watch_switch(main, map, camera_size, camera_focus, "the way out", true)
		_check_restored(main, camera_size, camera_focus, "the way out watched for brightness")
		hud.expedition_button().pressed.emit()
		await strip("way-in", 8, 100)
		while map.is_moving():
			await frames(1)
		await frames(3)
		map.close_button().pressed.emit()
		await strip("way-out", 8, 100)
		while map.is_open():
			await frames(1)
		await frames(3)

	# A toast up as a way starts shows once: the live one held hidden through it, back after.
	hud.show_message("Toast check")
	hud.expedition_button().pressed.emit()
	var live := await _toast_frames(main, map)
	check(live == 0 and hud.toast_text() == "Toast check",
		"a toast up as the way in starts never shows live during it (%d frames), and shows after" % live)
	hud.show_message("Toast check")
	map.close_button().pressed.emit()
	live = await _toast_frames(main, map)
	check(live == 0 and hud.toast_text() == "Toast check",
		"a toast up as the way out starts never shows live during it (%d frames), and shows after" % live)
	await main.get_tree().create_timer(2.5).timeout

	# A touch half way in skips the rest and presses nothing: here, where Scan sits; so does one half
	# way out, where Build sits.
	var scans := [0]
	var count_scan := func() -> void: scans[0] += 1
	map.scan_pressed.connect(count_scan)
	hud.expedition_button().pressed.emit()
	await main.get_tree().create_timer(SystemMap.SWITCH_IN * 0.5).timeout
	var scan_at := map.header_controls()[1].get_global_rect().get_center()
	await tap_screen(main, scan_at)
	check(map.phase() == SystemMap.Phase.OPEN, "a touch on the way in skips to the system (phase %d)" % map.phase())
	check(scans[0] == 0, "the touch that skips the way in, where Scan sits (%s), starts no scan (%d)" % [scan_at, scans[0]])
	map.scan_pressed.disconnect(count_scan)
	await _check_switch_gone(map, "a touch on the way in")
	map.close_button().pressed.emit()
	await main.get_tree().create_timer(SystemMap.SWITCH_OUT * 0.5).timeout
	var build_at := hud.build_button().get_global_rect().get_center()
	await tap_screen(main, build_at)
	check(not map.is_open(), "a touch on the way out skips to the base (phase %d)" % map.phase())
	check(not hud.is_panel_open(), "the touch that skips the way out, where Build sits (%s), leaves the build panel shut"
		% build_at)
	if hud.is_panel_open():
		hud.close_button().pressed.emit()
		await frames(10)
	_check_restored(main, camera_size, camera_focus, "a touch on the way out")
	await _check_switch_gone(map, "a touch on the way out")

	# Rendered, a resize of the window during either way cuts it short.
	if not harness.headless:
		var window := main.get_window().size
		hud.expedition_button().pressed.emit()
		await frames(4)
		main.get_window().size = WIDE
		await frames(2)
		check(map.phase() == SystemMap.Phase.OPEN and not map.has_still(),
			"a resize during the way in cuts it short (phase %d)" % map.phase())
		main.get_window().size = window
		await frames(4)
		map.close_button().pressed.emit()
		await frames(4)
		main.get_window().size = WIDE
		await frames(2)
		check(not map.is_open() and not map.has_still(), "a resize during the way out cuts it short (phase %d)" % map.phase())
		main.get_window().size = window
		await frames(4)
		_check_restored(main, camera_size, camera_focus, "a resize during the way out")

	# `instant` completes both at once.
	map.instant = true
	hud.expedition_button().pressed.emit()
	check(map.phase() == SystemMap.Phase.OPEN and not map.overlay().visible and not map.has_still(),
		"`instant` opens the system at once, no star map")
	map.close_button().pressed.emit()
	check(not map.is_open() and not map.overlay().visible and not map.has_still(),
		"`instant` gives the base back at once, no star map")
	await frames(2)
	_check_restored(main, camera_size, camera_focus, "`instant`")
	map.instant = false

	# The device's back on the way in turns it back where it is, and it ends in the base.
	hud.expedition_button().pressed.emit()
	await main.get_tree().create_timer(SystemMap.SWITCH_IN * 0.4).timeout
	map.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(map.phase() == SystemMap.Phase.OUT, "the device's back on the way in turns it back (phase %d)" % map.phase())
	timed = await _watch_switch(main, map, camera_size, camera_focus, "the way in turned back", false)
	check(timed.x < SystemMap.SWITCH_IN, "the way in turned back takes less than a way out (%.2f s)" % timed.x)
	_check_restored(main, camera_size, camera_focus, "the device's back on the way in")
	await _check_switch_gone(map, "the way in turned back")

	# Ways in and out, each skipped part way: nothing left behind (counted after WARM_CYCLES, once
	# whatever the first ones make for good is made).
	var objects := 0
	var orphans := 0
	for cycle: int in WARM_CYCLES + CYCLES:
		if cycle == WARM_CYCLES:
			await frames(3)
			objects = int(Performance.get_monitor(Performance.OBJECT_COUNT))
			orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
		hud.expedition_button().pressed.emit()
		await frames(3)
		map.finish_transition()
		await frames(1)
		map.close_button().pressed.emit()
		await frames(3)
		map.finish_transition()
		await frames(1)
	await frames(3)
	var objects_after := int(Performance.get_monitor(Performance.OBJECT_COUNT))
	var orphans_after := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	say("system_map: %d ways in and out: objects %d to %d, orphan nodes %d to %d" % [CYCLES, objects, objects_after,
		orphans, orphans_after])
	check(objects_after <= objects + CYCLE_SLACK and orphans_after <= orphans,
		"%d ways in and out leave no objects (%d to %d) or orphan nodes (%d to %d) behind" % [CYCLES, objects,
		objects_after, orphans, orphans_after])
	_check_restored(main, camera_size, camera_focus, "the ways in and out")

	hud.expedition_button().pressed.emit()
	while map.is_moving():
		await frames(1)
	map.instant = true
	await frames(3)
	await screenshot("whole")
	_check_labels(main, map, "the whole system")
	_check_taps(map)
	await _check_cost(main)
	# The title's slab and the hint take their touches: a tap on the title picks nothing behind it.
	await tap_screen(main, map.header_controls()[0].get_global_rect().get_center())
	check(map.selected() == -1 and map.is_open(), "a tap on the title selects nothing")

	# The zoom's ends: the closest about the home planet, then back out.
	var camera := map.view().camera
	var input := map.view().input
	for i: int in 30:
		input.pinched.emit(1.3, map.planet_centre(0))
		await frames(1)
	var height := main.get_viewport().get_visible_rect().size.y
	check(is_equal_approx(camera.distance, camera.min_distance)
		and absf(map.planet_radius(0) * 2.0 / height - SystemMap.CLOSEST_SHARE) < 0.05,
		"at the closest the home planet fills half the screen's height (%.2f)" % (map.planet_radius(0) * 2.0 / height))
	await frames(3)
	await screenshot("closest")
	for i: int in 30:
		input.pinched.emit(1.0 / 1.3, main.get_viewport().get_visible_rect().size * 0.5)
		await frames(1)
	check(is_equal_approx(camera.distance, camera.max_distance), "the widest zoom is the whole system's")

	# A two-finger pan (a pinch's midpoint moving) then a drag held still: the drag lets go with no
	# speed, so the view does not glide (the pinch's pans never count as the drag's).
	var middle_point := main.get_viewport().get_visible_rect().size * 0.5
	for i: int in 8:
		input.panned.emit(middle_point, Vector2(50, 0))
		await frames(1)
	var before_drag := camera.focus
	input.drag_started.emit(middle_point)
	await frames(2)
	input.dragged.emit(middle_point, Vector2.ZERO)
	await frames(2)
	input.drag_ended.emit(middle_point)
	await frames(6)
	check(camera.focus.distance_to(before_drag) < 0.01,
		"a still drag after a pinch does not fling the view (moved %.3f)" % camera.focus.distance_to(before_drag))
	map.show_whole()
	# A fling caught by a pinch: the glide stops; a two-finger pan ends an ease.
	input.drag_started.emit(middle_point)
	for i: int in 4:
		input.dragged.emit(middle_point + Vector2(60 * (i + 1), 0), Vector2(60, 0))
		await frames(1)
	input.drag_ended.emit(middle_point + Vector2(240, 0))
	input.pinched.emit(1.0, middle_point)
	var caught := camera.focus
	await frames(4)
	check(camera.focus.distance_to(caught) < 0.001, "a pinch stops the glide (moved %.3f)" % camera.focus.distance_to(caught))
	camera.ease_to(Vector3.ZERO, camera.max_distance, 1.0)
	await frames(2)
	input.panned.emit(middle_point, Vector2(10, 0))
	check(not camera.is_easing(), "a two-finger pan ends an ease")
	map.show_whole()

	# A pinch about a planet: it stays under the fingers.
	var k := _smallest(map)
	var point := map.planet_centre(k)
	input.pinched.emit(1.6, point)
	await frames(2)
	check(map.planet_centre(k).distance_to(point) < 2.0,
		"a pinch about planet %d keeps it under the fingers (%s to %s)" % [k, point, map.planet_centre(k)])
	await screenshot("pinch")

	# A pan to each edge, flung: the glide carries on after the finger lets go, the bounds hold, a
	# planet stays on screen.
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	var bounds := camera.bounds
	var directions := {"left": Vector2(1, 0), "right": Vector2(-1, 0), "top": Vector2(0, 1), "bottom": Vector2(0, -1)}
	for side: String in directions:
		var step: Vector2 = directions[side] * FLING_STEP
		input.drag_started.emit(middle - step * FLING_STEPS * 0.5)
		var at := middle - step * FLING_STEPS * 0.5
		for i: int in FLING_STEPS:
			at += step
			input.dragged.emit(at, step)
			await frames(1)
		var let_go := camera.focus
		input.drag_ended.emit(at)
		await frames(2)
		var glided := camera.focus.distance_to(let_go) > 0.0 or _at_bound(camera.focus, bounds)
		while camera.is_processing():
			await frames(1)
		await frames(2)
		var on_screen := 0
		for j: int in map.planet_count():
			if Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size).has_point(map.planet_centre(j)):
				on_screen += 1
		check(glided and bounds.grow(0.001).has_point(Vector2(camera.focus.x, camera.focus.z)) and on_screen > 0,
			"a fling to the %s glides, stops inside the bounds (%s in %s) with %d planets on screen"
			% [side, camera.focus, bounds, on_screen])
		await screenshot("pan-" + side)

	# A selection, by a real tap on a target's planet.
	map.show_whole()
	await frames(3)
	var limits_near := camera.min_distance
	var limits_bounds := camera.bounds
	var target := map.view().targets[_open_target(map)]
	var pick := map.view().targets.find(target) + 1
	heard = heard_counts(main)
	await tap_screen(main, map.planet_centre(pick))
	check_heard(main, heard, &"field_open", 1, "a target tapped")
	check(map.selected() == pick - 1 and map.is_sheet_open(), "a tap on target %d selected it" % (pick - 1))
	# Another target, not laid out yet: the sheet shows at once, waiting, then the field comes.
	map.select(pick % map.view().targets.size())
	check(map.is_sheet_open() and map.sheet().is_waiting() and map.sheet().attack_button().disabled
		and map.selected_field().is_empty(),
		"the sheet shows at once, waiting for the field")
	for i: int in 30:
		if not map.selected_field().is_empty():
			break
		await frames(1)
	check(not map.selected_field().is_empty(), "the waiting sheet's field arrived")
	map.select(pick - 1)
	for i: int in 30:
		if not map.selected_field().is_empty():
			break
		await frames(1)
	var field := map.selected_field()
	check(not map.sheet().attack_button().disabled, "the field arrived and the sheet's Attack is ready")
	check(JSON.stringify(field) == JSON.stringify(OutpostGenerator.generate(main.catalog, state, target.index)),
		"the selection's field is its layout")
	while camera.is_easing():
		await frames(1)
	await frames(3)
	var view_size := main.get_viewport().get_visible_rect().size
	var sheet := map.sheet_panel().get_global_rect()
	var room := map.room(true)
	check(sheet.position.x >= view_size.x * 0.5 and sheet.size.x >= view_size.x * 0.3,
		"the sheet is docked at the right (%s)" % sheet)
	check(room.has_point(map.planet_centre(pick)) and not sheet.has_point(map.planet_centre(pick)),
		"the selected planet is framed in the room the sheet leaves (%s in %s)" % [map.planet_centre(pick), room])
	_check_labels(main, map, "the selection", false)
	check(not map.label_shown(pick), "the selected planet's label gives way to the sheet")
	_check_selection(main, map, pick)
	_check_sheet(map, "the selection")
	await screenshot("selected")

	# The sheet and the header take their touches: a tap on the sheet over a planet behind it changes
	# nothing, and a drag starting on the sheet does not pan.
	var behind := _point_on(map.sheet_panel().get_global_rect(), map)
	var focus_before := camera.focus
	await tap_screen(main, behind)
	touch_screen(main, behind, true)
	await frames(1)
	var drag := InputEventScreenDrag.new()
	drag.position = main.get_viewport().get_final_transform() * (behind - Vector2(200, 0))
	drag.relative = Vector2(-200, 0)
	Input.parse_input_event(drag)
	await frames(1)
	touch_screen(main, behind - Vector2(200, 0), false)
	await frames(3)
	check(map.selected() == pick - 1 and map.is_open() and camera.focus.is_equal_approx(focus_before),
		"a tap and a drag on the sheet (at %s, picking %d behind it) reach nothing under it" % [behind, map.pick(behind)])

	# Attack with the Hangars empty: refused by main, the index and the field carried.
	_attacked = []
	map.sheet().attack_button().pressed.emit()
	await frames(2)
	check(_attacked.size() == 2 and int(_attacked[0]) == target.index and JSON.stringify(_attacked[1]) == JSON.stringify(field),
		"Attack carries the target's index (%d) and its laid-out field" % target.index)
	check(main.battle == null and hud.toast_text() == "Train some units first",
		"Attack with the Hangars empty is refused: '%s'" % hud.toast_text())
	_check_toast(hud, map, "a refused Attack")

	# Back deselects (and the camera eases back inside its own limits); so does a tap on empty space;
	# a real touch that goes down on a planet and comes up off it selects nothing.
	map.sheet().back_button().pressed.emit()
	await frames(2)
	check(map.selected() == -1 and not map.is_sheet_open() and not map.marker_shown(),
		"Back closes the sheet and deselects, the marker going")
	await wait_seconds(main, SystemMap.FADE_OUT)
	check(not map.marker().visible, "the marker faded out")
	while camera.is_easing():
		await frames(1)
	check(not camera.is_widened() and is_equal_approx(camera.min_distance, limits_near)
		and camera.bounds == limits_bounds and camera.distance >= camera.min_distance - 0.001,
		"after the selection the camera is back inside its own limits (closest %.2f, %.2f before)"
		% [camera.min_distance, limits_near])
	# The selection's widened limits never leak: a pinch during the relax settles it; a close() with the
	# selection standing (Attack's) and the quick reopen drop it; a way out skipped by a tap drops it.
	await _select_and_settle(map, pick - 1)
	map.deselect()
	await frames(1)
	input.pinched.emit(1.0, middle_point)
	check(not camera.is_widened(), "a pinch during the relax after a deselection leaves no widened limits")
	await _select_and_settle(map, pick - 1)
	var widened := camera.is_widened()
	map.close()
	await frames(2)
	main.open_system_map(true)
	await frames(2)
	check(widened and not camera.is_widened(), "a close() with a selection standing, then the quick reopen, leaves no widened limits")
	await _select_and_settle(map, pick - 1)
	map.instant = false
	map.close_button().pressed.emit()
	await frames(2)
	await tap_screen(main, middle_point)
	map.instant = true
	main.open_system_map()
	await frames(2)
	check(map.is_open() and not camera.is_widened(), "a way out skipped by a tap, then a reopen, leaves no widened limits")
	map.show_whole()
	await frames(2)
	map.select(pick - 1)
	var empty := _empty_point(main, map)
	input.tapped.emit(empty)
	await frames(2)
	check(map.selected() == -1, "a tap on empty space (%s) deselects" % empty)
	map.show_whole()
	await frames(2)
	await _drag_touch(main, map.planet_centre(pick), map.planet_centre(pick) + Vector2(90, 0))
	check(map.selected() == -1 and not map.is_sheet_open(),
		"a touch down on a planet and up off it (a real drag) selects nothing")
	while camera.is_processing():
		await frames(1)

	# A cleared target: its stamp; selected, the sheet in its cleared state.
	map.show_whole()
	state.sector.clear_field(target.index)
	state.changed.emit()
	await frames(3)
	check(map.label_cleared(pick), "a cleared target wears its stamp")
	await screenshot("cleared")
	check(map.select(pick - 1) and map.is_sheet_open() and map.sheet().attack_button().disabled
		and map.sheet().cleared_line().is_visible_in_tree(),
		"a cleared target is selected, its sheet cleared with Attack off")
	while camera.is_easing():
		await frames(1)
	await frames(3)
	_check_sheet(map, "a cleared selection")
	await screenshot("cleared-selected")
	map.deselect()

	# A scan: the planets change over.
	var ids := PackedStringArray()
	for each: RaidTarget in map.view().targets:
		ids.append(each.id)
	heard = heard_counts(main)
	map.scan_button().pressed.emit()
	check_heard(main, heard, &"scan", 1, "Scan pressed")
	await frames(2)
	check(map.view().is_changing() and not ids.has(map.view().targets[0].id), "a scan changes the planets over")
	if harness.headless:
		timed = await _time_until(main, func() -> bool: return not map.view().is_changing())
		say("system_map: the scan's change-over took %.2f s, the slowest frame %.1f ms" % [timed.x, timed.y])
	else:
		await strip("scan", 8, 80)
	while map.view().is_changing() or camera.is_easing():
		await frames(1)
	await frames(2)
	_check_whole(main, map, "after the scan")
	_check_labels(main, map, "after the scan")

	# The hint.
	var snapshot := state.sector.cc
	state.sector.cc = state.cc_level() - 1
	state.changed.emit()
	await frames(3)
	check(map.hint_shown(), "the hint shows while the snapshot (CC %d) is below the base" % state.sector.cc)
	_check_whole(main, map, "under the hint")
	await screenshot("hint")
	state.sector.cc = snapshot
	state.changed.emit()
	await frames(3)

	# A 20:9 window and a narrow safe area.
	if not harness.headless:
		var window := main.get_window().size
		main.get_window().size = WIDE
		await frames(4)
		_check_whole(main, map, "20:9")
		_check_labels(main, map, "20:9")
		await screenshot("wide")
		await _open_sheet(main, map, _open_target(map), "20:9", "wide-sheet")
		map.deselect()
		main.get_window().size = window
		await frames(4)
	var full := main.get_viewport().get_visible_rect()
	hud.apply_safe_area(full.grow_individual(-NOTCH_SIDE, -NOTCH_TOP, -NOTCH_SIDE, -NOTCH_BOTTOM))
	await frames(3)
	map.show_whole()
	await frames(3)
	_check_whole(main, map, "a narrow safe area")
	_check_labels(main, map, "a narrow safe area")
	await screenshot("narrow")
	# The sheet on the notched phone, open and cleared: whole, nothing cut, nothing to scroll.
	var open_at := _open_target(map)
	await _open_sheet(main, map, open_at, "a narrow safe area", "narrow-sheet")
	# Headless the window is far taller than a phone's, so the sheet's minimap is not small there.
	if not harness.headless:
		check(map.sheet().band_tag().visible, "the notched sheet, open, has its band on the tag, the minimap's plan clear")
	map.deselect()
	state.sector.clear_field(map.view().targets[open_at].index)
	state.changed.emit()
	await frames(3)
	await _open_sheet(main, map, open_at, "a narrow safe area, cleared", "narrow-cleared")
	if not harness.headless:
		check(map.sheet().band_tag().visible, "the notched sheet, cleared, has its band on the tag")
	map.deselect()
	hud.apply_safe_area(full)
	await frames(2)

	# The home planet's tap: the real way out.
	map.instant = false
	map.show_whole()
	await frames(3)
	heard = heard_counts(main)
	await tap_screen(main, map.planet_centre(0))
	check_heard(main, heard, &"map_close", 1, "the home planet tapped")
	check(map.is_moving(), "the home planet's tap starts the way out")
	while map.is_open():
		await frames(1)
	_check_restored(main, camera_size, camera_focus, "the home planet")
	await frames(3)
	await screenshot("back-to-base")

	# Back from a battle: straight into the system, no star map, then out.
	main.open_system_map(true)
	await frames(1)
	check(map.phase() == SystemMap.Phase.OPEN and map.view().is_inside_tree(),
		"a quick open (back from a battle) goes straight into the system")
	await strip("quick-open", 4, 70)
	map.instant = true
	map.close()
	await frames(2)
	_check_restored(main, camera_size, camera_focus, "close() after a quick open")
	# Left at once after a quick open: the leave waits for the fade, then the way out runs on a clean
	# picture of the system.
	map.instant = false
	main.open_system_map(true)
	await frames(1)
	map.close_button().pressed.emit()
	await frames(1)
	check(map.phase() == SystemMap.Phase.OPEN, "leaving within the quick open's fade waits for it (phase %d)" % map.phase())
	var asked := Time.get_ticks_msec()
	while not map.has_still() and Time.get_ticks_msec() - asked < 1000:
		await frames(1)
	var waited := Time.get_ticks_msec() - asked
	await frames(2)
	check(map.is_moving() and map.overlay().visible and map.has_still(),
		"leaving within the quick open's fade then runs the way out (after %d ms)" % waited)
	if not harness.headless and map.has_still():
		var picture := _mean(map.still_picture().get_image())
		say("system_map: the picture of a way out asked for within the quick open's fade: mean brightness %.3f" % picture)
		check(picture >= DARK_FLOOR, "the way out asked for within the quick open's fade shows a clean picture (%.3f, at least %.2f)"
			% [picture, DARK_FLOOR])
	while map.is_open():
		await frames(1)
	_check_restored(main, camera_size, camera_focus, "leaving within the quick open's fade")
	# The device's back on the way out: it ends.
	hud.expedition_button().pressed.emit()
	while map.is_moving():
		await frames(1)
	map.close_button().pressed.emit()
	await frames(2)
	map.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(not map.is_open(), "the device's back on the way out ends it")
	_check_restored(main, camera_size, camera_focus, "the device's back on the way out")

	# The device's back.
	map.instant = true
	hud.expedition_button().pressed.emit()
	await frames(2)
	map.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await frames(2)
	check(not map.is_open() and main.get_tree().quit_on_go_back, "the device's back leaves the map, and quits the game again after")
	_check_restored(main, camera_size, camera_focus, "the device's back")


## Selects target `i` and waits for the camera's ease.
func _select_and_settle(map: SystemMap, i: int) -> void:
	map.show_whole()
	await frames(2)
	map.select(i)
	while map.view().camera.is_easing():
		await frames(1)
	await frames(1)


## A real one-finger drag: down at `from`, moved to `to` in four steps, up there.
func _drag_touch(main: MainScript, from: Vector2, to: Vector2) -> void:
	touch_screen(main, from, true)
	await frames(1)
	var at := from
	for i: int in 4:
		var next := from.lerp(to, (i + 1) / 4.0)
		var drag := InputEventScreenDrag.new()
		drag.position = main.get_viewport().get_final_transform() * next
		drag.relative = main.get_viewport().get_final_transform().basis_xform(next - at)
		Input.parse_input_event(drag)
		at = next
		await frames(1)
	touch_screen(main, to, false)
	await frames(2)


## Waits until `done` holds, timing every frame: (seconds in all, the slowest frame in ms, frames).
func _time_until(main: MainScript, done: Callable) -> Vector3:
	var started := Time.get_ticks_usec()
	var last := started
	var slowest := 0.0
	var count := 0
	while not done.call():
		await frames(1)
		var at := Time.get_ticks_usec()
		slowest = maxf(slowest, (at - last) / 1000.0)
		last = at
		count += 1
		if at - started > 5000000:
			check(false, "still waiting after 5 s")
			break
	return Vector3((last - started) / 1000000.0, slowest, count)


## Waits out the way in or out under way, timing every frame and watching it: the base's camera at
## `size` and `focus` throughout, the system's camera never easing, the overlay showing; `bright`
## (rendered) samples every frame's mean brightness against DARK_FLOOR instead of timing it, the
## reading back being slow. Returns (seconds in all, the slowest frame in ms, frames).
func _watch_switch(main: MainScript, map: SystemMap, size: float, focus: Vector3, what: String, bright: bool) -> Vector3:
	var started := Time.get_ticks_usec()
	var last := started
	var slowest := 0.0
	var count := 0
	var camera_held := true
	var never_eased := true
	var overlay_shown := true
	var darkest := 1.0
	while map.is_moving():
		camera_held = camera_held and is_equal_approx(main.camera.size, size) and main.camera.focus.is_equal_approx(focus)
		never_eased = never_eased and not map.view().camera.is_easing()
		overlay_shown = overlay_shown and map.overlay().visible
		await frames(1)
		if bright and map.is_moving():
			darkest = minf(darkest, _brightness(main))
		var at := Time.get_ticks_usec()
		slowest = maxf(slowest, (at - last) / 1000.0)
		last = at
		count += 1
		if at - started > 5000000:
			check(false, "still waiting after 5 s")
			break
	camera_held = camera_held and is_equal_approx(main.camera.size, size) and main.camera.focus.is_equal_approx(focus)
	if bright:
		say("system_map: %s's darkest frame of %d has a mean brightness of %.3f" % [what, count, darkest])
		check(darkest >= DARK_FLOOR, "no frame of %s is near-black (the darkest %.3f, at least %.2f)" % [what, darkest,
			DARK_FLOOR])
		return Vector3((last - started) / 1000000.0, slowest, count)
	say("system_map: %s took %.2f s over %d frames, the slowest %.1f ms" % [what, (last - started) / 1000000.0, count,
		slowest])
	check(camera_held, "the base's camera keeps its size and focus through %s (%.2f at %s)" % [what, main.camera.size,
		main.camera.focus])
	check(never_eased, "the system's camera never eases during %s" % what)
	check(overlay_shown, "the star map's overlay shows through %s" % what)
	return Vector3((last - started) / 1000000.0, slowest, count)


## Waits out the way under way, counting the frames the HUD's toast shows live.
func _toast_frames(main: MainScript, map: SystemMap) -> int:
	var live := 0
	while map.is_moving():
		if main.hud.toast_text() != "":
			live += 1
		await frames(1)
	return live


## The window's last frame's mean brightness, its channels averaged, from a small copy.
func _brightness(main: MainScript) -> float:
	return _mean(main.get_viewport().get_texture().get_image())


## An image's mean brightness, its channels averaged, from a small copy.
func _mean(image: Image) -> float:
	image.resize(32, 18, Image.INTERPOLATE_BILINEAR)
	var sum := 0.0
	for y: int in 18:
		for x: int in 32:
			var colour := image.get_pixel(x, y)
			sum += (colour.r + colour.g + colour.b) / 3.0
	return sum / (32.0 * 18.0)


## After the way in or out: the overlay hidden and, a frame on, no still picture or its viewport.
func _check_switch_gone(map: SystemMap, what: String) -> void:
	await frames(1)
	var viewports := 0
	for child: Node in map.get_children():
		if child is SubViewport:
			viewports += 1
	check(not map.overlay().visible and not map.has_still() and viewports == 0,
		"after %s the star map's overlay is hidden and no picture kept (%d viewports)" % [what, viewports])


## The base as it was before the map opened: the camera's size and focus and its being current, the
## base's view, the world's input and the HUD's base parts in place, the base's light on.
func _check_restored(main: MainScript, size: float, focus: Vector3, what: String) -> void:
	var sun_on := false
	for node: Node in main.get_children():
		if node is DirectionalLight3D:
			sun_on = (node as DirectionalLight3D).visible
	check(not main.system_map.is_open() and is_equal_approx(main.camera.size, size)
		and main.camera.focus.is_equal_approx(focus) and main.camera.current and main.base_view.is_inside_tree()
		and not main.system_map.view().is_inside_tree() and main.world_input.is_inside_tree()
		and main.hud.build_button().is_visible_in_tree() and sun_on,
		"%s gave the base back as it was (camera %.1f at %s, input and HUD back, its light on)" % [what,
		main.camera.size, main.camera.focus])


## At the whole system's zoom: every planet's disc inside the screen and clear of the header's
## controls (and the hint).
func _check_whole(main: MainScript, map: SystemMap, what: String) -> void:
	map.show_whole()
	var screen := main.get_viewport().get_visible_rect()
	var header: Array[Control] = map.header_controls()
	header.append(map.hint_strip())
	var bad := PackedStringArray()
	for k: int in map.planet_count():
		var disc := Rect2(map.planet_centre(k) - Vector2.ONE * map.planet_radius(k), Vector2.ONE * map.planet_radius(k) * 2.0)
		var clear := screen.encloses(disc)
		for control: Control in header:
			if control.is_visible_in_tree() and control.get_global_rect().intersects(disc):
				clear = false
		if not clear:
			bad.append("%d %s" % [k, disc])
	check(bad.is_empty(), "%s: every planet on screen, clear of the header (%d planets; off: %s)" % [what,
		map.planet_count(), ", ".join(bad)])
	var box := Rect2(map.planet_centre(0), Vector2.ZERO)
	for k: int in map.planet_count():
		box = box.merge(Rect2(map.planet_centre(k) - Vector2.ONE * map.planet_radius(k),
			Vector2.ONE * map.planet_radius(k) * 2.0))
	var room := map.room(false)
	var share := maxf(box.size.x / room.size.x, box.size.y / room.size.y)
	say("system_map: %s: the planets span %s of the room %s (%.0f%%)" % [what, box.size, room.size, share * 100.0])
	check(share >= FILL_SHARE, "%s: the system fills the room (%.0f%% across its tighter side)" % [what, share * 100.0])


## No label shown over another, over a planet, under the header's controls or the hint or the sheet,
## and nothing on a shown label under MIN_PX.
func _check_labels(main: MainScript, map: SystemMap, what: String, whole: bool = true) -> void:
	if whole:
		map.show_whole()
	else:
		map.pick(Vector2.ZERO)
	var blocks: Array[Control] = map.header_controls()
	blocks.append_array([map.hint_strip(), map.sheet_panel()])
	var overlaps := PackedStringArray()
	var shown := 0
	var small := PackedStringArray()
	for k: int in map.planet_count():
		if not map.label_shown(k):
			continue
		shown += 1
		var rect := map.label_rect(k)
		if map.label_near(k) and k > 0 and rect.size.x > NEAR_WIDEST:
			overlaps.append("label %d %.0f px wide" % [k, rect.size.x])
		for control: Control in blocks:
			if control.is_visible_in_tree() and control.get_global_rect().intersects(rect):
				overlaps.append("label %d under %s" % [k, control.get_class()])
		for j: int in map.planet_count():
			if j != k and map.label_shown(j) and j > k and map.label_rect(j).intersects(rect):
				overlaps.append("labels %d and %d" % [k, j])
			var centre := map.planet_centre(j)
			var nearest := Vector2(clampf(centre.x, rect.position.x, rect.end.x), clampf(centre.y, rect.position.y, rect.end.y))
			if nearest.distance_to(centre) < map.planet_radius(j) - 0.5:
				overlaps.append("label %d over planet %d" % [k, j])
		for node: Node in map.label(k).find_children("*", "", true, false):
			var control := node as Control
			if control == null or not control.is_visible_in_tree():
				continue
			if control is Label and control.get_theme_font_size("font_size") < MIN_PX:
				small.append("%s %d px" % [(control as Label).text, control.get_theme_font_size("font_size")])
			elif control is HudIcon and minf(control.size.x, control.size.y) < MIN_PX:
				small.append("icon %s" % control.size)
	say("system_map: %s: %d of %d labels shown" % [what, shown, map.planet_count()])
	check(overlaps.is_empty() and (shown > 0 or not whole), "%s: no label over another or a planet (%s)" % [what, ", ".join(overlaps)])
	check(small.is_empty(), "%s: nothing on a label under %.0f px (%s)" % [what, MIN_PX, ", ".join(small)])


## A tap just inside the TAP_MIN target beside each planet smaller than it picks that planet, unless
## another's disc or label holds the point.
func _check_taps(map: SystemMap) -> void:
	var bad := PackedStringArray()
	var tried := 0
	for k: int in map.planet_count():
		if map.planet_radius(k) * 2.0 >= TAP_MIN:
			continue
		var at := map.planet_centre(k) + Vector2(TAP_MIN * 0.5 - 1.0, 0.0)
		var other := false
		for j: int in map.planet_count():
			if j != k and (at.distance_to(map.planet_centre(j)) <= maxf(map.planet_radius(j), TAP_MIN * 0.5)
					or (map.label_shown(j) and map.label_rect(j).has_point(at))):
				other = true
		if other:
			continue
		tried += 1
		if map.pick(at) != k:
			bad.append(str(k))
	say("system_map: %d small planets' tap targets tried" % tried)
	check(bad.is_empty(), "every planet's tap target is at least %.0f px across (missed: %s)" % [TAP_MIN, ", ".join(bad)])


## The scene's draw calls and primitives, the viewport's own (the HUD's canvas apart), rendered.
func _check_cost(main: MainScript) -> void:
	if harness.headless:
		say("system_map: the scene's cost skipped (headless)")
		return
	var rid := main.get_viewport().get_viewport_rid()
	var draws := 0
	var prims := 0
	for i: int in 10:
		await frames(1)
		draws = maxi(draws, RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
		prims = maxi(prims, RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
			RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	say("system_map: the scene draws %d calls, %d primitives (the whole frame %d calls)" % [draws, prims,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))])
	var budget := _primitive_budget(main)
	check(draws <= DRAW_BUDGET and prims <= budget,
		"the scene within %d draw calls and %d primitives (%d, %d)" % [DRAW_BUDGET, budget, draws, prims])


## The most primitives the scene's planets may draw, from their budgets: every target the catalog
## may show at its triangle budget and the home planet at its, each twice (body and outline), and
## PRIMITIVE_SLACK for the backdrop and the rest.
func _primitive_budget(main: MainScript) -> int:
	var targets: int = main.catalog.expedition_max_fields()
	return (targets * PlanetModels.Builders.TARGET_TRIANGLES + PlanetModels.Builders.HOME_TRIANGLES) * 2 + PRIMITIVE_SLACK


## The target whose planet is smallest on screen, as a planet's position (i + 1).
func _smallest(map: SystemMap) -> int:
	var best := 1
	for k: int in range(1, map.planet_count()):
		if map.planet_radius(k) < map.planet_radius(best):
			best = k
	return best


## The first target that is not cleared, by its position in the view's targets.
func _open_target(map: SystemMap) -> int:
	for i: int in map.view().targets.size():
		if not map.view().targets[i].cleared:
			return i
	return 0


## Selects target `i`, waits for its field (unless cleared) and the camera, checks the sheet whole
## and shoots it as `name`.
func _open_sheet(main: MainScript, map: SystemMap, i: int, what: String, name: String) -> void:
	map.select(i)
	for n: int in 60:
		if not map.sheet().is_waiting() or map.view().targets[i].cleared:
			break
		await frames(1)
	while map.view().camera.is_easing():
		await frames(1)
	await frames(3)
	_check_sheet(map, what)
	_check_selection(main, map, i + 1)
	await screenshot(name)


## The sheet whole: every part of it that shows inside the area its scroll shows, give or take the
## hard shadows, and nothing to scroll.
func _check_sheet(map: SystemMap, what: String) -> void:
	var scroll := map.sheet().get_parent() as ScrollContainer
	var shown := scroll.get_global_rect().grow(Hud.SHADOW_CARD.x + 1.0)
	var lowest := 0.0
	var cut := PackedStringArray()
	for node: Node in map.sheet().find_children("*", "Control", true, false):
		var control := node as Control
		if not control.is_visible_in_tree() or control.size == Vector2.ZERO:
			continue
		var rect := control.get_global_rect()
		lowest = maxf(lowest, rect.end.y)
		if not shown.encloses(rect):
			cut.append("%s %s" % [control.get_class(), rect])
	# Under RIBBON_MIN the band leaves the minimap for its tag in the name's row.
	var small := map.sheet().minimap().size.x < TargetSheet.RIBBON_MIN
	check(map.sheet().band_tag().visible == small and (map.sheet().minimap().band_text() == "") == small,
		"%s: the band on the %s" % [what, "tag in the name's row" if small else "minimap's strip"])
	var bar := scroll.get_v_scroll_bar()
	say("system_map: %s: the sheet %s in %s, its parts down to %.0f, the minimap %.0f px" % [what,
		map.sheet().size, scroll.get_global_rect(), lowest, map.sheet().minimap().size.x])
	check(cut.is_empty() and bar.max_value <= scroll.size.y + 0.5,
		"%s: the sheet whole, nothing cut or to scroll (%d cut%s)" % [what, cut.size(),
		(": " + ", ".join(cut.slice(0, 3))) if not cut.is_empty() else ""])


## While planet `k` is selected, once the camera has eased: its reach (rings and moons) inside the
## room the sheet leaves, its body at least SELECT_LEAST of the room's tighter side across, and the
## marker showing, centred on it and round its reach.
func _check_selection(_main: MainScript, map: SystemMap, k: int) -> void:
	var room := map.room(true)
	var centre := map.planet_centre(k)
	var reach := map.planet_reach(k)
	var across := map.planet_radius(k) * 2.0
	var tighter := minf(room.size.x, room.size.y)
	var marker := map.marker().get_global_rect()
	say("system_map: planet %d selected, %.0f px across, %.0f%% of the room's tighter side" % [k, across,
		across / tighter * 100.0])
	check(room.grow(1.0).encloses(Rect2(centre - Vector2.ONE * reach, Vector2.ONE * reach * 2.0))
		and across >= tighter * SELECT_LEAST,
		"the selected planet's reach lies in the free room %s, it %.0f px across (at least %.0f%% of %.0f)"
		% [room, across, SELECT_LEAST * 100.0, tighter])
	check(map.marker().is_visible_in_tree() and marker.get_center().distance_to(centre) < 2.0
		and marker.size.x >= reach * 2.0, "the marker %s shows round the selected planet at %s" % [marker, centre])


## A point on `rect` over a planet if one lies behind it, else its middle.
func _point_on(rect: Rect2, map: SystemMap) -> Vector2:
	var inner := rect.grow(-20.0)
	for k: int in map.planet_count():
		if inner.has_point(map.planet_centre(k)):
			return map.planet_centre(k)
	return rect.get_center()


## A point in the room under the header that picks nothing.
func _empty_point(main: MainScript, map: SystemMap) -> Vector2:
	var room := map.room(map.is_sheet_open())
	for y: int in range(int(room.position.y) + 20, int(room.end.y), 40):
		for x: int in range(int(room.position.x) + 20, int(room.end.x), 40):
			if map.pick(Vector2(x, y)) == -1:
				return Vector2(x, y)
	return main.get_viewport().get_visible_rect().size * Vector2(0.05, 0.9)


func _at_bound(focus: Vector3, bounds: Rect2) -> bool:
	return is_equal_approx(focus.x, bounds.position.x) or is_equal_approx(focus.x, bounds.end.x) \
		or is_equal_approx(focus.z, bounds.position.y) or is_equal_approx(focus.z, bounds.end.y)


## The toast keeps clear of the header's controls while the map is open.
func _check_toast(hud: Hud, map: SystemMap, what: String) -> void:
	var toast := hud.toast_rect()
	var clear := toast.has_area()
	for control: Control in map.header_controls():
		if control.is_visible_in_tree() and control.get_global_rect().intersects(toast):
			clear = false
	check(clear, "the toast of %s (%s) clears the header's controls" % [what, toast])
