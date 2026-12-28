extends HarnessScenario
## The human troops' gallery (docs/reference/art-style.md, **Figures** and **Units**): the ranger,
## the breacher and the jet trooper alone, for iterating on their models in well under two minutes.
## On the bare field, the base's own views hidden. It logs each troop's body triangles near and far
## (UnitModels.meshes with `far`) at every tier and checks them against the troops' budgets (BUDGET,
## FAR_BUDGET), and checks that every troop at every tier is on the screen in its shots.
## The clock is held in a lamp's BLINK on phase throughout (LIT_CLOCK), so the breacher's fuse shows
## lit. Rendered, the screenshots, each a different frame:
## - "<type>-front-4", "<type>-back-4", "<type>-side-4": the troop at all five tiers in a row, Base
##   on the left, at camera size 4 (under the camera's own closest zoom, set directly), turned
##   TURN degrees off facing the camera, then from behind (turned half a round more: an attacker's
##   usual view) and in profile, facing the screen's left.
## - "mix-front-10", "mix-back-10", "mix-front-24", "mix-back-24": the readability shot: the three
##   troops at Base side by side with a dune runner and a hover tank, and a row behind them of the
##   same at Crown, at the closest play zoom and the default battle zoom, from the front and from
##   behind.
## - "far-front-24", "far-back-24": the same two rows from the far meshes, what the battle draws
##   from camera size 20 out, at size 24.
## - "pilot-dune_runner-3", "patrol-hangar-3", "cadet-academy-3", "troopers-3": the other colonists,
##   which share the troops' figure, close at size 3: the dune runner's driver, the level 1 hangar's
##   patrol, the level 1 Cadet Academy's hologram cadet and a pair of escort troopers
##   (Parts.escort_troopers) on the bare field, each turned off the camera.

const TROOPS: Array[String] = ["ranger", "breacher", "jet_trooper"]
## The machines the readability shot stands the troops beside.
const MACHINES: Array[String] = ["dune_runner", "hover_tank"]
## Body triangles a troop may have, near (unit_gallery's BUDGETS for the human troops) and far.
const BUDGET := 2000
const FAR_BUDGET := 1150
## Degrees the troops are turned from facing the camera: a three-quarter view.
const TURN := 25.0
## The space between two troops in a tier row, and between two units in the readability shot, and
## the depth between its Base and its Crown row.
const TIER_SPACING := 1.05
const MIX_SPACING := 1.25
const MIX_DEPTH := 2.0
## How high over the ground a shot is centered: a troop's middle, the jet trooper's flight between.
const CLOSE_MIDDLE := 0.62
const MIX_MIDDLE := 0.5
## A clock (seconds) in a phase-0 BLINK's on phase (effects.gdshaderinc: lit 0.2 s of every 1.2 s).
const LIT_CLOCK := 0.05
## Degrees past facing the camera the academy and the escort troopers are turned for their close
## shots (_colonists), so the cadet and both troopers stand in clear view.
const ACADEMY_TURN := -40.0
const TROOPERS_TURN := 100.0
## How far past the outermost unit's middle a shot reaches, each side, in world units.
const FIT_MARGIN := 0.5
const SETTLE_SECONDS := 0.4
const SETTLE_FRAMES := 8

## Every shot's group of units, shown one at a time.
var _groups: Array[Node3D] = []


func run(main: MainScript) -> void:
	for view: BuildingView in main.base_view.views.values():
		view.visible = false
	var root := Node3D.new()
	main.add_child(root)
	var view_basis := Basis.from_euler(Vector3(deg_to_rad(IsoCamera.PITCH_DEG), deg_to_rad(IsoCamera.YAW_DEG), 0.0))
	var across := Vector3(view_basis.x.x, 0, view_basis.x.z).normalized()
	var down := Vector3(view_basis.z.x, 0, view_basis.z.z).normalized()
	var facing := atan2(down.x, down.z)
	var tiers: Array = Parts.Tier.values()
	# Held in a phase-0 BLINK's on phase, so the breacher's fuse shows lit, and the same in every run.
	fix_clock(LIT_CLOCK)

	for type: String in TROOPS:
		for tier: int in tiers:
			var near := UnitModels.build(type, tier).body.triangle_count()
			var far := UnitModels.build(type, tier, UnitModels.FAR_DETAIL).body.triangle_count()
			say("%s at %s: %d body triangles, %d far" % [type, _tier_name(tier), near, far])
			check(near <= BUDGET and far <= FAR_BUDGET, "%s at %s: %d triangles (budget %d), %d far (budget %d)" % [type,
				_tier_name(tier), near, BUDGET, far, FAR_BUDGET])

	# [name suffix, turn in degrees past facing the camera]
	var views: Array[Array] = [["front", TURN], ["back", TURN + 180.0], ["side", 90.0]]
	for type: String in TROOPS:
		for v: Array in views:
			var group := _group(root)
			var first := -(tiers.size() - 1) * TIER_SPACING * 0.5
			for tier: int in tiers:
				var unit := UnitModels.create(type, tier)
				unit.position = across * (first + TIER_SPACING * tier)
				unit.rotation.y = facing + deg_to_rad(float(v[1]))
				group.add_child(unit)
			await _shot(main, group, 4.0, Vector3(0, CLOSE_MIDDLE, 0), "%s-%s-4" % [type, v[0]])

	var mix: Array[String] = []
	mix.append_array(TROOPS)
	mix.append_array(MACHINES)
	for far: bool in [false, true]:
		for back: bool in [false, true]:
			var group := _group(root)
			var first := -(mix.size() - 1) * MIX_SPACING * 0.5
			for row: int in 2:
				var tier: int = Parts.Tier.BASE if row == 0 else Parts.Tier.CROWN
				for k: int in mix.size():
					var unit := BuildingModels.assemble(UnitModels.meshes(mix[k], tier, far))
					unit.position = across * (first + MIX_SPACING * k) - down * MIX_DEPTH * row
					unit.rotation.y = facing + deg_to_rad(TURN + (180.0 if back else 0.0))
					group.add_child(unit)
			var middle := -down * MIX_DEPTH * 0.5 + Vector3(0, MIX_MIDDLE, 0)
			var facing_name := "back" if back else "front"
			if far:
				await _shot(main, group, 24.0, middle, "far-%s-24" % facing_name)
			else:
				await _shot(main, group, 10.0, middle, "mix-%s-10" % facing_name)
				await _shot(main, group, 24.0, middle, "mix-%s-24" % facing_name)
	await _colonists(main, root, facing)
	release_clock()
	root.queue_free()


## The other colonists close: the dune runner's driver, the hangar's patrol, the academy's hologram
## cadet and the escort troopers, each alone at size 3, turned off facing the camera so the figure
## stands clear: the runner and the hangar TURN, the academy ACADEMY_TURN (its sign board and pole
## stand before the cadet at TURN) and the troopers TROOPERS_TURN (at TURN they walk along the
## camera's line, one behind the other).
func _colonists(main: MainScript, root: Node3D, facing: float) -> void:
	var turn := facing + deg_to_rad(TURN)
	var runner := _group(root)
	var unit := UnitModels.create("dune_runner", Parts.Tier.BASE)
	unit.rotation.y = turn
	runner.add_child(unit)
	await _shot(main, runner, 3.0, Vector3(0, 0.45, 0), "pilot-dune_runner-3")
	# [name, type, footprint, the figure's point in the building's space, degrees past facing]
	var buildings: Array[Array] = [
		["patrol-hangar-3", "hangar", 5, Vector3(0.95, 0.4, 0.2), TURN],
		["cadet-academy-3", "cadet_academy", 3, Vector3(-0.55, 0.75, 0.85), ACADEMY_TURN],
	]
	for spec: Array in buildings:
		var group := _group(root)
		var building := BuildingModels.create(spec[1], 1, spec[2], Parts.Tier.BASE)
		building.rotation.y = facing + deg_to_rad(float(spec[4]))
		group.add_child(building)
		await _shot(main, group, 3.0, building.transform * (spec[3] as Vector3), spec[0])
	var pad := Parts.new()
	Parts.escort_troopers(pad, 0.6, 0.0, 0.4)
	var troopers := _group(root)
	var node := BuildingModels.instantiate(pad)
	node.rotation.y = facing + deg_to_rad(TROOPERS_TURN)
	troopers.add_child(node)
	await _shot(main, troopers, 3.0, node.transform * Vector3(0.6, 0.4, -0.25), "troopers-3")


## A new group of units under `root`, hidden until its shot.
func _group(root: Node3D) -> Node3D:
	var group := Node3D.new()
	group.visible = false
	root.add_child(group)
	_groups.append(group)
	return group


func _tier_name(tier: int) -> String:
	return str(Parts.Tier.keys()[tier]).to_lower()


## Shows `group` alone, frames the camera at `size` on `target` (wider where the window is too
## narrow for the group's width, as a headless run's square one is), checks that every unit in it is
## on the screen, and takes the screenshot `name`.
func _shot(main: MainScript, group: Node3D, size: float, target: Vector3, name: String) -> void:
	for other: Node3D in _groups:
		other.visible = other == group
	var screen := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	var right := main.camera.global_transform.basis.x
	var reach := 0.0
	for unit: Node3D in group.get_children():
		reach = maxf(reach, absf((unit.global_position - target).dot(right)))
	var fit := maxf(size, (reach + FIT_MARGIN) * 2.0 * screen.size.y / screen.size.x)
	await frame_settled(main, fit, target, SETTLE_SECONDS, SETTLE_FRAMES)
	var off := 0
	for unit: Node3D in group.get_children():
		if not screen.has_point(main.camera.unproject_position(unit.global_position + Vector3(0, CLOSE_MIDDLE, 0))):
			off += 1
	check(off == 0, "%s: all %d units on the screen" % [name, group.get_child_count() - off])
	await screenshot(name)
