extends HarnessScenario
## A planet's liquids round its land (docs/reference/art-style.md, **A planet's land**,
## **Liquids**): the water of an ocean world's sea, a jungle's streams and a fungal world's spore
## pools, and a gas giant's cloud sea, each land built as a battle on its planet builds it
## (BaseView.setup with the planet's palette and biome) in the base's place, the HUD hidden.
##
## Checked, headless too: every liquid is one surface on liquid.gdshader with the water's marks (a
## cloud sea's, its deep), the home has none; a gas giant stands a cloud sea (_check_sea: the
## catalog's sheet at its size, the sea's picture), and no other land one.
##
## Rendered, for SEEDS and the hardest seas and skies over SCAN seeds (the most orange sea, the
## pinkest, the darkest, the palest giant), the animation clock held at CLOCK, the camera's scene
## bottom the land's: the land at the game's widest view, its camera's widest zoom
## (IsoCamera.MAX_ZOOM_SIZE) at the corner of its bounds away from it ("wide-<kind>-<seed>"), at that
## zoom over the field ("normal-…"), close on the nearest wet ground or the shelf's edge ("close-…");
## on a giant, the sea is on the screen by then and its top clouds' layout is read back
## (_check_layout): the cloud covers COVER of the sea, and no top stands over the land's level;
## then, the clock running, a strip of STRIP frames STRIP_MS apart on the last close view for the
## first ocean and the first giant ("strip-…"). In each of those views and at the widest zoom at
## each corner of the bounds, the sky is swapped for VOID for a frame and its pixels counted: at most
## VOID_PIXELS in all, so nothing a player can reach looks through the land into the void. Then the
## budget (_budget).

const SEEDS: Array[int] = [7, 8, 13, 30, 11, 6]
const SCAN := 600
const CLOCK := 10.0
const NORMAL := 44.0
const CLOSE := 16.0
const STRIP := 8
const STRIP_MS := 300
## The catalog's sheet's size, and the share of a cloud sea its top clouds cover, least and most
## (every planet is dealt the same number of pieces; what they cover varies with their overlaps).
const SHEET := Vector2i(4096, 3072)
const COVER := Vector2(0.4, 0.6)
## The budget (_budget) and its frames.
const DRAW_SLACK := 6
const SEA_PRIMITIVES := 64
const FRAME_SHARE := 1.5
const COST_SETTLE := 20
const COST_FRAMES := 120
const BUDGET_ROUNDS := 7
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
		var wanted := 1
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
			_check_sea(view, kind, seed_value)
		else:
			check(view.cloud_sea == null, "%s %d: no cloud sea" % [kind, seed_value])
		if harness.headless:
			view.free()
			continue
		main.remove_child(main.base_view)
		main.add_child(view)
		main.camera.scene_bottom = view.scene_bottom()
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
		if view.cloud_sea != null:
			_check_layout(view, kind, seed_value)
		var seen := 0
		for where: String in void_at:
			seen += int(void_at[where])
		check(seen <= VOID_PIXELS, "%s %d: no void shows past the land at any view the battle's camera reaches (%s)"
			% [kind, seed_value, void_at])
		release_clock()
		if (kind == "ocean" or kind == "giant") and not stripped.has(kind):
			stripped[kind] = true
			await strip("strip-%s-%d" % [kind, seed_value], STRIP, STRIP_MS)
		main.camera.scene_bottom = IsoCamera.SCENE_BOTTOM
		main.remove_child(view)
		view.free()
		main.add_child(main.base_view)
	if not harness.headless:
		await _budget(main, seeds)


## The budget, after the shots (so measuring changes none): the home, the first ocean of `seeds` and
## each giant at the widest view, BUDGET_ROUNDS rounds of a COST_FRAMES window each in turn (so the
## machine's drift falls on all alike), each one's median window taken: a giant's draw calls
## DRAW_SLACK over the ocean's at most, its primitives SEA_PRIMITIVES over the ocean's at most (its
## sea is flat pictures, a few triangles each), and, in a shown run only (a hidden window's frames
## are never presented, so their times are not the game's), its frame time FRAME_SHARE of the
## ocean's at most. Vsync is off and the frame rate uncapped while it measures.
func _budget(main: MainScript, seeds: Array[int]) -> void:
	var names: Array[String] = ["home"]
	var views: Array[Node3D] = [main.base_view]
	for seed_value: int in seeds:
		var kind := PlanetModels.body_kind(seed_value)
		if kind == "giant" or (kind == "ocean" and not names.has("ocean")):
			var view := BaseView.new()
			view.setup(main.catalog.grid_size, seed_value, GroundPalette.of_planet(seed_value), Biome.of_planet(seed_value))
			names.append("ocean" if kind == "ocean" else "giant %d" % seed_value)
			views.append(view)
	var vsync := DisplayServer.window_get_vsync_mode()
	var cap := Engine.max_fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var bounds: Rect2 = main.camera.bounds
	var counts: Array[Vector2i] = []
	var times: Array[PackedFloat32Array] = []
	for k: int in views.size():
		counts.append(Vector2i.ZERO)
		times.append(PackedFloat32Array())
	main.remove_child(main.base_view)
	for round_no: int in BUDGET_ROUNDS:
		for k: int in views.size():
			var view := views[k]
			main.add_child(view)
			main.camera.scene_bottom = (view as BaseView).scene_bottom()
			frame_world(main, IsoCamera.MAX_ZOOM_SIZE, Vector3(bounds.position.x, 0, bounds.position.y))
			await frames(COST_SETTLE)
			if round_no == 0:
				counts[k] = Vector2i(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
					int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
			var began := Time.get_ticks_usec()
			await frames(COST_FRAMES)
			times[k].append((Time.get_ticks_usec() - began) / 1000.0 / COST_FRAMES)
			main.remove_child(view)
	main.camera.scene_bottom = IsoCamera.SCENE_BOTTOM
	main.add_child(main.base_view)
	DisplayServer.window_set_vsync_mode(vsync)
	Engine.max_fps = cap
	var ocean := names.find("ocean")
	for k: int in views.size():
		var sorted := times[k].duplicate()
		sorted.sort()
		var median := sorted[sorted.size() / 2]
		say("raid_liquids: budget, %s: %d draw calls, %d primitives, %.2f ms a frame (median of %s)" % [names[k],
			counts[k].x, counts[k].y, median, Array(sorted).map(func(t: float) -> String: return "%.2f" % t)])
		times[k] = PackedFloat32Array([median])
	for k: int in views.size():
		if names[k].begins_with("giant") and ocean >= 0:
			var timed := harness.hide_window or times[k][0] <= times[ocean][0] * FRAME_SHARE
			check(counts[k].x <= counts[ocean].x + DRAW_SLACK and counts[k].y <= counts[ocean].y + SEA_PRIMITIVES and timed,
				"%s: within the budget (%d draws against the ocean's %d, %d primitives against the ocean's %d, %.2f ms against the ocean's %.2f%s)"
				% [names[k], counts[k].x, counts[ocean].x, counts[k].y, counts[ocean].y, times[k][0], times[ocean][0],
				", not judged: the window is hidden" if harness.hide_window else ""])
	for k: int in range(1, views.size()):
		views[k].free()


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


## A cloud sea: the catalog its top clouds are laid out from at its size, and the picture its walk
## is drawn into, kept finely (half-float).
func _check_sea(view: BaseView, kind: String, seed_value: int) -> void:
	var sea := view.cloud_sea
	if sea == null:
		check(false, "%s %d: a cloud sea" % [kind, seed_value])
		return
	var sheet: Texture2D = load(CloudSea.PIECE_SHEET)
	var size := Vector2i.ZERO if sheet == null else Vector2i(sheet.get_size())
	check(size == SHEET and sea.picture != null and sea.picture.use_hdr_2d,
		"%s %d: a cloud sea, its catalog's sheet %s (%s wanted), its picture kept finely" % [kind, seed_value, size, SHEET])


## A cloud sea's top clouds, from their layout read back (rendered runs): the sea is on the screen,
## the cloud covers between COVER's two shares of it, and no top stands over the land's level (the
## mock-up's heights lie CloudSea.SINK over the game's), so no cloud hides the land's edge. Every
## fourth texel each way is read.
func _check_layout(view: BaseView, kind: String, seed_value: int) -> void:
	var sea := view.cloud_sea
	check(sea.shown(), "%s %d: the cloud sea's pictures are drawn and it is on the screen" % [kind, seed_value])
	var picture := sea.layout_image()
	var read := 0
	var cloud := 0
	var highest := -INF
	for j: int in range(0, picture.get_height(), 4):
		for i: int in range(0, picture.get_width(), 4):
			var texel := picture.get_pixel(i, j)
			var top := texel.r + texel.g
			read += 1
			if top > texel.b + texel.a:
				cloud += 1
				highest = maxf(highest, top - CloudSea.SINK)
	var cover := float(cloud) / maxi(read, 1)
	say("raid_liquids: %s %d: its top clouds cover %.1f%% of the sea, the highest top at %.2f" % [kind, seed_value,
		cover * 100.0, highest])
	check(cover >= COVER.x and cover <= COVER.y, "%s %d: its top clouds cover %.0f%% of the sea (%.0f%% to %.0f%% wanted)"
		% [kind, seed_value, cover * 100.0, COVER.x * 100.0, COVER.y * 100.0])
	check(highest < 0.0, "%s %d: no top cloud stands over the land's level (the highest at %.2f)" % [kind, seed_value, highest])
