extends HarnessScenario
## A planet's liquids round its land (docs/reference/art-style.md, **A planet's land**,
## **Liquids**): the water of an ocean world's sea, a jungle's streams and a fungal world's spore
## pools, and a gas giant's cloud sea, each land built as a battle on its planet builds it
## (BaseView.setup with the planet's palette and biome) in the base's place, the HUD hidden.
##
## Checked, headless too: every liquid is one surface on liquid.gdshader with the water's marks (a
## cloud sea's, its deep), the home has none; a gas giant stands a cloud sea (_check_sea: the
## catalog's sheet at its size, the sea's picture), and no other land one. A headless run draws
## nothing, so the sea itself (its pictures, its colours, its place on the screen) is checked only
## rendered.
##
## Rendered, for SEEDS and the hardest seas and skies over SCAN seeds (the most orange sea, the
## pinkest, the darkest, the palest giant), the animation clock held at CLOCK, the camera's scene
## bottom the land's: the land at the game's widest view, its camera's widest zoom
## (IsoCamera.MAX_ZOOM_SIZE) at the corner of its bounds away from it ("wide-<kind>-<seed>"), at that
## zoom over the field ("normal-…"), close on the nearest wet ground or, on a giant, on the sea
## SEA_OUT past the shelf's edge ("close-…"; the camera's bounds are let out for it, so it is nearer
## the clouds than a player comes, to see them and their motion); on a giant, the wide view is taken once more with the
## sea hidden and the two compared (_check_screen: the sea changes SEA_SHARE of the screen at least,
## and LIT_SHARE of the screen at least is the top clouds' lit tone), and its top clouds' layout is
## read back (_check_layout): the cloud covers COVER of the sea, and no top stands over the land's
## level; then, the clock running, a strip of STRIP frames STRIP_MS apart on the last close view for
## the first ocean and the first giant ("strip-…"), the giant's of its clouds sliding; and a giant's
## sea is then freed and the video memory it gives back counted: SEA_MEMORY at most (_check_memory). In each of those views and at the widest zoom at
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
## (the pieces are dealt, so planets differ little: by where the masses fall and how pieces overlap).
const SHEET := Vector2i(4096, 3072)
const COVER := Vector2(0.4, 0.6)
## The most textures a canvas shader is handed (measured on the development Mac).
const WALK_TEXTURES := 8
## A giant's close view: how far past the shelf's edge it looks, and how far the camera's bounds are
## let out for it. Its wide view (_check_screen): the
## least share of the screen the sea changes, how far a channel must differ (of 255) to count, the
## least share of the screen in the top clouds' lit tone, and how near a channel must be to count.
const SEA_OUT := 10.0
const SEA_REACH := 60.0
const SEA_SHARE := 0.2
const SEA_DIFFERS := 8
const LIT_SHARE := 0.02
const LIT_NEAR := 6
## The budget (_budget) and its frames: a giant's draw calls over the ocean's, and the draw calls and
## primitives its sea may add to its own frame.
const DRAW_SLACK := 6
const SEA_DRAWS := 2
const SEA_PRIMITIVES := 8
## The most video memory a cloud sea's pictures may hold once made, in megabytes by the engine's
## count, at the harness's 1280 by 720 (66 as built; 147 when every picture was a SubViewport).
const SEA_MEMORY := 80.0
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
		if view.cloud_sea != null:
			await _check_screen(main, view, kind, seed_value)
		for corner: Vector2 in [bounds.position, Vector2(bounds.end.x, bounds.position.y), bounds.end,
				Vector2(bounds.position.x, bounds.end.y)]:
			frame_world(main, IsoCamera.MAX_ZOOM_SIZE, Vector3(corner.x, 0, corner.y))
			await frames(3)
			void_at["corner %s" % corner] = await _void_pixels(main)
		frame_world(main, NORMAL, Vector3(4, 0, 6))
		await frames(4)
		await screenshot("normal-%s-%d" % [kind, seed_value])
		void_at["normal"] = await _void_pixels(main)
		var wet := _nearest_wet(view) if view.cloud_sea == null else _at_sea(view)
		if view.cloud_sea != null:
			main.camera.bounds = bounds.grow(SEA_REACH)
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
		if view.cloud_sea != null:
			await _check_memory(view, kind, seed_value)
		main.camera.scene_bottom = IsoCamera.SCENE_BOTTOM
		main.camera.bounds = bounds
		main.remove_child(view)
		view.free()
		main.add_child(main.base_view)
	if not harness.headless:
		await _budget(main, seeds)


## The budget, after the shots (so measuring changes none): the home, the first ocean of `seeds` and
## each giant at the widest view, BUDGET_ROUNDS rounds of a COST_FRAMES window each in turn (so the
## machine's drift falls on all alike), each one's median window taken: a giant's draw calls
## DRAW_SLACK over the ocean's at most; what its sea adds to its own frame (the frame with the sea
## shown against hidden, its pictures drawn either way) SEA_DRAWS draw calls and SEA_PRIMITIVES
## primitives at most (the sea is one quad); and, in a shown run only (a hidden window's frames are
## never presented, so their times are not the game's), its frame time FRAME_SHARE of the ocean's
## at most. Vsync is off and the frame rate uncapped while it measures.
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
	var bare: Array[Vector2i] = []
	var times: Array[PackedFloat32Array] = []
	for k: int in views.size():
		counts.append(Vector2i.ZERO)
		bare.append(Vector2i.ZERO)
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
				counts[k] = _frame_counts()
				var sea := (view as BaseView).cloud_sea
				if sea != null:
					sea.visible = false
					await frames(3)
					bare[k] = _frame_counts()
					sea.visible = true
					await frames(3)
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
			var adds := counts[k] - bare[k]
			check(counts[k].x <= counts[ocean].x + DRAW_SLACK and adds.x <= SEA_DRAWS and adds.y <= SEA_PRIMITIVES and timed,
				"%s: within the budget (%d draws against the ocean's %d, its sea adding %d draws and %d primitives to its frame, %.2f ms against the ocean's %.2f%s)"
				% [names[k], counts[k].x, counts[ocean].x, adds.x, adds.y, times[k][0], times[ocean][0],
				", not judged: the window is hidden" if harness.hide_window else ""])
	for k: int in range(1, views.size()):
		views[k].free()


## The frame's draw calls and primitives.
static func _frame_counts() -> Vector2i:
	return Vector2i(int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))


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


## A point out on a cloud sea, SEA_OUT past the shelf's edge at least: the nearest to the field.
static func _at_sea(view: BaseView) -> Vector3:
	var at := Vector3(-40, 0, -40)
	var best := INF
	for x: int in range(-60, 61, 2):
		for z: int in range(-60, 61, 2):
			if view.shore_out(x, z) >= SEA_OUT and Vector2(x, z).length() < best:
				best = Vector2(x, z).length()
				at = Vector3(x, 0, z)
	return at


## A cloud sea on the screen, at the view the camera stands at: the frame with the sea against the
## frame with it hidden (the deep then shows where it was). The sea changes SEA_SHARE of the screen
## at least, so its quad draws and what it draws is not the deep; and LIT_SHARE of the screen at
## least is within LIT_NEAR of the top clouds' lit tone as CloudSea mixes it, so the walk paints the
## palette's colours and the screen shows them as given.
func _check_screen(main: MainScript, view: BaseView, kind: String, seed_value: int) -> void:
	var sea := view.cloud_sea
	check(sea.shown(), "%s %d: the cloud sea's pictures are drawn and it is on the screen" % [kind, seed_value])
	var with_sea := main.get_viewport().get_texture().get_image()
	with_sea.convert(Image.FORMAT_RGBA8)
	sea.visible = false
	await frames(2)
	var without := main.get_viewport().get_texture().get_image()
	without.convert(Image.FORMAT_RGBA8)
	sea.visible = true
	await frames(2)
	var lit := view.palette.liquid_shallow.lerp(Color.WHITE, CloudSea.PALE_WHITE)
	var a := with_sea.get_data()
	var b := without.get_data()
	var changed := 0
	var toned := 0
	for i: int in range(0, a.size(), 4):
		if absi(a[i] - b[i]) > SEA_DIFFERS or absi(a[i + 1] - b[i + 1]) > SEA_DIFFERS or absi(a[i + 2] - b[i + 2]) > SEA_DIFFERS:
			changed += 1
		if absi(a[i] - lit.r8) <= LIT_NEAR and absi(a[i + 1] - lit.g8) <= LIT_NEAR and absi(a[i + 2] - lit.b8) <= LIT_NEAR:
			toned += 1
	var pixels := maxi(a.size() / 4, 1)
	check(float(changed) / pixels >= SEA_SHARE and float(toned) / pixels >= LIT_SHARE,
		"%s %d: the cloud sea shows at the widest view (it changes %.0f%% of the screen, %.0f%% at least; %.1f%% in its lit tone, %.0f%% at least)"
		% [kind, seed_value, 100.0 * changed / pixels, SEA_SHARE * 100.0, 100.0 * toned / pixels, LIT_SHARE * 100.0])


## A cloud sea's video memory: what the engine's count of texture memory falls by when the sea is
## freed (the last thing done with this land), SEA_MEMORY megabytes at most.
func _check_memory(view: BaseView, kind: String, seed_value: int) -> void:
	await frames(2)
	var held := Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)
	view.cloud_sea.free()
	view.cloud_sea = null
	await frames(2)
	var megabytes := (held - Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) / 1048576.0
	check(megabytes > 1.0 and megabytes <= SEA_MEMORY, "%s %d: its cloud sea's pictures hold %.1f MB of video memory (%.0f at most)"
		% [kind, seed_value, megabytes, SEA_MEMORY])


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


## A cloud sea: the catalog its top clouds are laid out from at its size, the picture its walk is
## drawn into, kept finely (half-float), and the walk's shader within WALK_TEXTURES textures: this
## renderer hands a canvas shader no more, and a texture past them is not bound, with no error (the
## lower layer's own shadow went unseen that way).
func _check_sea(view: BaseView, kind: String, seed_value: int) -> void:
	var sea := view.cloud_sea
	if sea == null:
		check(false, "%s %d: a cloud sea" % [kind, seed_value])
		return
	var sheet: Texture2D = load(CloudSea.PIECE_SHEET)
	var size := Vector2i.ZERO if sheet == null else Vector2i(sheet.get_size())
	check(size == SHEET and sea.picture != null and sea.picture.use_hdr_2d,
		"%s %d: a cloud sea, its catalog's sheet %s (%s wanted), its picture kept finely" % [kind, seed_value, size, SHEET])
	var textures := 0
	for uniform: Dictionary in CloudSea.WALK_SHADER.get_shader_uniform_list():
		textures += int(int(uniform["type"]) == TYPE_OBJECT)
	check(textures > 0 and textures <= WALK_TEXTURES, "%s %d: the walk's shader reads %d textures (%d at most)"
		% [kind, seed_value, textures, WALK_TEXTURES])


## A cloud sea's top clouds, from their layout read back (rendered runs): the cloud covers between
## COVER's two shares of the sea, and no top stands over the land's level (the
## mock-up's heights lie CloudSea.SINK over the game's), so no cloud hides the land's edge. Every
## fourth texel each way is read.
func _check_layout(view: BaseView, kind: String, seed_value: int) -> void:
	var sea := view.cloud_sea
	var picture := sea.layout_image()
	var read := 0
	var cloud := 0
	var highest := -INF
	for j: int in range(0, picture.get_height(), 4):
		for i: int in range(0, picture.get_width(), 4):
			var texel := picture.get_pixel(i, j)
			var top := CloudSea.top_of(texel.r8, texel.g8)
			read += 1
			if top > CloudSea.top_of(texel.b8, texel.a8):
				cloud += 1
				highest = maxf(highest, top - CloudSea.SINK)
	var cover := float(cloud) / maxi(read, 1)
	say("raid_liquids: %s %d: its top clouds cover %.1f%% of the sea, the highest top at %.2f" % [kind, seed_value,
		cover * 100.0, highest])
	check(cover >= COVER.x and cover <= COVER.y, "%s %d: its top clouds cover %.0f%% of the sea (%.0f%% to %.0f%% wanted)"
		% [kind, seed_value, cover * 100.0, COVER.x * 100.0, COVER.y * 100.0])
	check(highest < 0.0, "%s %d: no top cloud stands over the land's level (the highest at %.2f)" % [kind, seed_value, highest])
