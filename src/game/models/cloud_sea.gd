class_name CloudSea
extends Node3D
## A gas giant's cloud sea (BaseView._build_cloud_sea; docs/reference/art-style.md, **Liquids**): the
## mock-up the maintainer chose from, Cumulus Sea's top clouds over Drawn Wind's lower layer, which rises
## and falls. Everything of the clouds' shape and light is worked out once, when the planet is built,
## into pictures; a frame only looks them up.
##
## The top clouds come from a catalog of twenty-six pieces (PIECE_SHEET, drawn by the bake_clouds
## scenario from the mock-up's own lines: fourteen banks, six puffs and six large clouds, each kept as
## its shape from above). When a planet is built its pieces are laid out from its seed, each at a
## place, a turn and a pick of its own (cloud_lay.gdshader), and the layout is drawn once from the
## camera's fixed angle and lit by the mock-up's rules (cloud_view.gdshader: what each ray meets, the
## clouds' shadow on themselves and their shadow on what lies below). The lower layer is one sheet
## that only slides with the wind, so it too is drawn once: its shape and shading from above by the
## mock-up's own lines (cloud_low.gdshader), then what the view sees of it and its shadow on itself;
## and the land's shadow once (cloud_land.gdshader). From then on a pixel looks all of it up
## (cloud_walk.gdshader), and the picture is inked where one form stands before another and drawn
## over the view at the depth each ray met (cloud_draw.gdshader), so the game's land and everything
## on it stand in front. Every top is under the land's level.
##
## The pictures are made over the sea's first frames, a stage a frame (Stage, _drawn, _advance): the top
## clouds' layout, then the lower layer's sheet, then everything made from the two; the sea is shown
## from the fourth frame, and until then the deep shows (BaseView._build_deep). Each picture is drawn
## in a SubViewport of its own, 8 bits a channel, then taken out of it into a plain texture and the
## SubViewport freed: the renderer gives every SubViewport a depth buffer, which a picture has no use
## for, and a plain texture can keep only the channels its picture fills. So the sea holds about a
## third of the video memory the SubViewports would, and at no moment more than one large picture
## being drawn. The camera's pitch and turn are taken as fixed (IsoCamera's): the views are drawn for
## them once.
##
## The walk is drawn into a half-float picture (`picture`, a SubViewport) `share` of the view's size
## in pixels each way; _process hands both shaders the camera every frame. The land the walk knows is a
## map of how far each point lies past the shelf's edge (SHORE_CELLS a side over SHORE_REACH each
## way), flat-topped at the land's level with sheer sides, as the mock-up's was.

const WALK_SHADER := preload("res://src/game/cloud_walk.gdshader")
const DRAW_SHADER := preload("res://src/game/cloud_draw.gdshader")
const LAY_SHADER := preload("res://src/game/cloud_lay.gdshader")
const VIEW_SHADER := preload("res://src/game/cloud_view.gdshader")
const LOW_SHADER := preload("res://src/game/cloud_low.gdshader")
const LAND_SHADER := preload("res://src/game/cloud_land.gdshader")
const PIECE_SHEET := "res://assets/textures/cloud_pieces.png"
const SHORE_REACH := 128.0
const SHORE_CELLS := 192
## The layout: the ground it spans before it repeats (the shaders' SPAN), its picture's texels a
## unit, its rise's picture's, and the texels a unit of what the view sees of a layer (both layers',
## which share a picture, so the lower layer's span is the same).
const SPAN := 128.0
const LAY_TEXELS := 16
const RISE_TEXELS := 8
const VIEW_TEXELS := 8
## The lower layer: the ground its sheet spans before it repeats (the shaders' LOW_SPAN), its
## picture's texels a side, the heights it lies between, and how
## much of the sheet under its top is cloud (all of it: a thin shell lets a ray through a steep side).
const LOW_SPAN := 128.0
const LOW_SIZE := 2048
const LOW_HIGH := -10.5
const LOW_FLOOR := -27.5
const LOW_SLAB := 40.0
## The heights the two layouts keep, each over its range from its least (cloud_lay.gdshader's FROM
## and RANGE; cloud_low.gdshader's DEEPEST and KEPT).
const TOP_FROM := -14.0
const TOP_RANGE := 20.0
const LOW_FROM := -26.0
const LOW_RANGE := 16.0
## Each layer's shadows' picture's texels a side; the land's shadow's.
const SHADE_SIZE := 1024
const LAND_SIZE := 512
## How many frames a stage's pictures are asked for again before the sea is given up.
const TRIES := 30
## How far the whole sea lies under the mock-up's: its tallest top is then under the land's level.
const SINK := 0.7
## The mock-up's sun by the screen, which lights the clouds (the maintainer's choice over the game's, which
## stands high and in front and flattens them): its share across the screen and into the picture, and
## its rise.
const SUN_BY_SCREEN := Vector3(-0.3833, 0.6633, 0.643)
## How far the deep's bands are taken towards the land's dark tone (BaseView._build_deep), and the
## colours' mixes (setup).
const DEEP_DARK := 0.6
const PALE_WHITE := 0.35
const DEEP_INK := 0.5

## The walk's picture (null once the sea is given up, _give_up).
var picture: SubViewport
## The picture's size as a share of the view's, in pixels, each way. 1 everywhere: the lever if a
## phone's frame needs one (the clouds and their ink then show in blocks of 1 / share pixels).
var share := 1.0

## The stages of making the pictures: which is being drawn.
enum Stage { TOP_LAYOUT, LOW_LAYOUT, VIEWS, SHOWN }

var _sheet: ColorRect
var _walk: ShaderMaterial
var _draw: ShaderMaterial
var _screen: MeshInstance3D
var _seed := 0
var _shore_map: ImageTexture
var _top_layout: ImageTexture
var _low_layout: ImageTexture
var _stage := Stage.TOP_LAYOUT
## The stage's pictures while they are drawn, and how many frames they have been asked for again.
var _drawing: Array[SubViewport] = []
var _asked_again := 0
## The camera's pitch, its sine and cotangent, and the way to the sun across the ground, as _process
## last saw them (0 until it has), for the pictures drawn from the view.
var _rise := 0.0
var _cot := 0.0
var _sun_ground := Vector2.ZERO


func _enter_tree() -> void:
	RenderingServer.frame_post_draw.connect(_drawn)


func _exit_tree() -> void:
	RenderingServer.frame_post_draw.disconnect(_drawn)


## After every frame drawn with the sea in the scene: the next stage, if this one's pictures are
## drawn. The work is done here and not in _process, because a SubViewport made while the scene's
## nodes are processed is not drawn in that frame; one made here is drawn in the next.
func _drawn() -> void:
	if _drawing.is_empty() or _rise <= 0.0:
		return
	var images: Array[Image] = []
	for port: SubViewport in _drawing:
		var image := port.get_texture().get_image()
		if image == null or image.is_empty() or not _holds(image):
			# Not drawn yet (the sea came into the scene too late in the frame, or left it): once more.
			# A picture that never comes (a device that cannot make it) is given up, and the sea with
			# it: the deep is then all there is.
			_asked_again += 1
			if _asked_again > TRIES:
				push_warning("CloudSea: a picture was not drawn in %d frames; the cloud sea is left out" % TRIES)
				_give_up()
				return
			for again: SubViewport in _drawing:
				again.render_target_update_mode = SubViewport.UPDATE_ONCE
			return
		images.append(image)
	_asked_again = 0
	for port: SubViewport in _drawing:
		remove_child(port)
		port.free()
	_drawing = []
	_advance(images)


## Builds the sea for a land: its seed, palette and biome, and `shore`, how far a point (x, z) lies
## past the shelf's edge (negative on the shelf).
func setup(seed_value: int, palette: GroundPalette, biome: Biome, shore: Callable) -> void:
	var cells := SHORE_CELLS
	var data := PackedFloat32Array()
	data.resize(cells * cells)
	for j: int in cells:
		for i: int in cells:
			var at := (Vector2(i + 0.5, j + 0.5) / cells * 2.0 - Vector2.ONE) * SHORE_REACH
			data[j * cells + i] = shore.call(at.x, at.y)
	# (Kept in half floats: a phone's renderer may not smooth a full float picture's texels.)
	var shore_image := Image.create_from_data(cells, cells, false, Image.FORMAT_RF, data.to_byte_array())
	shore_image.convert(Image.FORMAT_RH)
	_shore_map = ImageTexture.create_from_image(shore_image)
	_seed = seed_value
	_walk = ShaderMaterial.new()
	_walk.shader = WALK_SHADER
	_walk.set_shader_parameter("shore_map", _shore_map)
	_walk.set_shader_parameter("shore_reach", SHORE_REACH)
	_walk.set_shader_parameter("sink", SINK)
	# The mock-up's four colours, related to the planet's ground as its palettes' were: LO the ground's
	# own tone, HI the lighter band (the top clouds' body), PALE the lightest, DEEP the ground's tone
	# half way to the ink.
	_walk.set_shader_parameter("PALE", _rgb(palette.liquid_shallow.lerp(Color.WHITE, PALE_WHITE)))
	_walk.set_shader_parameter("HI", _rgb(palette.liquid_mid))
	_walk.set_shader_parameter("LO", _rgb(palette.field))
	_walk.set_shader_parameter("DEEP", _rgb(palette.field.lerp(MaterialKit.INK, DEEP_INK)))
	_walk.set_shader_parameter("WIND", biome.wind)
	picture = SubViewport.new()
	picture.disable_3d = true
	picture.transparent_bg = true
	picture.use_hdr_2d = true
	picture.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_sheet = ColorRect.new()
	_sheet.material = _walk
	picture.add_child(_sheet)
	add_child(picture)
	_draw = ShaderMaterial.new()
	_draw.shader = DRAW_SHADER
	_draw.set_shader_parameter("walk", picture.get_texture())
	_draw.set_shader_parameter("INK", _rgb(MaterialKit.INK))
	_draw.set_shader_parameter("sink", SINK)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	_screen = MeshInstance3D.new()
	_screen.mesh = quad
	_screen.material_override = _draw
	_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_screen.custom_aabb = AABB(Vector3(-1000.0, -1000.0, -1000.0), Vector3(2000.0, 2000.0, 2000.0))
	_screen.visible = false
	add_child(_screen)
	# The first stage: the top clouds' layout and their tops' rise across the light's looks
	# (cloud_lay.gdshader's two parts), from the catalog's sheet, which is held only while they are
	# drawn.
	var sheet: Texture2D = load(PIECE_SHEET)
	for part: int in 2:
		var lay := ShaderMaterial.new()
		lay.shader = LAY_SHADER
		lay.set_shader_parameter("pieces", sheet)
		lay.set_shader_parameter("seed", _seed)
		lay.set_shader_parameter("part", part)
		_drawing.append(_asked(lay, Vector2i.ONE * int(SPAN) * (LAY_TEXELS if part == 0 else RISE_TEXELS)))


## Frees the pictures being drawn and the walk's own, and asks for no more: the sea is never shown.
func _give_up() -> void:
	for port: SubViewport in _drawing:
		remove_child(port)
		port.free()
	_drawing = []
	_draw.set_shader_parameter(&"walk", null)
	remove_child(picture)
	picture.free()
	picture = null


## The next stage: this one's pictures (`images`, as drawn, their SubViewports freed already, and
## with them the catalog's sheet after the first) become plain textures handed to the walk, and the
## next stage's are asked for.
func _advance(images: Array[Image]) -> void:
	match _stage:
		Stage.TOP_LAYOUT:
			_top_layout = ImageTexture.create_from_image(images[0])
			_walk.set_shader_parameter(&"top_layout", _top_layout)
			_walk.set_shader_parameter(&"top_rise", ImageTexture.create_from_image(images[1]))
			# The lower layer's sheet (its sun is the screen's, so it needs no camera).
			var low := ShaderMaterial.new()
			low.shader = LOW_SHADER
			low.set_shader_parameter("seed", _seed)
			low.set_shader_parameter("SUN", SUN_BY_SCREEN)
			_drawing = [_asked(low, Vector2i.ONE * LOW_SIZE)]
			_stage = Stage.LOW_LAYOUT
		Stage.LOW_LAYOUT:
			_low_layout = ImageTexture.create_from_image(images[0])
			_walk.set_shader_parameter(&"low_layout", _low_layout)
			# What the view sees of each layer (squeezed by the camera's pitch, so that it lies as the
			# screen shows it; the two in one picture, the lower layer's under the top clouds', since
			# the walk's shader is handed eight textures at most), the top clouds' two shadows, the
			# lower layer's own, and the land's.
			var land := ShaderMaterial.new()
			land.shader = LAND_SHADER
			land.set_shader_parameter("shore_map", _shore_map)
			land.set_shader_parameter("shore_reach", SHORE_REACH)
			land.set_shader_parameter("sun_ground", _sun_ground)
			_drawing = [
				_asked(_view_material(false, 0), Vector2i(int(SPAN) * VIEW_TEXELS, int(round(SPAN * VIEW_TEXELS * _rise))),
					_view_material(true, 0)),
				_asked(_view_material(false, 1), Vector2i.ONE * SHADE_SIZE),
				_asked(_view_material(true, 2), Vector2i.ONE * SHADE_SIZE),
				_asked(land, Vector2i.ONE * LAND_SIZE),
			]
			_stage = Stage.VIEWS
		Stage.VIEWS:
			# Each keeps only the channels its picture fills.
			_walk.set_shader_parameter(&"views", _kept(images[0], Image.FORMAT_RG8))
			_walk.set_shader_parameter(&"top_shades", _kept(images[1], Image.FORMAT_RG8))
			_walk.set_shader_parameter(&"low_shade", _kept(images[2], Image.FORMAT_R8))
			_walk.set_shader_parameter(&"land_cast", _kept(images[3], Image.FORMAT_RG8))
			_walk.set_shader_parameter(&"SUN_VIEW", SUN_BY_SCREEN)
			_screen.visible = true
			_stage = Stage.SHOWN


## cloud_view.gdshader over a layer's layout (the lower layer's if `lower`), in `mode`.
func _view_material(lower: bool, mode: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = VIEW_SHADER
	material.set_shader_parameter("layout", _low_layout if lower else _top_layout)
	material.set_shader_parameter("mode", mode)
	material.set_shader_parameter("u_cot", _cot)
	material.set_shader_parameter("SUN", SUN_BY_SCREEN)
	material.set_shader_parameter("kept_from", LOW_FROM if lower else TOP_FROM)
	material.set_shader_parameter("kept_range", LOW_RANGE if lower else TOP_RANGE)
	if lower:
		material.set_shader_parameter("span", LOW_SPAN)
		material.set_shader_parameter("high", LOW_HIGH)
		material.set_shader_parameter("low", LOW_FLOOR)
		material.set_shader_parameter("slab", LOW_SLAB)
	return material


## A picture asked for: a SubViewport `size` across, 8 bits a channel, that `material` draws over
## all of, once, in the next frame drawn (if it is made before that frame's nodes are processed).
## With `below`, the picture is twice as tall and `below` draws its lower half.
func _asked(material: ShaderMaterial, size: Vector2i, below: ShaderMaterial = null) -> SubViewport:
	var port := SubViewport.new()
	port.disable_3d = true
	port.transparent_bg = true
	port.size = size if below == null else Vector2i(size.x, size.y * 2)
	port.render_target_update_mode = SubViewport.UPDATE_ONCE
	var sheet := ColorRect.new()
	sheet.size = Vector2(size)
	sheet.material = material
	port.add_child(sheet)
	if below != null:
		var lower := ColorRect.new()
		lower.position = Vector2(0.0, size.y)
		lower.size = Vector2(size)
		lower.material = below
		port.add_child(lower)
	add_child(port)
	return port


## Whether a picture read back from its SubViewport has been drawn: an undrawn one is clear
## everywhere, and no drawn one is (every shader of them writes at least one channel that is never
## nothing over a whole picture), so a few texels across it tell.
static func _holds(image: Image) -> bool:
	var size := image.get_size()
	for k: int in 16:
		var at := Vector2i((2 * k + 1) * size.x / 32, (2 * k + 1) * size.y / 32)
		var texel := image.get_pixel(at.x, (at.y * 7) % size.y)
		if texel.r8 + texel.g8 + texel.b8 + texel.a8 > 0:
			return true
	return false


## A plain texture of a picture's first channels (`format`).
static func _kept(image: Image, format: Image.Format) -> ImageTexture:
	image.convert(format)
	return ImageTexture.create_from_image(image)


## Whether the sea's pictures are drawn and it is on the screen.
func shown() -> bool:
	return _stage == Stage.SHOWN


## The top clouds' layout, read back (a rendered run's checks; null until it is drawn): at each point
## of SPAN square, the top in red and green and the underside in blue and alpha (top_of; cloud where
## the top is over the underside), in the mock-up's heights, which lie SINK over the game's.
func layout_image() -> Image:
	return null if _top_layout == null else _top_layout.get_image()


## A height of the top clouds' layout from its two channels' bytes (cloud_maths.gdshaderinc's split8).
static func top_of(whole: int, part: int) -> float:
	return TOP_FROM + (whole + part / 255.0) * TOP_RANGE / 255.0


## A colour's display values, as the mock-up's shader mixes them.
static func _rgb(colour: Color) -> Vector3:
	return Vector3(colour.r, colour.g, colour.b)


## The camera, to both shaders, and the picture kept `share` of the view's size in pixels (the
## pixels drawn, not the canvas's units, which the window's stretch scales); and the camera's pitch
## and the sun's way kept for the pictures drawn from the view (_drawn).
func _process(_delta: float) -> void:
	var view := get_viewport()
	var camera := view.get_camera_3d()
	if camera == null or picture == null:
		return
	var pixels := view.get_texture().get_size()
	var wanted := Vector2i((pixels * share).round())
	if picture.size != wanted:
		picture.size = wanted
		_sheet.size = Vector2(wanted)
		_draw.set_shader_parameter(&"walk", picture.get_texture())
	var basis := camera.global_transform.basis
	var forward := -basis.z
	var across := Vector2(basis.x.x, basis.x.z).normalized()
	var away := Vector2(forward.x, forward.z).normalized()
	var rise := -forward.y
	var run := sqrt(maxf(1.0 - rise * rise, 0.0))
	var eye := camera.global_position
	var middle := eye + forward * (-eye.y / forward.y)
	var sun_across := across * SUN_BY_SCREEN.x + away * SUN_BY_SCREEN.y
	var sun := Vector3(sun_across.x, sun_across.y, SUN_BY_SCREEN.z)
	var focus := Vector2(middle.x, middle.z)
	_hand_camera(_walk, pixels, camera.size, focus, across, away, rise, run / rise)
	_hand_camera(_draw, pixels, camera.size, focus, across, away, rise, run / rise)
	_walk.set_shader_parameter(&"SUN", sun)
	_rise = rise
	_cot = run / rise
	_sun_ground = sun_across.normalized()


## The camera to one of the two shaders that draw every frame.
func _hand_camera(material: ShaderMaterial, pixels: Vector2, zoom: float, focus: Vector2, across: Vector2, away: Vector2,
		rise: float, cot: float) -> void:
	material.set_shader_parameter(&"u_res", pixels)
	material.set_shader_parameter(&"u_zoom", zoom)
	material.set_shader_parameter(&"u_focus", focus)
	material.set_shader_parameter(&"ACROSS", across)
	material.set_shader_parameter(&"AWAY", away)
	material.set_shader_parameter(&"u_sin", rise)
	material.set_shader_parameter(&"u_cot", cot)
