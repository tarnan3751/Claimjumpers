extends HarnessScenario
## The sky features' sheet generator (docs/reference/art-style.md, **The far features**): renders each
## far feature's model (src/game/models/sky_features.gd: the ringed worlds, the galaxies, the comets) in
## its cell of the sheet (SpaceBackdrop.feature_cell) and writes the sheet the system screen's sky draws
## them from, `assets/textures/sky_features.png` (SpaceBackdrop.FEATURE_SHEET), with a copy in the
## output directory. Rendered only, and only when asked: `tools/harness/run.sh bake_sky_features
## --rendered`; the sheet is committed with its `.import` (mipmaps on), so the game never renders one.
##
## Each picture: the model built, seen from the system camera's angle (SystemCamera) under the system's
## light (PlanetModels.SUN, the world's ambient), orthographic, in a viewport SUPERSAMPLE times the
## cell's size (MSAA on, the ink line widened to INK_PX final pixels; a far world's faded towards the
## sky by WORLD_INK_FADE), read back and scaled to the cell (Lanczos), then turned from the render's
## premultiplied alpha to straight alpha (its colour divided by its alpha), its edge colours carried
## BLEED texels out into its clear texels (the rest the sky's colour), so the sky's straight blend and
## the mipmaps never darken its edge. The animation clock is held at BAKE_CLOCK while the pictures are
## taken (fix_clock), so everything on a world that moves (its spin, its ring's drift) is photographed at
## the same phase by every bake, wherever in the run it comes. A comet's coma and tail are its glow
## (Features.comet_glow), drawn soft over its nucleus with Features.glow_material(); the glow counts in
## its triangles and its fingerprint.
##
## The bake depends on the GPU and its driver: rebaked on another machine the sheet comes out a little
## different, so it is rebaked only when a feature changes, and the change committed with it. A rendered
## bake also writes the models' fingerprint (FINGERPRINT: per picture its triangles and a hash of its
## meshes' arrays rounded, and a hash of the framing and the look) beside the sheet. Both modes check
## every model stays in its triangle budget and the committed sheet is the layout's size; headless,
## that the models are still the ones the sheet was baked from (the fingerprint matches), so an edit to
## sky_features.gd, a world's planet or the framing without a rebake fails here.

const Features := preload("res://src/game/models/sky_features.gd")

const FINGERPRINT := "res://assets/textures/sky_features_fingerprint.txt"
## The most triangles a feature's model may have. A model is drawn only here, once, into the sheet the
## sky draws its picture from, so its triangles cost the game nothing; the budget keeps a bake quick and
## a model from growing without a look at why.
const BUDGET := 3000
## The animation clock (seconds) the pictures are taken at.
const BAKE_CLOCK := 0.0
const SUPERSAMPLE := 4
## The ink line's width in the picture's final pixels.
const INK_PX := 2.6
const DISTANCE := 50.0
## How deep (texels) a picture's edge colours are carried into its clear texels; and how far a far
## world's ink line is faded towards the sky.
const BLEED := 6
## The least median light of the sheet's edge texels against their opaque neighbours'.
const EDGE_LIGHT := 0.75
const WORLD_INK_FADE := 0.55


func run(main: MainScript) -> void:
	var pictures := _pictures()
	for picture: Array in pictures:
		var triangles := _triangles(picture)
		check(triangles > 0 and triangles <= BUDGET, "the %s has %d triangles (at most %d)" % [_name(picture), triangles, BUDGET])
	var fingerprint := _fingerprint(pictures)
	if ResourceLoader.exists(SpaceBackdrop.FEATURE_SHEET):
		var sheet_now: Texture2D = load(SpaceBackdrop.FEATURE_SHEET)
		check(Vector2i(sheet_now.get_size()) == SpaceBackdrop.FEATURE_SHEET_SIZE,
			"the committed sheet is the layout's %s (%s)" % [SpaceBackdrop.FEATURE_SHEET_SIZE, sheet_now.get_size()])
		_check_layout(sheet_now.get_image(), pictures)
	else:
		check(DisplayServer.get_name() != "headless", "the sheet %s is committed" % SpaceBackdrop.FEATURE_SHEET)
	if DisplayServer.get_name() == "headless":
		var baked := FileAccess.get_file_as_string(FINGERPRINT)
		check(baked == fingerprint, "the committed sheet was baked from the sky features' models as they are (%s)"
			% ("its fingerprint matches" if baked == fingerprint else "rebake: `tools/harness/run.sh bake_sky_features --rendered`"))
		if baked != fingerprint:
			say("fingerprint now:\n%s" % fingerprint)
		say("the sheet is not baked (headless: nothing is drawn)")
		return
	var size := SpaceBackdrop.FEATURE_SHEET_SIZE
	var sheet := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(SpaceBackdrop.SPACE, 0.0))
	fix_clock(BAKE_CLOCK)
	for picture: Array in pictures:
		var cell := SpaceBackdrop.feature_cell(picture[0], picture[1])
		var image := await _picture(main, picture, cell.size)
		sheet.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), cell.position)
	release_clock()
	var path := ProjectSettings.globalize_path(SpaceBackdrop.FEATURE_SHEET)
	check(sheet.save_png(path) == OK, "the sheet is written to %s" % path)
	sheet.save_png(harness.out_dir.path_join("sky_features.png"))
	var file := FileAccess.open(FINGERPRINT, FileAccess.WRITE)
	file.store_string(fingerprint)
	file.close()
	# The sheet over the sky's colour, at its size and halved, to look at.
	var shown := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	shown.fill(SpaceBackdrop.SPACE)
	shown.blend_rect(sheet, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	shown.save_png(harness.out_dir.path_join("sky_features-on-space.png"))


## The sheet agrees with the layout: every picture's cell (SpaceBackdrop.feature_cell) holds a picture
## (opaque texels, none of them on the cell's border, so mipmaps never bleed one into the next), and
## outside the cells nothing is drawn.
func _check_layout(sheet: Image, pictures: Array[Array]) -> void:
	sheet.decompress()
	var size := sheet.get_size()
	var owner := PackedInt32Array()
	owner.resize(size.x * size.y)
	owner.fill(-1)
	for k: int in pictures.size():
		var cell := SpaceBackdrop.feature_cell(pictures[k][0], pictures[k][1])
		var opaque := 0
		var edge := 0
		for y: int in range(cell.position.y, cell.end.y):
			for x: int in range(cell.position.x, cell.end.x):
				owner[y * size.x + x] = k
				if sheet.get_pixel(x, y).a > 0.5:
					opaque += 1
					if x == cell.position.x or y == cell.position.y or x == cell.end.x - 1 or y == cell.end.y - 1:
						edge += 1
		check(opaque > cell.get_area() / 20 and edge == 0, "the %s's cell %s holds its picture (%d opaque texels, %d on its border)"
			% [_name(pictures[k]), cell, opaque, edge])
	# Straight alpha: an edge texel (alpha a quarter to two thirds) about as light as the opaque texels
	# next to it, where a premultiplied one would be its alpha's share of them.
	var ratios := PackedFloat32Array()
	for y: int in range(1, size.y - 1):
		for x: int in range(1, size.x - 1):
			var here := sheet.get_pixel(x, y)
			if here.a < 0.25 or here.a > 0.66:
				continue
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var next := sheet.get_pixel(x + d.x, y + d.y)
				if next.a > 0.95 and next.get_luminance() > 0.1:
					ratios.append(here.get_luminance() / next.get_luminance())
					break
	ratios.sort()
	var median := ratios[ratios.size() / 2] if ratios.size() > 0 else 0.0
	say("the sheet's edge texels: their light over their opaque neighbours', the median of %d: %.2f" % [ratios.size(), median])
	check(median >= EDGE_LIGHT, "the sheet holds straight alpha: its edge texels as light as their insides (median %.2f, at least %.2f)" % [
		median, EDGE_LIGHT])
	var stray := 0
	for y: int in size.y:
		for x: int in size.x:
			if owner[y * size.x + x] < 0 and sheet.get_pixel(x, y).a > 0.02:
				stray += 1
	check(stray == 0, "nothing drawn outside the sheet's cells (%d texels)" % stray)


## Every picture: [kind, index] (SpaceBackdrop.FEATURE_WORLD, _GALAXY, _COMET).
func _pictures() -> Array[Array]:
	var all: Array[Array] = []
	for k: int in Features.WORLD_SEEDS.size():
		all.append([SpaceBackdrop.FEATURE_WORLD, k])
	for k: int in Features.GALAXIES.size():
		all.append([SpaceBackdrop.FEATURE_GALAXY, k])
	for k: int in Features.COMETS.size():
		all.append([SpaceBackdrop.FEATURE_COMET, k])
	return all


func _name(picture: Array) -> String:
	return "%s %d" % [["world", "galaxy", "comet"][picture[0]], picture[1]]


## A picture's model's surface arrays: [opaque, holo, outline], and a comet's glow (Features.comet_glow).
func _arrays(picture: Array) -> Array:
	var kind: int = picture[0]
	var index: int = picture[1]
	if kind == SpaceBackdrop.FEATURE_WORLD:
		var data := Features.world(index)
		return [data.opaque, data.holo, data.outline]
	var m := LowPolyMesh.new()
	if kind == SpaceBackdrop.FEATURE_GALAXY:
		Features.galaxy(m, index)
	else:
		Features.comet(m, index)
		return [m.to_arrays(), m.holo_arrays(), m.to_outline_arrays(), Features.comet_glow(index)]
	return [m.to_arrays(), m.holo_arrays(), m.to_outline_arrays()]


## A picture's triangles: its model's body's, and a comet's glow's.
func _triangles(picture: Array) -> int:
	var all := _arrays(picture)
	var count := 0
	for k: int in [0, 3]:
		if k >= all.size():
			continue
		var arrays: Array = all[k]
		if arrays.is_empty():
			continue
		var indices: Variant = arrays[Mesh.ARRAY_INDEX]
		if indices != null:
			count += (indices as PackedInt32Array).size() / 3
		else:
			count += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return count


## The models' fingerprint: a line per picture, its triangles and the MD5 of its arrays (every number
## rounded to a ten-thousandth, so a machine's last bits do not count), then the MD5 of the framing and
## the look.
func _fingerprint(pictures: Array[Array]) -> String:
	var lines := PackedStringArray()
	for picture: Array in pictures:
		var numbers := PackedInt32Array()
		for arrays: Array in _arrays(picture):
			for array: Variant in arrays:
				match typeof(array):
					TYPE_PACKED_VECTOR3_ARRAY:
						for v: Vector3 in (array as PackedVector3Array):
							numbers.append_array(PackedInt32Array([roundi(v.x * 10000.0), roundi(v.y * 10000.0),
								roundi(v.z * 10000.0)]))
					TYPE_PACKED_VECTOR2_ARRAY:
						for v: Vector2 in (array as PackedVector2Array):
							numbers.append_array(PackedInt32Array([roundi(v.x * 10000.0), roundi(v.y * 10000.0)]))
					TYPE_PACKED_COLOR_ARRAY:
						for c: Color in (array as PackedColorArray):
							numbers.append_array(PackedInt32Array([roundi(c.r * 10000.0), roundi(c.g * 10000.0),
								roundi(c.b * 10000.0), roundi(c.a * 10000.0)]))
					TYPE_PACKED_FLOAT32_ARRAY:
						for f: float in (array as PackedFloat32Array):
							numbers.append(roundi(f * 10000.0))
					TYPE_PACKED_INT32_ARRAY:
						numbers.append_array(array as PackedInt32Array)
		lines.append("%s %d %s" % [_name(picture), _triangles(picture), _md5(numbers.to_byte_array())])
	lines.append("look %s" % _md5(var_to_str([Features.WORLD_FRAME, Features.GALAXY_FRAME, Features.COMET_FRAME,
		Features.COMET_HEAD_AT, SpaceBackdrop.FEATURE_SHEET_SIZE, SpaceBackdrop.FEATURE_CELLS, SpaceBackdrop.FEATURE_GUTTER,
		SpaceBackdrop.FEATURE_ROWS, INK_PX, SUPERSAMPLE, BLEED, WORLD_INK_FADE, PlanetModels.SUN, SystemView.SUN_ENERGY,
		MaterialKit.SUN, MaterialKit.INK, SpaceBackdrop.SPACE, SystemCamera.PITCH_DEG, SystemCamera.YAW_DEG]).to_utf8_buffer()))
	return "\n".join(lines) + "\n"


func _md5(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(bytes)
	return context.finish().hex_encode()


## `picture`'s render at `size`: its model framed in the cell as SpaceBackdrop draws it (a world
## WORLD_FRAME of its radius each way, a galaxy GALAXY_FRAME of its disc's, a comet its length
## COMET_FRAME each way along it with its head COMET_HEAD_AT along).
func _picture(main: MainScript, picture: Array, size: Vector2i) -> Image:
	var kind: int = picture[0]
	var index: int = picture[1]
	var render := size * SUPERSAMPLE
	var viewport := SubViewport.new()
	viewport.size = render
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main.add_child(viewport)
	var environment := main.get_viewport().world_3d.environment.duplicate() as Environment
	environment.background_mode = Environment.BG_CLEAR_COLOR
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = DISTANCE * 2.0
	camera.environment = environment
	camera.basis = Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), deg_to_rad(SystemCamera.YAW_DEG), 0.0))
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(PlanetModels.SUN.normalized(), Vector3.UP)
	sun.light_color = MaterialKit.SUN
	sun.light_energy = SystemView.SUN_ENERGY
	viewport.add_child(sun)
	var ink_px := INK_PX * SUPERSAMPLE * 720.0 / render.y
	var model: Node3D
	var tall := float(size.y) / size.x
	# Half the picture's width, model units: a world's WORLD_FRAME of its radius, a galaxy's
	# GALAXY_FRAME of its disc's, a comet's COMET_FRAME of its length; its height `tall` of that.
	var half_width := 1.0
	var centre := Vector3.ZERO
	var view := camera.basis
	if kind == SpaceBackdrop.FEATURE_WORLD:
		model = PlanetModels.node(Features.world(index))
		half_width = Features.WORLD_FRAME
	else:
		var m := LowPolyMesh.new()
		if kind == SpaceBackdrop.FEATURE_GALAXY:
			Features.galaxy(m, index)
			half_width = Features.GALAXY_FRAME
		else:
			Features.comet(m, index)
			var length: float = Features.COMETS[index]["length"]
			half_width = length * Features.COMET_FRAME
			var along := length * (Features.COMET_HEAD_AT - 0.5) * Features.COMET_FRAME * 2.0
			centre = Vector3(-along, 0, 0)
		model = PlanetModels.node(_data_of(m))
		if kind == SpaceBackdrop.FEATURE_COMET:
			# The comet's glow: its coma and tail, soft, drawn round its nucleus.
			var glow := ArrayMesh.new()
			glow.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, Features.comet_glow(index))
			var glow_instance := MeshInstance3D.new()
			glow_instance.mesh = glow
			glow_instance.material_override = Features.glow_material()
			glow_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			model.add_child(glow_instance)
	viewport.add_child(model)
	for child: Node in model.find_children("*", "MeshInstance3D", true, false):
		var instance: MeshInstance3D = child
		var material := instance.mesh.surface_get_material(0)
		if material == MaterialKit.ink_floating():
			var ink := MaterialKit.ink_floating().duplicate() as ShaderMaterial
			ink.set_shader_parameter("ink_px", ink_px)
			# A far world's ink faded towards the sky with its distance.
			if kind == SpaceBackdrop.FEATURE_WORLD:
				ink.set_shader_parameter("ink_color", MaterialKit.INK.lerp(SpaceBackdrop.SPACE, WORLD_INK_FADE))
			instance.material_override = ink
	camera.size = half_width * tall * 2.0
	# Centred on the model's middle as the camera sees it: on screen, the point `centre`.
	camera.position = centre + view.z * DISTANCE
	await frames(4)
	var image := viewport.get_texture().get_image()
	viewport.queue_free()
	image.convert(Image.FORMAT_RGBA8)
	# The render is premultiplied (its edge texels resolved against the clear black): shrunk as it is,
	# then its colour divided out by its alpha, so the sheet holds straight alpha, as the sky blends it.
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	for y: int in size.y:
		for x: int in size.x:
			var color := image.get_pixel(x, y)
			if color.a < 0.02:
				image.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				image.set_pixel(x, y, Color(minf(color.r / color.a, 1.0), minf(color.g / color.a, 1.0),
					minf(color.b / color.a, 1.0), color.a))
	_bleed(image)
	return image


## Carries the picture's edge colours out into its clear texels, BLEED texels deep (the rest the sky's
## colour), so filtering and mipmaps blend the edge only with its own colour.
func _bleed(image: Image) -> void:
	var size := image.get_size()
	var filled := PackedByteArray()
	filled.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			filled[y * size.x + x] = 1 if image.get_pixel(x, y).a >= 0.02 else 0
	for pass_count: int in BLEED:
		var next := filled.duplicate()
		for y: int in size.y:
			for x: int in size.x:
				if filled[y * size.x + x] == 1:
					continue
				var sum := Color(0, 0, 0, 0)
				var count := 0
				for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var at := Vector2i(x, y) + d
					if at.x >= 0 and at.y >= 0 and at.x < size.x and at.y < size.y and filled[at.y * size.x + at.x] == 1:
						sum += image.get_pixel(at.x, at.y)
						count += 1
				if count > 0:
					var colour := sum / count
					image.set_pixel(x, y, Color(colour.r, colour.g, colour.b, 0.0))
					next[y * size.x + x] = 1
		filled = next
	for y: int in size.y:
		for x: int in size.x:
			if filled[y * size.x + x] == 0:
				image.set_pixel(x, y, Color(SpaceBackdrop.SPACE, 0.0))


## A LowPolyMesh's arrays as a PlanetModels.PlanetData, to make its node as a planet's.
func _data_of(m: LowPolyMesh) -> PlanetModels.PlanetData:
	var data := PlanetModels.PlanetData.new()
	data.name = "Feature"
	data.opaque = m.to_arrays()
	data.holo = m.holo_arrays()
	data.outline = m.to_outline_arrays()
	data.reach = 4.0
	return data
