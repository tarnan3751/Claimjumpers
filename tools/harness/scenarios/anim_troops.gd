extends "res://tools/harness/scenarios/anim_units.gd"
## The human troops' animation (docs/reference/art-style.md, **The troops' rig**), the quick subset
## of anim_units for the ranger, the breacher and the jet trooper, built on its battles and helpers.
## Every strip runs on the battle's clock (BattleView.frame_step, so each frame is a fixed STEP of
## battle however slow the capture), cropped to the window's centre half.
##
## For each troop, in a battle of its own against the silo (anim_units' TARGET), deployed down the
## screen of it, so it walks up the screen away from the camera, as the player sees an attack:
## "<unit>-close-turn" (or "-close-bank") from its deploy; "<unit>-close-walk", two whole gait
## cycles at a fine step (WALK_FRAMES), framed on its path at the close zoom, from the side;
## "<unit>-play-walk-24" and "-10", from behind at the start zoom and the closest; then
## "<unit>-close-stop" (its stop to fire; the breacher's "-close-charge": its run-in, crouch, leap and
## slam), "<unit>-close-fire" (two shots), "<unit>-play-fire-24" and "-10" from behind. Then
## "<unit>-hit" (a railgun's shot landing on it) and "<unit>-deaths": three of it side by side,
## each a death of its own (its persona's: Rig.persona_of), staged through BattleUnits.die. Last
## "squad-walk-24", "-10", "squad-fight-24", "-10" and "squad-deaths-24": SQUAD (eight rangers,
## three breachers, three jet troopers, a dune runner and a hover tank) on a defended silo.
##
## Checks: each troop moved, turned (a banked jet trooper), fired (the silo's hull drops; the
## breacher's charge went off) and was hit. Walking, through its walk strip on the CPU (Rig, its
## soles' vertices posed in the state and transform it was drawn in): its lowest sole within
## SOLE_SLACK of the ground but in a stride's flight (FLIGHT_MAX at most), and a planted foot (its
## lowest point on the ground) kept within SLIDE_SLACK of where it came down while it stays planted.
## Firing, every bolt leaves on the frame its shot is drawn (the troop drawn aiming with its fire
## phase at the shot: on its kick's first frame, its flash open), so it starts at the muzzle as drawn (the CPU and the
## shaders posing it alike, which the rig scenario checks). The breacher's body, posed as drawn as its
## blow lands, reaches its target's drawn wall (BattleUnits._outline): no further than FACE_SLACK into
## it and no more than SLAM_SHORT short of it. The three staged
## deaths are three different deaths, each played and gone by its death's seconds, each body's
## travel easing from rest (a jet trooper's from its flight) to rest without a step (_Travel); a
## ranger and a breacher killed by a railgun on either side along the screen's width fall away from
## it (_knocked); and the squad walks and fights.

const STEP := 1.0 / 60.0
const WALK_FRAMES := 24
const STRIP_FRAMES := 16
const STOP_FRAMES_T := 20
const DEATH_FRAMES_T := 16
const TROOPS: Array[String] = ["ranger", "breacher", "jet_trooper"]
const SOLE_SLACK := 0.02
## How high a running troop's lowest sole may rise in its stride's flight (both feet off the ground).
const FLIGHT_MAX := 0.06
const SLIDE_SLACK := 0.05
## How far into its fire phase a troop may be drawn as its bolt leaves (seconds): its first frame.
const SHOT_FRAME := 0.001
const FACE_SLACK := 0.05
## How far short of the drawn wall the breacher's nearest point may be as its blow lands.
const SLAM_SHORT := 0.12
## The slams: the breacher deployed from each of these directions (cells, from the target) on the
## silo (round) and on a short line of walls (square); and the heights its drawn wall is cast at.
const SLAM_FROM: Array[Vector2i] = [Vector2i(5, -5), Vector2i(6, 6), Vector2i(-7, 2)]
const SLAM_HEIGHTS: Array[float] = [0.3, 0.45, 0.6, 0.75]
## How far short of the drawn wall a dive on a footprint's square (no outlines) may stop.
const FALLBACK_SHORT := 1.0
## The knock-back's battle (_knocked): the railgun's and the troop's cells off the silo's, along the
## screen's width.
const KNOCK_TURRET := 11
const KNOCK_UNIT := 5
const TROOP_SQUAD := {"ranger": 8, "breacher": 3, "jet_trooper": 3, "dune_runner": 1, "hover_tank": 1}

var _view: BattleView


func run(main: MainScript) -> void:
	_catalog = main.catalog
	await _warm(main)
	for unit: String in TROOPS:
		await _troop(main, unit)
	for unit: String in TROOPS:
		await _hit_t(main, unit)
	for unit: String in TROOPS:
		await _deaths(main, unit)
	for unit: String in ["ranger", "breacher"]:
		for side: int in [1, -1]:
			await _knocked(main, unit, side)
	for target: String in ["silo", "wall"]:
		for k: int in SLAM_FROM.size():
			await _slam(main, target, SLAM_FROM[k], k)
	await _slam(main, "silo", SLAM_FROM[0], -1)
	await _troop_squad(main)


## Runs the battle `frames` frames at STEP a frame, shooting them as `name` when `shot`, and checks
## that the animation clock kept step with the battle's through the strip (the driver's hold), so
## the strip shows the rig at the game's speed.
func _stepped(main: MainScript, name: String, count: int, shot: bool = true) -> void:
	var anim_from := Motion.clock()
	var battle_from := _view.clock()
	_view.frame_step = STEP
	if shot:
		var started := Engine.get_process_frames()
		await strip(name, count, 1, true)
		while Engine.get_process_frames() - started < count + 1:
			await main.get_tree().process_frame
	else:
		await frames(count)
	_view.frame_step = 0.0
	if shot:
		var anim := fposmod(Motion.clock() - anim_from, float(Motion.WRAP_SECONDS))
		var battle := (_view.clock() - battle_from) / maxi(_view.speed, 1)
		check(absf(anim - battle) <= STEP, "%s: the animation clock kept step with the battle's (%.3f s against %.3f s)" % [
			name, anim, battle])


## The deploy cell down the screen of the silo, `units` field units beyond its reach.
func _below(unit: String, units: int) -> Vector2i:
	var size := _catalog.size_of(TARGET)
	var reach := int(_catalog.unit_level_stats(unit, LEVEL).get("range_units", 0))
	var steps := maxi(1, ceili((reach + units) / 1414.0))
	return Vector2i(TARGET_CELL.x + size + steps, TARGET_CELL.y + size + steps)


func _troop(main: MainScript, unit: String) -> void:
	var target := {"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	if not _open(main, [target], unit):
		return
	_view = main.battle
	var view := _view
	var size := _catalog.size_of(TARGET)
	var reach := int(_catalog.unit_level_stats(unit, LEVEL).get("range_units", 0))
	var cell := _start_cell(reach + maxi(WALK_UNITS, int(_catalog.unit_speed(unit) * WALK_SECONDS)), size)
	check(view.deploy(unit, cell) == "", "%s deployed on %s" % [unit, cell])
	await _until(view, func() -> bool: return view.units.drawn() > 0)
	var close := _close_zoom(unit)
	frame_world(main, close, view.units.aim_point(1))
	var banked := [0.0]
	var watch_bank := func() -> void:
		banked[0] = maxf(banked[0], absf(view.units.drawn_state(1).r - Rig.BANK_BASE))
	main.get_tree().process_frame.connect(watch_bank)
	await _stepped(main, "%s-close-%s" % [unit, "bank" if unit == "jet_trooper" else "turn"], STRIP_FRAMES)
	main.get_tree().process_frame.disconnect(watch_bank)
	if unit == "jet_trooper":
		check(banked[0] >= BANK_SEEN, "%s banked into its turn (%.2f)" % [unit, banked[0]])
	await _stepped(main, "", 12, false)
	# The walk, from the side: framed ahead on its path.
	var from := view.sim.unit_position(1)
	var speed := _catalog.unit_speed(unit) / 1000.0
	var at := view.units.aim_point(1)
	var goal := view.building_centre(1)
	var heading := Vector3(goal.x - at.x, 0.0, goal.z - at.z).normalized()
	var cycle_guess := 2.0 * view.units.stride(1) / speed
	frame_world(main, close * 1.6, at + heading * speed * clampf(2.0 * cycle_guess, WALK_FRAMES * STEP, 0.8) * 0.5)
	var feet := _Feet.new(unit)
	var watch := func() -> void:
		feet.sample(view)
	main.get_tree().process_frame.connect(watch)
	var cycle := 2.0 * view.units.stride(1) / speed
	var walk_frames := clampi(ceili(2.0 * cycle / STEP), WALK_FRAMES, 48)
	await _stepped(main, "%s-close-walk" % unit, walk_frames)
	main.get_tree().process_frame.disconnect(watch)
	say("%s: a step %.3f, a cycle %.2f s; lowest sole %.3f to %.3f; worst planted slide %.3f over %d plants"
		% [unit, view.units.stride(1), cycle, feet.low_min, feet.low_max, feet.worst_slide, feet.plants])
	check(view.sim.unit_position(1) != from, "%s walked" % unit)
	if unit != "jet_trooper":
		check(feet.low_min >= -SOLE_SLACK and feet.low_max <= FLIGHT_MAX,
			"%s's soles never go through the ground and leave it only in a stride's flight (%.3f to %.3f)"
			% [unit, feet.low_min, feet.low_max])
		check(feet.plants > 0 and feet.worst_slide <= SLIDE_SLACK,
			"%s's planted feet stay where they came down (worst %.3f over %d plants)" % [unit, feet.worst_slide, feet.plants])
	# Its stop to fire, or its charge.
	var hull := view.sim.building_hp(1)
	if _catalog.unit_self_destructs(unit):
		await _charge_t(main, unit)
		await _leave(main)
		await _from_behind(main, unit)
		return
	await _until(view, func() -> bool: return view.sim.army.cooldown[0] > 0 and _gap_units(view) < 1.2)
	frame_world(main, close * 1.25, view.units.aim_point(1) + heading * 0.4)
	await _stepped(main, "%s-close-stop" % unit, STOP_FRAMES_T)
	await _until(view, func() -> bool: return view.sim.unit_state(1) == BattleArmy.ATTACKING)
	var muzzles := _Muzzles.new()
	var watch_bolts := func() -> void:
		muzzles.sample(view)
	main.get_tree().process_frame.connect(watch_bolts)
	await _until(view, func() -> bool: return view.sim.army.cooldown[0] > FIRE_LEAD_MS)
	await _until(view, func() -> bool: return view.sim.army.cooldown[0] <= FIRE_LEAD_MS)
	frame_world(main, close, view.units.aim_point(1))
	var fire_ms := int(_catalog.unit_level_stats(unit, LEVEL).get("fire_ms", 1000))
	await _stepped(main, "%s-close-fire" % unit, clampi(ceili(fire_ms * 1.4 / 1000.0 / STEP / 3.0), 16, 40))
	main.get_tree().process_frame.disconnect(watch_bolts)
	check(view.sim.building_hp(1) < hull, "%s hit the %s (hull %d of %d)" % [unit, TARGET, view.sim.building_hp(1), hull])
	check(muzzles.bolts > 0 and muzzles.worst <= SHOT_FRAME,
		"%s's bolts leave on the frame its shot is drawn (%d bolts, its fire phase at most %.3f s past the shot)"
		% [unit, muzzles.bolts, muzzles.worst])
	await _leave(main)
	await _from_behind(main, unit)
	await _from_front(main, unit)


## The troop running at the camera (deployed up the screen of the silo), so its face shows: close
## ("<unit>-front-run") and at the closest play zoom ("<unit>-front-run-10").
func _from_front(main: MainScript, unit: String) -> void:
	var target := {"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	if not _open(main, [target], unit):
		return
	_view = main.battle
	var view := _view
	var reach := int(_catalog.unit_level_stats(unit, LEVEL).get("range_units", 0))
	var steps := maxi(1, ceili((reach + 5000) / 1000.0))
	var cell := Vector2i(TARGET_CELL.x - 1 - steps / 2, TARGET_CELL.y - 1 - steps)
	check(view.deploy(unit, cell) == "", "%s deployed up the screen of the silo" % unit)
	await _until(view, func() -> bool: return view.units.drawn() > 0)
	await _stepped(main, "", 40, false)
	var speed := _catalog.unit_speed(unit) / 1000.0
	var at := view.units.aim_point(1)
	var goal := view.building_centre(1)
	var heading := Vector3(goal.x - at.x, 0.0, goal.z - at.z).normalized()
	frame_world(main, _close_zoom(unit) * 1.4, at + heading * speed * STRIP_FRAMES * STEP)
	await _stepped(main, "%s-front-run" % unit, STRIP_FRAMES * 2)
	frame_world(main, 10.0, view.units.aim_point(1) + heading * speed * STRIP_FRAMES * STEP * 0.5)
	await _stepped(main, "%s-front-run-10" % unit, STRIP_FRAMES)
	await _leave(main)


## The troop as the player sees it: deployed down the screen of the silo, walking up it and firing
## (or charging) away from the camera, at the start zoom and the closest.
func _from_behind(main: MainScript, unit: String) -> void:
	var target := {"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	if not _open(main, [target], unit):
		return
	_view = main.battle
	var view := _view
	check(view.deploy(unit, _below(unit, 5000)) == "", "%s deployed down the screen of the silo" % unit)
	await _until(view, func() -> bool: return view.units.drawn() > 0)
	await _stepped(main, "", 40, false)
	var speed := _catalog.unit_speed(unit) / 1000.0
	var at := view.units.aim_point(1)
	var goal := view.building_centre(1)
	var heading := Vector3(goal.x - at.x, 0.0, goal.z - at.z).normalized()
	for size: float in [24.0, 10.0]:
		frame_world(main, size, view.units.aim_point(1) + heading * speed * STRIP_FRAMES * STEP * 0.5)
		await _stepped(main, "%s-play-walk-%d" % [unit, int(size)], STRIP_FRAMES)
	if _catalog.unit_self_destructs(unit):
		await _until(view, func() -> bool: return _gap_units(view) < 1.6)
		frame_world(main, 10.0, view.units.aim_point(1) + heading * 0.6)
		await _stepped(main, "%s-play-charge-10" % unit, 36)
		await _leave(main)
		return
	await _until(view, func() -> bool: return view.sim.unit_state(1) == BattleArmy.ATTACKING)
	for size: float in [24.0, 10.0]:
		await _until(view, func() -> bool: return view.sim.army.cooldown[0] > FIRE_LEAD_MS)
		await _until(view, func() -> bool: return view.sim.army.cooldown[0] <= FIRE_LEAD_MS)
		frame_world(main, size, view.units.aim_point(1))
		await _stepped(main, "%s-play-fire-%d" % [unit, int(size)], STRIP_FRAMES)
	await _leave(main)


## The unit's gap to its target's face, world units.
func _gap_units(view: BattleView) -> float:
	var size := _catalog.size_of(TARGET)
	var rect := Rect2i(TARGET_CELL * 1000, Vector2i.ONE * size * 1000)
	var reach := int(_catalog.unit_level_stats(view.sim.unit_type(1), LEVEL).get("range_units", 0))
	return (_gap(view.sim.unit_position(1), rect) - reach) / 1000.0


## The breacher's run-in, dive and blast, close and from its side; checked for reaching no further
## than FACE_SLACK into the silo's footprint as its blow lands.
func _charge_t(main: MainScript, unit: String) -> void:
	var view := _view
	await _until(view, func() -> bool: return _gap_units(view) < 1.1)
	var at := view.units.aim_point(1)
	var goal := view.building_centre(1)
	var heading := Vector3(goal.x - at.x, 0.0, goal.z - at.z).normalized()
	frame_world(main, _close_zoom(unit) * 1.5, at + heading * 0.9)
	var worst := [-INF]
	var blown := [false]
	var watch := func() -> void:
		if blown[0] or not view.units.charging(1):
			return
		blown[0] = true
		worst[0] = _slam_depth(view, unit)
	main.get_tree().process_frame.connect(watch)
	await _stepped(main, "%s-close-charge" % unit, 48)
	await _until(view, func() -> bool: return view.sim.unit_state(1) == BattleArmy.DEAD)
	main.get_tree().process_frame.disconnect(watch)
	check(blown[0], "the breacher's charge went off")
	check(worst[0] <= FACE_SLACK and worst[0] >= -SLAM_SHORT,
		"the breacher slams onto the silo's drawn wall, neither into it nor short of it (%.3f in, cast against its triangles)"
		% worst[0])


## How far (world units) unit 1's charge reaches into the wall it slams onto, as drawn now
## (negative: short of it), measured apart from the dive's own outline: along the line from its drawn
## origin to the building its blow struck, its body's furthest posed point against the nearest of
## that building's drawn triangles a ray meets at SLAM_HEIGHTS, down the line and BattleUnits.
## SLAM_HALF_WIDTH either side of it (the building's view's meshes, or for a wall the merged walls'),
## each ray cast from a unit behind the origin.
func _slam_depth(view: BattleView, unit: String) -> float:
	var building: int = view.units._dive_for[0]
	var meshes: Array[MeshInstance3D] = []
	if view._views.has(building):
		for child: Node in view._views[building].find_children("*", "MeshInstance3D", true, false):
			meshes.append(child as MeshInstance3D)
	else:
		meshes.append(view.field.walls.body)
	var xf := view.units.drawn_transform(1)
	var origin := Vector3(xf.origin.x, 0.0, xf.origin.z)
	var centre := view.building_centre(building)
	var along := Vector3(centre.x - origin.x, 0.0, centre.z - origin.z).normalized()
	var surface := INF
	for instance: MeshInstance3D in meshes:
		if instance == null or instance.mesh == null:
			continue
		var world := instance.global_transform
		for surface_index: int in instance.mesh.get_surface_count():
			var arrays := instance.mesh.surface_get_arrays(surface_index)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var count := indices.size() if not indices.is_empty() else vertices.size()
			for t: int in range(0, count - 2, 3):
				var a := world * vertices[indices[t] if not indices.is_empty() else t]
				var b := world * vertices[indices[t + 1] if not indices.is_empty() else t + 1]
				var c := world * vertices[indices[t + 2] if not indices.is_empty() else t + 2]
				for ray: int in SLAM_HEIGHTS.size() * 3:
					var height: float = SLAM_HEIGHTS[ray / 3]
					var aside := Vector3(-along.z, 0.0, along.x) * BattleUnits.SLAM_HALF_WIDTH * (ray % 3 - 1)
					var from := origin - along + aside + Vector3(0.0, height, 0.0)
					var hit: Variant = Geometry3D.ray_intersects_triangle(from, along, a, b, c)
					if hit != null:
						surface = minf(surface, (hit as Vector3).distance_to(from) - 1.0)
	var mesh := UnitModels.meshes(unit, Parts.Tier.BASE).body
	var all: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var joints := BattleUnits._joint_arrays(mesh)
	var state := view.units.drawn_state(1)
	var d := Rig.drive(state, Motion.clock())
	var front := -INF
	for i: int in range(0, all.size(), 4):
		front = maxf(front, (xf * BattleUnits._posed_vertex(all[i], joints, i, state, d) - origin).dot(along))
	return front - surface


## The breacher deployed `from` (cells from the target) on the silo ("silo") or on a line of four walls
## ("wall"), checked as its blow lands to slam onto the drawn wall (_slam_depth); its contact shot
## ("breacher-slam-<target>-<n>") from the first two directions, `n` being the direction's. With `n`
## -1, the outlines are dropped first (BattleUnits reads its footprint's square in their place): its
## dive must still not enter the drawn wall, and stop no more than a cell (FALLBACK_SHORT) short.
func _slam(main: MainScript, target: String, from: Vector2i, n: int) -> void:
	var buildings: Array = []
	if target == "silo":
		buildings.append({"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]})
	else:
		buildings.append({"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x - 12, TARGET_CELL.y - 12]})
		for k: int in 4:
			buildings.append({"id": 2 + k, "type": "barrier_wall", "level": 1, "cell": [TARGET_CELL.x + k, TARGET_CELL.y]})
	if not _open(main, buildings, "breacher"):
		return
	_view = main.battle
	var view := _view
	var size := _catalog.size_of(TARGET) if target == "silo" else 1
	var cell := TARGET_CELL + Vector2i(size / 2, size / 2) + from
	check(view.deploy("breacher", cell) == "", "a breacher deployed %s of the %s" % [from, target])
	if n < 0:
		view.units._drawn_walls.clear()
	view.frame_step = STEP
	var blown := [false]
	var depth := [0.0]
	var watch := func() -> void:
		if blown[0] or not view.units.charging(1):
			return
		blown[0] = true
		depth[0] = _slam_depth(view, "breacher")
	main.get_tree().process_frame.connect(watch)
	if n < 2:
		await _until(view, func() -> bool: return view.units.drawn() > 0)
		await _until(view, func() -> bool:
			return view.units._dive_at[0] >= 0.0 or view.sim.unit_state(1) == BattleArmy.DEAD)
		var at := view.units.aim_point(1)
		var slam := view.units.slam_point(1, view.sim.unit_target(1))
		frame_world(main, 3.6, Vector3((at.x + slam.x) * 0.5, 0.4, (at.z + slam.z) * 0.5))
		var started := Engine.get_process_frames()
		await strip("breacher-slam-%s-%d" % [target, n], 24, 1, true)
		while Engine.get_process_frames() - started < 25:
			await main.get_tree().process_frame
	await _until(view, func() -> bool: return blown[0] or view.sim.unit_state(1) == BattleArmy.DEAD)
	await frames(2)
	main.get_tree().process_frame.disconnect(watch)
	view.frame_step = 0.0
	say("breacher from %s on the %s%s: its front %.3f into the drawn wall at its blow" % [from, target,
		" with no outlines" if n < 0 else "", depth[0]])
	if n < 0:
		check(blown[0] and depth[0] <= FACE_SLACK and depth[0] >= -FALLBACK_SHORT,
			"with no outlines, the breacher's dive on the %s's footprint stays out of its drawn wall and short of it by under a cell (%.3f in)"
			% [target, depth[0]])
	else:
		check(blown[0] and depth[0] <= FACE_SLACK and depth[0] >= -SLAM_SHORT,
			"the breacher from %s slams onto the %s's drawn wall, neither into it nor short of it (%.3f in)"
			% [from, target, depth[0]])
	await _leave(main)


## A railgun's shots landing on the troop, close.
func _hit_t(main: MainScript, unit: String) -> void:
	var turret := {"id": 1, "type": DEATH_TURRET, "level": HIT_TURRET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	if not _open(main, [turret], unit):
		return
	_view = main.battle
	var view := _view
	check(view.deploy(unit, _below(unit, 1000)) == "", "%s deployed in the turret's range" % unit)
	await _until(view, func() -> bool: return view.units.drawn() > 0)
	var whole := view.sim.unit_max_hp(1)
	await _until(view, func() -> bool: return view.sim.unit_hp(1) < whole)
	var hp := view.sim.unit_hp(1)
	frame_world(main, _close_zoom(unit) * 1.25, view.units.aim_point(1))
	await _stepped(main, "%s-hit" % unit, 30)
	await _until(view, func() -> bool: return view.sim.unit_hp(1) < hp)
	check(view.sim.unit_hp(1) < hp, "%s was hit (hull %d, %d before)" % [unit, view.sim.unit_hp(1), hp])
	await _leave(main)


## Three of the troop side by side, walking on the silo, killed at once in the view: three deaths.
func _deaths(main: MainScript, unit: String) -> void:
	var target := {"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	var setup := {
		"seed": SEED,
		"attacker": {"army": {unit: 4}, "unit_levels": {unit: LEVEL}, "abilities": {}, "ability_levels": {}},
		"defender": {"buildings": [target], "resources": {}},
		"commands": [],
	}
	var error := main.open_battle(setup, BattleView.Mode.PRACTICE)
	check(error == "", "the deaths' battle for %s opens: '%s'" % [unit, error])
	if error != "":
		return
	main.battle_hud.visible = false
	main.battle.select_unit("")
	_view = main.battle
	var view := _view
	var cell := _below(unit, 6000)
	var commands: Array[Dictionary] = []
	for k: int in 3:
		commands.append({"op": "deploy", "tick": 0, "unit": unit, "cell": [cell.x - 2 * k, cell.y + 2 * k]})
	view.script_commands(commands)
	await _until(view, func() -> bool: return view.units.drawn() >= 3)
	await _stepped(main, "", 20, false)
	var middle := (view.units.aim_point(1) + view.units.aim_point(2) + view.units.aim_point(3)) / 3.0
	frame_world(main, _close_zoom(unit) * 3.6, Vector3(middle.x, 0.3, middle.z))
	var variants: Dictionary[int, bool] = {}
	for id: int in range(1, 4):
		variants[Rig.persona_of(id) % 3] = true
		view.units.die(id, view.clock())
	var played := [0]
	var travel: Array[_Travel] = [_Travel.new(), _Travel.new(), _Travel.new()]
	var watch := func() -> void:
		var n := 0
		for id: int in range(1, 4):
			if view.units.drawn_state(id).a > 0.0:
				n += 1
				# A jet trooper's middle, the pivot of its turns; a troop on foot's feet, the pivot of its topple.
				travel[id - 1].sample(view.units.body_point(id) if unit == "jet_trooper" else view.units.drawn_transform(id).origin)
		played[0] = maxi(played[0], n)
	main.get_tree().process_frame.connect(watch)
	await _stepped(main, "%s-deaths" % unit, DEATH_FRAMES_T * 3)
	await _stepped(main, "", ceili(view.units.death_seconds(1) / STEP), false)
	main.get_tree().process_frame.disconnect(watch)
	check(variants.size() == 3, "%s's three die three different deaths (%d)" % [unit, variants.size()])
	check(played[0] == 3 and view.units.drawn() == 0, "%s's three deaths played out (%d played, %d drawn after)"
		% [unit, played[0], view.units.drawn()])
	for id: int in range(1, 4):
		var t := travel[id - 1]
		say("%s %d (death %d) travels %.3f, its speed a frame (world units a second): %s" % [unit, id,
			Rig.persona_of(id) % 3, t.distance(), t.speeds()])
		if unit == "jet_trooper":
			check(t.eased(false), "%s %d's fall carries its flight on and eases to rest, never stepping (from %.2f, peak %.2f, worst step %.2f, last %.2f)"
				% [unit, id, t.first(), t.peak(), t.worst_step(), t.last()])
		else:
			check(t.eased(true), "%s %d's fall travels from rest, gathers speed and eases to rest, never stepping (from %.2f, peak %.2f, worst step %.2f, last %.2f)"
				% [unit, id, t.first(), t.peak(), t.worst_step(), t.last()])
	await _leave(main)


## A troop deployed between the silo and a railgun along the screen's width (the railgun on the
## silo's right for `side` 1, its left for -1), killed by the railgun: it falls away from it, its
## feet (the pivot of its topple) carried that way (on one of the two sides, against the way a fall
## with no shot known would go: behind it).
func _knocked(main: MainScript, unit: String, side: int) -> void:
	var silo := {"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	var turret := {"id": 2, "type": DEATH_TURRET, "level": DEATH_TURRET_LEVEL,
		"cell": [TARGET_CELL.x + side * KNOCK_TURRET, TARGET_CELL.y - side * KNOCK_TURRET]}
	if not _open(main, [silo, turret], unit):
		return
	_view = main.battle
	var view := _view
	var cell := Vector2i(TARGET_CELL.x + side * KNOCK_UNIT, TARGET_CELL.y - side * KNOCK_UNIT)
	var where := "right" if side > 0 else "left"
	check(view.deploy(unit, cell) == "", "%s deployed between the silo and the railgun on its %s" % [unit, where])
	await _until(view, func() -> bool: return view.units.drawn() > 0)
	await _until(view, func() -> bool: return view.sim.unit_state(1) == BattleArmy.DEAD)
	var from := view.units.drawn_transform(1).origin
	await _stepped(main, "", ceili(view.units.death_seconds(1) / STEP) + 2, false)
	var to := view.units.drawn_transform(1).origin
	var across := Basis(Vector3.UP, deg_to_rad(IsoCamera.YAW_DEG)) * Vector3.RIGHT
	var away := (from - view.building_centre(2)).dot(across)
	var went := (to - from).dot(across)
	say("%s between the silo and the railgun on its %s (%.2f across from the railgun) fell %.3f across"
		% [unit, where, away, went])
	check(view.sim.unit_state(1) == BattleArmy.DEAD and away * side < 0.0 and went * away > 0.0,
		"%s killed by the railgun on the silo's %s falls away from it (%.2f from it, fell %.3f)"
		% [unit, where, away, went])
	await _leave(main)


## The mixed squad at the play camera.
func _troop_squad(main: MainScript) -> void:
	var silo := {"id": 1, "type": TARGET, "level": TARGET_LEVEL, "cell": [TARGET_CELL.x, TARGET_CELL.y]}
	var buildings := [silo,
		{"id": 2, "type": "laser_turret", "level": 3, "cell": [TARGET_CELL.x + 4, TARGET_CELL.y - 2]},
		{"id": 3, "type": "laser_turret", "level": 3, "cell": [TARGET_CELL.x - 2, TARGET_CELL.y - 3]},
		{"id": 4, "type": DEATH_TURRET, "level": 3, "cell": [TARGET_CELL.x + 4, TARGET_CELL.y + 3]}]
	var army := {}
	var levels := {}
	for unit: String in TROOP_SQUAD:
		army[unit] = int(TROOP_SQUAD[unit]) + 1
		levels[unit] = LEVEL
	var setup := {
		"seed": SEED,
		"attacker": {"army": army, "unit_levels": levels, "abilities": {}, "ability_levels": {}},
		"defender": {"buildings": buildings, "resources": {}},
		"commands": [],
	}
	var error := main.open_battle(setup, BattleView.Mode.PRACTICE)
	check(error == "", "the squad's battle opens: '%s'" % error)
	if error != "":
		return
	main.battle_hud.visible = false
	main.battle.select_unit("")
	_view = main.battle
	var view := _view
	var commands: Array[Dictionary] = []
	var k := 0
	var start := Vector2i(TARGET_CELL.x + 9, TARGET_CELL.y + 9)
	for unit: String in TROOP_SQUAD:
		for n: int in int(TROOP_SQUAD[unit]):
			var cell := start + Vector2i(k % 4 - k / 4, k / 4 + k % 4 - 2)
			commands.append({"op": "deploy", "tick": k, "unit": unit, "cell": [cell.x, cell.y]})
			k += 1
	view.script_commands(commands)
	await _until(view, func() -> bool: return view.sim.tick >= 30)
	check(view.sim.unit_count() == k, "the squad is deployed (%d of %d)" % [view.sim.unit_count(), k])
	for size: float in [24.0, 10.0]:
		frame_world(main, size, _squad_middle(view))
		await _stepped(main, "squad-walk-%d" % int(size), STRIP_FRAMES)
	var fighting := func() -> bool:
		var attacking := 0
		for unit: int in range(1, view.sim.unit_count() + 1):
			if view.sim.unit_state(unit) == BattleArmy.ATTACKING:
				attacking += 1
		return attacking >= 6
	await _until(view, fighting)
	check(fighting.call(), "the squad fights (six or more attacking)")
	for size: float in [24.0, 10.0]:
		frame_world(main, size, _squad_middle(view))
		await _stepped(main, "squad-fight-%d" % int(size), STRIP_FRAMES * 2)
	frame_world(main, 24.0, _squad_middle(view))
	await _stepped(main, "squad-deaths-24", STRIP_FRAMES * 3)
	await _leave(main)


## A dying troop's travel, the pivot of its fall (a troop on foot's feet, a jet trooper's middle,
## so its fall's own turns are not in it) sampled each frame it is drawn dying: its horizontal speed
## a frame, which must start near rest (TRAVEL_START of its peak at most on its first frame; a jet
## trooper's carries its flight on instead), never drop by more than TRAVEL_STEP of its peak in a
## frame, and end below TRAVEL_START of it.
class _Travel:
	extends RefCounted

	const TRAVEL_START := 0.12
	const TRAVEL_STEP := 0.25
	var _at := PackedVector3Array()
	var _speed := PackedFloat32Array()

	func sample(origin: Vector3) -> void:
		if not _at.is_empty():
			var last := _at[_at.size() - 1]
			_speed.append(Vector2(origin.x - last.x, origin.z - last.z).length() / STEP)
		_at.append(origin)

	func distance() -> float:
		if _at.size() < 2:
			return 0.0
		var a := _at[0]
		var b := _at[_at.size() - 1]
		return Vector2(b.x - a.x, b.z - a.z).length()

	func peak() -> float:
		var top := 0.0
		for v: float in _speed:
			top = maxf(top, v)
		return top

	func first() -> float:
		return _speed[0] if not _speed.is_empty() else 0.0

	func last() -> float:
		return _speed[_speed.size() - 1] if not _speed.is_empty() else 0.0

	func worst_step() -> float:
		var worst := 0.0
		for i: int in range(1, _speed.size()):
			worst = maxf(worst, _speed[i - 1] - _speed[i])
		return worst

	func eased(from_rest: bool) -> bool:
		var top := peak()
		return top > 0.0 and (first() <= TRAVEL_START * top or not from_rest) and worst_step() <= TRAVEL_STEP * top \
			and last() <= TRAVEL_START * top

	func speeds() -> String:
		var parts := PackedStringArray()
		for v: float in _speed:
			parts.append("%.2f" % v)
		return " ".join(parts)


## A troop's feet through its walk strip: its soles (the vertices on its ankles near the lowest)
## posed each frame as unit 1 is drawn, the lowest of them over the ground, and while one foot
## bears the weight alone (its lowest point the troop's lowest, the other foot PLANTED higher), how
## far its soles' middle moves on the ground from where it came down.
class _Feet:
	extends RefCounted
	const PLANTED := 0.004
	var all := PackedVector3Array()
	var joints: Array[PackedFloat32Array] = []
	var soles: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var low_min := INF
	var low_max := -INF
	var worst_slide := 0.0
	var plants := 0
	var _down: Array[Vector3] = [Vector3.INF, Vector3.INF]
	var _heading := Vector3.ZERO

	func _init(unit: String) -> void:
		var mesh := UnitModels.meshes(unit, Parts.Tier.BASE).body
		all = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		joints = BattleUnits._joint_arrays(mesh)
		var style := BattleUnits._troop_style(mesh)
		var lowest := INF
		for i: int in all.size():
			for s: int in 2:
				if roundi(BattleUnits._joint_at(joints, 0, i).w) == Rig.troop(style, Rig.TJ_ANKLE_L + s):
					lowest = minf(lowest, all[i].y)
		for i: int in all.size():
			for s: int in 2:
				if roundi(BattleUnits._joint_at(joints, 0, i).w) == Rig.troop(style, Rig.TJ_ANKLE_L + s) \
						and all[i].y < lowest + BattleUnits.SOLE_BAND:
					soles[s].append(i)

	func sample(view: BattleView) -> void:
		if soles[0].is_empty():
			return
		var state := view.units.drawn_state(1)
		var xf := view.units.drawn_transform(1)
		var d := Rig.drive(state, Motion.clock())
		# A turning troop's planted foot pivots with it: measured only while it walks straight.
		var turning := absf(xf.basis.z.signed_angle_to(_heading, Vector3.UP)) > 0.004
		_heading = xf.basis.z
		var lows: Array[float] = [INF, INF]
		var points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
		for s: int in 2:
			for i: int in soles[s]:
				var p := xf * BattleUnits._posed_vertex(all[i], joints, i, state, d)
				lows[s] = minf(lows[s], p.y)
				points[s] += p / soles[s].size()
		var low := minf(lows[0], lows[1])
		for s: int in 2:
			var mid := points[s]
			if lows[s] <= low + PLANTED and lows[s] < lows[1 - s] - PLANTED and state.g > 0.95 and not turning:
				if _down[s] == Vector3.INF:
					_down[s] = mid
					plants += 1
				else:
					worst_slide = maxf(worst_slide, Vector2(mid.x - _down[s].x, mid.z - _down[s].z).length())
			else:
				_down[s] = Vector3.INF
		low_min = minf(low_min, low)
		low_max = maxf(low_max, low)


## A troop's bolts: each new one checked to leave on the frame its shot is drawn, unit 1 drawn
## aiming in its fire phase's first frame (its kick's first, its flash open), the most that
## phase was past its shot as a bolt left kept.
class _Muzzles:
	extends RefCounted
	var seen := -1
	var bolts := 0
	var worst := 0.0

	func sample(view: BattleView) -> void:
		if seen < 0:
			seen = view.effects.bolts_fired
			return
		if view.effects.bolts_fired == seen:
			return
		seen = view.effects.bolts_fired
		bolts += 1
		var state := view.units.drawn_state(1)
		var phase := fposmod(state.r, 2.0)
		worst = maxf(worst, minf(phase, 2.0 - phase) if state.g < 0.0 else INF)
