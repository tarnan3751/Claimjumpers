extends HarnessScenario
## A planet's liquids round its land (docs/reference/art-style.md, **A planet's land**,
## **Liquids**): the water of an ocean world's sea, a jungle's streams and a fungal world's spore
## pools, and a gas giant's cloud sea, each land built as a battle on its planet builds it
## (BaseView.setup with the planet's palette and biome) in the base's place, the HUD hidden.
##
## Checked, headless too: a water kind's liquid is one surface, a cloud sea's two (its deck and the
## deck below), the home's none; every liquid surface is on liquid.gdshader with the water's marks,
## a cloud sea's with the cloud deck's too; a cloud sea stands BANKS_LEAST cloud banks or more, on
## the liquid shader, and no other land any.
##
## Rendered, for SEEDS and the hardest seas and skies over SCAN seeds (the most orange sea, the
## pinkest, the darkest, the palest giant), the animation clock held at CLOCK: the land at the game's
## widest view, its camera's widest zoom (IsoCamera.MAX_ZOOM_SIZE) at the corner of its bounds away
## from it ("wide-<kind>-<seed>"), at that zoom over the field ("normal-…"), close on the nearest wet
## ground or the shelf's edge ("close-…"), and close on the cloud bank nearest the field ("bank-…");
## then, the clock running, a strip of STRIP frames STRIP_MS apart on the last close view for the
## first ocean and the first giant ("strip-…"). In each of those views and at the widest zoom at
## each corner of the bounds, the sky is swapped for VOID for a frame and its pixels counted: at most
## VOID_PIXELS in all, so nothing a player can reach looks through the land into the void.

const SEEDS: Array[int] = [7, 8, 13, 30, 11, 6]
const SCAN := 600
const CLOCK := 10.0
const NORMAL := 44.0
const CLOSE := 16.0
const STRIP := 8
const STRIP_MS := 300
const BANKS_LEAST := 12
## The void's colour while it is counted (the sky swapped for it), and how many pixels of it a
## land's views may show in all.
const VOID := Color(1, 0, 1)
const VOID_PIXELS := 0


func run(main: MainScript) -> void:
	main.hud.visible = false
	var catalog: Catalog = main.catalog
	check(main.base_view.liquid == null, "the base has no liquid")
	var seeds: Array[int] = []
	seeds.assign(SEEDS)
	for extreme: int in _extremes():
		if not seeds.has(extreme):
			seeds.append(extreme)
	var stripped := {}
	for seed_value: int in seeds:
		var view := BaseView.new()
		view.setup(catalog.grid_size, seed_value, GroundPalette.of_planet(seed_value), Biome.of_planet(seed_value))
		var kind := PlanetModels.body_kind(seed_value)
		var wanted := 2 if view.biome.liquid == Biome.Liquid.CLOUD else 1
		var surfaces := 0 if view.liquid == null else view.liquid.mesh.get_surface_count()
		var on_shader := true
		for s: int in surfaces:
			var material := view.liquid.mesh.surface_get_material(s) as ShaderMaterial
			on_shader = on_shader and material != null and material.shader == BaseView.LIQUID_SHADER \
				and material.get_shader_parameter("marks") != null
		check(surfaces == wanted and on_shader, "%s %d: its liquid has %d surfaces on the liquid shader (%d wanted)"
			% [kind, seed_value, surfaces, wanted])
		var cloud := view.biome.liquid == Biome.Liquid.CLOUD
		if cloud:
			for s: int in surfaces:
				on_shader = on_shader and (view.liquid.mesh.surface_get_material(s) as ShaderMaterial) \
					.get_shader_parameter("clouds") != null
			on_shader = on_shader and view.cloud_banks != null \
				and (view.cloud_banks.mesh.surface_get_material(0) as ShaderMaterial).shader == BaseView.LIQUID_SHADER
		var banks := view.cloud_bank_spots.size()
		if cloud:
			check(banks >= BANKS_LEAST and on_shader, "%s %d: %d cloud banks (%d or more wanted), they and the deck on the liquid shader with the cloud deck's marks"
				% [kind, seed_value, banks, BANKS_LEAST])
		else:
			check(banks == 0 and view.cloud_banks == null, "%s %d: no cloud banks" % [kind, seed_value])
		if harness.headless:
			view.free()
			continue
		main.remove_child(main.base_view)
		main.add_child(view)
		fix_clock(CLOCK)
		# The game's widest view: its widest zoom at the corner of the camera's bounds away from it.
		var bounds: Rect2 = main.camera.bounds
		frame_world(main, IsoCamera.MAX_ZOOM_SIZE, Vector3(bounds.position.x, 0, bounds.position.y))
		await frames(5)
		await screenshot("wide-%s-%d" % [kind, seed_value])
		var void_at := {}
		void_at["wide"] = await _void_pixels(main)
		for corner: Vector2 in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end,
				Vector2(bounds.position.x, bounds.end.y)]:
			frame_world(main, IsoCamera.MAX_ZOOM_SIZE, Vector3(corner.x, 0, corner.y))
			await frames(3)
			void_at["corner %s" % corner] = await _void_pixels(main)
		frame_world(main, NORMAL, Vector3(4, 0, 6))
		await frames(4)
		await screenshot("normal-%s-%d" % [kind, seed_value])
		void_at["normal"] = await _void_pixels(main)
		var wet := _nearest_wet(view)
		frame_world(main, CLOSE, wet)
		await frames(4)
		await screenshot("close-%s-%d" % [kind, seed_value])
		void_at["close"] = await _void_pixels(main)
		if not view.cloud_bank_spots.is_empty():
			var bank := view.cloud_bank_spots[0]
			for spot: Vector3 in view.cloud_bank_spots:
				if Vector2(spot.x, spot.y).length() < Vector2(bank.x, bank.y).length():
					bank = spot
			frame_world(main, CLOSE, Vector3(bank.x, view.biome.liquid_level, bank.y))
			await frames(4)
			await screenshot("bank-%s-%d" % [kind, seed_value])
			void_at["bank"] = await _void_pixels(main)
		var seen := 0
		for where: String in void_at:
			seen += int(void_at[where])
		check(seen <= VOID_PIXELS, "%s %d: no void shows past the land at any view the battle's camera reaches (%s)"
			% [kind, seed_value, void_at])
		release_clock()
		if (kind == "ocean" or kind == "giant") and not stripped.has(kind):
			stripped[kind] = true
			await strip("strip-%s-%d" % [kind, seed_value], STRIP, STRIP_MS)
		main.remove_child(view)
		view.free()
		main.add_child(main.base_view)


## The seeds over SCAN of the most orange sea, the pinkest, the darkest, and the palest giant.
func _extremes() -> Array[int]:
	var best := {"orange": [0, -1.0], "pink": [0, -1.0], "dark": [0, -1.0], "pale": [0, -1.0]}
	for seed_value: int in range(1, SCAN + 1):
		var kind := PlanetModels.body_kind(seed_value)
		var sea: Color = PlanetModels.ground_colours(seed_value)[0]
		var scores := {}
		if kind == "ocean":
			scores["orange"] = sea.ok_hsl_s * (1.0 - absf(angle_difference(sea.ok_hsl_h * TAU, 0.16 * TAU)) / PI)
			scores["pink"] = sea.ok_hsl_s * (1.0 - absf(angle_difference(sea.ok_hsl_h * TAU, 0.97 * TAU)) / PI)
			scores["dark"] = 1.0 - sea.ok_hsl_l
		elif kind == "giant":
			scores["pale"] = sea.ok_hsl_l
		for what: String in scores:
			if float(scores[what]) > float(best[what][1]):
				best[what] = [seed_value, float(scores[what])]
	var picks: Array[int] = []
	for what: String in best:
		say("raid_liquids: the %s: seed %d" % [what, int(best[what][0])])
		picks.append(int(best[what][0]))
	return picks


## The wet ground nearest the field, past 30 out: a shore, a stream, a pool or the shelf's edge.
static func _nearest_wet(view: BaseView) -> Vector3:
	var at := Vector3(-30, 0, -26)
	var best := INF
	for x: int in range(-50, 51, 2):
		for z: int in range(-50, 51, 2):
			if view.terrain_height(x, z) < view.biome.liquid_level and maxf(absf(x), absf(z)) > 30 \
					and Vector2(x, z).length() < best:
				best = Vector2(x, z).length()
				at = Vector3(x, 0, z)
	return at


## How many pixels of the next frame show the void, the sky behind the land: the sky swapped for
## VOID while it is drawn, then put back.
func _void_pixels(main: MainScript) -> int:
	var world := main.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment
	var environment := world.environment
	var mode := environment.background_mode
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = VOID
	await frames(2)
	var image := main.get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	var data := image.get_data()
	environment.background_mode = mode
	await frames(1)
	var count := 0
	for i: int in range(0, data.size(), 4):
		if data[i] > 250 and data[i + 1] < 5 and data[i + 2] > 250:
			count += 1
	return count
