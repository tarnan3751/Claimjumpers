extends "res://tools/harness/scenarios/system_labels.gd"
## The system map's labels through selections over many systems (docs/reference/hud.md, **System
## map**, **Labels in motion**): system_labels' sampling and checks (no jump, no pop, no chatter, no
## lag, none drawn outside the labels' room, none hiding under SHOWN_LEAST after it showed, no engine
## error or warning), run over SYSTEMS sector seeds instead of its gestures. Every EIGHT_EVERY-th
## system has eight targets (the catalog given eight, its bands 3, 3 and 2), the rest the count their
## seed deals (five to seven); in each, every target is selected in turn, the next as soon as the
## camera's ease to the last has ended and NEXT_FRAMES more (the quickest a player taps through
## them), then the last deselected and the relax waited out. It checks that the sweep met five, six,
## seven and eight targets, and logs the least time between any two changes of one label
## over the sweep (its margin over CHATTER_SECONDS). The sector's seed and epoch are put back after. Held at FPS frames a second; one shape, the
## window as it is, headless or rendered.

## The systems swept, the sector seeds' start and step, how often a system has eight targets, and the
## frames between an ease's end and the next selection.
const SYSTEMS := 24
const SEED_START := 1801000000
const SEED_STEP := 7919
const EIGHT_EVERY := 4
const NEXT_FRAMES := 6


func run(main: MainScript) -> void:
	leave_online(main)
	_main = main
	_map = main.system_map
	var expedition := main.catalog.expedition
	_fields.append_array([int(expedition["fields_min"]), int(expedition["fields_max"])])
	for band: Variant in expedition["bands"]:
		_fields.append_array([int((band as Dictionary)["fields_min"]), int((band as Dictionary)["fields_max"])])
	var max_fps := Engine.max_fps
	Engine.max_fps = FPS
	var errors := ErrorLog.new()
	OS.add_logger(errors)
	main.hud.template_button().pressed.emit()
	await frames(2)
	# The sector as it was, put back after.
	var sector_seed_was := main.state.sector.sector_seed
	var epoch_was := main.state.sector.epoch
	_map.instant = true
	main.open_system_map()
	await frames(3)
	var counts: Dictionary[int, int] = {}
	for system: int in SYSTEMS:
		var sector_seed := SEED_START + system * SEED_STEP
		if system % EIGHT_EVERY == EIGHT_EVERY - 1:
			await _with_eight(sector_seed)
		else:
			await _restore_count(sector_seed)
		var count := _map.view().targets.size()
		counts[count] = counts.get(count, 0) + 1
		_map.show_whole()
		await frames(SETTLE)
		_begin(true)
		var camera := _map.view().camera
		for i: int in count:
			_map.select(i)
			await _frame()
			while camera.is_easing():
				await _frame()
			for f: int in NEXT_FRAMES:
				await _frame()
		_map.deselect()
		await _settle()
		_end("system %d (seed %d, %d targets)" % [system, sector_seed, count])
	main.state.sector.epoch = epoch_was
	await _restore_count(sector_seed_was)
	_map.close()
	await frames(2)
	Engine.max_fps = max_fps
	OS.remove_logger(errors)
	say("system_labels_sweep: %d systems by their targets %s; the least time between any two changes of one label %.2f s (%.2f s over the %.2f s window)"
		% [SYSTEMS, counts, _closest, _closest - CHATTER_SECONDS, CHATTER_SECONDS])
	check(counts.has(5) and counts.has(6) and counts.has(7) and counts.has(8),
		"the sweep met five, six, seven and eight targets (%s)" % counts)
	check(errors.count == 0, "no engine error or warning logged while the labels moved (%d: %s)"
		% [errors.count, " | ".join(errors.lines)])
