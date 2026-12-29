extends HarnessScenario
## The units others gave a base, defending it (docs/reference/battle.md, **The garrison**; battle-view.md, **The
## garrison**): the template base with GARRISON in its Alliance Beacon, raided by a scripted army from the side the
## Beacon stands on, a tick a frame.
##
## Nothing shows of them before the attackers come near. Then they come out one by one and are heard, each drawn where
## the sim has it and on its red ring, an aircraft at its height; one on the ground is lifted over a wall it crosses;
## attackers turn to them, and go back to their buildings; an Orbital Strike lands among them; the fallen are the ones
## the result says are lost, and are drawn no more. In a replay the wall goes from under one that stands on it, which comes
## down with its ring over some frames, not at once. The battle's commands run
## headless to the same result, and its replay, on another player's planets, ends on the same hash. Rendered, the draw
## calls with the garrison and without it, and the stills: `sortie`, `fight`, `fight-near`, `after`, and the
## fight again on the lightest, the darkest and the reddest ground another player's planet can have (one of them twice
## over is shot once).

const ARMY := {"ranger": 60, "brawler": 12, "jet_trooper": 8, "hover_tank": 3, "gunship": 1}
const GARRISON := {"ranger": 20, "jet_trooper": 4, "brawler": 2, "hover_tank": 1}
const SEED := 1793856615
## The defenses' level, so that the attackers last long enough to fight, and where these are deployed.
const DEFENSE_LEVEL := 1
const EDGE: Array[Vector2i] = [Vector2i(0, 28), Vector2i(0, 31), Vector2i(0, 34)]
const FRAME_STEP := BattleView.TICK_SECONDS
## The camera's size as a battle is played, and near.
const FAR := 24.0
const NEAR := 11.0
## Coming out, the still's count of them; the hits between units in a second at which the fight is shot, and how long
## after it the strike is called; how long after the strike the field is shot, and the battle given up, some of them
## still standing.
const OUT := 6
const HITS := 8
const STRIKE_AFTER := 30
const AFTER := 24
const LAST_TICK := 1600
## How far (radians) an attacker may still face away from the unit it is on, a while after it turned to it.
const FACED := 0.35
const TURN_TICKS := 12
## How far (world units) a unit's middle may be drawn from its place in the sim: a tick's way, a kick and a flinch; a
## brawler steps up to its target too. And a ring from under its unit, and an aircraft from its height.
const ASTRAY := 0.5
const RING_ASTRAY := 0.35
const HEIGHT_ASTRAY := 0.6
## The frames after the battle by which the last body is gone (a death takes 0.85 s at most).
const GONE := 20
## The frames a second the fall of a wall is watched at, and for how many.
const FALL_RATE := 60
const FALL_FRAMES := 24
## The ticks waited for one of them to fire from a wall.
const WALL_WAIT := 120
## The ceilings of the maxed base (docs/reference/art-style.md, **Cost**).
const DRAW_CALLS := 1600

var _view: BattleView
var _sorties := PackedInt32Array()
var _lost: Dictionary[String, int] = {}
var _hits_by := Vector2i.ZERO
## The ticks of the hits between units.
var _hit_ticks := PackedInt32Array()
var _badly_ringed: int = 0
## The most any was drawn from where it is, its body, its ring from its body, and an aircraft from its height.
var _astray: float = 0.0
var _ring_astray: float = 0.0
var _height_astray: float = 0.0
## The deploys heard before the first of them came out, by which the attackers are all down.
var _heard: Dictionary = {}
var _highest: float = 0.0
var _flew: bool = false
## Per attacker on a unit: since when; those that faced theirs, and those that went on with their building after.
var _on_since: Dictionary[int, int] = {}
var _was_at: Dictionary[int, int] = {}
var _faced: int = 0
var _went_back: int = 0


func run(main: MainScript) -> void:
	leave_online(main)
	main.hud.template_button().pressed.emit()
	await frames(2)
	var catalog: Catalog = main.catalog
	var setup := _setup(main)
	check(main.open_battle(setup, BattleView.Mode.PRACTICE) == "", "the battle opens")
	if main.battle == null:
		return
	_view = main.battle
	var beacon := _beacon(catalog, setup)
	check(beacon != 0, "the base has its Alliance Beacon")
	check(_view.garrison != null and _view.garrison.drawn() == 0 and _view.effects._marks_shown == 0, "none of the garrison shows")
	_view.select_unit("")
	_view.script_commands(_deploys())
	_view.frame_step = FRAME_STEP
	var front := _view.building_center(beacon).lerp(_view.field.cell_to_world(EDGE[1], 1), 0.45)
	zoom_to(main, FAR, front)
	var shot := {}
	var strike := {}
	while not _view.sim.is_over() and _view.sim.tick < LAST_TICK:
		if _sorties.is_empty():
			_heard = heard_counts(main)
		await frames(1)
		_note()
		if _sorties.size() >= OUT and not shot.has("sortie"):
			shot["sortie"] = true
			await _still(main, "sortie")
		if not shot.has("fight") and _hits_lately() >= HITS and _sorties.size() >= 3 * OUT:
			shot["fight"] = _view.sim.tick
			await _still(main, "fight")
			await _cost(main)
			zoom_to(main, NEAR, _middle())
			await _still(main, "fight-near")
			zoom_to(main, FAR, front)
		if shot.has("fight") and strike.is_empty() and _view.sim.tick >= int(shot["fight"]) + STRIKE_AFTER:
			strike = _strike()
		if not strike.is_empty() and not strike.has("done") and _view.sim.tick > int(strike["lands"]):
			strike["done"] = true
			_check_strike(strike)
		if strike.has("done") and _view.sim.tick >= int(strike["lands"]) + AFTER:
			await _still(main, "after")
			break
	if not _view.sim.is_over():
		_view.surrender()
	await frames(GONE)
	check(_view.garrison.drawn() == _view.sim.garrison_alive() and _view.effects._marks_shown == _view.sim.garrison_alive(),
		"the fallen gone, %d are drawn and %d rings, for the %d that stand" % [_view.garrison.drawn(), _view.effects._marks_shown,
		_view.sim.garrison_alive()])

	var out := _view.sim.garrison_count()
	check(shot.has("fight"), "the two sides fought")
	check(out > 1 and _sorties.size() == out, "%d of the %d came out, an event each" % [out, _total(GARRISON)])
	var gaps := range(1, _sorties.size()).map(func(i: int) -> int: return _sorties[i] - _sorties[i - 1])
	check(gaps.min() >= int(catalog.garrison["interval_ms"]) / BattleSim.TICK_MS, "one by one, %d ticks apart at the least" % gaps.min())
	check(_badly_ringed == 0, "every one of them that stands has its ring, and nothing else has (%d ticks not)" % _badly_ringed)
	check(_highest > 0.5, "one on the ground went over a wall, %.2f up" % _highest)
	check(_astray < ASTRAY, "each is drawn where it is, %.2f off at the most" % _astray)
	check(_ring_astray < RING_ASTRAY, "and its ring under it, %.2f off at the most" % _ring_astray)
	check(_flew and _height_astray < HEIGHT_ASTRAY, "and one flew, %.2f off its height at the most" % _height_astray)
	check(_hits_by.x > 0 and _hits_by.y > 0, "the attackers hit them %d times and were hit %d" % [_hits_by.x, _hits_by.y])
	check(_faced > 0, "%d attackers turned to face one" % _faced)
	check(_went_back > 0, "and %d went on with the building they were at" % _went_back)
	check(_sorties[0] > int(_deploys()[-1]["tick"]), "they came once the last attacker was down")
	for key: StringName in [&"deploy_ground", &"deploy_air"]:
		var played := main.audio.play_count(key) - int(_heard[key])
		check(played > 0, "and were heard, %s x%d" % [key, played])

	check(_view.sim.garrison_alive() > 0 and out - _view.sim.garrison_alive() == _total(_lost), "%d of them outlived it, and %d fell" % [
		_view.sim.garrison_alive(), _total(_lost)])
	var result := _view.sim.result()
	check(JSON.stringify(result["garrison_lost"]) == JSON.stringify(_sorted(_lost)) and not _lost.is_empty(),
		"the result has those that fell: %s" % result["garrison_lost"])
	var replay := setup.duplicate(true)
	replay["commands"] = result["commands"]
	check(JSON.stringify(BattleSim.run(catalog, replay)) == JSON.stringify(result), "the same battle headless gives the same result, hash %d" % result["hash"])
	await _leave(main)
	await _replays(main, replay, result, int(shot.get("fight", 0)), front)


func _setup(main: MainScript) -> Dictionary:
	var catalog: Catalog = main.catalog
	var setup := main.practice_setup()
	var levels := {}
	for unit: String in catalog.unit_types():
		levels[unit] = catalog.unit_max_level(unit)
	for building: Dictionary in setup["defender"]["buildings"]:
		if catalog.battle_class(building["type"]) == Catalog.CLASS_DEFENSE:
			building["level"] = DEFENSE_LEVEL
	setup["seed"] = SEED
	setup["attacker"] = {"army": ARMY, "unit_levels": levels, "abilities": {"orbital_strike": 1}, "ability_levels": {}}
	setup["defender"]["garrison"] = {"units": GARRISON, "unit_levels": levels}
	return setup


func _beacon(catalog: Catalog, setup: Dictionary) -> int:
	for building: Dictionary in setup["defender"]["buildings"]:
		if building["type"] == catalog.garrison["building"]:
			return int(building["id"])
	return 0


func _deploys() -> Array[Dictionary]:
	var commands: Array[Dictionary] = []
	var n := 0
	for unit: String in ARMY:
		for k: int in int(ARMY[unit]):
			var cell := EDGE[n % EDGE.size()] + Vector2i(0, (n / EDGE.size()) % 3)
			commands.append({"op": "deploy", "tick": 1 + n / 6, "unit": unit, "cell": [cell.x, cell.y]})
			n += 1
	return commands


## What the tick just stepped shows of the garrison.
func _note() -> void:
	var sim := _view.sim
	var events := sim.events
	for i: int in events.count:
		match events.kind[i]:
			BattleEvents.SORTIE:
				_sorties.append(sim.tick)
			BattleEvents.UNIT_FIGHT:
				_hits_by += Vector2i(0, 1) if events.source[i] > BattleSim.GARRISON_IDS else Vector2i(1, 0)
				_hit_ticks.append(sim.tick)
			BattleEvents.DEATH:
				if events.target[i] > BattleSim.GARRISON_IDS:
					var type := sim.unit_type(events.target[i])
					_lost[type] = _lost.get(type, 0) + 1
	if _view.effects._marks_shown != sim.garrison_alive():
		_badly_ringed += 1
	var ring := 0
	for id: int in range(BattleSim.GARRISON_IDS + 1, BattleSim.GARRISON_IDS + sim.garrison_count() + 1):
		if sim.unit_state(id) == BattleArmy.DEAD:
			continue
		_place(id, ring)
		ring += 1
		var up := _view.garrison.drawn_transform(id).origin.y
		if _view.catalog.unit_class(sim.unit_type(id)) == "ground":
			_highest = maxf(_highest, up)
		else:
			_flew = true
	for id: int in range(1, sim.unit_count() + 1):
		var foe := sim.unit_foe(id)
		if sim.unit_state(id) == BattleArmy.DEAD:
			_on_since.erase(id)
			_was_at.erase(id)
		elif foe != 0:
			if not _on_since.has(id):
				_on_since[id] = sim.tick
				_was_at[id] = sim.unit_target(id)
			elif sim.tick - _on_since[id] == TURN_TICKS:
				var line := _view.garrison.aim_point(foe) - _view.units.aim_point(id)
				var yaw := _view.units._yaw[id - 1]
				_faced += 1 if absf(angle_difference(yaw, atan2(line.x, line.z))) < FACED else 0
		elif _on_since.has(id):
			_on_since.erase(id)
			if _was_at[id] != 0 and sim.unit_target(id) == _was_at[id]:
				_went_back += 1


## Measures how far unit `id` is drawn from its place in the sim, and the `ring`-th ring from it: they are added in the
## units' order. Read from the buffers the two are drawn from, so whatever moves an instance shows.
func _place(id: int, ring: int) -> void:
	var sim := _view.sim
	var units := _view.garrison
	var type := sim.unit_type(id)
	var t: int = units._type_of_name[type]
	var at := sim.unit_position(id)
	var place := _view._ground(at.x, at.y)
	# Its middle as built, through each instance of its type drawn now: the nearest to where it should be is its own.
	var middle := units._box[t].get_center()
	var should := Vector3(place.x, units._middle[t] + units.standing_height(id), place.y)
	var body := Vector3.INF
	for i: int in units._drawn[t]:
		var there := _instance(units._buffers[t], i) * middle
		if there.distance_squared_to(should) < body.distance_squared_to(should):
			body = there
	var off := Vector2(body.x, body.z).distance_to(place)
	_astray = maxf(_astray, off - (BattleUnits.STAND_OFF if units._melee[t] == 1 else 0.0))
	var under := _instance(_view.effects._mark_buffer, ring).origin
	var feet := units.drawn_transform(id).origin
	# An aircraft pitches about its middle, so its ring keeps under that, a little below it.
	if units._air[t] == 1:
		_height_astray = maxf(_height_astray, absf(body.y - float(BattleUnits.FLIGHT_MIDDLE[type])))
		var drawn := units.body_point(id)
		_ring_astray = maxf(_ring_astray, Vector2(under.x - drawn.x, under.z - drawn.z).length())
		check(under.y < drawn.y and under.y > drawn.y - 1.5, "%s's ring hangs under it, at %.2f of %.2f" % [type, under.y, drawn.y])
	else:
		_ring_astray = maxf(_ring_astray, under.distance_to(feet))


## Instance `i` of a buffer (BattleEffects.Instances).
func _instance(buffer: BattleEffects.Instances, i: int) -> Transform3D:
	var k := i * BattleEffects.FLOATS
	var d := buffer.data
	return Transform3D(Vector3(d[k], d[k + 4], d[k + 8]), Vector3(d[k + 1], d[k + 5], d[k + 9]), Vector3(d[k + 2], d[k + 6], d[k + 10]),
		Vector3(d[k + 3], d[k + 7], d[k + 11]))


## The middle of those of the garrison that stand.
func _middle() -> Vector3:
	var sum := Vector3.ZERO
	var count := 0
	for id: int in range(BattleSim.GARRISON_IDS + 1, BattleSim.GARRISON_IDS + _view.sim.garrison_count() + 1):
		if _view.sim.unit_state(id) != BattleArmy.DEAD:
			sum += _view.garrison.aim_point(id)
			count += 1
	return Vector3(sum.x / maxi(count, 1), 0.0, sum.z / maxi(count, 1))


func _hits_lately() -> int:
	var count := 0
	for tick: int in _hit_ticks:
		count += 1 if tick > _view.sim.tick - BattleSim.TICKS_PER_SECOND else 0
	return count


## A still of the battle as it stands.
func _still(_main: MainScript, name: String) -> void:
	_view.speed = 0
	await frames(3)
	await screenshot(name)
	_view.speed = 1


## The draw calls of the frame as it stands, with the garrison drawn and without.
func _cost(main: MainScript) -> void:
	if harness.headless:
		say("the draw calls skipped (headless)")
		return
	_view.speed = 0
	main.camera.size = IsoCamera.MAX_ZOOM_SIZE
	await frames(4)
	var with := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_view.garrison.visible = false
	var marks: MultiMeshInstance3D = null
	for node: Node in _view.effects.get_children():
		if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh == _view.effects._marks:
			marks = node
	marks.visible = false
	await frames(4)
	var without := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_view.garrison.visible = true
	marks.visible = true
	check(with <= DRAW_CALLS and with - without <= 3 * GARRISON.size() + 1,
		"%d draw calls at the widest zoom, %d of them the garrison's %d kinds and their rings" % [with, with - without, GARRISON.size()])
	_view.speed = 1


## The strike called on the thick of the garrison: where, when it lands and what stood there.
func _strike() -> Dictionary:
	var sim := _view.sim
	var best := 0
	var most := 0
	var ids := range(BattleSim.GARRISON_IDS + 1, BattleSim.GARRISON_IDS + sim.garrison_count() + 1).filter(func(id: int) -> bool:
		return sim.unit_state(id) != BattleArmy.DEAD)
	for id: int in ids:
		var near := ids.filter(func(other: int) -> bool: return sim.unit_position(id).distance_to(sim.unit_position(other)) < 1500.0).size()
		if near > most:
			most = near
			best = id
	if best == 0:
		return {}
	var cell := sim.unit_position(best) / 1000
	check(_view.cast("orbital_strike", cell) == "", "an Orbital Strike on %d of them" % most)
	var stats := _view.catalog.ability_level_stats("orbital_strike", 1)
	return {"cell": cell, "lands": sim.tick + int(stats["delay_ms"]) / BattleSim.TICK_MS}


func _check_strike(strike: Dictionary) -> void:
	say("the strike landed at %s: %d of the garrison stand, lost so far %s" % [strike["cell"], _view.sim.garrison_alive(), _lost])


func _leave(main: MainScript) -> void:
	_view.leave()
	while main.battle != null:
		await frames(1)
	await frames(2)


## The battle again as its replay, on other players' planets, each to the moment the fight was shot; the last to its
## end.
func _replays(main: MainScript, replay: Dictionary, result: Dictionary, tick: int, front: Vector3) -> void:
	var grounds := _grounds()
	for name: String in grounds:
		check(main.open_battle(replay, BattleView.Mode.REPLAY, {}, int(result["hash"]), grounds[name]) == "", "its replay on the %s ground there is, hue %.2f" % [name, grounds[name]])
		_view = main.battle
		_view.frame_step = FRAME_STEP
		zoom_to(main, FAR, front)
		_view.speed = 2
		while _view.sim.tick < tick:
			await frames(1)
		await _still(main, "fight-%s" % name)
		if name == grounds.keys()[0]:
			await _wall_falls(main)
		if name != grounds.keys()[-1]:
			await _leave(main)
	_view.speed = 2
	_view.frame_step = 2.0 * FRAME_STEP
	while not _view.sim.is_over():
		await frames(1)
	await frames(2)
	check(_view.sim.state_hash() == int(result["hash"]) and _view.ended_as_fought(), "the replay ends on the hash it was fought to")
	await _leave(main)


## The wall under one of the garrison that stands on it and fires is destroyed, in the view alone: it comes down with its
## ring, no frame by more than its fall's rate, to the ground, and what it would leave if it died is at its height all the
## way.
func _wall_falls(main: MainScript) -> void:
	var units := _view.garrison
	var found := 0
	var until := _view.sim.tick + WALL_WAIT
	_view.speed = 1
	while found == 0 and _view.sim.tick < until:
		await frames(1)
		for id: int in range(BattleSim.GARRISON_IDS + 1, BattleSim.GARRISON_IDS + _view.sim.garrison_count() + 1):
			if _view.sim.unit_state(id) == BattleArmy.ATTACKING and units.standing_height(id) > 0.8:
				found = id
	check(found != 0, "one of them fires from a wall")
	if found == 0:
		return
	var from := units.standing_height(found)
	var u := found - BattleSim.GARRISON_IDS - 1
	var rest := units._middle[units._type[u]] - units._altitude[units._type[u]]
	check(is_equal_approx(units.rest_point(found).y, rest + from), "what it leaves if it dies is at the wall's height, %.2f" % from)
	zoom_to(main, NEAR, units.aim_point(found))
	_view.frame_step = 1.0 / FALL_RATE
	_view.speed = 0
	await frames(2)
	var heights := PackedFloat32Array([from])
	var apart := [0.0]
	var note := func() -> void:
		if _view.speed > 0:
			heights.append(units.standing_height(found))
			var ring := range(BattleSim.GARRISON_IDS + 1, found).filter(func(id: int) -> bool:
				return _view.sim.unit_state(id) != BattleArmy.DEAD).size()
			apart[0] = maxf(apart[0], absf(_instance(_view.effects._mark_buffer, ring).origin.y - units.drawn_transform(found).origin.y))
	main.get_tree().process_frame.connect(note)
	var place := units.drawn_transform(found).origin
	var cell := _view.field.world_to_cell(place)
	for id: int in _view._cells.keys():
		if _view._walls.has(_view._cells[id]) and (_view._cells[id] - cell).length_squared() <= 2:
			_view._fall(id)
	_view.speed = 1
	if harness.headless:
		await frames(FALL_FRAMES)
	else:
		await strip("wall-falls", FALL_FRAMES, 1, true)
	main.get_tree().process_frame.disconnect(note)
	var steepest := 0.0
	for i: int in range(1, heights.size()):
		steepest = maxf(steepest, heights[i - 1] - heights[i])
	check(steepest <= BattleUnits.WALL_FALL / FALL_RATE + 0.01 and heights[-1] == 0.0 and _view.sim.unit_state(found) != BattleArmy.DEAD,
		"its wall gone, it comes down from %.2f to %.2f by %.2f a frame at the most" % [from, heights[-1], steepest])
	check(apart[0] < RING_ASTRAY, "its ring with it, %.2f off at the most" % apart[0])
	_view.frame_step = FRAME_STEP


## The hues of the lightest, the darkest and the reddest ground of another player's planet.
func _grounds() -> Dictionary[String, float]:
	var found: Dictionary[String, float] = {}
	var best := {"lightest": -INF, "darkest": -INF, "reddest": -INF}
	for k: int in 40:
		var hue := fposmod(RaidTargets.HUE_ARC.x + RaidTargets.HUE_ARC.y * k / 39.0, 1.0)
		var ground: Color = PlanetModels.player_colors(hue)[0]
		var apart := Vector3(ground.r - MaterialKit.DEFENSE.r, ground.g - MaterialKit.DEFENSE.g, ground.b - MaterialKit.DEFENSE.b).length()
		var scores := {"lightest": ground.get_luminance(), "darkest": -ground.get_luminance(), "reddest": -apart}
		for name: String in scores:
			if float(scores[name]) > float(best[name]):
				best[name] = scores[name]
				found[name] = hue
	# The darkest is the reddest as the colors are now: once is enough.
	if is_equal_approx(found["darkest"], found["reddest"]):
		found.erase("reddest")
	return found


func _total(units: Dictionary) -> int:
	var total := 0
	for unit: String in units:
		total += int(units[unit])
	return total


func _sorted(units: Dictionary) -> Dictionary:
	var names := units.keys()
	names.sort()
	var sorted := {}
	for unit: String in names:
		sorted[unit] = units[unit]
	return sorted
