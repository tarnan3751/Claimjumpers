extends HarnessScenario
## The scenery of the ten kinds of planet (SceneryModels; docs/reference/art-style.md, **Scenery**),
## away from the base (its views and the HUD hidden), under the game's own camera and key light.
##
## Checks, headless as well: every prop in every variant, for SEEDS seeds of its kind's planets, keeps
## under its role's triangle budget (SceneryModels.BUDGETS), reaches no lower than SINK under its
## origin, and stays within the footprint radius and the height its INFO states; the same arguments
## build the same arrays (vertices, colours and flags) twice (on two planets a kind); every prop with a
## moving or pulsing part is stamped Surf.SPREAD on every vertex; its three variants differ from each
## other, and two planets' seeds give two different builds; a scale scales its measures; two planets
## of a kind give different colours; and BATCH instances of a floating prop in one MultiMesh stand on
## as many spread buckets.
##
## Rendered, the screenshots:
## - "kind-<name>": a kind's sheet at the battle camera's angle and the battle's zoom (BATTLE_SIZE):
##   two planets of the kind side by side, each on a ground patch in its landscape's colours with its
##   planet model inset over it; each block a row per prop (landmark at the back) and a column per
##   variant, a Cadet Academy and three units beside it for scale.
## - "kind-<name>-<k>": each planet's block closer (CLOSE_SIZE).
## - "batch-bob": a strip of BATCH tethered shards in one MultiMesh with the clock running, each on its
##   own clock (Surf.SPREAD), out of step.
## On the rock and shattered sheets two fallen buildings' heaps stand right of the small and low rows,
## so scenery and wreck are seen side by side.
## - "overview": the ten kinds side by side, two rows of five, each the first planet's props at the
##   first variant.

## The camera sizes (world units of the view's height) of the battle's start and of the close shots.
const BATTLE_SIZE := 24.0
const CLOSE_SIZE := 17.0
const OVERVIEW_SIZE := 52.0
## How many planets of each kind the checks build every prop for: enough that an extent a seed in a
## few hundred reaches is found (about 36,000 builds, half a minute headless).
const SEEDS := 300
## The batch check: how many instances of one floating prop share a MultiMesh, how far apart, and the
## strip of them with the clock running.
const BATCH := 6
const BATCH_APART := 3.0
const STRIP_FRAMES := 8
const STRIP_MS := 300
## Spacing of a sheet's grid: across the screen, and into it (along the ground, away from the camera).
const COLUMN := 4.2
const ROW := 5.0
## Room between the two planets' blocks.
const GAP := 5.0
const CLOCK := 3.0
const SETTLE_FRAMES := 6

var _root: Node3D
var _right := Vector3.RIGHT
var _away := Vector3.FORWARD


func run(main: MainScript) -> void:
	main.base_view.visible = false
	main.hud.visible = false
	_root = Node3D.new()
	main.add_child(_root)
	var basis := main.camera.global_transform.basis
	_right = Vector3(basis.x.x, 0.0, basis.x.z).normalized()
	_away = -Vector3(basis.z.x, 0.0, basis.z.z).normalized()
	var seeds := {}
	for kind: String in SceneryModels.KINDS:
		seeds[kind] = _seeds_of(kind, SEEDS)
	_check_props(seeds)
	_check_colours(seeds)
	fix_clock(CLOCK)
	for kind: String in SceneryModels.KINDS:
		var two: Array[int] = []
		two.assign((seeds[kind] as Array).slice(0, 2))
		await _sheet(main, kind, two)
	await _overview(main, seeds)
	release_clock()
	await _batch(main, seeds)


## The first `count` seeds from 1 up whose planet is of `kind`.
func _seeds_of(kind: String, count: int) -> Array[int]:
	var found: Array[int] = []
	var seed := 1
	while found.size() < count:
		if PlanetModels.body_kind(seed) == kind:
			found.append(seed)
		seed += 1
	return found


## A hash of a built prop's arrays: its vertices, colours and flags.
static func _hash(prop: SceneryModels.Prop) -> int:
	var bytes := (prop.body[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array()
	bytes.append_array((prop.body[Mesh.ARRAY_COLOR] as PackedColorArray).to_byte_array())
	bytes.append_array((prop.body[Mesh.ARRAY_TEX_UV2] as PackedVector2Array).to_byte_array())
	bytes.append_array((prop.outline[Mesh.ARRAY_VERTEX] as PackedVector3Array).to_byte_array())
	return hash(bytes)


func _check_props(seeds: Dictionary) -> void:
	var total := 0
	var over := 0
	var low := 0
	var wide := 0
	var tall := 0
	var unsteady := 0
	var alike := 0
	var unseeded := 0
	var unspread := 0
	for kind: String in SceneryModels.KINDS:
		var kind_seeds: Array = seeds[kind]
		for prop: String in SceneryModels.props_of(kind):
			var info: Array = SceneryModels.INFO[prop]
			var budget: int = SceneryModels.BUDGETS[info[0]]
			var most := Vector3.ZERO
			var line := PackedStringArray()
			for seed: int in kind_seeds:
				var colours := SceneryModels.colours_of(seed)
				var full: bool = seed == kind_seeds[0] or seed == kind_seeds[1]
				var hashes: Array[int] = []
				for variant: int in SceneryModels.VARIANTS:
					var built := SceneryModels.build(prop, variant, colours, seed)
					total += 1
					most = Vector3(maxf(most.x, built.triangles), maxf(most.y, built.radius), maxf(most.z, built.height))
					if seed == kind_seeds[0]:
						line.append("v%d %d tris r %.2f h %.2f" % [variant, built.triangles, built.radius, built.height])
					if built.triangles >= budget:
						over += 1
						say("OVER BUDGET %s v%d seed %d: %d >= %d" % [prop, variant, seed, built.triangles, budget])
					if built.bottom < -SceneryModels.SINK - 0.001:
						low += 1
						say("BELOW %s v%d seed %d: %.3f" % [prop, variant, seed, built.bottom])
					if built.radius > float(info[3]):
						wide += 1
						say("WIDE %s v%d seed %d: %.2f > %.2f" % [prop, variant, seed, built.radius, info[3]])
					if built.height > float(info[4]):
						tall += 1
						say("TALL %s v%d seed %d: %.2f > %.2f" % [prop, variant, seed, built.height, info[4]])
					if built.floats or _flagged(built, Surf.PULSE) or _flagged(built, Surf.FLOW) or _flagged(built, Surf.FLICKER):
						if not _all_flagged(built, Surf.SPREAD):
							unspread += 1
							say("UNSPREAD %s v%d seed %d" % [prop, variant, seed])
					if full:
						var again := SceneryModels.build(prop, variant, colours, seed)
						if _hash(again) != _hash(built):
							unsteady += 1
							say("UNSTEADY %s v%d seed %d" % [prop, variant, seed])
					hashes.append(_hash(built))
				for a: int in hashes.size():
					for b: int in range(a + 1, hashes.size()):
						if hashes[a] == hashes[b]:
							alike += 1
							say("ALIKE %s v%d v%d seed %d" % [prop, a, b, seed])
			# Two planets' seeds build two different shapes in the same colours.
			var colours0 := SceneryModels.colours_of(kind_seeds[0])
			if _hash(SceneryModels.build(prop, 0, colours0, kind_seeds[0])) == _hash(SceneryModels.build(prop, 0, colours0,
					kind_seeds[1])):
				unseeded += 1
				say("UNSEEDED %s" % prop)
			say("%s/%s (%s, budget %d, r <= %.2f, h <= %.2f): %s; most %d tris, r %.2f, h %.2f" % [kind, prop,
				SceneryModels.ROLE_NAMES[info[0]], budget, info[3], info[4], ", ".join(line), most.x, most.y, most.z])
	check(over == 0, "every prop under its role's budget (%d over of %d builds)" % [over, total])
	check(low == 0, "nothing reaches below SINK (%d of %d)" % [low, total])
	check(wide == 0 and tall == 0, "every prop within its stated radius and height (%d wide, %d tall)" % [wide, tall])
	check(unsteady == 0, "the same arguments build the same prop (%d differ)" % unsteady)
	check(unspread == 0, "every prop that moves runs on its own clock by where it stands (%d not)" % unspread)
	check(alike == 0, "a prop's variants differ (%d pairs alike)" % alike)
	check(unseeded == 0, "two planets' seeds build different props (%d alike)" % unseeded)
	var small := SceneryModels.build("boulder_pile", 1, SceneryModels.colours_of(1), 1)
	var big := SceneryModels.build("boulder_pile", 1, SceneryModels.colours_of(1), 1, 1.5)
	check(absf(big.height - small.height * 1.5) < 0.001 and absf(big.radius - small.radius * 1.5) < 0.001
		and big.triangles == small.triangles, "a scale scales the prop (h %.3f -> %.3f)" % [small.height, big.height])
	check(SceneryModels.KINDS == PlanetModels.Builders.BODY_NAMES, "the kinds are the planets' bodies")


func _check_colours(seeds: Dictionary) -> void:
	var same := 0
	for kind: String in SceneryModels.KINDS:
		var kind_seeds: Array = seeds[kind]
		var a := SceneryModels.colours_of(kind_seeds[0])
		var b := SceneryModels.colours_of(kind_seeds[1])
		if a.life.is_equal_approx(b.life) and a.accent.is_equal_approx(b.accent):
			same += 1
		say("%s colours, seeds %d and %d: life %s / %s, accent %s / %s, glow %s / %s" % [kind, kind_seeds[0],
			kind_seeds[1], a.life.to_html(false), b.life.to_html(false), a.accent.to_html(false), b.accent.to_html(false),
			a.glows[0].to_html(false), b.glows[0].to_html(false)])
	check(same == 0, "two planets of a kind give different colours (%d kinds alike)" % same)


## Whether any vertex of the prop's body carries `flag`.
static func _flagged(prop: SceneryModels.Prop, flag: int) -> bool:
	for uv2: Vector2 in prop.body[Mesh.ARRAY_TEX_UV2] as PackedVector2Array:
		if roundi(uv2.y) & flag:
			return true
	return false


## Whether every vertex of the prop's body and outline carries `flag`.
static func _all_flagged(prop: SceneryModels.Prop, flag: int) -> bool:
	for arrays: Array in [prop.body, prop.outline]:
		for uv2: Vector2 in arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array:
			if not (roundi(uv2.y) & flag):
				return false
	return true


## A prop's node: its body and its outline.
static func _node(prop: SceneryModels.Prop) -> Node3D:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = prop.body_mesh()
	root.add_child(body)
	var outline := prop.outline_mesh()
	if outline != null:
		var ink := MeshInstance3D.new()
		ink.mesh = outline
		ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ink)
	return root


## A flat patch of ground `size` across (right, away) at `centre`, in `palette`'s terrain.
static func _ground(centre: Vector3, size: Vector2, palette: GroundPalette, right: Vector3) -> Node3D:
	var m := LowPolyMesh.new()
	var yaw := rad_to_deg(atan2(-right.z, right.x))
	m.box(Vector3(size.x, 0.1, size.y), Vector3(0, -0.1, 0), Surf.make(MaterialKit.Layer.FLAT, palette.terrain), Vector3(0, yaw, 0))
	var node := MeshInstance3D.new()
	node.mesh = m.to_mesh()
	node.position = centre
	return node


## One planet's block at `origin` (its front left corner): its ground, a row per prop and a column per
## variant, the planet inset behind it, and a building and units beside it. Returns its middle.
func _block(kind: String, seed: int, origin: Vector3, variants: int = SceneryModels.VARIANTS) -> Vector3:
	var props := SceneryModels.props_of(kind)
	var palette := GroundPalette.of_planet(seed)
	var colours := SceneryModels.colours_from(palette)
	var width := COLUMN * variants
	var depth := ROW * props.size()
	var middle := origin + _right * COLUMN * (variants - 1) * 0.5 + _away * (depth * 0.5 - ROW * 0.5)
	_root.add_child(_ground(middle - _right * 1.5, Vector2(width + 4.0, depth + 1.0), palette, _right))
	for row: int in props.size():
		for variant: int in variants:
			var prop := SceneryModels.build(props[props.size() - 1 - row], variant, colours, seed)
			var node := _node(prop)
			node.position = origin + _right * COLUMN * variant + _away * ROW * row
			_root.add_child(node)
	var planet := PlanetModels.target(seed, 1.0, "even", "outpost", false)
	planet.position = middle + _right * (width * 0.5 + 0.5) + _away * (depth * 0.5 + 1.0) + Vector3.UP * 4.0
	planet.scale = Vector3.ONE * 1.8
	_root.add_child(planet)
	if kind in ["rock", "shattered"]:
		# A fallen building's heaps beside the stones, so scenery and wreck can be told apart.
		for k: int in 2:
			var heap := BuildingModels.create_rubble(2 + k, ["defense", "metal"][k], k)
			heap.position = origin + _right * (COLUMN * SceneryModels.VARIANTS - 0.6) + _away * ROW * (1 - k)
			_root.add_child(heap)
	var academy := BuildingModels.create("cadet_academy", 1, 3, Parts.Tier.BASE)
	academy.position = origin - _right * 3.4 + _away * ROW * 1.0
	_root.add_child(academy)
	var units: Array[String] = ["ranger", "hover_tank", "siege_walker"]
	for k: int in units.size():
		var unit := UnitModels.create(units[k], 0)
		unit.position = origin - _right * (4.6 - 1.4 * k) + _away * (ROW * 1.0 + 2.8)
		_root.add_child(unit)
	return middle


func _clear() -> void:
	for child: Node in _root.get_children():
		_root.remove_child(child)
		child.queue_free()


func _sheet(main: MainScript, kind: String, seeds: Array[int]) -> void:
	_clear()
	var middles: Array[Vector3] = []
	var block := COLUMN * SceneryModels.VARIANTS + 4.0 + GAP
	for k: int in seeds.size():
		middles.append(_block(kind, seeds[k], _right * (block * (k - 0.5) - COLUMN) - _away * ROW * 1.5))
		say("%s sheet: planet %d (seed %d)" % [kind, k, seeds[k]])
	if not DisplayServer.get_name() == "headless":
		await frame_settled(main, BATTLE_SIZE, (middles[0] + middles[1]) * 0.5 + Vector3.UP * 1.5, 0.1, SETTLE_FRAMES)
		await screenshot("kind-%s" % kind)
		for k: int in middles.size():
			await frame_settled(main, CLOSE_SIZE, middles[k] - _right * 1.0 + Vector3.UP * 2.0, 0.1, SETTLE_FRAMES)
			await screenshot("kind-%s-%d" % [kind, k])


func _overview(main: MainScript, seeds: Dictionary) -> void:
	_clear()
	var centre := Vector3.ZERO
	for k: int in SceneryModels.KINDS.size():
		var kind := SceneryModels.KINDS[k]
		var origin := _right * ((k % 5) - 2.0) * 10.5 - _away * (k / 5) * 30.0
		centre += origin
		var kind_seeds: Array = seeds[kind]
		_block(kind, kind_seeds[0], origin, 1)
	if not DisplayServer.get_name() == "headless":
		await frame_settled(main, OVERVIEW_SIZE, centre / SceneryModels.KINDS.size() + _away * 6.0, 0.1, SETTLE_FRAMES)
		await screenshot("overview")


## BATCH instances of a floating prop in one MultiMesh, BATCH_APART apart, the clock running: their
## cells' spread buckets differ, so each bobs and pulses on its own clock; a strip shows them out of
## step.
func _batch(main: MainScript, seeds: Dictionary) -> void:
	_clear()
	var seed: int = (seeds["giant"] as Array)[0]
	var prop := SceneryModels.build("tethered_shard", 0, SceneryModels.colours_of(seed), seed)
	var buckets := {}
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.mesh = prop.body_mesh()
	multi.instance_count = BATCH
	var ink := MultiMesh.new()
	ink.transform_format = MultiMesh.TRANSFORM_3D
	ink.mesh = prop.outline_mesh()
	ink.instance_count = BATCH
	for k: int in BATCH:
		var at := _right * (k - (BATCH - 1) * 0.5) * BATCH_APART + Vector3(0.3, 0, 0.3)
		buckets[Motion.spread_bucket(at)] = true
		var xf := Transform3D(Basis.IDENTITY, at)
		multi.set_instance_transform(k, xf)
		ink.set_instance_transform(k, xf)
	for mesh: MultiMesh in [multi, ink]:
		var node := MultiMeshInstance3D.new()
		node.multimesh = mesh
		if mesh == ink:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_root.add_child(node)
	check(buckets.size() == BATCH, "a batch of %d floating props stands on %d spread buckets" % [BATCH, buckets.size()])
	if not DisplayServer.get_name() == "headless":
		await frame_settled(main, 14.0, Vector3.UP * 2.5, 0.1, SETTLE_FRAMES)
		await strip("batch-bob", STRIP_FRAMES, STRIP_MS)
