extends HarnessScenario
## The planets' look study (docs/reference/art-style.md, **Planets**): PlanetModels' home planet,
## target planets and backdrop, away from the base (its views and the HUD hidden), under a camera of
## the scenario's own looking down PITCH degrees from +Z and the base's key light turned along
## PlanetModels.SUN, after PlanetModels.warm on the camera (the two frames after it logged against
## two before). It logs each planet's body triangles and draws and checks them against the budgets
## (HOME_BUDGET, TARGET_BUDGET, DRAW_BUDGET, the backdrop's BACKDROP_DRAWS) and its reach against its
## cap (PlanetModels.target_reach for a target), checks that a seed builds the same planet twice,
## logs the time the composed system's seven planets and backdrop take to build (their arrays on one
## thread, the main thread's meshes and nodes, the arrays on the WorkerThreadPool) and checks the
## main thread's share against BUILD_BUDGET_MS, and checks that every planet a shot frames is on the
## screen. Its variety check (_check_variety) reads the plans of VARIETY_SEEDS seeds: each body and
## modifier at about its share, every body with every ring and moon count (but one), the base hues over the
## wheel but the home planet's violet, every colour fair (out of the violet, never grey or grim), the
## radii, the moons' orbits, and how often two of a run of RUN consecutive seeds come out alike
## against chance. The clock is held (CLOCK), so two runs draw the same, but for the moon strip.
## Rendered, the screenshots:
## - "home-ladder": the home planet at Command Center 1 to 10, two rows of five, 1 top left.
## - "home-<cc>": each level alone, close.
## - "contact-<n>": seeds 1 to CONTACT_SEEDS, twelve a sheet in four columns and three rows, row by
##   row, each at its own size (logged with its body, family, rings and moons), about 70 px across.
## - "body-<name>": each body's first BODY_SHOWN seeds at their own sizes.
## - "modifiers": a planet with one ring band, two, a debris belt, one moon, two, clouds, polar caps
##   and the steepest tilt, in that order.
## - "cleared": a hard, an even and an easy target, live in the back row, cleared in the front.
## - "real-targets": a real sector's six targets at each of REAL_CCS, a row each.
## - "system-ortho", "system-persp": the home planet and six targets placed by RaidTargets.place_all
##   over the backdrop, orthographic and perspective (FOV degrees), framed on the home planet and the
##   easy targets (the others run off).
## - "system-far": the same, zoomed out until a target of radius 0.8 is about FAR_PX across, all
##   seven on the screen.
## - "look-<look>", "look-<look>-close": the composed system in each PlanetModels.Look (INKED, the
##   chosen look; HEAVY; SMOOTH), framed as "system-ortho", and its home planet with two targets
##   side by side, close.
## - "moon-orbit": a strip of eight frames 2.5 s apart of a target with two moons, the clock running.

const B := PlanetModels.Builders
## How far the camera looks down from the horizontal, and the perspective camera's vertical field.
const PITCH := 60.0
const FOV := 30.0
const CLOCK := 7.3
## Budgets (docs/reference/art-style.md, **Planets**): body triangles, and draws a planet (its body's
## surfaces and its outline), the backdrop's.
const HOME_BUDGET := 3000
const TARGET_BUDGET := 2200
const DRAW_BUDGET := 4
const BACKDROP_DRAWS := 2
const BUILD_BUDGET_MS := 20.0
## The composed system: its targets' bodies (the first seed of each), bands and cleared flags,
## placed as the screen places them on SYSTEM_SEED.
const SYSTEM_BODIES: Array[int] = [B.Body.OCEAN, B.Body.ROCK, B.Body.GIANT, B.Body.CRYSTAL, B.Body.MOLTEN,
	B.Body.FUNGAL]
const SYSTEM_BANDS: Array[String] = ["easy", "easy", "even", "even", "hard", "hard"]
const SYSTEM_CLEARED: Array[bool] = [false, true, false, false, false, false]
const SYSTEM_SEED := 20261222
const HOME_CC := 7
const BACKDROP_SEED := 4242
const BACKDROP_EXTENT := 30.0
## The real targets' shot: the shipped catalog's sectors at these Command Center levels.
const REAL_CCS: Array[int] = [3, 6, 10]
## The far shot: a target of radius 0.8 this many pixels across.
const FAR_PX := 60.0
const SETTLE_FRAMES := 6
## The contact sheets: how many seeds, in sheets of COLUMNS by ROWS, the cells this far apart along x
## and z; each body's sheet; the moon strip's frames and their gap.
const CONTACT_SEEDS := 48
const COLUMNS := 4
const ROWS := 3
const CELL := Vector2(6.0, 5.6)
const BODY_SHOWN := 6
const STRIP_FRAMES := 8
const STRIP_MS := 2500
## The seeds of each body whose moving parts the period check reads.
const PERIOD_SEEDS := 8
## The variety check: how many plans it reads, how far a share may stray from its odds, the run of
## consecutive seeds compared pair by pair, and how near two radii count as alike.
const VARIETY_SEEDS := 2000
const SHARE_SLACK := 0.03
const RUN := 200
const RADIUS_ALIKE := 0.05
## The one combination of body, ring and moons the plans never make: a shattered world's chunks
## leave a ring no room for two moons outside it, so its pair keeps one (Builders.MOON_SHRUNK).
const CROWDED := "shattered:1:2"
## The scenario's own metas on a target it builds: its radius and seed, for the reach's cap.
const RADIUS_META := "gallery_radius"
const SEED_META := "gallery_seed"
## The home planet's violet: hues (0 to 1) no nebula plate may take, at any saturation over
## PURPLE_SATURATION; and how bright a plate may be (HSV value).
const PURPLE_HUES := Vector2(0.64, 0.80)
const PURPLE_SATURATION := 0.15
const PLATE_VALUE := 0.45

var _camera: Camera3D
var _root: Node3D
var _shown: Array[Node3D] = []


func run(main: MainScript) -> void:
	main.base_view.visible = false
	main.hud.visible = false
	for child: Node in main.get_children():
		if child is DirectionalLight3D:
			var sun := child as DirectionalLight3D
			sun.basis = Basis.looking_at(PlanetModels.SUN, Vector3.UP)
	_camera = Camera3D.new()
	main.add_child(_camera)
	_camera.make_current()
	# The backdrop's shader, the one new shader, compiled by warm() before anything else draws it.
	await frames(4)
	var before := Time.get_ticks_usec()
	await frames(2)
	var idle := (Time.get_ticks_usec() - before) / 1000.0
	PlanetModels.warm(_camera)
	before = Time.get_ticks_usec()
	await frames(2)
	say("warm(): two frames %.1f ms against %.1f ms without it" % [(Time.get_ticks_usec() - before) / 1000.0, idle])
	_root = Node3D.new()
	main.add_child(_root)
	fix_clock(CLOCK)
	var backdrop := PlanetModels.backdrop(BACKDROP_SEED, BACKDROP_EXTENT)
	_root.add_child(backdrop)
	_check_backdrop(backdrop)
	_check_constants()
	_check_periods()
	_check_variety()
	_check_repeats()
	await _ladder(main)
	await _contact(main)
	await _bodies(main)
	await _modifiers(main)
	await _cleared(main)
	await _real_targets(main)
	await _system(main)
	await _looks(main)
	await _moon_strip(main)


## The first `count` seeds from 1 up whose plan `wanted` accepts.
func _seeds_where(wanted: Callable, count: int = 1) -> Array[int]:
	var found: Array[int] = []
	var seed := 1
	while found.size() < count and seed < 100000:
		if wanted.call(B.plan(seed)):
			found.append(seed)
		seed += 1
	return found


func _first_of(body: int, count: int = 1) -> Array[int]:
	return _seeds_where(func(plan: B.Plan) -> bool: return plan.body == body, count)


## A target at its own radius, measured against the budgets and its reach's cap.
func _target(seed: int, band: String, cleared: bool, what: String,
		look: PlanetModels.Look = PlanetModels.LOOK) -> Node3D:
	var radius := PlanetModels.target_radius(seed)
	var planet := PlanetModels.target(seed, radius, band, "outpost", cleared, look)
	planet.set_meta(RADIUS_META, radius)
	planet.set_meta(SEED_META, seed)
	_measure(planet, what, TARGET_BUDGET)
	return planet


## One line on what a seed's plan is.
func _describe(seed: int) -> String:
	var plan := B.plan(seed)
	return "seed %d %s %s r %.2f, %d ring bands%s, %d moons%s%s, tilt %.0f, base hue %.2f" % [seed,
		B.BODY_NAMES[plan.body], B.FAMILY_NAMES[plan.family], plan.size, plan.rings.size(),
		", a belt" if plan.belt != Vector2.ZERO else "", plan.moons.size(),
		", %d clouds" % plan.clouds if plan.clouds > 0 else "", ", caps" if plan.caps else "",
		rad_to_deg(plan.tilt.get_rotation_quaternion().get_angle()), plan.colours[0].h]


func _ladder(main: MainScript) -> void:
	var group: Array[Node3D] = []
	var first := Time.get_ticks_usec()
	PlanetModels.home(1).free()
	say("first planet built in %.1f ms (the kit's texture loaded with it)" % [(Time.get_ticks_usec() - first) / 1000.0])
	for cc: int in range(1, 11):
		var planet := PlanetModels.home(cc)
		_measure(planet, "home %d" % cc, HOME_BUDGET)
		planet.position = Vector3(((cc - 1) % 5 - 2) * 4.4, 0, -2.4 + 4.8 * ((cc - 1) / 5))
		group.append(planet)
	await _shot(main, group, false, Vector3.ZERO, 12.5, "home-ladder")
	for cc: int in range(1, 11):
		var alone: Array[Node3D] = [group[cc - 1]]
		await _shot(main, alone, false, group[cc - 1].position, 5.4, "home-%d" % cc)


## The kit's constants that others mirror: the home planet's radius and reach against RaidTargets'
## (which spaces the planets by them), the target sizes against the bodies', and BOB_HEIGHT against
## the shader's (effects.gdshaderinc), which moves a bobbing part by it.
func _check_constants() -> void:
	check(is_equal_approx(PlanetModels.HOME_RADIUS, RaidTargets.HOME_RADIUS)
		and is_equal_approx(PlanetModels.HOME_REACH, RaidTargets.HOME_REACH),
		"PlanetModels' home radius and reach (%.2f, %.2f) are RaidTargets' (%.2f, %.2f)" % [
		PlanetModels.HOME_RADIUS, PlanetModels.HOME_REACH, RaidTargets.HOME_RADIUS, RaidTargets.HOME_REACH])
	var sizes := Vector2(INF, 0.0)
	for range_of: Vector2 in B.BODY_SIZES:
		sizes = Vector2(minf(sizes.x, range_of.x), maxf(sizes.y, range_of.y))
	check(sizes.is_equal_approx(PlanetModels.TARGET_SIZES) and PlanetModels.TARGET_RADII.x <= sizes.x
		and PlanetModels.TARGET_RADII.y >= sizes.y, "the bodies' sizes %s are TARGET_SIZES %s, inside TARGET_RADII %s"
		% [sizes, PlanetModels.TARGET_SIZES, PlanetModels.TARGET_RADII])
	var shader := FileAccess.get_file_as_string("res://src/game/effects.gdshaderinc")
	var found := RegEx.create_from_string("const float BOB_HEIGHT = ([0-9.]+);").search(shader)
	check(found != null and is_equal_approx(found.get_string(1).to_float(), PlanetModels.BOB_HEIGHT),
		"PlanetModels.BOB_HEIGHT %.3f is the shader's (%s)" % [PlanetModels.BOB_HEIGHT,
		found.get_string(1) if found != null else "not found"])


## Every period a planet's part moves on divides the animation clock's hour (Motion.WRAP_SECONDS),
## so nothing jumps when the clock wraps: the shader's BOB_PERIOD, and every spin's read back from
## the motion channels of the home planet at every level and of PERIOD_SEEDS seeds of each body,
## live and cleared (a planet's turn, rings, belts, moons, chunks, clouds, satellites).
func _check_periods() -> void:
	var periods: Dictionary[float, String] = {}
	var shader := FileAccess.get_file_as_string("res://src/game/effects.gdshaderinc")
	var bob := RegEx.create_from_string("const float BOB_PERIOD = ([0-9.]+);").search(shader)
	periods[bob.get_string(1).to_float() if bob != null else 0.0] = "the shader's BOB_PERIOD"
	var datas: Array[PlanetModels.PlanetData] = []
	for cc: int in range(1, 11):
		datas.append(PlanetModels.home_data(cc))
	for body: int in B.Body.size():
		for seed: int in _first_of(body, PERIOD_SEEDS):
			for cleared: bool in [false, true]:
				datas.append(PlanetModels.target_data(seed, 0.8, "hard", "outpost", cleared))
	for data: PlanetModels.PlanetData in datas:
		for arrays: Array in [data.opaque, data.colony, data.holo]:
			if arrays.is_empty() or typeof(arrays[Mesh.ARRAY_CUSTOM0]) == TYPE_NIL:
				continue
			var flags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
			var c0: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM0]
			var c3: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM3]
			for i: int in flags.size():
				if int(flags[i].y) & Surf.MOVE == 0:
					continue
				var motion := Motion.from_channels(Vector4(c0[i * 4], c0[i * 4 + 1], c0[i * 4 + 2], c0[i * 4 + 3]),
					Vector4(c3[i * 4], c3[i * 4 + 1], c3[i * 4 + 2], c3[i * 4 + 3]))
				if motion.kind == Motion.Kind.SPIN and motion.rate > 0.0:
					periods[snappedf(TAU / motion.rate, 0.01)] = data.name
	var wrong := PackedStringArray()
	for period: float in periods:
		var laps := Motion.WRAP_SECONDS / period if period > 0.0 else 0.0
		if period <= 0.0 or absf(laps - roundf(laps)) > 0.01:
			wrong.append("%.2f s (%s)" % [period, periods[period]])
	var seen: Array = periods.keys()
	seen.sort()
	say("periods the planets move on: %s s" % [seen])
	check(wrong.is_empty(), "every period a planet moves on divides the clock's hour (%d s): %s" % [Motion.WRAP_SECONDS,
		wrong])


## The variety of VARIETY_SEEDS plans (art-style.md, **Planets**): the shares of the bodies and of
## each modifier against their odds (within SHARE_SLACK; the clouds and caps of the bodies that may
## have them within twice it), every body with every ring count (none, a ring) and moon count (but
## CROWDED), the
## base colours' hues in twelve bins (every bin with any hue outside HOME_HUES used, none holding
## more than a quarter), every colour fair, the radii and the moons' orbits; then, over RUN
## consecutive seeds, how many pairs share body, family, ring bands and moons with radii within
## RADIUS_ALIKE, against what chance gives for those shares.
func _check_variety() -> void:
	var bodies: Array[int] = []
	bodies.resize(B.Body.size())
	bodies.fill(0)
	var families: Array[int] = []
	families.resize(B.FAMILY_HUES.size())
	families.fill(0)
	var moons: Array[int] = [0, 0, 0]
	var bands: Array[int] = [0, 0, 0]
	var ringed := 0
	var belted := 0
	var clouded: Array[int] = [0, 0]
	var capped: Array[int] = [0, 0]
	var combos: Dictionary[String, int] = {}
	var hues: Array[int] = []
	hues.resize(12)
	hues.fill(0)
	var unfair := PackedStringArray()
	var smallest := INF
	var largest := 0.0
	var total := 0.0
	var steepest := 0.0
	var nearest_moon := INF
	var furthest := 0.0
	var moon_sizes := Vector2(INF, 0.0)
	var plans: Array[B.Plan] = []
	var darkest: Array[float] = []
	darkest.resize(B.Body.size())
	darkest.fill(INF)
	var darkest_at: Array[String] = []
	darkest_at.resize(B.Body.size())
	var cold_lava := 0
	for seed: int in range(1, VARIETY_SEEDS + 1):
		var plan := B.plan(seed)
		plans.append(plan)
		var lit := plan.colours[0].get_luminance()
		if lit < darkest[plan.body]:
			darkest[plan.body] = lit
			darkest_at[plan.body] = "%s (seed %d)" % [plan.colours[0].to_html(false), seed]
		if plan.body == B.Body.MOLTEN and plan.colours[3].get_luminance() < lit + B.LAVA_LEAD - 0.001:
			cold_lava += 1
		bodies[plan.body] += 1
		families[plan.family] += 1
		moons[plan.moons.size()] += 1
		bands[plan.rings.size()] += 1
		ringed += 1 if not plan.rings.is_empty() else 0
		belted += 1 if plan.belt != Vector2.ZERO else 0
		if B.CLOUDED.has(plan.body):
			clouded[0] += 1
			clouded[1] += 1 if plan.clouds > 0 else 0
		if B.CAPPED.has(plan.body):
			capped[0] += 1
			capped[1] += 1 if plan.caps else 0
		var key := "%s:%d:%d" % [B.BODY_NAMES[plan.body], mini(plan.rings.size(), 1), plan.moons.size()]
		combos[key] = combos.get(key, 0) + 1
		hues[mini(int(plan.colours[0].h * 12.0), 11)] += 1
		var colours: Array[Color] = []
		colours.append_array(plan.colours)
		colours.append_array(plan.ring_colours)
		colours.append_array(plan.moon_colours)
		for colour: Color in colours:
			if not _fair(colour) and unfair.size() < 8:
				unfair.append("seed %d %s" % [seed, colour.to_html(false)])
		smallest = minf(smallest, plan.size)
		largest = maxf(largest, plan.size)
		total += plan.size
		steepest = maxf(steepest, rad_to_deg(plan.tilt.get_rotation_quaternion().get_angle()))
		for moon: Vector4 in plan.moons:
			nearest_moon = minf(nearest_moon, moon.y)
			moon_sizes = Vector2(minf(moon_sizes.x, moon.x), maxf(moon_sizes.y, moon.x))
		furthest = maxf(furthest, plan.reach)
	var n := float(VARIETY_SEEDS)
	var shares := PackedStringArray()
	var off := PackedStringArray()
	for k: int in bodies.size():
		shares.append("%s %.3f" % [B.BODY_NAMES[k], bodies[k] / n])
		if absf(bodies[k] / n - 1.0 / bodies.size()) > SHARE_SLACK:
			off.append(B.BODY_NAMES[k])
	say("variety, %d seeds: bodies %s" % [VARIETY_SEEDS, ", ".join(shares)])
	say("variety: families %s; ring bands none/one/two %s; belts %d; moons none/one/two %s; clouds on %d of %d that may; caps on %d of %d"
		% [families, bands, belted, moons, clouded[1], clouded[0], capped[1], capped[0]])
	check(off.is_empty(), "every body at about a tenth (within %.2f): %s" % [SHARE_SLACK, off])
	var odds: Array[float] = [B.RING_CHANCE / 100.0, B.BELT_CHANCE / 100.0 * (1.0 - B.RING_CHANCE / 100.0),
		B.MOON_ODDS[0] / 100.0, B.MOON_ODDS[1] / 100.0, B.MOON_ODDS[2] / 100.0]
	var seen: Array[float] = [ringed / n, belted / n, moons[0] / n, moons[1] / n, moons[2] / n]
	var names: Array[String] = ["rings", "belts", "no moon", "one moon", "two moons"]
	for k: int in odds.size():
		check(absf(seen[k] - odds[k]) <= SHARE_SLACK, "%s on %.3f of the planets (odds %.3f)" % [names[k], seen[k], odds[k]])
	check(absf(float(clouded[1]) / clouded[0] - B.CLOUD_CHANCE / 100.0) <= 2.0 * SHARE_SLACK
		and absf(float(capped[1]) / capped[0] - B.CAP_CHANCE / 100.0) <= 2.0 * SHARE_SLACK,
		"clouds on %.3f of the bodies that may have them (odds %.2f), caps on %.3f (odds %.2f)" % [
		float(clouded[1]) / clouded[0], B.CLOUD_CHANCE / 100.0, float(capped[1]) / capped[0], B.CAP_CHANCE / 100.0])
	var missing := PackedStringArray()
	for body: String in B.BODY_NAMES:
		for ring: int in 2:
			for count: int in 3:
				var key := "%s:%d:%d" % [body, ring, count]
				if not combos.has(key) and key != CROWDED:
					missing.append(key)
	check(missing.is_empty() and not combos.has(CROWDED),
		"every body with and without a ring and with none, one and two moons but %s (%d of %d seen; missing %s)"
		% [CROWDED, combos.size(), B.BODY_NAMES.size() * 6, missing])
	var empty := PackedStringArray()
	var crowded := PackedStringArray()
	for bin: int in hues.size():
		var middle := (bin + 0.5) / 12.0
		var in_gap := middle > B.HOME_HUES.x and middle < B.HOME_HUES.y
		if hues[bin] == 0 and not in_gap:
			empty.append(str(bin))
		if hues[bin] > VARIETY_SEEDS / 4:
			crowded.append(str(bin))
	say("variety: the base colours' hues in twelve bins from red: %s (bins %d to %d lie mostly in the home planet's violet, %.2f to %.2f)"
		% [hues, int(B.HOME_HUES.x * 12.0), int(B.HOME_HUES.y * 12.0), B.HOME_HUES.x, B.HOME_HUES.y])
	check(empty.is_empty() and crowded.is_empty(), "the base hues cover the wheel outside the violet: empty bins %s, bins over a quarter %s"
		% [empty, crowded])
	check(unfair.is_empty(), "every colour of every plan out of the violet, never grey or grim: %s" % [unfair])
	var lits := PackedStringArray()
	var murky := 0
	for body: int in darkest.size():
		lits.append("%s %.3f %s" % [B.BODY_NAMES[body], darkest[body], darkest_at[body]])
		murky += 1 if darkest[body] < B.LIT_LEAST - 0.001 else 0
	say("variety: the darkest base colour (the lit band's dominant) by body, luminance: %s" % ", ".join(lits))
	check(murky == 0 and cold_lava == 0, "every body's base colour at least %.2f in luminance (%d bodies under), every molten world's lava %.2f brighter than its crust (%d not)"
		% [B.LIT_LEAST, murky, B.LAVA_LEAD, cold_lava])
	say("variety: radius %.3f to %.3f, mean %.3f; tilt at most %.1f degrees; moons %.3f to %.3f of the radius, the nearest orbit %.3f; reach at most %.3f of the radius"
		% [smallest, largest, total / n, steepest, moon_sizes.x, moon_sizes.y, nearest_moon, furthest])
	check(smallest >= PlanetModels.TARGET_SIZES.x - 0.0001 and largest <= PlanetModels.TARGET_SIZES.y + 0.0001
		and absf(total / n - 0.8) <= 0.05, "the radii within %s, their mean %.3f near 0.8" % [PlanetModels.TARGET_SIZES, total / n])
	check(steepest <= B.TILT_DEGREES + 0.01 and nearest_moon >= B.MOON_LEAST - 0.0001 and furthest <= B.MAX_TARGET_REACH,
		"tilts within %.0f degrees, moons from %.2f radii out, reaches within %.1f radii" % [B.TILT_DEGREES, B.MOON_LEAST,
		B.MAX_TARGET_REACH])
	# Alike pairs in a run, against chance: the shares of each part of the key over all the plans,
	# and the share of same-body pairs whose radii lie within RADIUS_ALIKE, over the run itself.
	var chance := 1.0
	for counts: Array in [bodies, families, bands, moons]:
		var same := 0.0
		for c: int in counts:
			same += (c / n) * (c / n)
		chance *= same
	var same_body := 0
	var near := 0
	var alike := 0
	for i: int in RUN:
		for j: int in i:
			var a := plans[i]
			var b := plans[j]
			if a.body != b.body:
				continue
			same_body += 1
			var close := absf(a.size - b.size) <= RADIUS_ALIKE * maxf(a.size, b.size)
			near += 1 if close else 0
			if close and a.family == b.family and a.rings.size() == b.rings.size() and a.moons.size() == b.moons.size():
				alike += 1
	var pairs := RUN * (RUN - 1) / 2
	var expected := pairs * chance * float(near) / maxi(same_body, 1)
	say("variety: %d of %d pairs of seeds 1 to %d alike (body, family, ring bands, moons, radius within %.0f%%), chance gives %.1f"
		% [alike, pairs, RUN, RADIUS_ALIKE * 100.0, expected])
	check(alike <= maxf(2.0 * expected, expected + 3.0 * sqrt(expected) + 1.0),
		"no more alike pairs than chance allows: %d against %.1f" % [alike, expected])


## A colour the planets may wear: out of the home planet's violet unless pale, never grey (VIVID
## unless BRIGHT), never grim (DEEPEST).
func _fair(colour: Color) -> bool:
	if colour.s > B.PALE + 0.001 and colour.h > B.HOME_HUES.x + 0.001 and colour.h < B.HOME_HUES.y - 0.001:
		return false
	return colour.v >= B.DEEPEST - 0.002 and (colour.s >= B.VIVID - 0.002 or colour.v >= B.BRIGHT - 0.002)


## The same arguments give the same planet: two builds of every body's first seed, cleared and live,
## the same in every array of every surface (vertices, normals, UVs, flags, colours, the motion
## channels), its reach and its tilt.
func _check_repeats() -> void:
	for body: int in B.Body.size():
		var seed: int = _first_of(body)[0]
		for cleared: bool in [false, true]:
			var first := PlanetModels.target_data(seed, 0.8, "hard", "outpost", cleared)
			var second := PlanetModels.target_data(seed, 0.8, "hard", "outpost", cleared)
			var same := first.reach == second.reach and first.tilt == second.tilt
			for pair: Array in [[first.opaque, second.opaque], [first.colony, second.colony], [first.holo, second.holo],
					[first.outline, second.outline]]:
				var a: Array = pair[0]
				var b: Array = pair[1]
				same = same and a.size() == b.size()
				for slot: int in mini(a.size(), b.size()):
					same = same and typeof(a[slot]) == typeof(b[slot]) and a[slot] == b[slot]
			check(same, "%s (seed %d)%s: the same seed builds the same planet twice, every array, the reach and the tilt"
				% [B.BODY_NAMES[body], seed, " cleared" if cleared else ""])
	var home_a := B.build_home(10, PlanetModels.style())
	var home_b := B.build_home(10, PlanetModels.style())
	check(home_a.world.to_arrays() == home_b.world.to_arrays()
		and home_a.world.to_outline_arrays() == home_b.world.to_outline_arrays(),
		"the home planet at level 10 builds the same twice, every array")


## `seeds` laid out row by row in `columns`, CELL apart, centred on the origin, each a live target of
## `band` at its own size; logged.
func _grid(seeds: Array[int], columns: int, what: String, band: String = "even") -> Array[Node3D]:
	var group: Array[Node3D] = []
	var rows := ceili(seeds.size() / float(columns))
	for k: int in seeds.size():
		var planet := _target(seeds[k], band, false, "%s %d" % [what, k + 1])
		planet.position = Vector3((k % columns - (columns - 1) * 0.5) * CELL.x, 0, (k / columns - (rows - 1) * 0.5) * CELL.y)
		group.append(planet)
		say("%s, %d (row %d, column %d): %s" % [what, k + 1, k / columns + 1, k % columns + 1, _describe(seeds[k])])
	return group


## The height of a 16:9 orthographic frame holding `columns` by `rows` cells of CELL, with room.
func _grid_size(columns: int, rows: int) -> float:
	return maxf(rows * CELL.y * sin(deg_to_rad(PITCH)) + 1.6, (columns * CELL.x + 1.0) * 9.0 / 16.0)


## Seeds 1 to CONTACT_SEEDS, twelve a sheet.
func _contact(main: MainScript) -> void:
	var per := COLUMNS * ROWS
	for sheet: int in CONTACT_SEEDS / per:
		var seeds: Array[int] = []
		for k: int in per:
			seeds.append(sheet * per + k + 1)
		var group := _grid(seeds, COLUMNS, "contact-%d" % (sheet + 1))
		await _shot(main, group, false, Vector3.ZERO, _grid_size(COLUMNS, ROWS), "contact-%d" % (sheet + 1),
			[] as Array[Node3D], false, false)
		_drop(group)


## Each body's first BODY_SHOWN seeds, three a row.
func _bodies(main: MainScript) -> void:
	for body: int in B.Body.size():
		var group := _grid(_first_of(body, BODY_SHOWN), 3, "body-%s" % B.BODY_NAMES[body])
		await _shot(main, group, false, Vector3.ZERO, _grid_size(3, 2), "body-%s" % B.BODY_NAMES[body], [] as Array[Node3D],
			false, false)
		_drop(group)


## A planet with each modifier: one ring band, two, a belt, one moon, two, clouds, caps, the steepest
## tilt (over 22 degrees), the first seed of each.
func _modifiers(main: MainScript) -> void:
	var wants: Array[Callable] = [
		func(plan: B.Plan) -> bool: return plan.rings.size() == 1 and plan.moons.is_empty(),
		func(plan: B.Plan) -> bool: return plan.rings.size() == 2 and plan.moons.is_empty(),
		func(plan: B.Plan) -> bool: return plan.belt != Vector2.ZERO and plan.moons.is_empty(),
		func(plan: B.Plan) -> bool: return plan.moons.size() == 1 and plan.rings.is_empty() and plan.belt == Vector2.ZERO,
		func(plan: B.Plan) -> bool: return plan.moons.size() == 2 and plan.rings.is_empty() and plan.belt == Vector2.ZERO,
		func(plan: B.Plan) -> bool: return (plan.clouds > 0 and not plan.caps and plan.moons.is_empty()
			and plan.rings.is_empty()),
		func(plan: B.Plan) -> bool: return (plan.caps and plan.clouds == 0 and plan.moons.is_empty()
			and plan.rings.is_empty()),
		func(plan: B.Plan) -> bool: return (rad_to_deg(plan.tilt.get_rotation_quaternion().get_angle()) > 22.0
			and plan.moons.is_empty() and plan.rings.is_empty()),
	]
	var seeds: Array[int] = []
	for want: Callable in wants:
		seeds.append(_seeds_where(want)[0])
	var group := _grid(seeds, 4, "modifiers")
	await _shot(main, group, false, Vector3.ZERO, _grid_size(4, 2), "modifiers", [] as Array[Node3D], false, false)
	_drop(group)


func _cleared(main: MainScript) -> void:
	var group: Array[Node3D] = []
	var bands: Array[String] = ["hard", "even", "easy"]
	var seeds: Array[int] = [_first_of(B.Body.ROCK, 2)[1], _first_of(B.Body.ICE, 2)[1], _first_of(B.Body.DESERT, 2)[1]]
	for row: int in 2:
		for k: int in bands.size():
			var planet := _target(seeds[k], bands[k], row == 1, "%s %s%s" % [B.BODY_NAMES[B.plan(seeds[k]).body],
				bands[k], " cleared" if row == 1 else ""])
			planet.position = Vector3((k - 1) * CELL.x, 0, (row - 0.5) * CELL.y)
			group.append(planet)
	await _shot(main, group, false, Vector3.ZERO, _grid_size(3, 2), "cleared")
	_drop(group)


## Real targets: the six fields of a sector of the shipped catalog (OutpostGenerator.summary) at each
## of REAL_CCS, the sector laid out against a colony at that level with every storage it may have
## at the even band's levels, a row each, the first level at the back, each at its own size. Logs
## each and checks that no row comes out all one body.
func _real_targets(main: MainScript) -> void:
	var catalog: Catalog = main.catalog
	var even := catalog.expedition_band(2)
	var group: Array[Node3D] = []
	for row: int in REAL_CCS.size():
		var cc := REAL_CCS[row]
		var capacity: Dictionary[String, int] = {}
		for res: String in catalog.resources:
			capacity[res] = 0
		for type: String in catalog.types():
			var storage: Dictionary = catalog.level_stats(type, OutpostGenerator.outpost_level(catalog, even, type, cc)) \
				.get("storage", {})
			for res: Variant in storage:
				capacity[str(res)] += int(storage[res]) * catalog.max_count(type, cc)
		var sector := Sector.new()
		sector.sector_seed = Sector.seed_from_time(1798900000 + cc)
		sector.epoch = 4
		sector.snapshot(cc, capacity)
		var kinds: Dictionary[int, int] = {}
		var count := catalog.expedition_field_count()
		for index: int in count:
			var field := OutpostGenerator.summary(catalog, sector, index)
			var seed: int = field["seed"]
			kinds[B.plan(seed).body] = 1
			say("real target, Command Center %d, %s: %s" % [cc, field["band"], _describe(seed)])
			var planet := _target(seed, field["band"], false, "real target %d:%d" % [cc, index])
			planet.position = Vector3((index - (count - 1) * 0.5) * CELL.x, 0, (row - 1) * CELL.y)
			group.append(planet)
		check(kinds.size() > 1, "real targets at Command Center %d: %d bodies" % [cc, kinds.size()])
	await _shot(main, group, false, Vector3.ZERO, _grid_size(catalog.expedition_field_count(), REAL_CCS.size()),
		"real-targets", [] as Array[Node3D], false, false)
	_drop(group)


## The composed system's targets, placed as the screen places them.
func _system_targets() -> Array[RaidTarget]:
	var targets: Array[RaidTarget] = []
	for k: int in SYSTEM_BODIES.size():
		var target := RaidTarget.new()
		target.id = "o:0:%d" % k
		target.kind = RaidTarget.OUTPOST
		target.index = k
		target.band = SYSTEM_BANDS[k]
		target.seed = _first_of(SYSTEM_BODIES[k], 3)[2]
		target.cleared = SYSTEM_CLEARED[k]
		targets.append(target)
	RaidTargets.place_all(targets, SYSTEM_SEED, 0)
	return targets


## The home planet and the six targets at their places.
func _build_system(targets: Array[RaidTarget], look: PlanetModels.Look = PlanetModels.LOOK) -> Array[Node3D]:
	var planets: Array[Node3D] = [PlanetModels.home(HOME_CC, look)]
	for target: RaidTarget in targets:
		var planet := PlanetModels.target(target.seed, target.radius, target.band, "outpost", target.cleared, look)
		planet.set_meta(RADIUS_META, target.radius)
		planet.set_meta(SEED_META, target.seed)
		planet.position = SystemView.place_of(target)
		planets.append(planet)
	return planets


## The frame of the home planet and the easy targets (the first two): its middle and its height.
func _near_frame(planets: Array[Node3D]) -> Vector4:
	var box := AABB()
	for k: int in 3:
		var reach := float(planets[k].get_meta(PlanetModels.REACH_META))
		box = box.merge(AABB(planets[k].position - Vector3.ONE * reach, Vector3.ONE * reach * 2.0))
	var middle := box.get_center()
	var high := box.size.z * sin(deg_to_rad(PITCH)) + box.size.y * cos(deg_to_rad(PITCH))
	return Vector4(middle.x, 0.0, middle.z, maxf(high, box.size.x * 9.0 / 16.0) + 1.0)


func _system(main: MainScript) -> void:
	var targets := _system_targets()
	for target: RaidTarget in targets:
		say("system: %s at %s, %s" % [target.band, target.place, _describe(target.seed)])
	# Timed cold, at a look nothing has been built in yet (the home planet's level uncached): each
	# planet's array work and then the main thread's share, the meshes and the node; then the array
	# work on the WorkerThreadPool, the seven at once, as a screen would build them.
	var cold_look := PlanetModels.Look.SMOOTH
	var pieces := PackedStringArray()
	var datas: Array[PlanetModels.PlanetData] = []
	var start := Time.get_ticks_usec()
	var at := start
	datas.append(PlanetModels.home_data(HOME_CC, cold_look))
	pieces.append("home %.1f" % ((Time.get_ticks_usec() - at) / 1000.0))
	for target: RaidTarget in targets:
		at = Time.get_ticks_usec()
		datas.append(PlanetModels.target_data(target.seed, target.radius, target.band, "outpost", target.cleared, cold_look))
		pieces.append("%s %.1f" % [B.BODY_NAMES[B.plan(target.seed).body], (Time.get_ticks_usec() - at) / 1000.0])
	var arrays_ms := (Time.get_ticks_usec() - start) / 1000.0
	at = Time.get_ticks_usec()
	for data: PlanetModels.PlanetData in datas:
		PlanetModels.node(data).free()
	PlanetModels.backdrop(BACKDROP_SEED + 1, BACKDROP_EXTENT).free()
	var cold := (Time.get_ticks_usec() - at) / 1000.0
	say("system build, one thread: the arrays %.1f ms (%s); the meshes and nodes of the seven and the backdrop %.1f ms" % [
		arrays_ms, ", ".join(pieces), cold])
	var pool_look := PlanetModels.Look.HEAVY
	var jobs: Array[PlanetModels.PlanetData] = []
	jobs.resize(targets.size() + 1)
	var job := func(k: int) -> void:
		if k == 0:
			jobs[0] = PlanetModels.home_data(HOME_CC, pool_look)
		else:
			var target := targets[k - 1]
			jobs[k] = PlanetModels.target_data(target.seed, target.radius, target.band, "outpost", target.cleared, pool_look)
	at = Time.get_ticks_usec()
	var group := WorkerThreadPool.add_group_task(job, jobs.size(), -1, true, "planets")
	WorkerThreadPool.wait_for_group_task_completion(group)
	var pooled := (Time.get_ticks_usec() - at) / 1000.0
	var built := 0
	for data: PlanetModels.PlanetData in jobs:
		if data != null and not data.opaque.is_empty():
			built += 1
	say("system build on the WorkerThreadPool (heavy look): the arrays of all seven in %.1f ms of wall time" % pooled)
	check(built == jobs.size(), "the worker threads built all %d planets" % jobs.size())
	start = Time.get_ticks_usec()
	var planets := _build_system(targets)
	var warm := (Time.get_ticks_usec() - start) / 1000.0
	say("system build, main thread, the home planet's meshes cached: %.1f ms" % warm)
	check(cold <= BUILD_BUDGET_MS, "the main thread's share of seven planets and the backdrop: %.1f ms (budget %.0f)" % [cold,
		BUILD_BUDGET_MS])
	for planet: Node3D in planets:
		_measure(planet, "system %s" % planet.name, HOME_BUDGET if planet.name == "Home" else TARGET_BUDGET)
	# As the screen will show it: the home planet and the easy targets round it, the rest of the
	# system running off the edges; then far out, the whole system.
	var near: Array[Node3D] = [planets[0], planets[1], planets[2]]
	var frame := _near_frame(planets)
	var focus := Vector3(frame.x, 0.0, frame.z)
	await _shot(main, planets, false, focus, frame.w, "system-ortho", near)
	await _shot(main, planets, true, focus, frame.w * 0.5 / tan(deg_to_rad(FOV * 0.5)), "system-persp", near)
	_log_draws("system-persp")
	var screen := main.get_viewport().get_visible_rect().size
	await _shot(main, planets, false, Vector3.ZERO, 1.6 * screen.y / FAR_PX, "system-far")
	_drop(planets)


func _looks(main: MainScript) -> void:
	var targets := _system_targets()
	for chosen: int in [PlanetModels.Look.INKED, PlanetModels.Look.HEAVY, PlanetModels.Look.SMOOTH]:
		var planets := _build_system(targets, chosen as PlanetModels.Look)
		var name := str(PlanetModels.Look.keys()[chosen]).to_lower()
		for planet: Node3D in planets:
			_measure(planet, "%s %s" % [name, planet.name], HOME_BUDGET if planet.name == "Home" else TARGET_BUDGET)
		var near: Array[Node3D] = [planets[0], planets[1], planets[2]]
		var frame := _near_frame(planets)
		# The chosen look's is "system-ortho" again, the same frame.
		await _shot(main, planets, false, Vector3(frame.x, 0.0, frame.z), frame.w, "look-%s" % name, near,
			chosen == PlanetModels.Look.INKED)
		# Close: the home planet with two targets beside it.
		var close: Array[Node3D] = [planets[0], planets[4], planets[1]]
		var places: Array[Vector3] = [Vector3(-2.2, 0, 0.3), Vector3(2.4, 0, -1.6), Vector3(2.6, 0, 2.0)]
		for k: int in close.size():
			close[k].position = places[k]
		await _shot(main, close, false, Vector3(0.2, 0, 0.2), 7.6, "look-%s-close" % name)
		_drop(planets)


## A target with two moons, alone and close, the clock running: STRIP_FRAMES frames STRIP_MS apart.
func _moon_strip(main: MainScript) -> void:
	var seed: int = _seeds_where(func(plan: B.Plan) -> bool: return (plan.moons.size() == 2 and plan.rings.is_empty()
		and plan.belt == Vector2.ZERO))[0]
	say("moon strip: %s" % _describe(seed))
	var planet := _target(seed, "even", false, "moon strip")
	var alone: Array[Node3D] = [planet]
	var reach := float(planet.get_meta(PlanetModels.REACH_META))
	await _shot(main, alone, false, Vector3.ZERO, reach * 2.3, "moon-start")
	release_clock()
	await frames(2)
	await strip("moon-orbit", STRIP_FRAMES, STRIP_MS)
	_drop(alone)


## Logs a planet's body triangles, draws (its body's surfaces and its outline) and reach and checks
## them against `budget`, DRAW_BUDGET and its reach's cap: PlanetModels.target_reach for a target
## (RADIUS_META and SEED_META, the scenario's), PlanetModels.HOME_REACH for the home planet.
func _measure(planet: Node3D, what: String, budget: int) -> void:
	var body := planet.get_node("Body") as MeshInstance3D
	var triangles := 0
	for s: int in body.mesh.get_surface_count():
		triangles += body.mesh.surface_get_array_len(s) / 3
	var draws := body.mesh.get_surface_count() + (1 if planet.has_node("Outline") else 0)
	say("%s: %d body triangles, %d draws, reach %.2f" % [what, triangles, draws, float(planet.get_meta(PlanetModels.REACH_META))])
	check(triangles <= budget, "%s: %d triangles (budget %d)" % [what, triangles, budget])
	check(draws <= DRAW_BUDGET, "%s: %d draws (budget %d)" % [what, draws, DRAW_BUDGET])
	var reach := float(planet.get_meta(PlanetModels.REACH_META))
	var cap := PlanetModels.HOME_REACH
	if planet.has_meta(SEED_META):
		cap = PlanetModels.target_reach(int(planet.get_meta(SEED_META)), float(planet.get_meta(RADIUS_META)))
	check(reach <= cap + 0.0001, "%s: reach %.3f (cap %.3f)" % [what, reach, cap])


## The backdrop's draws, its plates' colours (out of the home planet's violet, darker than PLATE_VALUE)
## and its clear middle (every plate's lobes outside PlanetModels.BACKDROP_CLEAR).
func _check_backdrop(backdrop: Node3D) -> void:
	var draws := 0
	for child: Node in backdrop.get_children():
		if child is MeshInstance3D:
			draws += (child as MeshInstance3D).mesh.get_surface_count()
	say("backdrop: %d draws" % draws)
	check(draws <= BACKDROP_DRAWS, "backdrop: %d draws (budget %d)" % [draws, BACKDROP_DRAWS])
	for colour: Color in PlanetModels.PLATE_COLOURS:
		check(not _purple(colour) and colour.v <= PLATE_VALUE, "nebula plate %s: out of the violet, value %.2f" % [
			colour.to_html(false), colour.v])
	var material := (backdrop.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial
	var plates: PackedVector4Array = material.get_shader_parameter("plates")
	var nearest := INF
	for plate: Vector4 in plates:
		if plate.z > 0.0:
			nearest = minf(nearest, Vector2(plate.x, plate.y).length() - 1.29 * plate.z)
	check(nearest >= PlanetModels.BACKDROP_CLEAR, "the backdrop's middle clear of plates: nearest lobe %.2f from the origin" % nearest)


func _purple(colour: Color) -> bool:
	return colour.s > PURPLE_SATURATION and colour.h >= PURPLE_HUES.x and colour.h <= PURPLE_HUES.y


func _log_draws(name: String) -> void:
	say("%s: %d draw calls, %d primitives in the frame" % [name,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


## Frees a set of planets once its shots are taken.
func _drop(planets: Array[Node3D]) -> void:
	for planet: Node3D in planets:
		planet.queue_free()


## Shows `planets` alone over the backdrop, the camera looking down PITCH degrees at `target`:
## orthographic `size` units high, or with `perspective` FOV degrees from `size` units away; checks
## every planet of `checked` (all of them by default) is whole on the screen, its centre and its
## reach across the view (only its centre when not `whole`: a contact sheet's moons may run into
## the next cell), and takes the screenshot `name`.
func _shot(main: MainScript, planets: Array[Node3D], perspective: bool, target: Vector3, size: float, name: String,
		checked: Array[Node3D] = [], may_repeat: bool = false, whole: bool = true) -> void:
	if checked.is_empty():
		checked = planets
	for planet: Node3D in _shown:
		if is_instance_valid(planet):
			planet.visible = false
	_shown = planets.duplicate()
	for planet: Node3D in planets:
		if planet.get_parent() == null:
			_root.add_child(planet)
		planet.visible = true
	# The frame is the shot's own, chosen for a 16:9 window; on a narrower one (a headless run's is
	# square) it widens by the window's shape alone, never by where the planets are, so the check
	# below can fail.
	var screen := Rect2(Vector2.ZERO, main.get_viewport().get_visible_rect().size)
	size *= maxf(1.0, (16.0 / 9.0) / (screen.size.x / screen.size.y))
	var away := 40.0 if not perspective else size
	var eye := target + Vector3(0, sin(deg_to_rad(PITCH)), cos(deg_to_rad(PITCH))) * away
	_camera.look_at_from_position(eye, target, Vector3.UP)
	if perspective:
		_camera.projection = Camera3D.PROJECTION_PERSPECTIVE
		_camera.fov = FOV
		_camera.near = maxf(0.5, away - 20.0)
		_camera.far = away + 30.0
	else:
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.size = size
		_camera.near = away - 20.0
		_camera.far = away + 30.0
	await frames(SETTLE_FRAMES)
	# Every checked planet whole on the screen: its centre and the four ends of its reach across the
	# view.
	var off := 0
	var basis := _camera.global_transform.basis
	for planet: Node3D in checked:
		var reach := float(planet.get_meta(PlanetModels.REACH_META)) if whole else 0.0
		for offset: Vector3 in [Vector3.ZERO, basis.x * reach, -basis.x * reach, basis.y * reach, -basis.y * reach]:
			var point := planet.global_position + offset
			if _camera.is_position_behind(point) or not screen.has_point(_camera.unproject_position(point)):
				off += 1
				break
	check(off == 0, "%s: all %d planets %s on the screen" % [name, checked.size() - off, "whole" if whole else "centred"])
	await screenshot(name, may_repeat)
