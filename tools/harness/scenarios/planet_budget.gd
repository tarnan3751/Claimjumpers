extends HarnessScenario
## The planets' budget and reach, swept (docs/reference/art-style.md, **Planets**): headless, no
## shots, run with `--timeout 900` (several minutes). PlanetModels' data for SEEDS target seeds (about
## a tenth of them each body) at every band, cleared and not, each at its own radius
## (PlanetModels.target_radius) in the chosen look, and at the hard band in the study's other two
## looks; the home planet at all ten levels in all three looks. For each set it logs the most
## triangles by body (opaque, colony and hologram surfaces) and the seed that gave them, the most
## draws, and how close the reach came to target_reach() and to MAX_TARGET_REACH times the radius,
## and checks: every target within TARGET_BUDGET and DRAW_BUDGET, every home planet within
## HOME_BUDGET; every target's reach (the node's REACH_META) within PlanetModels.target_reach() for
## the same seed and radius, and target_reach() within MAX_TARGET_REACH times the radius (HOME_REACH
## for the home planet), also at the ends of TARGET_RADII; and on every SAMPLE-th seed, and on every
## home planet, that no vertex of any surface (the outline's included) lies beyond the reach once
## posed at its motion's extreme (every motion a spin about the centre, which keeps a vertex's
## distance; a bobbing part risen PlanetModels.BOB_HEIGHT), and that the culling box
## (PlanetModels.bounds_of) holds the reach. Each check counts its failures over the whole set, so a
## single seed over budget fails it.

const SEEDS := 5000
const SAMPLE := 25
const BANDS: Array[String] = ["easy", "even", "hard"]
const TARGET_BUDGET := 2200
const HOME_BUDGET := 3000
const DRAW_BUDGET := 4
const B := PlanetModels.Builders


func run(_main: MainScript) -> void:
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
	var started := Time.get_ticks_usec()
	var overall := 0
	for look: int in looks:
		var bands: Array[String] = BANDS if look == PlanetModels.LOOK else (["hard"] as Array[String])
		for band: String in bands:
			for cleared: bool in [false, true]:
				overall = maxi(overall, _sweep(look as PlanetModels.Look, band, cleared, -1.0,
					SEEDS if look == PlanetModels.LOOK else SEEDS / 5))
	say("targets: the most triangles of any, %d (budget %d); %.1f s for the sweeps" % [overall, TARGET_BUDGET,
		(Time.get_ticks_usec() - started) / 1000000.0])
	# The radius's ends: the reach's cap holds there too.
	for radius: float in [PlanetModels.TARGET_RADII.x, PlanetModels.TARGET_RADII.y]:
		_sweep(PlanetModels.LOOK, "hard", true, radius, 400)
	_check_tops()


## Every body's own features (its shell and what stands on it, built as build_target builds them but
## without the colony, the orbiters and the clouds, so with all the room) within its BODY_TOP over
## SEEDS seeds at radius 1: a ring, a belt, the moons and the clouds start outside it, so none cuts
## through them.
func _check_tops() -> void:
	var tops: Array[float] = []
	tops.resize(B.Body.size())
	tops.fill(0.0)
	var over := 0
	for seed: int in range(1, SEEDS + 1):
		var rng := B._stream(seed)
		var plan := B._plan(rng)
		var built := B.Built.new()
		built.colony = LowPolyMesh.new()
		var palette: Array[Surf] = []
		for colour: Color in plan.colours:
			palette.append(Surf.make(MaterialKit.Layer.FLAT, colour))
		B._body(built, rng, 1.0, plan, palette, PlanetModels.style())
		var far := 0.0
		for vertex: Vector3 in built.world.to_arrays()[Mesh.ARRAY_VERTEX] as PackedVector3Array:
			far = maxf(far, vertex.length())
		tops[plan.body] = maxf(tops[plan.body], far)
		if far > B.BODY_TOP[plan.body] + 0.0001:
			over += 1
	var parts := PackedStringArray()
	for k: int in tops.size():
		parts.append("%s %.3f (top %.3f)" % [B.BODY_NAMES[k], tops[k], B.BODY_TOP[k]])
	say("bodies' features, %d seeds, farthest: %s" % [SEEDS, ", ".join(parts)])
	check(over == 0, "every body's features within its BODY_TOP: %d of %d past it" % [over, SEEDS])


## Every seed from 1 to `count` at `band`, `cleared`, in `look`, at `radius` (or, negative, each
## seed's own): the most triangles and draws by body, how close the reach came to its caps, the
## checks. Returns the most triangles.
func _sweep(look: PlanetModels.Look, band: String, cleared: bool, radius: float, count: int) -> int:
	var most: Array[int] = []
	var at: Array[int] = []
	for k: int in B.Body.size():
		most.append(0)
		at.append(0)
	var draws := 0
	var tight := 0.0
	var tight_at := 0
	var widest := 0.0
	var widest_at := 0
	var over := 0
	var over_draws := 0
	var past_reach := 0
	var past_cap := 0
	for seed: int in range(1, count + 1):
		var r := radius if radius > 0.0 else PlanetModels.target_radius(seed)
		var data := PlanetModels.target_data(seed, r, band, "outpost", cleared, look)
		var triangles := _triangles(data)
		var body := B.plan(seed).body
		if triangles > most[body]:
			most[body] = triangles
			at[body] = seed
		if triangles > TARGET_BUDGET:
			over += 1
		var planet_draws := _draws(data)
		draws = maxi(draws, planet_draws)
		if planet_draws > DRAW_BUDGET:
			over_draws += 1
		var clamped := clampf(r, PlanetModels.TARGET_RADII.x, PlanetModels.TARGET_RADII.y)
		var reach := PlanetModels.target_reach(seed, r)
		if data.reach > reach + 0.0001:
			past_reach += 1
		if reach > PlanetModels.MAX_TARGET_REACH * clamped + 0.0001:
			past_cap += 1
		if data.reach / reach > tight:
			tight = data.reach / reach
			tight_at = seed
		if reach / clamped > widest:
			widest = reach / clamped
			widest_at = seed
		if seed % SAMPLE == 0:
			_check_vertices(data, "seed %d %s %s r %.2f" % [seed, band, "cleared" if cleared else "live", r])
	var parts := PackedStringArray()
	var top := 0
	for k: int in most.size():
		parts.append("%s %d (seed %d)" % [B.BODY_NAMES[k], most[k], at[k]])
		top = maxi(top, most[k])
	var what := "targets, %s, %s, %s, %s, %d seeds" % [_look(look), band, "cleared" if cleared else "live",
		"radius %.2f" % radius if radius > 0.0 else "own radii", count]
	say("%s: most triangles %d: %s; most draws %d; the reach at most %.4f of target_reach() (seed %d), target_reach() at most %.3f times the radius (seed %d)"
		% [what, top, ", ".join(parts), draws, tight, tight_at, widest, widest_at])
	check(over == 0, "%s: %d of %d over %d triangles" % [what, over, count, TARGET_BUDGET])
	check(over_draws == 0, "%s: %d of %d over %d draws" % [what, over_draws, count, DRAW_BUDGET])
	check(past_reach == 0, "%s: %d of %d reach past target_reach()" % [what, past_reach, count])
	check(past_cap == 0, "%s: %d of %d target_reach() past %.1f times the radius" % [what, past_cap, count,
		PlanetModels.MAX_TARGET_REACH])
	return top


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


## The draws of a planet: a surface for each of its body's arrays that has any, and its outline.
func _draws(data: PlanetModels.PlanetData) -> int:
	var total := 0
	for arrays: Array in [data.opaque, data.colony, data.holo, data.outline]:
		if not arrays.is_empty() and not (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
			total += 1
	return total


func _look(look: int) -> String:
	return str(PlanetModels.Look.keys()[look]).to_lower()
