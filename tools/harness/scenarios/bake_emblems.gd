extends HarnessScenario
## The emblem sheet's generator (docs/reference/hud.md, **Icons**; art-style.md, **Emblems**): renders
## each emblem model (src/game/models/emblems.gd) in each tier of the sheet (HudIcon.EMBLEM_TIERS: the
## small build in the small tiers, the large in the rest), and writes the sheet HudIcon
## draws them from, `assets/textures/emblems.png` (HudIcon.EMBLEM_SHEET), with a copy in the output
## directory. Rendered only, and only when asked: `tools/harness/run.sh bake_emblems --rendered`; the
## sheet is committed with its `.import` (mipmaps on), so the game never renders an emblem.
##
## Each picture: the model built (Emblems.build), turned to its pose (Emblems.POSES), framed from the
## world's angle (IsoCamera) under the key light, with no ambient, in a viewport SUPERSAMPLE times the
## picture's side (MSAA on, the ink line widened to the same final pixels), read back and halved; the
## gaps the model encloses filled with ink (_ink_holes); round the silhouette at that size the sticker's
## edge, as the cards' pictures have it (picture_edge.gdshader, computed here in exact distances, wider
## than that shader reaches): a paper keyline, ink past it and the ink again as the hard shadow; then
## halved again to the picture's side (Lanczos) and laid in the sheet. A league's badge has none of its
## ink from its model, whose shell shows wider or narrower with the way an edge turns and with what lies
## behind it: a second render gives each of its parts a flat color of its own (_part_ids), and its ink
## is drawn from distances in the picture, the ink line's width all round the silhouette inside the
## sticker's edge, the same round each part where it passes in front of another, and the same along the seams
## of a stack of chevrons, which meet in one plane (_ink_joins). The
## transparent texels carry the ink's color, so filtering and mipmaps never fringe an edge in another
## color. The sheet's white block is the texel HudIcon.Pen draws everything else through.
##
## The bake depends on the GPU and its driver: rebaked on another machine the sheet comes out a little
## different, so it is rebaked only when an emblem changes, and the change committed with it. A rendered
## bake also writes the models' fingerprint (FINGERPRINT: per emblem and build, its triangles and a hash
## of its meshes' arrays rounded, and a hash of the poses, the tiers and the looks) beside the sheet.
## Both modes check that every emblem model stays in its triangle budget; headless, that the models and
## the looks are still the ones the committed sheet was baked from (the fingerprint matches), so an edit
## to emblems.gd or to a look without a rebake fails here.

const Emblems := preload("res://src/game/models/emblems.gd")
const LeagueBadges := preload("res://src/game/models/league_badges.gd")

## The models' fingerprint, written beside the sheet by a rendered bake (not a resource: the harness reads
## it, the game never does).
const FINGERPRINT := "res://assets/textures/emblems_fingerprint.txt"
## The most triangles an emblem's model may have, large or small.
const BUDGET := 600
## The render's side as a multiple of the picture's; the edge is drawn at half of it.
const SUPERSAMPLE := 4
## Each tier's look, in the order of HudIcon.EMBLEM_TIERS (the badges' rows, after the eighth, take the
## look of the row of their size before it, _look), in the picture's final pixels: the models' ink line,
## the paper keyline, the ink past it and the hard shadow's offset (the small tiers, as HudIcon's small
## drawing, no keyline and no shadow, a heavier line for their size), and how much the picture is
## sharpened at its side (an unsharp mask). The abilities' pictures (LIGHT_EDGE) take the troop
## pictures' lighter edge instead at TROOP_EDGE_FROM px and over, the sizes their cards draw them at as
## large as a troop's, so it does not weigh on the card's block (_look); every other emblem keeps the
## sticker's edge on every tier, the same on every screen.
const LOOKS := [
	{"ink_line": 1.6, "keyline": 0.0, "ink": 1.8, "shadow": Vector2.ZERO, "sharpen": 0.6},
	{"ink_line": 1.9, "keyline": 0.0, "ink": 2.2, "shadow": Vector2.ZERO, "sharpen": 0.6},
	{"ink_line": 2.6, "keyline": 0.0, "ink": 3.0, "shadow": Vector2.ZERO, "sharpen": 0.5},
	{"ink_line": 1.5, "keyline": 2.2, "ink": 1.6, "shadow": Vector2(1.9, 2.2), "sharpen": 0.5},
	{"ink_line": 1.8, "keyline": 2.8, "ink": 2.0, "shadow": Vector2(2.4, 2.8), "sharpen": 0.5},
	{"ink_line": 2.4, "keyline": 4.0, "ink": 2.8, "shadow": Vector2(3.4, 4.0), "sharpen": 0.5},
	{"ink_line": 3.2, "keyline": 6.0, "ink": 4.0, "shadow": Vector2(5.0, 6.0), "sharpen": 0.5},
	{"ink_line": 4.2, "keyline": 8.4, "ink": 5.6, "shadow": Vector2(7.0, 8.4), "sharpen": 0.4},
]
## The emblems whose large pictures take the troop pictures' edge (the abilities, by their effects), and
## the side from which they do.
const LIGHT_EDGE: Array[String] = ["swarm", "emp", "strike"]
const TROOP_EDGE_FROM := 104
## How far the abilities' silhouettes are closed before their edge is drawn (_edged's `close`), as a share
## of the edge's reach (keyline and ink): narrow gaps between their parts are filled, so the edge runs
## round each picture as one smooth line. The other emblems keep their edge as it was.
const CLOSE_SHARE := 0.9
const DISTANCE := 50.0


func run(main: MainScript) -> void:
	for small: bool in [false, true]:
		for name: String in Emblems.NAMES:
			var p := Parts.new()
			Emblems.build(p, name, small)
			var triangles := p.body.triangle_count()
			check(triangles > 0 and triangles <= BUDGET, "the %s emblem%s has %d triangles (at most %d)"
				% [name, " (small)" if small else "", triangles, BUDGET])
	var fingerprint := _fingerprint()
	if DisplayServer.get_name() == "headless":
		var baked := FileAccess.get_file_as_string(FINGERPRINT)
		check(baked == fingerprint, "the committed sheet was baked from the emblem models and looks as they are (%s)"
			% ("its fingerprint matches" if baked == fingerprint else "rebake: `tools/harness/run.sh bake_emblems --rendered`"))
		if baked != fingerprint:
			say("fingerprint now:\n%s" % fingerprint)
		say("the sheet is not baked (headless: nothing is drawn)")
		return
	var sheet := Image.create(HudIcon.EMBLEM_SHEET_SIZE.x, HudIcon.EMBLEM_SHEET_SIZE.y, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(Hud.INK, 0.0))
	sheet.fill_rect(HudIcon.EMBLEM_WHITE, Color.WHITE)
	for tier: int in HudIcon.EMBLEM_TIERS.size():
		for k: int in range(int(HudIcon.EMBLEM_TIERS[tier][5]), int(HudIcon.EMBLEM_TIERS[tier][6])):
			var name: String = Emblems.NAMES[k]
			var picture := await _picture(main, name, tier)
			var cell := HudIcon.emblem_rect(k, tier)
			check(picture.get_size() == cell.size, "the %s picture in tier %d is %s px" % [name, tier, picture.get_size()])
			sheet.blit_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), cell.position)
	var path := ProjectSettings.globalize_path(HudIcon.EMBLEM_SHEET)
	check(sheet.save_png(path) == OK, "the sheet is written to %s" % path)
	sheet.save_png(harness.out_dir.path_join("emblems.png"))
	var file := FileAccess.open(FINGERPRINT, FileAccess.WRITE)
	file.store_string(fingerprint)
	file.close()
	var large := Image.create(HudIcon.EMBLEM_SHEET_SIZE.x * 2, HudIcon.EMBLEM_SHEET_SIZE.y * 2, false, Image.FORMAT_RGBA8)
	large.fill(Hud.PANEL)
	var doubled := sheet.duplicate() as Image
	doubled.resize(doubled.get_width() * 2, doubled.get_height() * 2, Image.INTERPOLATE_NEAREST)
	large.blend_rect(doubled, Rect2i(Vector2i.ZERO, doubled.get_size()), Vector2i.ZERO)
	large.save_png(harness.out_dir.path_join("emblems-on-panel-2x.png"))


## The models' and the looks' fingerprint: a line per emblem and build, its triangles and the MD5 of its
## meshes' arrays (every number rounded to a ten-thousandth, so a machine's last bits do not count),
## then the MD5 of the poses, the tiers and the looks.
func _fingerprint() -> String:
	var lines := PackedStringArray()
	for name: String in Emblems.NAMES:
		for small: bool in [false, true]:
			var p := Parts.new()
			Emblems.build(p, name, small)
			var data := BuildingModels.mesh_data(p)
			var numbers := PackedInt32Array()
			for arrays: Array in [data.opaque, data.holo, data.outline]:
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
			lines.append("%s %s %d %s" % [name, "small" if small else "large", p.body.triangle_count(),
				_md5(numbers.to_byte_array())])
	lines.append("looks %s" % _md5(var_to_str([Emblems.POSES, HudIcon.EMBLEM_TIERS, LOOKS, LIGHT_EDGE,
		TROOP_EDGE_FROM, CLOSE_SHARE]).to_utf8_buffer()))
	return "\n".join(lines) + "\n"


func _md5(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	context.start(HashingContext.HASH_MD5)
	context.update(bytes)
	return context.finish().hex_encode()


## Emblem `name`'s look in `tier`: the tier's (LOOKS), or for an ability at TROOP_EDGE_FROM px and over
## the troop pictures' edge (ModelPreview's KEYLINE, EDGE_INK and EDGE_SHADOW at its 160 px), scaled to
## the picture's side.
func _look(name: String, tier: int) -> Dictionary:
	var look: Dictionary = (LOOKS[tier if tier < LOOKS.size() else tier - LOOKS.size()] as Dictionary).duplicate()
	var side: int = HudIcon.EMBLEM_TIERS[tier][0]
	if LIGHT_EDGE.has(name) and side >= TROOP_EDGE_FROM:
		var scale := side / float(ModelPreview.SIZE)
		look["keyline"] = ModelPreview.KEYLINE * scale
		look["ink"] = ModelPreview.EDGE_INK * scale
		look["shadow"] = ModelPreview.EDGE_SHADOW * scale
	if LIGHT_EDGE.has(name):
		look["close"] = (float(look["keyline"]) + float(look["ink"])) * CLOSE_SHARE
	return look


## Emblem `name`'s picture in `tier`, edged, at its final side.
func _picture(main: MainScript, name: String, tier: int) -> Image:
	return await _photograph(main, name, HudIcon.EMBLEM_TIERS[tier][4], HudIcon.EMBLEM_TIERS[tier][0], _look(name, tier))


## Emblem `name`, its `small` build or its large one, photographed `side` px across in `look` and edged.
func _photograph(main: MainScript, name: String, small: bool, side: int, look: Dictionary) -> Image:
	var render := side * SUPERSAMPLE
	var viewport := SubViewport.new()
	viewport.size = Vector2i(render, render)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	main.add_child(viewport)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_CLEAR_COLOR
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.near = 0.1
	camera.far = DISTANCE * 2.0
	camera.environment = environment
	camera.basis = Basis.from_euler(Vector3(deg_to_rad(IsoCamera.PITCH_DEG), deg_to_rad(IsoCamera.YAW_DEG), 0.0))
	viewport.add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = ModelPreview.SUN_ROTATION
	sun.light_color = MaterialKit.SUN
	viewport.add_child(sun)
	var ink := MaterialKit.ink().duplicate() as ShaderMaterial
	ink.set_shader_parameter("ink_px", float(look["ink_line"]) * SUPERSAMPLE * 720.0 / render)

	var p := Parts.new()
	Emblems.build(p, name, small)
	var model := BuildingModels.assemble(BuildingModels.meshes_from(BuildingModels.mesh_data(p)))
	model.rotation_degrees = Emblems.POSES[name]
	viewport.add_child(model)
	var view := camera.basis
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for child: Node in model.find_children("*", "MeshInstance3D", true, false):
		var instance: MeshInstance3D = child
		if instance.has_meta(BuildingModels.OUTLINE_META):
			instance.material_override = ink
			continue
		var arrays := instance.mesh.surface_get_arrays(0)
		for point: Vector3 in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var at := model.transform * point
			low = low.min(Vector2(at.dot(view.x), at.dot(view.y)))
			high = high.max(Vector2(at.dot(view.x), at.dot(view.y)))
	# Room round the model for its ink line and its sticker's edge, then a pixel.
	var shadow: Vector2 = look["shadow"]
	var pad := float(look["keyline"]) + float(look["ink"]) + maxf(shadow.x, shadow.y) + float(look["ink_line"]) + 1.0
	var extent := high - low
	camera.size = maxf(extent.x, extent.y) * side / (side - 2.0 * pad)
	var center := (low + high) / 2.0
	camera.position = view.x * center.x + view.y * center.y + view.z * DISTANCE
	await frames(4)
	var image := viewport.get_texture().get_image()
	var badge := p.body as LeagueBadges.Casting
	var parts: Image = null
	if badge != null:
		model.visible = false
		viewport.add_child(_part_ids(badge))
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		await frames(4)
		parts = viewport.get_texture().get_image()
	viewport.queue_free()
	image.convert(Image.FORMAT_RGBA8)
	image.resize(side * 2, side * 2, Image.INTERPOLATE_LANCZOS)
	_ink_holes(image)
	if look.has("close"):
		_drop_stray_ink(image, ceili(float(look["ink_line"]) * 2.0) + 2)
	var lined := badge != null or (look.has("close") and float(look["keyline"]) > 0.0)
	var edged := _edged(image, float(look["keyline"]) * 2.0, float(look["ink"]) * 2.0, Vector2i((shadow * 2.0).round()),
		float(look.get("close", 0.0)) * 2.0, float(look["ink_line"]) * 2.0 if lined else 0.0)
	if badge != null:
		_ink_joins(edged, parts, badge, float(look["ink_line"]) * 2.0)
	edged.resize(side, side, Image.INTERPOLATE_LANCZOS)
	edged = _sharpened(edged, float(look["sharpen"]))
	# Lanczos rings a little past the edge: no texel beyond the silhouette keeps a stray alpha, and
	# every transparent one carries the ink's color.
	for y: int in side:
		for x: int in side:
			var color := edged.get_pixel(x, y)
			if color.a < 0.02:
				edged.set_pixel(x, y, Color(Hud.INK, 0.0))
	return edged


## What a part's number is multiplied by for its color's red (_part_ids), so the render's rounding cannot take
## one for the next.
const PART_STEP := 12


## `badge` with every part in a flat color of its own, its number in the red.
func _part_ids(badge: LeagueBadges.Casting) -> MeshInstance3D:
	var arrays := badge.to_arrays()
	var colors := PackedColorArray()
	for vertex: int in (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size():
		colors.append(Color8(badge.part_of(vertex) * PART_STEP, 0, 0))
	var flat: Array = []
	flat.resize(Mesh.ARRAY_MAX)
	flat[Mesh.ARRAY_VERTEX] = arrays[Mesh.ARRAY_VERTEX]
	flat[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, flat)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	return instance


## Draws an ink line `line` px wide on `edged` round every part of `badge` that passes in front of
## another, on the part behind: outside the one in front as the silhouette's line is, so the two run on
## into each other as one line; and one as wide along the seam where two bars of a stack meet, half on each,
## since neither is in front. `parts` is the parts' render (_part_ids), at a multiple of the picture's
## size.
func _ink_joins(edged: Image, parts: Image, badge: LeagueBadges.Casting, line: float) -> void:
	var size := edged.get_size()
	var step := parts.get_width() / size.x
	var ids := PackedByteArray()
	ids.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var texel := parts.get_pixel(x * step, y * step)
			ids[y * size.x + x] = roundi(texel.r8 / float(PART_STEP)) if texel.a > 0.5 else 0
	for front: int in range(1, badge.starts.size() + 1):
		var mask := PackedByteArray()
		mask.resize(ids.size())
		for i: int in ids.size():
			mask[i] = 1 if ids[i] == front else 0
		var away := _distance(mask, size, ceili(line) + 1)
		for i: int in ids.size():
			if ids[i] == 0 or ids[i] == front:
				continue
			var reach := 0.0
			if badge.depths[ids[i] - 1] < badge.depths[front - 1]:
				reach = line + 0.5
			elif badge.stacked.has(front) and badge.stacked.has(ids[i]):
				# Half the line's own cover on each side of the seam, so the two halves come to its width.
				reach = line * 0.5 + 0.75
			var cover := clampf(reach - away[i], 0.0, 1.0)
			if cover > 0.0:
				var at := Vector2i(i % size.x, i / size.x)
				var under := edged.get_pixelv(at)
				edged.set_pixelv(at, Color(under.lerp(MaterialKit.INK, cover), under.a))


## Fills the clear texels of `image` that the clear space round it does not reach (the gaps a model
## encloses, between an atom's rings and its core) with ink, so the sticker's edge runs round the outer
## silhouette only and an enclosed gap reads dark, as a drawn icon's would, never as paper.
func _ink_holes(image: Image) -> void:
	var size := image.get_size()
	var outside := PackedByteArray()
	outside.resize(size.x * size.y)
	var queue := PackedInt32Array()
	for x: int in size.x:
		for y: int in [0, size.y - 1]:
			queue.append(y * size.x + x)
	for y: int in size.y:
		for x: int in [0, size.x - 1]:
			queue.append(y * size.x + x)
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		if outside[at] == 1:
			continue
		var x := at % size.x
		var y := at / size.x
		if image.get_pixel(x, y).a > 0.5:
			continue
		outside[at] = 1
		if x > 0:
			queue.append(at - 1)
		if x < size.x - 1:
			queue.append(at + 1)
		if y > 0:
			queue.append(at - size.x)
		if y < size.y - 1:
			queue.append(at + size.x)
	for y: int in size.y:
		for x: int in size.x:
			if outside[y * size.x + x] == 0 and image.get_pixel(x, y).a <= 0.5:
				image.set_pixel(x, y, Color(Hud.INK, 1.0))


## Clears the ink of `image` that lies more than `reach` texels from any colored part: a model's ink
## outline is drawn as a shell round each part, and where a shell's far rim shows past the part it reads as
## a stray line or sliver in the sticker's edge; the outline proper, within the ink line's width of its
## part, stays.
func _drop_stray_ink(image: Image, reach: int) -> void:
	var size := image.get_size()
	var body := PackedByteArray()
	body.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var texel := image.get_pixel(x, y)
			body[y * size.x + x] = 1 if texel.a > 0.5 and not _is_ink(texel) else 0
	var away := _distance(body, size, reach)
	for y: int in size.y:
		for x: int in size.x:
			var texel := image.get_pixel(x, y)
			if texel.a > 0.0 and away[y * size.x + x] > float(reach) and _is_ink(texel):
				image.set_pixel(x, y, Color(Hud.INK, 0.0))


## Whether `texel` is the ink's color (the outline's), near enough.
func _is_ink(texel: Color) -> bool:
	return maxf(absf(texel.r - MaterialKit.INK.r), maxf(absf(texel.g - MaterialKit.INK.g), absf(texel.b - MaterialKit.INK.b))) < 0.12


## `image` sharpened by `amount`: each texel pushed away from the mean of its 3x3 neighborhood.
func _sharpened(image: Image, amount: float) -> Image:
	var size := image.get_size()
	var out := image.duplicate() as Image
	for y: int in range(1, size.y - 1):
		for x: int in range(1, size.x - 1):
			var mean := Color(0, 0, 0, 0)
			for dy: int in range(-1, 2):
				for dx: int in range(-1, 2):
					mean += image.get_pixel(x + dx, y + dy)
			mean /= 9.0
			var here := image.get_pixel(x, y)
			var sharp := here + (here - mean) * amount
			out.set_pixel(x, y, Color(clampf(sharp.r, 0.0, 1.0), clampf(sharp.g, 0.0, 1.0), clampf(sharp.b, 0.0, 1.0),
				clampf(sharp.a, 0.0, 1.0)))
	return out


## `model` (straight alpha) with the sticker's edge under it: paper `keyline` px past its silhouette,
## ink `ink` px past that, and the ink shape again offset by `shadow` px; each edge antialiased over its
## last pixel, as picture_edge.gdshader draws them; the silhouette first closed by `close` px, and an ink
## line `line` px round its colored parts under the model, when given.
func _edged(model: Image, keyline: float, ink: float, shadow: Vector2i, close: float = 0.0,
		line: float = 0.0) -> Image:
	var size := model.get_size()
	var reach := ceili(keyline + ink) + 1
	var far := float(reach + 1)
	var covered := PackedByteArray()
	covered.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			covered[y * size.x + x] = 1 if model.get_pixel(x, y).a > 0.5 else 0
	# The silhouette's own ink line, `line` texels round the colored parts, drawn here rather than left to
	# the model's ink shells, which a small part shows only on some sides and with gaps.
	var to_body := PackedFloat32Array()
	if line > 0.0:
		var body := PackedByteArray()
		body.resize(size.x * size.y)
		for y: int in size.y:
			for x: int in size.x:
				var texel := model.get_pixel(x, y)
				body[y * size.x + x] = 1 if texel.a > 0.5 and not _is_ink(texel) else 0
		to_body = _distance(body, size, ceili(line) + 1)
		for i: int in covered.size():
			if to_body[i] <= line:
				covered[i] = 1
	if close > 0.0:
		# The silhouette closed by `close`: grown by it, then the growth taken back off, so a gap or notch
		# narrower than twice it is filled and the edge runs round it as one smooth line, as a die-cut
		# sticker's does, rather than dipping into it in slivers and notches.
		var spread := ceili(close) + 1
		var grown := _distance(covered, size, spread)
		var outside := PackedByteArray()
		outside.resize(covered.size())
		for i: int in covered.size():
			outside[i] = 1 if grown[i] > close else 0
		var inside := _distance(outside, size, spread)
		for i: int in covered.size():
			if inside[i] > close:
				covered[i] = 1
	var away := _distance(covered, size, reach)
	var out := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	for y: int in size.y:
		for x: int in size.x:
			var d := away[y * size.x + x]
			var edge := clampf(keyline + ink + 0.5 - d, 0.0, 1.0)
			var paper := clampf(keyline + 0.5 - d, 0.0, 1.0) if keyline > 0.0 else 0.0
			var cast := 0.0
			if shadow != Vector2i.ZERO:
				var from := Vector2i(x, y) - shadow
				var cast_d := far
				if from.x >= 0 and from.y >= 0 and from.x < size.x and from.y < size.y:
					cast_d = away[from.y * size.x + from.x]
				cast = clampf(keyline + ink + 0.5 - cast_d, 0.0, 1.0)
			var under := Color(Hud.INK, maxf(cast, edge))
			under = under.lerp(Color(Hud.PAPER, 1.0), paper)
			if line > 0.0:
				under = under.lerp(Color(MaterialKit.INK, 1.0), clampf(line + 0.5 - to_body[y * size.x + x], 0.0, 1.0))
			var top := model.get_pixel(x, y)
			var rgb := Color(under.r, under.g, under.b).lerp(Color(top.r, top.g, top.b), top.a)
			out.set_pixel(x, y, Color(rgb, top.a + under.a * (1.0 - top.a)))
	return out


## Each texel's distance to the nearest texel of `mask` (1), up to `reach` and a little past it: along its
## row first, then down its column, the least of the distances across and down.
func _distance(mask: PackedByteArray, size: Vector2i, reach: int) -> PackedFloat32Array:
	var far := float(reach + 1)
	var across := PackedFloat32Array()
	across.resize(size.x * size.y)
	for y: int in size.y:
		var last := -1000000
		for x: int in size.x:
			if mask[y * size.x + x] == 1:
				last = x
			across[y * size.x + x] = minf(far, float(x - last))
		last = 1000000
		for x: int in range(size.x - 1, -1, -1):
			if mask[y * size.x + x] == 1:
				last = x
			across[y * size.x + x] = minf(across[y * size.x + x], float(last - x))
	var away := PackedFloat32Array()
	away.resize(size.x * size.y)
	for y: int in size.y:
		for x: int in size.x:
			var nearest := far * far
			for dy: int in range(-reach, reach + 1):
				var row := y + dy
				if row < 0 or row >= size.y:
					continue
				var dx := across[row * size.x + x]
				nearest = minf(nearest, dx * dx + float(dy * dy))
			away[y * size.x + x] = sqrt(nearest)
	return away
