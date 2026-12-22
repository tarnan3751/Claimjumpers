extends HarnessScenario
## The system map's labels in motion (docs/reference/hud.md, **System map**, **Labels**): every
## planet's label glued to its planet and every change of a label eased, never a jump, through the
## gestures a player makes, stepped and sampled frame by frame.
##
## Each phase drives the map's own WorldInput signals a frame at a time (a slow pan round a path,
## slow pans that carry labels off each edge and back, a slow zoom in through the near/far threshold
## and out again, a quick pinch, a fling caught by its glide, a selection, another and a deselection
## through the camera's eases), each started and ended with everything at rest, and samples, at the
## start of every frame (what the frame before drew), per label: its alpha as drawn (its root's
## modulate, 0 while hidden), its centre on screen less its planet's centre as the camera projects
## it now (its offset), its side, its look and whether it is shown; and the selection marker's alpha
## and its centre less its planet's. Then, per phase:
##   (a) no jump: no frame moves a label's offset by more than JUMP_SHARE of what it moves over the
##       WINDOW frames either side (while it is kept inside the room, SystemMap.label_kept_in, where it
##       may ride along the room's edge or stop there as its planet moves on, the less of that and how
##       much farther it moved on screen than its planet did; the marker's, how far it went); a step
##       of under JUMP_FLOOR px always passes, and one within WINDOW frames of the phase's start or
##       end, or of a frame the label was not seen in, is not judged; so every move is spread over
##       frames;
##   (b) no pop: the same of its alpha and the marker's (a step under POP_FLOOR passes);
##   (c) no chatter: no label changes twice within CHATTER_SECONDS, its side, its look (seen) and
##       its being shown counted together;
##   (d) no lag: every planet's centre in the map's layout is within LAG_PX of the camera's own
##       projection of it in the same frame, so a label is laid out on the view it is drawn over;
##   (e) in the pans only: no label showing is drawn (scaled as drawn) more than EDGE_SLACK px outside
##       the labels' room (SystemMap.label_room: under the header, left of the sheet, on screen), one
##       fading out no farther than that and how far its planet's centre and reach have moved since
##       it last showed (or under the sheet that opened over it, to the screen's right edge); and none
##       hides under SHOWN_LEAST after it showed.
## And over the whole run no engine error or warning is logged (an ErrorLog on OS.add_logger).
## The phases run with the game's targets (its epoch's five to seven), then eight (the catalog given eight, its bands 3, 3 and 2
## fields), on the 16:9 window, and rendered on a 20:9 one too; then, rendered, frame strips of a
## slow pan, pans carrying labels off the right and left edges and off the bottom and top, the
## near/far switch, and a label giving way to the sheet and coming back, with the game's count and eight targets
## on both shapes. The checks are off during the strips (a capture's long frame is a
## jump of its own). The run is held at FPS frames a second (Engine.max_fps, put back after), a
## phone's rate: a hidden rendered run otherwise draws a thousand a second, every gesture over in a
## fraction of a second and every move spread over hundreds of frames.

const SECTOR_SEED := 20261222
## The engine's errors and warnings kept in full, of all logged while it runs.
const ERRORS_KEPT := 6
## The bounds of the checks above.
const JUMP_FLOOR := 6.0
const POP_FLOOR := 0.1
const JUMP_SHARE := 0.5
const WINDOW := 6
const CHATTER_SECONDS := 0.35
## The frames a settle waits on past its 30 for every label to come to rest.
const STILL_MORE := 60
const LAG_PX := 0.5
## The zoom of the pans off each edge, and their legs (a direction and its frames).
const EDGE_ZOOM := 2.2
const EDGE_LEGS: Array[Vector3] = [Vector3(1, 0, 90), Vector3(-1, 0, 180), Vector3(1, 0, 90), Vector3(0, 1, 55),
	Vector3(0, -1, 110), Vector3(0, 1, 55)]
## In the pans (and system_labels_sweep): how far outside the labels' room a label showing may be
## drawn, pixels (one fading out, as far again as its planet's centre and reach have moved since it
## last showed), and the least a label shows before it hides.
const EDGE_SLACK := 3.0
const SHOWN_LEAST := 0.3
## A wide phone's window, and the frame rate the run is held at.
const WIDE := Vector2i(1600, 720)
const FPS := 60
## The frames a phase waits before it samples, every label's move from the cut before it done.
const SETTLE := 45
## The slow pan's speed, pixels a frame; the slow zoom's factor a frame and its frames; the quick
## pinch's; a fling's steps.
const PAN_STEP := 5.0
const ZOOM_STEP := 1.008
const ZOOM_FRAMES := 140
const PINCH_STEP := 1.03
const PINCH_FRAMES := 40
const FLING_STEP := 70.0
## The bands' fields for the eight targets (past the shipped seven, so the pool grows).
const EIGHT := [3, 3, 2]

## Every engine error and warning logged while the scenario runs (OS.add_logger; a logger may be
## called from any thread): how many, and the first ERRORS_KEPT in full.
class ErrorLog:
	extends Logger

	var count: int = 0
	var lines: PackedStringArray = PackedStringArray()
	var _lock: Mutex = Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String,
			_editor_notify: bool, _error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		_lock.lock()
		count += 1
		if lines.size() < ERRORS_KEPT:
			lines.append("%s:%d %s: %s %s" % [file, line, function, code, rationale])
		_lock.unlock()


var _main: MainScript
var _map: SystemMap
## The catalog's own field counts, put back after: the epoch's fields_min and fields_max, then each
## band's.
var _fields: Array[int] = []
var _checking: bool = true
## The phase's samples: per label (and the marker last), per frame, its step of offset and of alpha;
## and per label its last offset, alpha, side, look and shown, and when each of the last three last
## changed (seconds into the phase).
var _steps: Array[PackedFloat32Array] = []
var _fades: Array[PackedFloat32Array] = []
var _offset: PackedVector2Array = PackedVector2Array()
var _screens: PackedVector2Array = PackedVector2Array()
var _kept: PackedByteArray = PackedByteArray()
var _alpha: PackedFloat32Array = PackedFloat32Array()
var _side: PackedInt32Array = PackedInt32Array()
var _near: PackedByteArray = PackedByteArray()
var _shown: PackedByteArray = PackedByteArray()
## Per label, when it last changed (any kind) and what that was.
var _changed: PackedFloat32Array = PackedFloat32Array()
var _change_what: PackedStringArray = PackedStringArray()
var _clock: float = 0.0
var _lag: float = 0.0
var _chatter: PackedStringArray = PackedStringArray()
var _counts: PackedInt32Array = PackedInt32Array()
var _frames: int = 0
## Whether the phase checks the room (EDGE_SLACK, SHOWN_LEAST): per label its planet's centre on
## screen at the last sample, how far it has moved since the label last showed, and when the label
## last turned shown; the worst found.
var _edges: bool = false
var _truths: PackedVector2Array = PackedVector2Array()
var _reaches: PackedFloat32Array = PackedFloat32Array()
var _travel: PackedFloat32Array = PackedFloat32Array()
var _shown_at: PackedFloat32Array = PackedFloat32Array()
var _outside: PackedStringArray = PackedStringArray()
var _brief: PackedStringArray = PackedStringArray()
var _worst_out: float = 0.0
var _shortest: float = INF
## The least time between two changes of one kind of one label, over the whole run.
var _closest: float = INF
## The widest a target's planet was across in the phase, pixels.
var _widest: float = 0.0


func run(main: MainScript) -> void:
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
	main.state.sector.sector_seed = SECTOR_SEED
	_map.instant = true
	main.open_system_map()
	await frames(3)
	await _phases("%d targets" % _count())
	await _with_eight()
	await _phases("8 targets")
	if not harness.headless:
		var window := main.get_window().size
		main.get_window().size = WIDE
		await frames(4)
		await _restore_count()
		await _phases("%d targets, 20:9" % _count())
		await _with_eight()
		await _phases("8 targets, 20:9")
		await _strips("20:9-8")
		await _restore_count()
		await _strips("20:9-%d" % _count())
		main.get_window().size = window
		await frames(4)
		await _strips("16:9-%d" % _count())
		await _with_eight()
		await _strips("16:9-8")
	await _restore_count()
	_map.close()
	await frames(2)
	Engine.max_fps = max_fps
	OS.remove_logger(errors)
	check(errors.count == 0, "no engine error or warning logged while the labels moved (%d: %s)"
		% [errors.count, " | ".join(errors.lines)])


## Every phase, each checked.
func _phases(what: String) -> void:
	var camera := _map.view().camera
	var middle := _middle()
	# A slow pan round a path, zoomed in so labels meet the edges and each other.
	_map.show_whole()
	_map.view().input.pinched.emit(1.7, middle)
	await frames(SETTLE)
	_begin(true)
	await _pan([Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(-1, 0), Vector2(0, -1), Vector2(0, -1),
		Vector2(1, 0), Vector2(1, 0), Vector2(0, 1)], 45)
	_end("%s: a slow pan" % what)
	# Slow pans that carry labels off each edge and back, each let go and glided out.
	_map.show_whole()
	_map.view().input.pinched.emit(EDGE_ZOOM, middle)
	await frames(SETTLE)
	_begin(true)
	for leg: Vector3 in EDGE_LEGS:
		await _pan([Vector2(leg.x, leg.y)], int(leg.z))
	_end("%s: slow pans off each edge" % what)
	# A slow zoom in through the near/far threshold and out again.
	_map.show_whole()
	await frames(SETTLE)
	_begin()
	await _zoom(ZOOM_STEP, ZOOM_FRAMES, middle)
	await _zoom(1.0 / ZOOM_STEP, ZOOM_FRAMES, middle)
	await _settle()
	_end("%s: a slow zoom in and out" % what)
	# Headless the window is 1280 square, every planet near at the whole system's zoom.
	if not harness.headless:
		check(_counts[1] > 0, "%s: the slow zoom took labels through the near/far switch (%d)" % [what, _counts[1]])
	# A quick pinch in and out, about a planet off the middle.
	_map.show_whole()
	await frames(SETTLE)
	_begin()
	var about := _map.planet_centre(1)
	await _zoom(PINCH_STEP, PINCH_FRAMES, about)
	await _zoom(1.0 / PINCH_STEP, PINCH_FRAMES, about)
	await _settle()
	_end("%s: a quick pinch" % what)
	# Flings each way, caught by their glides.
	_map.show_whole()
	_map.view().input.pinched.emit(1.5, middle)
	await frames(SETTLE)
	_begin()
	for direction: Vector2 in [Vector2(1, 0), Vector2(-1, 0.4), Vector2(0, -1)]:
		await _fling(direction)
	_end("%s: flings" % what)
	# A selection, another and a deselection, through the camera's eases.
	_map.show_whole()
	await frames(SETTLE)
	_begin()
	_map.select(0)
	await _settle()
	_map.select(_map.view().targets.size() - 1)
	await _settle()
	_map.deselect()
	await _settle()
	_end("%s: a selection, another and a deselection" % what)
	check(not camera.is_processing(), "%s: the camera settled" % what)


## Rendered strips of a slow pan, the near/far switch and a label giving way to the sheet and back.
func _strips(shape: String) -> void:
	_checking = false
	var middle := _middle()
	_map.show_whole()
	_map.view().input.pinched.emit(1.7, middle)
	await frames(3)
	var done := [false]
	var pan := func() -> void:
		await _pan([Vector2(1, 0), Vector2(1, 0)], 40)
		done[0] = true
	pan.call()
	await strip("pan-%s" % shape, 16, 50)
	while not done[0]:
		await frames(1)
	for edges: String in ["x", "y"]:
		_map.show_whole()
		_map.view().input.pinched.emit(EDGE_ZOOM, middle)
		await frames(SETTLE)
		done[0] = false
		var across := Vector2(1, 0) if edges == "x" else Vector2(0, 1)
		var off := func() -> void:
			await _pan([across], 70)
			await _pan([-across], 70)
			done[0] = true
		off.call()
		await strip("edges-%s-%s" % [edges, shape], 24, 100)
		while not done[0]:
			await frames(1)
	_map.show_whole()
	await frames(3)
	done[0] = false
	var zoom := func() -> void:
		await _zoom(1.015, 60, middle)
		done[0] = true
	zoom.call()
	await strip("near-far-%s" % shape, 16, 50)
	while not done[0]:
		await frames(1)
	_map.show_whole()
	await frames(3)
	done[0] = false
	var give_way := func() -> void:
		await frames(6)
		_map.select(0)
		await _settle()
		_map.deselect()
		await _settle()
		done[0] = true
	give_way.call()
	await strip("give-way-%s" % shape, 20, 70)
	while not done[0]:
		await frames(1)
	_checking = true


## A drag along `path` (screen directions), `steps` frames of PAN_STEP each, then let go and the
## glide waited out.
func _pan(path: Array, steps: int) -> void:
	var input := _map.view().input
	var at := _middle()
	input.drag_started.emit(at)
	for direction: Vector2 in path:
		for i: int in steps:
			var step := direction * PAN_STEP
			at += step
			input.dragged.emit(at, step)
			await _frame()
	input.drag_ended.emit(at)
	await _settle()


func _zoom(factor: float, count: int, about: Vector2) -> void:
	for i: int in count:
		_map.view().input.pinched.emit(factor, about)
		await _frame()


func _fling(direction: Vector2) -> void:
	var input := _map.view().input
	var at := _middle() - direction * FLING_STEP * 2.0
	input.drag_started.emit(at)
	for i: int in 4:
		at += direction * FLING_STEP
		input.dragged.emit(at, direction * FLING_STEP)
		await _frame()
	input.drag_ended.emit(at)
	await _settle()


## Frames until the camera is still, then 30 more, and on while any label is held or part faded, up
## to STILL_MORE (every rest and fade done; _end checks it).
func _settle() -> void:
	var camera := _map.view().camera
	while camera.is_processing():
		await _frame()
	for i: int in 30:
		await _frame()
	for i: int in STILL_MORE:
		if _all_still():
			break
		await _frame()


## Whether every label is at rest: none held, each shown whole or gone.
func _all_still() -> bool:
	for k: int in _map.planet_count():
		var alpha := _map.label_alpha(k)
		if _map.label_held(k) or (alpha > 0.0 and alpha < 1.0):
			return false
	return true


func _frame() -> void:
	await frames(1)
	if _checking:
		_sample()


func _count() -> int:
	return _map.view().targets.size()


func _middle() -> Vector2:
	return _main.get_viewport().get_visible_rect().size * 0.5


## The catalog's bands at EIGHT fields and sector seed `sector_seed`, so the map makes eight targets.
func _with_eight(sector_seed: int = SECTOR_SEED + 1) -> void:
	var expedition := _main.catalog.expedition
	expedition["fields_min"] = 8
	expedition["fields_max"] = 8
	var bands: Array = expedition["bands"]
	for b: int in bands.size():
		(bands[b] as Dictionary)["fields_min"] = EIGHT[b]
		(bands[b] as Dictionary)["fields_max"] = EIGHT[b]
	_main.state.sector.sector_seed = sector_seed
	_map.refresh(_main.state)
	_map.view().finish_change()
	await frames(3)
	check(_map.view().targets.size() == 8 and _map.planet_count() == 9, "eight targets shown (%d)" % _map.view().targets.size())


## The game's own field counts back (and sector seed `sector_seed`).
func _restore_count(sector_seed: int = SECTOR_SEED) -> void:
	var expedition := _main.catalog.expedition
	expedition["fields_min"] = _fields[0]
	expedition["fields_max"] = _fields[1]
	var bands: Array = expedition["bands"]
	for b: int in bands.size():
		(bands[b] as Dictionary)["fields_min"] = _fields[2 + 2 * b]
		(bands[b] as Dictionary)["fields_max"] = _fields[3 + 2 * b]
	_main.state.sector.sector_seed = sector_seed
	_map.refresh(_main.state)
	_map.view().finish_change()
	await frames(3)


## A phase's sampling from now, checking the room when `edges`.
func _begin(edges: bool = false) -> void:
	_edges = edges
	var count := _map.planet_count() + 1
	_truths.resize(count)
	_reaches.resize(count)
	_travel.resize(count)
	_shown_at.resize(count)
	_outside.clear()
	_brief.clear()
	_worst_out = 0.0
	_shortest = INF
	_steps.clear()
	_fades.clear()
	_changed.resize(count)
	_change_what.resize(count)
	for k: int in count:
		_steps.append(PackedFloat32Array())
		_fades.append(PackedFloat32Array())
		_changed[k] = -INF
	_offset.resize(count)
	_screens.resize(count)
	_kept.resize(count)
	_alpha.resize(count)
	_side.resize(count)
	_near.resize(count)
	_shown.resize(count)
	_counts = PackedInt32Array([0, 0, 0])
	_chatter.clear()
	_clock = 0.0
	_lag = 0.0
	_widest = 0.0
	_frames = 0
	for k: int in count:
		_offset[k] = _offset_of(k)
		_screens[k] = _map.label(k).get_global_rect().get_center() if k < count - 1 else _offset[k]
		_kept[k] = 1 if k < count - 1 and _map.label_kept_in(k) else 0
		_alpha[k] = _alpha_of(k)
		_side[k] = _side_of(k)
		_near[k] = 1 if k < count - 1 and _map.label_near(k) else 0
		_shown[k] = 1 if k < count - 1 and _map.label_shown(k) else 0
		_travel[k] = 0.0
		_shown_at[k] = -INF
		if k < count - 1:
			_truths[k] = _map.view().camera.unproject_position(_world(k))
			_reaches[k] = _map.planet_reach(k)


## One frame's sample (see the header); the marker is the last entry.
func _sample() -> void:
	_frames += 1
	_clock += _main.get_process_delta_time()
	var camera := _map.view().camera
	var count := _map.planet_count() + 1
	if _offset.size() != count:
		return
	for k: int in count:
		var offset := _offset_of(k)
		var alpha := _alpha_of(k)
		var both := alpha > 0.0 and _alpha[k] > 0.0
		# A label's step: its offset's from its planet, or, kept inside the room (where it may ride
		# along the room's edge, or stop there, while its planet moves on), the less of that and how
		# much farther it moved on screen than its planet did; the marker's, how far it moved.
		var step := offset.distance_to(_offset[k])
		if k < count - 1:
			var on_screen := _map.label(k).get_global_rect().get_center()
			var kept := _map.label_kept_in(k)
			if kept or _kept[k] == 1:
				var planet_moved := camera.unproject_position(_world(k)).distance_to(_truths[k])
				step = minf(step, maxf(on_screen.distance_to(_screens[k]) - planet_moved, 0.0))
			_screens[k] = on_screen
			_kept[k] = 1 if kept else 0
		# Unseen this frame or the last: no step (-1), and the steps near it are not judged.
		_steps[k].append(step if both else -1.0)
		_fades[k].append(absf(alpha - _alpha[k]))
		_offset[k] = offset
		_alpha[k] = alpha
		if k == count - 1:
			continue
		if k > 0:
			_widest = maxf(_widest, _map.planet_radius(k) * 2.0)
		var truth := camera.unproject_position(_world(k))
		if Rect2(Vector2.ZERO, _middle() * 2.0).has_point(truth):
			_lag = maxf(_lag, _map.planet_centre(k).distance_to(truth))
		var side := _side_of(k)
		var near := 1 if _map.label_near(k) else 0
		var shown := 1 if _map.label_shown(k) else 0
		if both and side != _side[k] and side >= 0 and _side[k] >= 0:
			_change(k, 0, "side %d to %d" % [_side[k], side])
		if alpha > 0.0:
			_side[k] = side
		# A change of look counts where it is seen.
		if near != _near[k] and alpha > 0.0:
			_change(k, 1, "look %s" % ("near" if near == 1 else "far"))
		_near[k] = near
		if shown != _shown[k]:
			_change(k, 2, "shown" if shown == 1 else "hidden")
			if shown == 1:
				_shown_at[k] = _clock
			elif _edges:
				_shortest = minf(_shortest, _clock - _shown_at[k])
				if _clock - _shown_at[k] < SHOWN_LEAST:
					_brief.append("label %d hid %.2f s after it showed, at %.2f s" % [k, _clock - _shown_at[k], _clock])
		_shown[k] = shown
		var reach := _map.planet_reach(k)
		_travel[k] = 0.0 if shown == 1 else _travel[k] + truth.distance_to(_truths[k]) + absf(reach - _reaches[k])
		_truths[k] = truth
		_reaches[k] = reach
		if _edges and alpha > 0.0:
			var rect := _map.label(k).get_global_rect()
			var room := _map.label_room()
			if shown == 0 and _map.is_sheet_open():
				# Fading out, it may do so under the sheet that opened over it (and past it into the
				# screen's margin at its right, a sliver for the fade's 0.12 s).
				room.end.x = maxf(room.end.x, _middle().x * 2.0)
			var out := maxf(maxf(room.position.x - rect.position.x, rect.end.x - room.end.x),
				maxf(room.position.y - rect.position.y, rect.end.y - room.end.y))
			var allowed := EDGE_SLACK + _travel[k]
			_worst_out = maxf(_worst_out, out - _travel[k])
			if out > allowed:
				_outside.append("label %d %.0f px out (%s, %s in %s) at %.2f s" % [k, out,
					"showing" if shown == 1 else "fading", rect, room, _clock])


## A change of `kind` (0 side, 1 look, 2 shown) to label `k`: chatter when any change of it came less
## than CHATTER_SECONDS before, of whatever kind.
func _change(k: int, kind: int, what: String) -> void:
	_counts[kind] += 1
	var last: float = _changed[k]
	_closest = minf(_closest, _clock - last)
	if _clock - last < CHATTER_SECONDS:
		_chatter.append("label %d %s %.2f s after its %s at %.2f s" % [k, what, _clock - last, _change_what[k], _clock])
	_changed[k] = _clock
	_change_what[k] = what


## The phase's checks (see the header), and its numbers logged.
func _end(what: String) -> void:
	var jumps := PackedStringArray()
	var pops := PackedStringArray()
	var worst_jump := 0.0
	var worst_pop := 0.0
	for k: int in _steps.size():
		var name := "marker" if k == _steps.size() - 1 else "label %d" % k
		var found := _spikes(_steps[k], JUMP_FLOOR)
		if found.x >= 0.0:
			jumps.append("%s %.0f px at frame %d" % [name, found.y, int(found.x)])
		worst_jump = maxf(worst_jump, found.z)
		found = _spikes(_fades[k], POP_FLOOR)
		if found.x >= 0.0:
			pops.append("%s %.2f at frame %d" % [name, found.y, int(found.x)])
		worst_pop = maxf(worst_pop, found.z)
	say(("system_labels: %s: %s screen, %d frames, %.2f s; %d side, %d look and %d shown changes; the biggest "
		+ "step's share of its window: offset %.2f, alpha %.2f; the worst lag %.2f px; a target %.0f px across at most")
		% [what, _middle() * 2.0, _frames, _clock, _counts[0], _counts[1], _counts[2], worst_jump, worst_pop, _lag, _widest])
	check(jumps.is_empty(), "%s: no label jumps on its planet (%d: %s)" % [what, jumps.size(), ", ".join(jumps.slice(0, 6))])
	check(pops.is_empty(), "%s: no label or the marker pops (%d: %s)" % [what, pops.size(), ", ".join(pops.slice(0, 6))])
	check(_chatter.is_empty(), "%s: no label changes twice (side, look or showing, together) within %.2f s (%d: %s)"
		% [what, CHATTER_SECONDS, _chatter.size(), ", ".join(_chatter.slice(0, 6))])
	check(_lag <= LAG_PX, "%s: every label laid out on the view drawn that frame (lag %.2f px)" % [what, _lag])
	var restless := PackedStringArray()
	for k: int in _map.planet_count():
		var alpha := _map.label_alpha(k)
		if _map.label_held(k) or (alpha > 0.0 and alpha < 1.0):
			restless.append("label %d%s alpha %.2f" % [k, " held" if _map.label_held(k) else "", alpha])
	check(restless.is_empty(), "%s: settled, no label left held or part faded (%s)" % [what, ", ".join(restless)])
	if _edges:
		say(("system_labels: %s: the farthest a label was drawn outside the room past its planet's travel %.1f px; "
			+ "the shortest showing %.2f s")
			% [what, maxf(_worst_out, 0.0), _shortest])
		check(_outside.is_empty(), "%s: no label drawn more than %.0f px outside the labels' room (%d: %s)"
			% [what, EDGE_SLACK, _outside.size(), ", ".join(_outside.slice(0, 6))])
		check(_brief.is_empty(), "%s: no label hides under %.1f s after it showed (%d: %s)"
			% [what, SHOWN_LEAST, _brief.size(), ", ".join(_brief.slice(0, 6))])


## The first step of `steps` over `floor` that is more than JUMP_SHARE of the sum over the WINDOW
## frames either side: (its frame, or -1, its size; and the largest such share of any step over the
## floor).
func _spikes(steps: PackedFloat32Array, floor_value: float) -> Vector3:
	var first := Vector3(-1.0, 0.0, 0.0)
	for f: int in steps.size():
		# A step whose window the phase's start or end cuts short, or a frame unseen (-1), is not
		# judged.
		if steps[f] <= floor_value or f < WINDOW or f + WINDOW >= steps.size():
			continue
		var around := 0.0
		var cut := false
		for g: int in range(f - WINDOW, f + WINDOW + 1):
			cut = cut or steps[g] < 0.0
			around += maxf(steps[g], 0.0)
		if cut:
			continue
		var share := steps[f] / around
		first.z = maxf(first.z, share)
		if share > JUMP_SHARE and first.x < 0.0:
			first.x = f
			first.y = steps[f]
	return first


func _world(k: int) -> Vector3:
	return Vector3.ZERO if k == 0 else SystemView.place_of(_map.view().targets[k - 1])


## Label `k`'s alpha as drawn (the marker's for the last entry).
func _alpha_of(k: int) -> float:
	var control := _map.marker() if k == _map.planet_count() else _map.label(k)
	return control.modulate.a if control.is_visible_in_tree() else 0.0


## Label `k`'s centre on screen less its planet's centre as the camera projects it (for the last
## entry the marker's centre on screen: it moves with the camera's ease, and from planet to planet).
func _offset_of(k: int) -> Vector2:
	var camera := _map.view().camera
	if k == _map.planet_count():
		return _map.marker().get_global_rect().get_center()
	return _map.label(k).get_global_rect().get_center() - camera.unproject_position(_world(k))


## Label `k`'s side: 0 below, 1 right, 2 left, 3 above.
func _side_of(k: int) -> int:
	if k >= _map.planet_count():
		return -1
	return _map.label_side(k)
