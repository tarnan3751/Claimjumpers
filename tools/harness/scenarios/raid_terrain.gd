extends HarnessScenario
## A raid's landscape on its target planet (docs/reference/art-style.md, **A planet's ground**;
## battle-view.md, **Expeditions**): a rival colony's field stands in the landscape of its target's
## seed, drawn in that planet's colours (GroundPalette.of_planet), the base and the practice raid in
## the home's.
##
## Checked, headless too: the base's landscape and a practice raid's are drawn in the home's roles
## on the kit's shared terrain material (their landscapes' hashes logged, to compare against an
## earlier build); a planet's palette over SCAN seeds keeps the battlefield readable (_check_rule:
## every ground role at least HULL_GAP under the hulls' lightness and INK_GAP over the ink's, the
## deploy mask's contrast, its red's sRGB distance from the field's dust times the palette's
## mask_boost, at least MASK_SHARE of the home's; a grey planet colour keeping the home's hues,
## GREY_HUE); the same
## target's landscape built twice is the same, colours included, and another target's differs in
## shape and colour, the base's landscape keeping its own; a rival battle opened through
## main.open_battle stands on its seed's planet's palette, on a terrain material of its own, its
## landscape's triangles and surfaces the practice's; and a planet's landscape builds about as fast
## as the home's (_check_build_time). The battles' opening times are logged, the planets' (rival
## colonies, whose buildings take the faction tint too) against the home's tile's (a practice).
##
## Then the sheet: after the home's tile (the same field as a practice raid), each of the ten
## bodies' first seed and the extreme palettes over SCAN seeds (the reddest ground, the palest, the
## darkest, the most saturated, the greenest): the battle on that planet opened as a rival colony
## with the first scanned field's outpost, a few units deployed and KEPT Rangers held back so the
## deploy mask stays up, run to RUN_TICKS and paused. Rendered, its frame's draw calls and primitives
## against the home's tile's (DRAW_SLACK, PRIMITIVE_SLACK), then its planet as the system screen
## draws it inset at the left: "planet-<n>-<what>" each, then "sheet.png", every shot at half size,
## four to a row.

const SECTOR_SEED := 20261024
## Seeds scanned for the extremes and checked against the rule.
const SCAN := 3000
const ARMY := {"ranger": 14, "brawler": 6, "hover_tank": 2}
const LEVEL := 5
## The deploy cells the units go down on, near the field's lower edges, and the ticks the battle
## runs before it is shot.
const DEPLOY: Array[Vector2i] = [Vector2i(24, 47), Vector2i(47, 30), Vector2i(10, 47)]
const RUN_TICKS := 70
## The Rangers kept back, so the Ranger stays selected and the deploy mask up.
const KEPT := 4
## The camera's size for a shot, and its focus: the field's lower half, so the units and the terrain
## beyond the near edges show.
const SHOT_ZOOM := 56.0
const SHOT_FOCUS := Vector3(4.0, 0.0, 6.0)
## The inset: its size and place, and how far the planet's camera looks down.
const INSET := Rect2(16, 200, 260, 260)
const PITCH := 60.0
## The readability rule's margins: the hulls' OK-HSL lightness over the ground's lightest role, the
## ground's darkest over the ink's, and the share of the home's mask contrast (the sRGB distance
## between the mask's red and the field's dust, times the mask's boost) a planet keeps.
const HULL_GAP := 0.08
const INK_GAP := 0.12
const MASK_SHARE := 0.35
## How far a grey planet's field and rock hues may lie from the home's (OK-HSL turns).
const GREY_HUE := 0.02
## The rival faction's green, for the greenest ground (OK-HSL hue).
const RIVAL_GREEN_HUE := 0.40
## How much a planet's landscape and battle may differ from the home's: its landscape's median build
## time (of BUILDS), at most OPEN_SHARE of the home's and OPEN_SLACK ms more; its frame's draw calls and share of primitives (the same units
## at the same tick, the camera framed alike; the shards and rocks stand where their seed puts them).
const BUILDS := 4
const OPEN_SHARE := 1.25
const OPEN_SLACK := 15.0
const DRAW_SLACK := 12
const PRIMITIVE_SLACK := 0.1
## The sheet's tiles: half the window, four to a row.
const TILE := Vector2i(640, 360)
const COLUMNS := 4

## How long the home's battles and the planets' took to open, ms; the home's tile's frame's draws
## and primitives.
var _home_opens: PackedFloat32Array = PackedFloat32Array()
var _planet_opens: PackedFloat32Array = PackedFloat32Array()
var _home_frame: Vector2i = Vector2i.ZERO
var _finished: bool = false
var _tiles: Array[Image] = []


func run(main: MainScript) -> void:
	var catalog: Catalog = main.catalog
	main.hud.template_button().pressed.emit()
	await frames(2)
	var state: BaseState = main.state
	state.sector.sector_seed = SECTOR_SEED
	var error := main.placement.scan()
	check(error == "", "the first scan starts an epoch: '%s'" % error)
	var field := OutpostGenerator.generate(catalog, state, 0)

	var home := main.base_view
	check(home.palette.home and home.terrain.mesh.surface_get_material(0) == MaterialKit.terrain(),
		"the base's landscape is drawn in the home's roles on the kit's terrain material")
	say("raid_terrain: home landscape hash %d" % _hash(home))
	_check_rule()
	_check_stable(catalog, int(field["seed"]) & SeededRng.MASK_32, home)
	_check_build_time(catalog, int(field["seed"]) & SeededRng.MASK_32)

	var levels := {}
	for unit: String in ARMY:
		levels[unit] = mini(LEVEL, catalog.unit_max_level(unit))
	var practice := main.practice_setup()
	practice["attacker"] = {"army": ARMY, "unit_levels": levels, "abilities": {}, "ability_levels": {}}
	practice["seed"] = int(field["seed"]) & SeededRng.MASK_32
	error = main.open_battle(practice, true)
	check(error == "" and main.battle != null and main.battle.field.palette.home
		and main.battle.field.terrain.mesh.surface_get_material(0) == MaterialKit.terrain(),
		"a practice raid stands in the home's colours: '%s'" % error)
	if main.battle != null:
		say("raid_terrain: practice landscape hash %d (seed %d)" % [_hash(main.battle.field), int(practice["seed"])])
		var plain := _cost(main.battle.field)
		await _leave(main)
		var rival := OutpostGenerator.battle_setup(field, ARMY, levels)
		error = main.open_battle(rival, true, {"epoch": state.sector.epoch, "index": 0})
		var view: BattleView = main.battle
		check(error == "" and view != null and view.rival, "the outpost's battle opens as a rival colony: '%s'" % error)
		if view != null:
			var wanted := GroundPalette.of_planet(int(field["seed"]))
			var material := view.field.terrain.mesh.surface_get_material(0)
			check(not view.field.palette.home and _same(view.field.palette, wanted) and material != MaterialKit.terrain()
				and home.terrain.mesh.surface_get_material(0) == MaterialKit.terrain(),
				"the rival battle stands on its target planet's palette, on a terrain material of its own")
			var cost := _cost(view.field)
			check(cost == plain, "the planet's landscape costs what the home's does (triangles and surfaces %s against %s)"
				% [cost, plain])
			await _leave(main)

	var picks := _picks()
	for k: int in picks.size():
		await _shoot(main, catalog, field, levels, k, picks[k])
	say("raid_terrain: a battle opens in %.1f ms on a planet, a rival colony (median of %d), %.1f ms at home, a practice (%s)"
		% [_median(_planet_opens), _planet_opens.size(), _median(_home_opens), _home_opens])
	_sheet()


## A landscape on a planet builds about as fast as the home's: BUILDS of each on the same seed, in
## turn, BaseView.setup timed, the medians compared (OPEN_SHARE, OPEN_SLACK).
func _check_build_time(catalog: Catalog, seed_value: int) -> void:
	var homes := PackedFloat32Array()
	var planets := PackedFloat32Array()
	for k: int in BUILDS * 2:
		var view := BaseView.new()
		var began := Time.get_ticks_usec()
		view.setup(catalog.grid_size, seed_value, GroundPalette.of_planet(seed_value) if k % 2 == 1 else null)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		if k % 2 == 1:
			planets.append(took)
		else:
			homes.append(took)
		view.free()
	check(_median(planets) <= _median(homes) * OPEN_SHARE + OPEN_SLACK,
		"a planet's landscape builds about as fast as the home's: %.1f ms against %.1f ms (medians of %s and %s)"
		% [_median(planets), _median(homes), planets, homes])


## The rule over SCAN seeds' palettes (GroundPalette.of_planet): each checked as the header says,
## the failures counted and the worst logged.
func _check_rule() -> void:
	var home := GroundPalette.new()
	var hull := MaterialKit.HULL_LIGHT.ok_hsl_l - HULL_GAP
	var ink := MaterialKit.INK.ok_hsl_l + INK_GAP
	var mask := GroundPalette.mask_gap(home.field)
	var low := 1.0
	var high := 0.0
	var worst_mask := 1.0
	var bad := PackedStringArray()
	for seed_value: int in range(1, SCAN + 1):
		var palette := GroundPalette.of_planet(seed_value)
		var ground: Array[Color] = [palette.field, palette.field_light, palette.field_dark, palette.field_plate,
			palette.terrain, palette.terrain_light, palette.terrain_dark, palette.rock, palette.rock_lit]
		var lightest := 0.0
		var darkest := 1.0
		for colour: Color in ground:
			lightest = maxf(lightest, colour.ok_hsl_l)
			darkest = minf(darkest, colour.ok_hsl_l)
		low = minf(low, darkest)
		high = maxf(high, lightest)
		var share := GroundPalette.mask_gap(palette.field) * palette.mask_boost / mask
		worst_mask = minf(worst_mask, share)
		if lightest > hull or darkest < ink or share < MASK_SHARE:
			bad.append("%d (L %.2f to %.2f, mask %.2f)" % [seed_value, darkest, lightest, share])
	say("raid_terrain: over %d planets the ground roles run L %.3f to %.3f (hulls %.3f, ink %.3f); the mask keeps %.2f of the home's contrast at worst"
		% [SCAN, low, high, MaterialKit.HULL_LIGHT.ok_hsl_l, MaterialKit.INK.ok_hsl_l, worst_mask])
	check(bad.is_empty(), "every planet's ground reads under the hulls, over the ink and under the mask (%d fail: %s)"
		% [bad.size(), ", ".join(bad.slice(0, 6))])
	# A grey planet colour (none today) keeps the home's hues, not one of float noise.
	var greys := PackedStringArray()
	for grey: Color in [Color(0.5, 0.5, 0.5), Color(0.5, 0.5, 0.50001), Color(0.5, 0.50001, 0.5), Color.BLACK, Color.WHITE]:
		var palette := GroundPalette.derive(grey, grey, Color.RED)
		var turned := absf(angle_difference(palette.field.ok_hsl_h * TAU, home.field.ok_hsl_h * TAU)) / TAU
		var rock := absf(angle_difference(palette.rock.ok_hsl_h * TAU, home.rock.ok_hsl_h * TAU)) / TAU
		if turned > GREY_HUE or rock > GREY_HUE:
			greys.append("%s (%.3f, %.3f)" % [grey.to_html(false), turned, rock])
	check(greys.is_empty(), "a grey planet's ground keeps the home's hues (off: %s)" % ", ".join(greys))


## The same target's landscape built twice is the same, colours included; another target's differs
## in shape and colour; and building them leaves the base's landscape as it was.
func _check_stable(catalog: Catalog, seed_value: int, home: BaseView) -> void:
	var before := _hash(home)
	var other := (seed_value * 7 + 12345) & SeededRng.MASK_32
	var hashes: Array[int] = []
	var fields: Array[BaseView] = []
	for s: int in [seed_value, seed_value, other]:
		var view := BaseView.new()
		view.setup(catalog.grid_size, s, GroundPalette.of_planet(s))
		hashes.append(_hash(view))
		fields.append(view)
	check(hashes[0] == hashes[1] and _same(fields[0].palette, fields[1].palette),
		"the same target gives the same landscape twice (%d)" % hashes[0])
	check(hashes[2] != hashes[0] and fields[2].mesas != fields[0].mesas and fields[2].palette.field != fields[0].palette.field,
		"another target gives another landscape (%d against %d)" % [hashes[2], hashes[0]])
	check(_hash(home) == before, "the base's landscape is unchanged by them")
	for view: BaseView in fields:
		view.free()


## The planets shot: each body's first seed, then the extremes over SCAN seeds, as (seed, what).
func _picks() -> Array[Array]:
	var picks: Array[Array] = [[0, "home"]]
	var bodies := {}
	var best := {"reddest": [0, -1.0], "palest": [0, -1.0], "darkest": [0, -1.0], "most-saturated": [0, -1.0],
		"greenest": [0, -1.0]}
	var red := GroundPalette.MASK_RED.ok_hsl_h
	for seed_value: int in range(1, SCAN + 1):
		var plan := PlanetModels.Builders.plan(seed_value)
		if not bodies.has(plan.body):
			bodies[plan.body] = seed_value
		var ground: Color = PlanetModels.ground_colours(seed_value)[0]
		var near_red := 1.0 - absf(angle_difference(ground.ok_hsl_h * TAU, red * TAU)) / PI
		var near_green := 1.0 - absf(angle_difference(ground.ok_hsl_h * TAU, RIVAL_GREEN_HUE * TAU)) / PI
		var scores := {"reddest": near_red * near_red * ground.ok_hsl_s, "palest": ground.ok_hsl_l,
			"darkest": 1.0 - ground.ok_hsl_l, "most-saturated": ground.ok_hsl_s,
			"greenest": near_green * near_green * ground.ok_hsl_s}
		for what: String in scores:
			if float(scores[what]) > float(best[what][1]):
				best[what] = [seed_value, float(scores[what])]
	for body: int in PlanetModels.Builders.Body.size():
		picks.append([int(bodies[body]), PlanetModels.Builders.BODY_NAMES[body]])
	for what: String in best:
		picks.append([int(best[what][0]), what])
	return picks


## The battle on `pick`'s planet ([seed, what]) as a rival colony, the field's outpost defending: a
## few units down, the mask up, the planet inset, shot as the k-th.
func _shoot(main: MainScript, catalog: Catalog, field: Dictionary, levels: Dictionary, k: int, pick: Array) -> void:
	var what: String = pick[1]
	var home := what == "home"
	var setup := OutpostGenerator.battle_setup(field, ARMY, levels)
	# The home's tile: the field's own seed as a practice raid, in the home's colours.
	var seed_value: int = int(setup["seed"]) & SeededRng.MASK_32 if home else pick[0]
	setup["seed"] = seed_value
	var began := Time.get_ticks_usec()
	var error := main.open_battle(setup, true, {} if home else {"epoch": 0, "index": 0})
	var opened := (Time.get_ticks_usec() - began) / 1000.0
	var view: BattleView = main.battle
	if error != "" or view == null:
		check(false, "the battle on planet %d opens: '%s'" % [seed_value, error])
		return
	check(_same(view.field.palette, GroundPalette.new() if home else GroundPalette.of_planet(seed_value)),
		"%s (%d): the field in its planet's palette" % [what, seed_value])
	var commands: Array[Dictionary] = []
	var n := 0
	for unit: String in ARMY:
		for j: int in int(ARMY[unit]) - (KEPT if unit == "ranger" else 0):
			var cell := _deploy_cell(view, DEPLOY[n % DEPLOY.size()], n / DEPLOY.size())
			commands.append({"op": "deploy", "tick": n % 6, "unit": unit, "cell": [cell.x, cell.y]})
			n += 1
	view.script_commands(commands)
	view.select_unit("ranger")
	var colours := PlanetModels.ground_colours(seed_value)
	say("raid_terrain: %s, seed %d, %s, opened in %.1f ms: ground %s, second %s, glow %s; field %s, terrain %s, rock %s, mask x%.2f"
		% [what, seed_value, PlanetModels.Builders.BODY_NAMES[PlanetModels.Builders.plan(seed_value).body], opened,
		colours[0].to_html(false), colours[1].to_html(false), colours[2].to_html(false),
		view.field.palette.field.to_html(false), view.field.palette.terrain.to_html(false),
		view.field.palette.rock.to_html(false), view.field.palette.mask_boost])
	if home:
		_home_opens.append(opened)
	else:
		_planet_opens.append(opened)
	if harness.headless:
		await _leave(main)
		return
	while view.sim.tick < RUN_TICKS and not view.sim.is_over():
		await frames(1)
	view.speed = 0
	frame_world(main, SHOT_ZOOM, SHOT_FOCUS)
	await frames(8)
	# The frame's cost before the inset adds its own.
	var cost := Vector2i(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	say("raid_terrain: %s draws %d calls, %d primitives" % [what, cost.x, cost.y])
	if home:
		_home_frame = cost
	else:
		check(absi(cost.x - _home_frame.x) <= DRAW_SLACK and absf(cost.y - _home_frame.y) <= _home_frame.y * PRIMITIVE_SLACK,
			"%s: the frame costs what the home's does (%s against %s)" % [what, cost, _home_frame])
	var inset := _inset(-1 if home else seed_value, "%s · %d" % [what, seed_value])
	main.add_child(inset)
	await frames(4)
	await screenshot("planet-%d-%s" % [k, what])
	var image := main.get_viewport().get_texture().get_image()
	image.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
	_tiles.append(image)
	inset.queue_free()
	view.speed = 1
	await _leave(main)


## The deploy cell nearest `point`, the `nth` free one out from it.
func _deploy_cell(view: BattleView, point: Vector2i, nth: int) -> Vector2i:
	var found := 0
	for reach: int in 8:
		for y: int in range(point.y - reach, point.y + reach + 1):
			for x: int in range(point.x - reach, point.x + reach + 1):
				if maxi(absi(x - point.x), absi(y - point.y)) == reach and view.sim.is_deploy_cell(Vector2i(x, y)):
					if found == nth:
						return Vector2i(x, y)
					found += 1
	return point


## The planet of `seed_value` (the home planet for -1) as the system screen draws it (PlanetModels.target, under its light
## along PlanetModels.SUN, on space), in a SubViewport of its own world shown at INSET, labelled.
func _inset(seed_value: int, label: String) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 40
	var border := ColorRect.new()
	border.color = MaterialKit.INK
	border.position = INSET.position - Vector2(4, 4)
	border.size = INSET.size + Vector2(8, 40)
	layer.add_child(border)
	var container := SubViewportContainer.new()
	container.position = INSET.position
	container.size = INSET.size
	container.stretch = true
	layer.add_child(container)
	var sub := SubViewport.new()
	sub.own_world_3d = true
	sub.size = Vector2i(INSET.size)
	container.add_child(sub)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = MaterialKit.SPACE
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = MaterialKit.AMBIENT
	environment.ambient_light_energy = 0.35
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var world := WorldEnvironment.new()
	world.environment = environment
	sub.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.light_color = MaterialKit.SUN
	sub.add_child(sun)
	sun.basis = Basis.looking_at(PlanetModels.SUN, Vector3.UP)
	var radius := PlanetModels.HOME_RADIUS if seed_value < 0 else PlanetModels.target_radius(seed_value)
	var planet := PlanetModels.home(10) if seed_value < 0 \
		else PlanetModels.target(seed_value, radius, "easy", RaidTarget.OUTPOST, false)
	sub.add_child(planet)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = (PlanetModels.HOME_REACH if seed_value < 0 else PlanetModels.target_reach(seed_value, radius)) * 2.3
	sub.add_child(camera)
	var pitch := deg_to_rad(PITCH)
	var eye := Vector3(0.0, sin(pitch), cos(pitch)) * 10.0
	camera.transform = Transform3D(Basis.looking_at(-eye, Vector3.UP), eye)
	camera.current = true
	var text := Label.new()
	text.text = label
	text.position = INSET.position + Vector2(6, INSET.size.y + 4)
	text.add_theme_color_override("font_color", Color.WHITE)
	text.add_theme_font_size_override("font_size", 22)
	layer.add_child(text)
	return layer


## Every tile in one image, COLUMNS to a row, saved beside the screenshots as "sheet".
func _sheet() -> void:
	if _tiles.is_empty():
		return
	var rows := (_tiles.size() + COLUMNS - 1) / COLUMNS
	var sheet := Image.create(TILE.x * COLUMNS, TILE.y * rows, false, _tiles[0].get_format())
	for k: int in _tiles.size():
		sheet.blit_rect(_tiles[k], Rect2i(Vector2i.ZERO, TILE), Vector2i(k % COLUMNS, k / COLUMNS) * TILE)
	var path := harness.out_dir.path_join("sheet.png")
	check(sheet.save_png(path) == OK, "the sheet is saved: %s" % path)


## Surrenders the open battle and leaves it by the result's Return.
func _leave(main: MainScript) -> void:
	_finished = false
	main.battle.finished.connect(func(_s: Dictionary, _r: Dictionary) -> void: _finished = true)
	main.battle.surrender()
	while main.battle_hud == null or not main.battle_hud.is_result_open():
		await frames(1)
	main.battle_hud.return_button().pressed.emit()
	while not _finished:
		await frames(1)
	await frames(2)


## A hash of a landscape: its terrain's points, normals and tints, its rocks' and outcrops' meshes,
## and the field's and terrain's colours.
func _hash(view: BaseView) -> int:
	var parts := []
	for instance: MeshInstance3D in [view.terrain, view.rocks, view.outcrops]:
		var arrays := instance.mesh.surface_get_arrays(0)
		parts.append(arrays[Mesh.ARRAY_VERTEX])
		parts.append(arrays[Mesh.ARRAY_COLOR])
	var palette := view.palette
	parts.append([palette.field, palette.field_light, palette.field_dark, palette.field_plate, palette.terrain,
		palette.terrain_light, palette.terrain_dark, palette.rock, palette.rock_lit, palette.shards])
	var material := view.terrain.mesh.surface_get_material(0) as ShaderMaterial
	for name: String in ["terrain_light", "terrain_dark", "rock_lit"]:
		parts.append(material.get_shader_parameter(name))
	return hash(var_to_bytes(parts))


## The landscape's triangles and surfaces: the terrain's, the rocks' and the outcrops', bodies and
## outlines.
func _cost(view: BaseView) -> Vector2i:
	var triangles := 0
	var surfaces := 0
	for instance: MeshInstance3D in [view.terrain, view.terrain_outline, view.rocks, view.rocks_outline,
			view.outcrops, view.outcrops_outline, view.boundary, view.boundary_outline]:
		for s: int in instance.mesh.get_surface_count():
			surfaces += 1
			var arrays := instance.mesh.surface_get_arrays(s)
			var indexed: Variant = arrays[Mesh.ARRAY_INDEX]
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			triangles += ((indexed as PackedInt32Array).size() if indexed != null else vertices.size()) / 3
	return Vector2i(triangles, surfaces)


static func _same(a: GroundPalette, b: GroundPalette) -> bool:
	return a.field == b.field and a.field_light == b.field_light and a.field_dark == b.field_dark \
		and a.field_plate == b.field_plate and a.terrain == b.terrain and a.terrain_light == b.terrain_light \
		and a.terrain_dark == b.terrain_dark and a.rock == b.rock and a.rock_lit == b.rock_lit and a.shards == b.shards


static func _median(values: PackedFloat32Array) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[sorted.size() / 2]
