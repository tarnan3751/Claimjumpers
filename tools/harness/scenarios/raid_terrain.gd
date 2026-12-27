extends HarnessScenario
## A raid's landscape on its target planet (docs/reference/art-style.md, **A planet's ground** and
## **A planet's land**; battle-view.md, **Expeditions**): a rival colony's field stands in the
## landscape of its target's seed, in that planet's colours (GroundPalette.of_planet) and on its kind
## of land (Biome.of_planet), the base and the practice raid on the home's.
##
## Checked, headless too: the base's landscape and a practice raid's are drawn in the home's roles
## on the kit's shared terrain material, on the home's land with no liquid (their landscapes' hashes
## logged, to compare against an earlier build); a planet's palette over SCAN seeds keeps the
## battlefield readable (_check_rule: every ground role at least HULL_GAP under the hulls' lightness
## and INK_GAP over the ink's, the deploy mask's contrast, its red's sRGB distance from the field's
## dust times the palette's mask_boost, at least MASK_SHARE of the home's; a grey planet colour
## keeping the home's hues, GREY_HUE); no kind but the crater worlds with a bowl in its atlas
## (_check_atlases); the same target's landscape built twice is the same, colours
## included, and another target's differs in shape and colour, the base's landscape keeping its own;
## each kind's land over its first KIND_SEEDS seeds (_check_kinds: its biome the planet's kind, within
## LAND_TRIANGLES of the home's triangles, nothing on the field or its flat border, PROPS_PLACED of
## its props standing, its animated props' parts in PHASES_LEAST phases or more (a phase each copy),
## no tall one in the field's corner nearest the camera, two planets of a kind on different land); a rival battle opened through main.open_battle stands on its seed's
## planet's palette and kind, on a terrain material of its own; and a planet's land builds about as
## fast as the home's (_check_build_time). The battles' opening times are logged, the planets'
## (rival colonies, whose buildings take the faction tint too) against the home's tile's (a
## practice).
##
## Then the sheets: after the home's tile (the same field as a practice raid), each kind's first
## SHOT_SEEDS seeds and the extreme palettes over SCAN seeds (the reddest ground, the palest, the
## darkest, the most saturated, the greenest): the battle on that planet opened as a rival colony
## with the first scanned field's outpost, a few units deployed and KEPT Rangers held back so the
## deploy mask stays up, run to RUN_TICKS and paused. Rendered, its frame's draw calls and primitives
## against the home's tile's (DRAW_SLACK, PRIMITIVE_SLACK), then its planet as the system screen
## draws it inset at the left: "planet-<n>-<what>" each; for the home and each kind's first planet,
## its land wide with no HUD over it, "land-<kind>", and its field's ground close at its far corner,
## "field-<kind>"; then "sheet.png", "land.png" and "field.png", every shot at half size, four to a
## row.

const SECTOR_SEED := 20261024
## Seeds scanned for the extremes and checked against the rule.
const SCAN := 3000
## Players' planets checked against the rule after them (GroundPalette.of_player).
const PLAYER_HUES := 500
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
## The kinds whose ground may show the home's craters; and the bowl search's stencil and step, in
## pixels, and how far the lean must fall across it (_check_atlases).
const CRATER_KINDS: Array[String] = ["rock", "shattered"]
const BOWL_STENCIL := 6
const BOWL_STEP := 2
const BOWL_DROP := 0.5
## How many battles of each are opened in turn to compare their opening times.
const OPENINGS := 10
## The seeds of each kind checked (_check_kinds, a few dozen, so a rare land's shortfall shows) and shot, and the most triangles a planet's land
## may have as a share of the home's.
const KIND_SEEDS := 24
const SHOT_SEEDS := 2
const LAND_TRIANGLES := 1.2
## The surface flags that animate a part, and the fewest phases the animated parts of a land's props
## must carry between them (a copy each, merged, would otherwise carry its variant's few).
const ANIMATED := Surf.BOB | Surf.PULSE | Surf.BLINK | Surf.FLICKER | Surf.JITTER
const PHASES_LEAST := 12
## The least share of a kind's props asked for that must find a place.
const PROPS_PLACED := 0.8
const OPEN_SHARE := 1.25
const OPEN_SLACK := 15.0
const DRAW_SLACK := 15
const PRIMITIVE_SLACK := 0.1
## The wide shot of a kind's land: the camera's size and focus.
const LAND_ZOOM := 80.0
const LAND_FOCUS := Vector3(-8.0, 0.0, -8.0)
## The close shot of the field's ground at its far corner, the kerb and the land beyond it.
const FIELD_ZOOM := 16.0
const FIELD_FOCUS := Vector3(-19.0, 0.0, -19.0)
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
var _land_tiles: Array[Image] = []
var _field_tiles: Array[Image] = []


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
	var kinds := _kind_seeds()
	_check_atlases(kinds)
	_check_kinds(catalog, kinds, _cost(home))
	_check_build_time(catalog, int(field["seed"]) & SeededRng.MASK_32, kinds)

	var levels := {}
	for unit: String in ARMY:
		levels[unit] = mini(LEVEL, catalog.unit_max_level(unit))
	var practice := main.practice_setup()
	practice["attacker"] = {"army": ARMY, "unit_levels": levels, "abilities": {}, "ability_levels": {}}
	practice["seed"] = int(field["seed"]) & SeededRng.MASK_32
	error = main.open_battle(practice, BattleView.Mode.PRACTICE)
	check(error == "" and main.battle != null and main.battle.field.palette.home
		and main.battle.field.terrain.mesh.surface_get_material(0) == MaterialKit.terrain(),
		"a practice raid stands in the home's colours: '%s'" % error)
	if main.battle != null:
		say("raid_terrain: practice landscape hash %d (seed %d)" % [_hash(main.battle.field), int(practice["seed"])])
		check(main.battle.field.biome.kind == "home" and main.battle.field.liquid == null,
			"a practice raid stands on the home's land")
		await _leave(main)
		var rival := OutpostGenerator.battle_setup(field, ARMY, levels)
		error = main.open_battle(rival, BattleView.Mode.PRACTICE, {"epoch": state.sector.epoch, "index": 0})
		var view: BattleView = main.battle
		check(error == "" and view != null and view.rival, "the outpost's battle opens as a rival colony: '%s'" % error)
		if view != null:
			var wanted := GroundPalette.of_planet(int(field["seed"]))
			var material := view.field.terrain.mesh.surface_get_material(0)
			check(not view.field.palette.home and _same(view.field.palette, wanted) and material != MaterialKit.terrain()
				and home.terrain.mesh.surface_get_material(0) == MaterialKit.terrain(),
				"the rival battle stands on its target planet's palette, on a terrain material of its own")
			check(view.field.biome.kind == PlanetModels.body_kind(int(field["seed"])) and main.battle.field != null,
				"the rival battle's land is its planet's kind (%s)" % view.field.biome.kind)
			await _leave(main)

	var picks := _picks(kinds)
	for k: int in picks.size():
		await _shoot(main, catalog, field, levels, k, picks[k])
	say("raid_terrain: a battle opens in %.1f ms on a planet, a rival colony (median of %d), %.1f ms at home, a practice (%s)"
		% [_median(_planet_opens), _planet_opens.size(), _median(_home_opens), _home_opens])
	await _check_opening(main, field, levels, kinds)
	_sheet(_tiles, "sheet.png")
	_sheet(_land_tiles, "land.png")
	_sheet(_field_tiles, "field.png")


## No kind but the crater worlds (CRATER_KINDS) draws a bowl, ring or pit in its ground: its atlas
## (Biome.atlas) is read for bowls, points where the surface's lean, BOWL_STENCIL pixels either side,
## falls by more than BOWL_DROP along both x and y (a bowl leans in from all round; a pebble, a
## plate or a leaf leans out), every BOWL_STEP pixels. The home's field texture has them (the check
## would see one); the crater kinds may.
func _check_atlases(kinds: Dictionary) -> void:
	var counts := {Biome.CRATERS: _bowls(Biome.CRATERS)}
	var bad := PackedStringArray()
	for kind: String in kinds:
		var atlas := Biome.of_planet(int(kinds[kind][0])).atlas
		if not counts.has(atlas):
			counts[atlas] = _bowls(atlas)
		if not CRATER_KINDS.has(kind) and int(counts[atlas]) > 0:
			bad.append("%s (%s: %d)" % [kind, atlas.get_file(), int(counts[atlas])])
	say("raid_terrain: bowls in the atlases: %s" % [counts])
	check(int(counts[Biome.CRATERS]) > 0 and bad.is_empty(),
		"only the crater worlds' ground has bowls, rings or pits (the home's atlas %d; others: %s)"
		% [int(counts[Biome.CRATERS]), ", ".join(bad)])


## The bowl points (_check_atlases) in the atlas at `path`.
func _bowls(path: String) -> int:
	var image: Image = load(path)
	var size := image.get_size()
	var found := 0
	for y: int in range(BOWL_STENCIL, size.y - BOWL_STENCIL, BOWL_STEP):
		for x: int in range(BOWL_STENCIL, size.x - BOWL_STENCIL, BOWL_STEP):
			var across := image.get_pixel(x + BOWL_STENCIL, y).r - image.get_pixel(x - BOWL_STENCIL, y).r
			var down := image.get_pixel(x, y + BOWL_STENCIL).g - image.get_pixel(x, y - BOWL_STENCIL).g
			if across < -BOWL_DROP and down < -BOWL_DROP:
				found += 1
	return found


## A planet's battle opens about as fast as a practice raid on the home's land, the two opened in
## turn OPENINGS times each under the same conditions (one of each kind's first planet in turn), the
## field's outpost defending, main.open_battle timed, the medians compared (OPEN_SHARE, OPEN_SLACK).
func _check_opening(main: MainScript, field: Dictionary, levels: Dictionary, kinds: Dictionary) -> void:
	var homes := PackedFloat32Array()
	var planets := PackedFloat32Array()
	var seeds: Array[int] = []
	for kind: String in kinds:
		seeds.append(int(kinds[kind][0]))
	for k: int in OPENINGS * 2:
		var setup := OutpostGenerator.battle_setup(field, ARMY, levels)
		var planet := k % 2 == 1
		setup["seed"] = seeds[(k / 2) % seeds.size()] if planet else int(setup["seed"]) & SeededRng.MASK_32
		var began := Time.get_ticks_usec()
		var error := main.open_battle(setup, BattleView.Mode.PRACTICE, {"epoch": 0, "index": 0} if planet else {})
		var took := (Time.get_ticks_usec() - began) / 1000.0
		if error != "" or main.battle == null:
			continue
		if planet:
			planets.append(took)
		else:
			homes.append(took)
		await frames(2)
		await _leave(main)
	check(_median(planets) <= _median(homes) * OPEN_SHARE + OPEN_SLACK,
		"a planet's battle opens about as fast as the home's, opened in turn: %.1f ms against %.1f ms (medians of %s and %s)"
		% [_median(planets), _median(homes), planets, homes])


## A planet's land builds about as fast as the home's: BUILDS home landscapes and one of each kind
## (its first seed) in turn, BaseView.setup timed, the medians compared (OPEN_SHARE, OPEN_SLACK).
func _check_build_time(catalog: Catalog, seed_value: int, kinds: Dictionary) -> void:
	var homes := PackedFloat32Array()
	var planets := PackedFloat32Array()
	var seeds: Array[int] = []
	for kind: String in kinds:
		seeds.append(int(kinds[kind][0]))
	for k: int in maxi(BUILDS, seeds.size()) * 2:
		var view := BaseView.new()
		var began := Time.get_ticks_usec()
		if k % 2 == 1:
			var s: int = seeds[(k / 2) % seeds.size()]
			view.setup(catalog.grid_size, s, GroundPalette.of_planet(s), Biome.of_planet(s))
		else:
			view.setup(catalog.grid_size, seed_value)
		var took := (Time.get_ticks_usec() - began) / 1000.0
		if k % 2 == 1:
			planets.append(took)
		else:
			homes.append(took)
		view.free()
	check(_median(planets) <= _median(homes) * OPEN_SHARE + OPEN_SLACK,
		"a planet's landscape builds about as fast as the home's: %.1f ms against %.1f ms (medians of %s and %s)"
		% [_median(planets), _median(homes), planets, homes])


## The rule over SCAN seeds' palettes (GroundPalette.of_planet) and PLAYER_HUES players' (of_player): each checked as the header says,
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
	for seed_value: int in range(1, SCAN + PLAYER_HUES + 1):
		var player := seed_value > SCAN
		var palette := GroundPalette.of_player(RaidTargets.player_hue("user-%d" % seed_value)) if player \
			else GroundPalette.of_planet(seed_value)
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
	say("raid_terrain: over %d planets and %d players' the ground roles run L %.3f to %.3f (hulls %.3f, ink %.3f); the mask keeps %.2f of the home's contrast at worst"
		% [SCAN, PLAYER_HUES, low, high, MaterialKit.HULL_LIGHT.ok_hsl_l, MaterialKit.INK.ok_hsl_l, worst_mask])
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
		view.setup(catalog.grid_size, s, GroundPalette.of_planet(s), Biome.of_planet(s))
		hashes.append(_hash(view))
		fields.append(view)
	check(hashes[0] == hashes[1] and _same(fields[0].palette, fields[1].palette),
		"the same target gives the same landscape twice (%d)" % hashes[0])
	check(hashes[2] != hashes[0] and fields[2].mesas != fields[0].mesas and fields[2].palette.field != fields[0].palette.field,
		"another target gives another landscape (%d against %d)" % [hashes[2], hashes[0]])
	check(_hash(home) == before, "the base's landscape is unchanged by them")
	for view: BaseView in fields:
		view.free()


## The first KIND_SEEDS seeds of each kind, from 1 up, by kind.
func _kind_seeds() -> Dictionary:
	var kinds := {}
	for name: String in PlanetModels.Builders.BODY_NAMES:
		kinds[name] = []
	var seed_value := 1
	var full := 0
	while full < kinds.size():
		var kind := PlanetModels.body_kind(seed_value)
		var seeds: Array = kinds[kind]
		if seeds.size() < KIND_SEEDS:
			seeds.append(seed_value)
			if seeds.size() == KIND_SEEDS:
				full += 1
		seed_value += 1
	return kinds


## Each kind's land over its KIND_SEEDS seeds: its biome the planet's kind; the land within
## LAND_TRIANGLES of the home's triangles; nothing on the field or its border (no scenery or liquid
## vertex within the kerb's outer face, the ground flat out to TERRAIN_FLAT all round); and two
## planets of a kind standing on different land. Each kind's triangles and build time logged.
func _check_kinds(catalog: Catalog, kinds: Dictionary, home_cost: Vector2i) -> void:
	var half := Vector2(catalog.grid_size) * 0.5
	var bad := PackedStringArray()
	var worst_props := 1.0
	var most_triangles := 0
	var phased := 0
	for kind: String in kinds:
		var hashes: Array[int] = []
		for seed_value: int in kinds[kind]:
			var view := BaseView.new()
			var began := Time.get_ticks_usec()
			view.setup(catalog.grid_size, seed_value, GroundPalette.of_planet(seed_value), Biome.of_planet(seed_value))
			var took := (Time.get_ticks_usec() - began) / 1000.0
			var cost := _cost(view)
			hashes.append(_hash(view))
			worst_props = minf(worst_props, float(view.prop_spots.size()) / maxf(1.0, _asked(view)))
			most_triangles = maxi(most_triangles, cost.x)
			if seed_value == int(kinds[kind][0]):
				say("raid_terrain: %s %d: %d triangles, %d surfaces, %d props, built in %.1f ms" % [kind, seed_value, cost.x,
					cost.y, view.prop_spots.size(), took])
			if view.biome.kind != kind:
				bad.append("%d is %s, not %s" % [seed_value, view.biome.kind, kind])
			if cost.x > home_cost.x * LAND_TRIANGLES:
				bad.append("%s %d: %d triangles" % [kind, seed_value, cost.x])
			var inside := _inside(view, half + Vector2.ONE * (BaseView.CURB_GAP + BaseView.CURB_WIDTH))
			if inside != "":
				bad.append("%s %d: %s" % [kind, seed_value, inside])
			# Its props: at least PROPS_PLACED of those asked for stand, none of the tall ones in the
			# field's corner nearest the camera.
			# Its animated props' parts run phases of their own copy by copy (merged, they share a clock).
			var phases := _animated_phases(view)
			if phases.x > 0 and phases.y < mini(phases.x, PHASES_LEAST):
				bad.append("%s %d: %d animated parts' vertices in only %d phases" % [kind, seed_value, phases.x, phases.y])
			phased = maxi(phased, phases.y)
			var asked := _asked(view)
			if view.prop_spots.size() < asked * PROPS_PLACED:
				bad.append("%s %d: %d of %d props placed" % [kind, seed_value, view.prop_spots.size(), asked])
			for spot: Vector4 in view.prop_spots:
				var role := SceneryModels.role_of(SceneryModels.props_of(kind)[int(spot.w)])
				var out := Vector2(maxf(absf(spot.x) - half.x, 0.0), maxf(absf(spot.y) - half.y, 0.0)).length()
				if role <= SceneryModels.Role.MID and spot.x > 0.0 and spot.y > 0.0 and out < BaseView.NEAR_CORNER:
					bad.append("%s %d: a tall prop in the near corner at (%.1f, %.1f)" % [kind, seed_value, spot.x, spot.y])
					break
			# Round the field's edge, 0.95 TERRAIN_FLAT out: along each side, and off each corner.
			for k: int in 64:
				var turn := TAU * k / 64.0
				var at := Vector2(cos(turn), sin(turn))
				at = at / maxf(absf(at.x), absf(at.y)) * half
				var out := Vector2(signf(at.x) if absf(at.x) >= half.x - 0.01 else 0.0,
					signf(at.y) if absf(at.y) >= half.y - 0.01 else 0.0).normalized()
				at += out * BaseView.TERRAIN_FLAT * 0.95
				if view.terrain_height(at.x, at.y) != 0.0:
					bad.append("%s %d: the ground at %s is %.2f high" % [kind, seed_value, at, view.terrain_height(at.x, at.y)])
					break
			view.free()
		if hashes.size() > 1 and hashes[0] == hashes[1]:
			bad.append("%s: two planets on the same land" % kind)
	say("raid_terrain: over %d planets a kind, the fewest props placed %.2f of those asked, the most triangles %d, the most phases among animated props %d"
		% [KIND_SEEDS, worst_props, most_triangles, phased])
	check(bad.is_empty(), "every kind's land is its own, within %d%% of the home's triangles, off the field and different per planet (%s)"
		% [roundi(LAND_TRIANGLES * 100.0 - 100.0), ", ".join(bad.slice(0, 8))])


## The vertices of `view`'s props' body that animate (BOB, PULSE, BLINK, FLICKER, JITTER), and how
## many distinct phases (the colour's alpha byte) they carry, as (vertices, phases).
static func _animated_phases(view: BaseView) -> Vector2i:
	if view.props == null:
		return Vector2i.ZERO
	var arrays := view.props.mesh.surface_get_arrays(0)
	var flags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var seen := {}
	var count := 0
	for k: int in flags.size():
		if int(flags[k].y) & ANIMATED != 0:
			count += 1
			seen[roundi(colors[k].a * 255.0)] = true
	return Vector2i(count, seen.size())


## How many props `view`'s biome asks for, all its kind's together.
static func _asked(view: BaseView) -> int:
	var asked := 0
	for count: int in view.biome.props:
		asked += count
	return asked


## Which of `view`'s rocks', outcrops', liquid's and props' vertices lie inside the rectangle `reach` either
## way of the centre, "" when none does.
func _inside(view: BaseView, reach: Vector2) -> String:
	var names := ["rocks", "outcrops", "liquid", "props"]
	var instances: Array[MeshInstance3D] = [view.rocks, view.outcrops, view.liquid, view.props]
	for i: int in instances.size():
		var instance := instances[i]
		if instance == null or instance.mesh == null:
			continue
		for s: int in instance.mesh.get_surface_count():
			var vertices: PackedVector3Array = instance.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for vertex: Vector3 in vertices:
				if absf(vertex.x) < reach.x - 0.001 and absf(vertex.z) < reach.y - 0.001:
					return "%s at %s" % [names[i], vertex]
	return ""


## The planets shot: the home, each kind's first SHOT_SEEDS seeds, then the extremes over SCAN
## seeds, as (seed, what).
func _picks(kinds: Dictionary) -> Array[Array]:
	var picks: Array[Array] = [[0, "home"]]
	for kind: String in kinds:
		for k: int in SHOT_SEEDS:
			picks.append([int(kinds[kind][k]), "%s-%d" % [kind, k + 1]])
	var best := {"reddest": [0, -1.0], "palest": [0, -1.0], "darkest": [0, -1.0], "most-saturated": [0, -1.0],
		"greenest": [0, -1.0]}
	var red := GroundPalette.MASK_RED.ok_hsl_h
	for seed_value: int in range(1, SCAN + 1):
		var ground: Color = PlanetModels.ground_colours(seed_value)[0]
		var near_red := 1.0 - absf(angle_difference(ground.ok_hsl_h * TAU, red * TAU)) / PI
		var near_green := 1.0 - absf(angle_difference(ground.ok_hsl_h * TAU, RIVAL_GREEN_HUE * TAU)) / PI
		var scores := {"reddest": near_red * near_red * ground.ok_hsl_s, "palest": ground.ok_hsl_l,
			"darkest": 1.0 - ground.ok_hsl_l, "most-saturated": ground.ok_hsl_s,
			"greenest": near_green * near_green * ground.ok_hsl_s}
		for what: String in scores:
			if float(scores[what]) > float(best[what][1]):
				best[what] = [seed_value, float(scores[what])]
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
	var error := main.open_battle(setup, BattleView.Mode.PRACTICE, {} if home else {"epoch": 0, "index": 0})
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
	# The land itself, wide, with no HUD over it: the home's and each kind's first planet's.
	if home or what.ends_with("-1"):
		main.battle_hud.visible = false
		frame_world(main, LAND_ZOOM, LAND_FOCUS)
		await frames(6)
		await screenshot("land-%s" % what.trim_suffix("-1"))
		var land := main.get_viewport().get_texture().get_image()
		land.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		_land_tiles.append(land)
		# And the field itself, close, at its corner by the land.
		frame_world(main, FIELD_ZOOM, FIELD_FOCUS)
		await frames(6)
		await screenshot("field-%s" % what.trim_suffix("-1"))
		var ground := main.get_viewport().get_texture().get_image()
		ground.resize(TILE.x, TILE.y, Image.INTERPOLATE_LANCZOS)
		_field_tiles.append(ground)
		main.battle_hud.visible = true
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
func _sheet(tiles: Array[Image], file: String) -> void:
	if tiles.is_empty():
		return
	var rows := (tiles.size() + COLUMNS - 1) / COLUMNS
	var sheet := Image.create(TILE.x * COLUMNS, TILE.y * rows, false, tiles[0].get_format())
	for k: int in tiles.size():
		sheet.blit_rect(tiles[k], Rect2i(Vector2i.ZERO, TILE), Vector2i(k % COLUMNS, k / COLUMNS) * TILE)
	var path := harness.out_dir.path_join(file)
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
	for instance: MeshInstance3D in [view.terrain, view.rocks, view.outcrops, view.liquid, view.props]:
		# A planet may stand no rocks or outcrops, and the home has no liquid: their parts are left out.
		if instance == null or instance.mesh.get_surface_count() == 0:
			continue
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


## The landscape's triangles and surfaces: the terrain's, the rocks', the outcrops' and the
## perimeter's, bodies and outlines, the liquid's and the props'.
func _cost(view: BaseView) -> Vector2i:
	var triangles := 0
	var surfaces := 0
	for instance: MeshInstance3D in [view.terrain, view.terrain_outline, view.rocks, view.rocks_outline,
			view.outcrops, view.outcrops_outline, view.boundary, view.boundary_outline, view.liquid, view.props,
			view.props_outline]:
		if instance == null or instance.mesh == null:
			continue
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
