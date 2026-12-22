extends HarnessScenario
## The planets' look study (docs/reference/art-style.md, **Planets**): PlanetModels' home planet,
## target planets and backdrop, away from the base (its views and the HUD hidden), under a camera of
## the scenario's own looking down PITCH degrees from +Z and the base's key light turned along
## PlanetModels.SUN, after PlanetModels.setup with the game's catalog and PlanetModels.warm on the
## camera (the two frames after it logged against two before). It logs each planet's body triangles and draws and checks them against the
## budgets (HOME_BUDGET, TARGET_BUDGET, DRAW_BUDGET, the backdrop's BACKDROP_DRAWS), checks that a
## seed builds the same planet twice, logs the time the composed system's seven planets and backdrop
## take to build (their arrays on one thread, the main thread's meshes and nodes, the arrays on the
## WorkerThreadPool) and checks the main thread's share against BUILD_BUDGET_MS, and checks that
## every planet a shot frames is on the screen, and that real targets (_real_targets) do not all take
## one accent. The clock is held (CLOCK), so two runs draw the same.
## Rendered, the screenshots:
## - "home-ladder": the home planet at Command Center 1 to 10, two rows of five, 1 top left.
## - "home-<cc>": each level alone, close.
## - "<archetype>-loot": each archetype at the same seed three times, its dominant loot metal,
##   crystal and antimatter from the left.
## - "cleared": a hard, an even and an easy target, live in the back row, cleared in the front.
## - "real-targets": a real sector's six targets at each of REAL_CCS, a row each.
## - "system-ortho", "system-persp": the home planet and six targets at the system screen's
##   distances (SYSTEM) over the backdrop, orthographic and perspective (FOV
##   degrees), framed NEAR_SIZE high on the home planet and the easy targets (the others run off).
## - "system-far": the same, zoomed out until a target of radius 0.75 is about FAR_PX across, all
##   seven on the screen.
## - "look-<look>", "look-<look>-close": the composed system in each PlanetModels.Look (INKED, the
##   chosen look; HEAVY; SMOOTH), framed as "system-ortho", and its home planet with two targets
##   side by side, close.

## How far the camera looks down from the horizontal, and the perspective camera's vertical field.
const PITCH := 60.0
const FOV := 30.0
const CLOCK := 7.3
## Budgets (docs/plans/planetary-system.md, §4): body triangles, and draws a planet (its body's
## surfaces and its outline), the backdrop's.
const HOME_BUDGET := 3000
const TARGET_BUDGET := 1800
const DRAW_BUDGET := 4
const BACKDROP_DRAWS := 2
const BUILD_BUDGET_MS := 20.0
## The composed system, at the system screen's distances: [distance from the home planet's
## centre, angle in degrees round it, radius, band, cleared, dominant loot] for each target, placed
## with the plane stretched 1.4 along the screen's width: two easy (3.4 to 4.1), two even (4.4 to
## 5.3), two hard (5.6 to 6.6), radii 0.55 to 0.95, their reaches well over 0.25 apart.
const SYSTEM: Array[Array] = [
	[3.7, 30.0, 0.65, "easy", false, "metal"],
	[3.9, 250.0, 0.6, "easy", true, "crystal"],
	[5.0, 150.0, 0.85, "even", false, "antimatter"],
	[4.8, 320.0, 0.75, "even", false, "crystal"],
	[6.4, 205.0, 0.95, "hard", false, "metal"],
	[6.2, 80.0, 0.9, "hard", false, "antimatter"],
]
const STRETCH := 1.4
## The archetype each of the system's targets is, so the six differ.
const SYSTEM_ARCHETYPES: Array[int] = [0, 2, 1, 5, 3, 4]
const HOME_CC := 7
const BACKDROP_SEED := 4242
const BACKDROP_EXTENT := 30.0
## The real targets' shot: the shipped catalog's sectors at these Command Center levels.
const REAL_CCS: Array[int] = [3, 6, 10]
## The far shot: a target of radius 0.75 this many pixels across.
const FAR_PX := 60.0
## The near shots of the composed system: centred here, this many units high.
const NEAR_FOCUS := Vector3(0.6, 0, -0.6)
const NEAR_SIZE := 11.0
const SETTLE_FRAMES := 6
## The scenario's own meta on a target it builds: its radius, for the reach's cap.
const RADIUS_META := "gallery_radius"
## The home planet's violet: hues (0 to 1) no target's palette and no nebula plate may take, at any
## saturation over PURPLE_SATURATION; and how bright a plate may be (HSV value).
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
	PlanetModels.setup(main.catalog)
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
	var seeds := _seeds()
	_check_constants()
	_check_repeats(seeds)
	await _ladder(main)
	await _archetypes(main, seeds)
	await _cleared(main, seeds)
	await _real_targets(main)
	await _system(main, seeds)
	await _looks(main, seeds)
	release_clock()


## The first three seeds of each archetype, from 1 up.
func _seeds() -> Array[PackedInt32Array]:
	var seeds: Array[PackedInt32Array] = []
	for k: int in PlanetModels.Builders.Archetype.size():
		seeds.append(PackedInt32Array())
	var seed := 1
	var found := 0
	while found < seeds.size() * 3:
		var archetype: int = PlanetModels.Builders.archetype_of(seed)
		if seeds[archetype].size() < 3:
			seeds[archetype].append(seed)
			found += 1
		seed += 1
	return seeds


func _ladder(main: MainScript) -> void:
	var group: Array[Node3D] = []
	var first := Time.get_ticks_usec()
	PlanetModels.home(1).free()
	say("first planet built in %.1f ms (the kit's texture and the catalog loaded with it)" % [
		(Time.get_ticks_usec() - first) / 1000.0])
	for cc: int in range(1, 11):
		var planet := PlanetModels.home(cc)
		_measure(planet, "home %d" % cc, HOME_BUDGET)
		planet.position = Vector3(((cc - 1) % 5 - 2) * 4.4, 0, -2.4 + 4.8 * ((cc - 1) / 5))
		group.append(planet)
	await _shot(main, group, false, Vector3.ZERO, 12.5, "home-ladder")
	for cc: int in range(1, 11):
		var alone: Array[Node3D] = [group[cc - 1]]
		await _shot(main, alone, false, group[cc - 1].position, 5.4, "home-%d" % cc)


## The kit's constants that others mirror: its radii and reaches against RaidTargets' (which spaces
## the planets by them), and BOB_HEIGHT against the shader's (effects.gdshaderinc), which moves a
## bobbing part by it.
func _check_constants() -> void:
	check(is_equal_approx(PlanetModels.HOME_RADIUS, RaidTargets.HOME_RADIUS)
		and is_equal_approx(PlanetModels.HOME_REACH, RaidTargets.HOME_REACH)
		and is_equal_approx(PlanetModels.TARGET_REACH, RaidTargets.TARGET_REACH),
		"PlanetModels' radius and reaches (%.2f, %.2f, %.2f) are RaidTargets' (%.2f, %.2f, %.2f)" % [
		PlanetModels.HOME_RADIUS, PlanetModels.HOME_REACH, PlanetModels.TARGET_REACH, RaidTargets.HOME_RADIUS,
		RaidTargets.HOME_REACH, RaidTargets.TARGET_REACH])
	var shader := FileAccess.get_file_as_string("res://src/game/effects.gdshaderinc")
	var found := RegEx.create_from_string("const float BOB_HEIGHT = ([0-9.]+);").search(shader)
	check(found != null and is_equal_approx(found.get_string(1).to_float(), PlanetModels.BOB_HEIGHT),
		"PlanetModels.BOB_HEIGHT %.3f is the shader's (%s)" % [PlanetModels.BOB_HEIGHT,
		found.get_string(1) if found != null else "not found"])


## The same arguments give the same planet: two builds of every archetype's first seed, cleared and
## live, the same in every array of every surface (vertices, normals, UVs, flags, colours, the motion
## channels) and in its reach.
func _check_repeats(seeds: Array[PackedInt32Array]) -> void:
	for archetype: int in seeds.size():
		for cleared: bool in [false, true]:
			var loot := {"crystal": 700, "metal": 200}
			var first := PlanetModels.target_data(seeds[archetype][0], 0.8, loot, "hard", "outpost", cleared)
			var second := PlanetModels.target_data(seeds[archetype][0], 0.8, loot, "hard", "outpost", cleared)
			var same := first.reach == second.reach
			for pair: Array in [[first.opaque, second.opaque], [first.colony, second.colony], [first.holo, second.holo],
					[first.outline, second.outline]]:
				var a: Array = pair[0]
				var b: Array = pair[1]
				same = same and a.size() == b.size()
				for slot: int in mini(a.size(), b.size()):
					same = same and typeof(a[slot]) == typeof(b[slot]) and a[slot] == b[slot]
			check(same, "%s%s: the same seed builds the same planet twice, every array and the reach" % [
				_name(archetype), " cleared" if cleared else ""])
	var home_a := PlanetModels.Builders.build_home(10, PlanetModels.style())
	var home_b := PlanetModels.Builders.build_home(10, PlanetModels.style())
	check(home_a.world.to_arrays() == home_b.world.to_arrays()
		and home_a.world.to_outline_arrays() == home_b.world.to_outline_arrays(),
		"the home planet at level 10 builds the same twice, every array")


func _archetypes(main: MainScript, seeds: Array[PackedInt32Array]) -> void:
	var loots: Array[Dictionary] = [{"metal": 900, "crystal": 300, "antimatter": 10},
		{"metal": 200, "crystal": 1200, "antimatter": 5}, {"metal": 300, "crystal": 300, "antimatter": 400}]
	for archetype: int in seeds.size():
		var group: Array[Node3D] = []
		for k: int in loots.size():
			var planet := PlanetModels.target(seeds[archetype][0], 0.8, loots[k], "even", "outpost", false)
			planet.set_meta(RADIUS_META, 0.8)
			_measure(planet, "%s %s" % [_name(archetype), PlanetModels.dominant(loots[k], seeds[archetype][0])], TARGET_BUDGET)
			planet.position = Vector3((k - 1) * 2.8, 0, 0)
			group.append(planet)
		await _shot(main, group, false, Vector3.ZERO, 5.0, "%s-loot" % _name(archetype))


func _cleared(main: MainScript, seeds: Array[PackedInt32Array]) -> void:
	var group: Array[Node3D] = []
	var bands: Array[String] = ["hard", "even", "easy"]
	for row: int in 2:
		for k: int in bands.size():
			var planet := PlanetModels.target(seeds[k * 2][1], 0.75, {"crystal": 500, "metal": 100}, bands[k], "outpost",
				row == 1)
			planet.set_meta(RADIUS_META, 0.75)
			_measure(planet, "%s %s%s" % [_name(k * 2), bands[k], " cleared" if row == 1 else ""], TARGET_BUDGET)
			planet.position = Vector3((k - 1) * 2.8, 0, -1.45 + 2.9 * row)
			group.append(planet)
	await _shot(main, group, false, Vector3.ZERO, 6.4, "cleared")


## Real targets: the six fields of a sector of the shipped catalog (OutpostGenerator.summary) at each
## of REAL_CCS, the sector laid out against a colony at that level with every storage it may have
## at the even band's levels, a row each, the first level at the back. Logs each target's loot and
## accent resource and checks that no row comes out all one colour.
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
		var accents: Dictionary[String, int] = {}
		for index: int in catalog.expedition_field_count():
			var field := OutpostGenerator.summary(catalog, sector, index)
			var loot: Dictionary = field["loot"]
			var seed: int = field["seed"]
			var id := PlanetModels.dominant(loot, seed)
			accents[id] = accents.get(id, 0) + 1
			say("real target, Command Center %d, %s: loot %s, accent %s, %s" % [cc, field["band"], loot, id,
				_name(PlanetModels.Builders.archetype_of(seed))])
			var planet := PlanetModels.target(seed, 0.7, loot, field["band"], "outpost", false)
			planet.set_meta(RADIUS_META, 0.7)
			_measure(planet, "real target %d:%d" % [cc, index], TARGET_BUDGET)
			planet.position = Vector3((index - 2.5) * 2.5, 0, (row - 1) * 2.8)
			group.append(planet)
		check(accents.size() > 1, "real targets at Command Center %d: %d accents %s" % [cc, accents.size(), accents])
	await _shot(main, group, false, Vector3.ZERO, 9.0, "real-targets")


## The home planet and six targets at the system screen's distances, one of each archetype but the last
## two's, timed as a screen would build them.
func _build_system(seeds: Array[PackedInt32Array], look: PlanetModels.Look = PlanetModels.LOOK) -> Array[Node3D]:
	var planets: Array[Node3D] = [PlanetModels.home(HOME_CC, look)]
	for k: int in SYSTEM.size():
		var spec: Array = SYSTEM[k]
		var seed: int = seeds[SYSTEM_ARCHETYPES[k]][2]
		var planet := PlanetModels.target(seed, spec[2], {spec[5]: 800, "metal": 50}, spec[3], "outpost", spec[4], look)
		planet.set_meta(RADIUS_META, spec[2])
		var angle := deg_to_rad(float(spec[1]))
		planet.position = Vector3(cos(angle) * float(spec[0]) * STRETCH, 0, sin(angle) * float(spec[0]))
		planets.append(planet)
	return planets


func _system(main: MainScript, seeds: Array[PackedInt32Array]) -> void:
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
	for k: int in SYSTEM.size():
		var spec: Array = SYSTEM[k]
		at = Time.get_ticks_usec()
		datas.append(PlanetModels.target_data(seeds[SYSTEM_ARCHETYPES[k]][2], spec[2], {spec[5]: 800, "metal": 50},
			spec[3], "outpost", spec[4], cold_look))
		pieces.append("%s %.1f" % [_name(SYSTEM_ARCHETYPES[k]), (Time.get_ticks_usec() - at) / 1000.0])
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
	jobs.resize(SYSTEM.size() + 1)
	var job := func(k: int) -> void:
		if k == 0:
			jobs[0] = PlanetModels.home_data(HOME_CC, pool_look)
		else:
			var spec: Array = SYSTEM[k - 1]
			jobs[k] = PlanetModels.target_data(seeds[SYSTEM_ARCHETYPES[k - 1]][2], spec[2], {spec[5]: 800, "metal": 50},
				spec[3], "outpost", spec[4], pool_look)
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
	var planets := _build_system(seeds)
	var warm := (Time.get_ticks_usec() - start) / 1000.0
	say("system build, main thread, the home planet's meshes cached: %.1f ms" % warm)
	check(cold <= BUILD_BUDGET_MS, "the main thread's share of seven planets and the backdrop: %.1f ms (budget %.0f)" % [cold,
		BUILD_BUDGET_MS])
	for planet: Node3D in planets:
		_measure(planet, "system %s" % planet.name, HOME_BUDGET if planet.name == "Home" else TARGET_BUDGET)
	# As the screen will show it: the home planet and the easy targets round it, the rest of the
	# system running off the edges; then far out, the whole system.
	var near: Array[Node3D] = [planets[0], planets[1], planets[2]]
	await _shot(main, planets, false, NEAR_FOCUS, NEAR_SIZE, "system-ortho", near)
	await _shot(main, planets, true, NEAR_FOCUS, NEAR_SIZE * 0.5 / tan(deg_to_rad(FOV * 0.5)), "system-persp", near)
	_log_draws("system-persp")
	var screen := main.get_viewport().get_visible_rect().size
	await _shot(main, planets, false, Vector3.ZERO, 1.5 * screen.y / FAR_PX, "system-far")
	_drop(planets)


func _looks(main: MainScript, seeds: Array[PackedInt32Array]) -> void:
	for chosen: int in [PlanetModels.Look.INKED, PlanetModels.Look.HEAVY, PlanetModels.Look.SMOOTH]:
		var planets := _build_system(seeds, chosen as PlanetModels.Look)
		var name := str(PlanetModels.Look.keys()[chosen]).to_lower()
		for planet: Node3D in planets:
			_measure(planet, "%s %s" % [name, planet.name], HOME_BUDGET if planet.name == "Home" else TARGET_BUDGET)
		var near: Array[Node3D] = [planets[0], planets[1], planets[2]]
		# The chosen look's is "system-ortho" again, the same frame.
		await _shot(main, planets, false, NEAR_FOCUS, NEAR_SIZE, "look-%s" % name, near, chosen == PlanetModels.Look.INKED)
		# Close: the home planet with the crystal target and the rock beside it.
		var close: Array[Node3D] = [planets[0], planets[4], planets[1]]
		var places: Array[Vector3] = [Vector3(-1.5, 0, 0.3), Vector3(1.9, 0, -1.1), Vector3(2.0, 0, 1.5)]
		for k: int in close.size():
			close[k].position = places[k]
		await _shot(main, close, false, Vector3(0.2, 0, 0.2), 5.6, "look-%s-close" % name)
		_drop(planets)


## Logs a planet's body triangles, draws (its body's surfaces and its outline) and reach and checks
## them against `budget`, DRAW_BUDGET and its reach's cap: PlanetModels.TARGET_REACH times a target's
## radius (RADIUS_META, the scenario's), PlanetModels.HOME_REACH for the home planet.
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
	if planet.has_meta(RADIUS_META):
		cap = PlanetModels.TARGET_REACH * float(planet.get_meta(RADIUS_META))
	check(reach <= cap + 0.0001, "%s: reach %.3f (cap %.3f)" % [what, reach, cap])


## The backdrop's draws, its plates' colours (out of the home planet's violet, darker than PLATE_VALUE)
## and its clear middle (every plate's lobes outside PlanetModels.BACKDROP_CLEAR); and every target
## palette out of the violet.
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
	var palettes: Array = PlanetModels.Builders.PALETTES
	for archetype: int in palettes.size():
		for row: Array in palettes[archetype]:
			for colour: Color in row:
				check(not _purple(colour), "%s palette %s: out of the home planet's violet" % [_name(archetype),
					colour.to_html(false)])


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


func _name(archetype: int) -> String:
	return PlanetModels.Builders.ARCHETYPE_NAMES[archetype]


## Shows `planets` alone over the backdrop, the camera looking down PITCH degrees at `target`:
## orthographic `size` units high, or with `perspective` FOV degrees from `size` units away; checks
## every planet's centre is on the screen, and takes the screenshot `name`.
func _shot(main: MainScript, planets: Array[Node3D], perspective: bool, target: Vector3, size: float, name: String,
		checked: Array[Node3D] = [], may_repeat: bool = false) -> void:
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
		var reach := float(planet.get_meta(PlanetModels.REACH_META))
		for offset: Vector3 in [Vector3.ZERO, basis.x * reach, -basis.x * reach, basis.y * reach, -basis.y * reach]:
			var point := planet.global_position + offset
			if _camera.is_position_behind(point) or not screen.has_point(_camera.unproject_position(point)):
				off += 1
				break
	check(off == 0, "%s: all %d planets whole on the screen" % [name, checked.size() - off])
	await screenshot(name, may_repeat)
