extends HarnessScenario
## The planets' budget and reach, swept (docs/reference/art-style.md, **Planets**): headless, no
## shots, run with `--timeout 900` (several minutes). PlanetModels' data for SEEDS target seeds (about
## a sixth of them each archetype) at every band, cleared and not, at the smallest and largest radius
## the screen draws (RADII) in the chosen look, and at the hard band in the study's other two looks;
## the home planet at all ten levels in all three looks. For each set it logs the most triangles
## (opaque, colony and hologram surfaces) and the seed that gave them, and the largest reach as a share
## of its cap, and checks: every target within TARGET_BUDGET, every home planet within HOME_BUDGET;
## every reach within PlanetModels.TARGET_REACH times the radius (HOME_REACH for the home planet),
## also at the ends of TARGET_RADII; and on every SAMPLE-th seed, and on every home planet, that no
## vertex of any surface (the outline's included) lies beyond the reach once posed at its motion's
## extreme (every motion a spin about the centre, which keeps a vertex's distance; a bobbing part
## risen PlanetModels.BOB_HEIGHT), and that the culling box (PlanetModels.bounds_of) holds the reach.

const SEEDS := 2000
const SAMPLE := 20
const RADII: Array[float] = [0.55, 0.95]
const BANDS: Array[String] = ["easy", "even", "hard"]
const TARGET_BUDGET := 1800
const HOME_BUDGET := 3000
const LOOT := {"crystal": 700, "metal": 200, "antimatter": 30}


func run(main: MainScript) -> void:
	PlanetModels.setup(main.catalog)
	var looks: Array = PlanetModels.Look.values()
	for look: int in looks:
		var most := 0
		var at := 0
		var share := 0.0
		for cc: int in range(1, 11):
			var data := PlanetModels.home_data(cc, look as PlanetModels.Look)
			var triangles := _triangles(data)
			if triangles > most:
				most = triangles
				at = cc
			share = maxf(share, data.reach / PlanetModels.HOME_REACH)
			_check_vertices(data, "home %d %s" % [cc, _look(look)])
			check(data.reach <= PlanetModels.HOME_REACH + 0.0001, "home %d %s: reach %.3f (cap %.3f)" % [cc, _look(look),
				data.reach, PlanetModels.HOME_REACH])
		say("home, %s: most %d triangles at level %d, reach at most %.3f of its cap" % [_look(look), most, at, share])
		check(most <= HOME_BUDGET, "home, %s: %d triangles (budget %d)" % [_look(look), most, HOME_BUDGET])
	for look: int in looks:
		var bands: Array[String] = BANDS if look == PlanetModels.LOOK else (["hard"] as Array[String])
		for band: String in bands:
			for cleared: bool in [false, true]:
				for radius: float in RADII:
					_sweep(look as PlanetModels.Look, band, cleared, radius, SEEDS if look == PlanetModels.LOOK else SEEDS / 4)
	# The radius's ends: the reach's cap holds there too.
	for radius: float in [PlanetModels.TARGET_RADII.x, PlanetModels.TARGET_RADII.y]:
		_sweep(PlanetModels.LOOK, "hard", true, radius, 200)


## Every seed from 1 to `count` at `band`, `cleared`, `radius` in `look`: the most triangles, by
## archetype, the largest reach's share of its cap, the checks.
func _sweep(look: PlanetModels.Look, band: String, cleared: bool, radius: float, count: int) -> void:
	var most: Array[int] = []
	var at: Array[int] = []
	for k: int in PlanetModels.Builders.Archetype.size():
		most.append(0)
		at.append(0)
	var share := 0.0
	var share_at := 0
	var over := 0
	var cap := PlanetModels.TARGET_REACH * radius
	for seed: int in range(1, count + 1):
		var data := PlanetModels.target_data(seed, radius, LOOT, band, "outpost", cleared, look)
		var triangles := _triangles(data)
		var archetype: int = PlanetModels.Builders.archetype_of(seed)
		if triangles > most[archetype]:
			most[archetype] = triangles
			at[archetype] = seed
		if triangles > TARGET_BUDGET:
			over += 1
		if data.reach / cap > share:
			share = data.reach / cap
			share_at = seed
		if seed % SAMPLE == 0:
			_check_vertices(data, "seed %d %s %s r %.2f" % [seed, band, "cleared" if cleared else "live", radius])
	var parts := PackedStringArray()
	for k: int in most.size():
		parts.append("%s %d (seed %d)" % [PlanetModels.Builders.ARCHETYPE_NAMES[k], most[k], at[k]])
	var what := "targets, %s, %s, %s, radius %.2f, %d seeds" % [_look(look), band, "cleared" if cleared else "live",
		radius, count]
	say("%s: most triangles %s; reach at most %.3f of its cap (seed %d)" % [what, ", ".join(parts), share, share_at])
	check(over == 0, "%s: %d over %d triangles" % [what, over, TARGET_BUDGET])
	check(share <= 1.0001, "%s: reach within %.2f times the radius (at most %.3f of it, seed %d)" % [what,
		PlanetModels.TARGET_REACH, share, share_at])


## No vertex of `data` beyond its reach, posed at its motion's extreme; its box holding the reach.
func _check_vertices(data: PlanetModels.PlanetData, what: String) -> void:
	var beyond := 0
	var off_centre := 0
	for arrays: Array in [data.opaque, data.colony, data.holo, data.outline]:
		if arrays.is_empty():
			continue
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var flags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
		var c0 := PackedFloat32Array()
		var c3 := PackedFloat32Array()
		if typeof(arrays[Mesh.ARRAY_CUSTOM0]) != TYPE_NIL:
			c0 = arrays[Mesh.ARRAY_CUSTOM0]
			c3 = arrays[Mesh.ARRAY_CUSTOM3]
		for i: int in vertices.size():
			var flag := int(flags[i].y)
			var rise := PlanetModels.BOB_HEIGHT if flag & Surf.BOB else 0.0
			if vertices[i].length() + rise > data.reach + 0.0001:
				beyond += 1
			if flag & Surf.MOVE:
				var motion := Motion.from_channels(Vector4(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2], c0[i * 4 + 3]),
					Vector4(c3[i * 4], c3[i * 4 + 1], c3[i * 4 + 2], c3[i * 4 + 3]))
				var pivot := Vector3(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2])
				if motion.kind != Motion.Kind.SPIN or pivot.length() > 0.0001:
					off_centre += 1
	var box := PlanetModels.bounds_of(data.reach)
	var held := box.has_point(Vector3.ONE * data.reach * 0.577) and box.has_point(-Vector3.ONE * data.reach * 0.577) \
		and box.position.x <= -data.reach and box.end.x >= data.reach
	if beyond > 0 or off_centre > 0 or not held:
		check(false, "%s: %d vertices beyond the reach %.3f, %d moving off the centre, box holds it: %s" % [what, beyond,
			data.reach, off_centre, held])


func _triangles(data: PlanetModels.PlanetData) -> int:
	var total := 0
	for arrays: Array in [data.opaque, data.colony, data.holo]:
		if not arrays.is_empty():
			total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


func _look(look: int) -> String:
	return str(PlanetModels.Look.keys()[look]).to_lower()
