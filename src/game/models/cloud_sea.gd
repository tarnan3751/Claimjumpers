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
## place, a turn and a pick of its own (cloud_lay.gdshader, `_lay`), and the layout is drawn once from
## the camera's fixed angle and lit by the mock-up's rules (cloud_view.gdshader: `_view`, what each
## ray meets, `_shade`, the clouds' shadow on themselves, and `_cast`, their shadow on what lies
## below). The lower layer is one sheet that only slides with the wind, so it too is drawn once: its
## shape and shading from above by the mock-up's own lines (cloud_low.gdshader, `_low_lay`), then
## what the view sees of it (`_low_view`) and its shadow on itself (`_low_shade`); and the land's
## shadow once (cloud_land.gdshader, `_land`). From then on a pixel looks all of it up
## (cloud_walk.gdshader), and the picture is inked where one form stands before another and drawn
## over the view at the depth each ray met (cloud_draw.gdshader), so the game's land and everything
## on it stand in front. Every top is under the land's level.
##
## The layouts are drawn in the sea's first frame and the pictures made from them in its second
## (_drawn, _process), and the sea is shown from the third; until then the deep shows
## (BaseView._build_deep). The camera's pitch and turn are taken as fixed (IsoCamera's): the views
## are drawn for them once.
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
## unit, and the view's picture's texels a unit.
const SPAN := 128.0
const LAY_TEXELS := 16
const VIEW_TEXELS := 8
## The lower layer: the ground its sheet spans before it repeats (the shaders' LOW_SPAN), its
## picture's texels a side, its view's picture's texels a unit, the heights it lies between, and how
## much of the sheet under its top is cloud (all of it: a thin shell lets a ray through a steep side).
const LOW_SPAN := 128.0
const LOW_SIZE := 2048
const LOW_VIEW_TEXELS := 8
const LOW_HIGH := -10.5
const LOW_FLOOR := -27.5
const LOW_SLAB := 40.0
## Each layer's own shadow's picture's texels a side; the land's shadow's.
const SHADE_SIZE := 1024
const LAND_SIZE := 512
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

## The walk's picture.
var picture: SubViewport
## The picture's size as a share of the view's, in pixels, each way. 1 everywhere: the lever if a
## phone's frame needs one (the clouds and their ink then show in blocks of 1 / share pixels).
var share := 1.0

var _sheet: ColorRect
var _walk: ShaderMaterial
var _draw: ShaderMaterial
var _screen: MeshInstance3D
var _lay: SubViewport
var _view: SubViewport
var _cast: SubViewport
var _low_lay: SubViewport
var _low_view: SubViewport
var _land: SubViewport
var _view_material: ShaderMaterial
var _cast_material: ShaderMaterial
var _low_view_material: ShaderMaterial
var _shade: SubViewport
var _low_shade: SubViewport
var _shade_materials: Array[ShaderMaterial] = []
var _land_material: ShaderMaterial
## How far the pictures have come: 0 the layouts asked for, 1 drawn, 2 the pictures made from them
## asked for, 3 drawn (and the sea shown). Each waits for a frame to have been drawn with the sea
## in the scene, so nothing is drawn from a layout that is not there yet.
var _stage := 0


func _enter_tree() -> void:
	RenderingServer.frame_post_draw.connect(_drawn)


func _exit_tree() -> void:
	RenderingServer.frame_post_draw.disconnect(_drawn)


func _drawn() -> void:
	if _stage == 0 and _lay != null:
		_stage = 1
		# The catalog's sheet has done its work.
		((_lay.get_child(0) as ColorRect).material as ShaderMaterial).set_shader_parameter("pieces", null)
	elif _stage == 2:
		_stage = 3
		_screen.visible = true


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
	var shore_map := ImageTexture.create_from_image(shore_image)
	# The top clouds: the layout, then the view of it and its shadows (asked for in _process, once
	# the layout is drawn).
	var lay := ShaderMaterial.new()
	lay.shader = LAY_SHADER
	lay.set_shader_parameter("pieces", load(PIECE_SHEET))
	lay.set_shader_parameter("seed", seed_value)
	_lay = _drawn_once(lay, Vector2i.ONE * int(SPAN) * LAY_TEXELS, true)
	_lay.render_target_update_mode = SubViewport.UPDATE_ONCE
	_view_material = ShaderMaterial.new()
	_view_material.shader = VIEW_SHADER
	_view_material.set_shader_parameter("layout", _lay.get_texture())
	_view_material.set_shader_parameter("mode", 0)
	# A view's picture is squeezed by the camera's pitch, so that it lies as the screen shows it. (Made
	# at its size once: a picture resized after a material took it can leave the material with the
	# old one.)
	var rise := sin(deg_to_rad(-IsoCamera.PITCH_DEG))
	_view = _drawn_once(_view_material, Vector2i(int(SPAN) * VIEW_TEXELS, int(round(SPAN * VIEW_TEXELS * rise))), true)
	_cast_material = ShaderMaterial.new()
	_cast_material.shader = VIEW_SHADER
	_cast_material.set_shader_parameter("layout", _lay.get_texture())
	_cast_material.set_shader_parameter("mode", 1)
	_cast = _drawn_once(_cast_material, Vector2i.ONE * int(SPAN) * VIEW_TEXELS, false)
	# The lower layer: its sheet (the sun is the screen's, so it can be drawn at once), then the view
	# of it; and the land's shadow.
	var low := ShaderMaterial.new()
	low.shader = LOW_SHADER
	low.set_shader_parameter("seed", seed_value)
	low.set_shader_parameter("SUN", SUN_BY_SCREEN)
	_low_lay = _drawn_once(low, Vector2i.ONE * LOW_SIZE, true)
	_low_lay.render_target_update_mode = SubViewport.UPDATE_ONCE
	_low_view_material = ShaderMaterial.new()
	_low_view_material.shader = VIEW_SHADER
	_low_view_material.set_shader_parameter("layout", _low_lay.get_texture())
	_low_view_material.set_shader_parameter("mode", 0)
	_low_view_material.set_shader_parameter("span", LOW_SPAN)
	_low_view_material.set_shader_parameter("high", LOW_HIGH)
	_low_view_material.set_shader_parameter("low", LOW_FLOOR)
	_low_view_material.set_shader_parameter("slab", LOW_SLAB)
	_low_view = _drawn_once(_low_view_material, Vector2i(int(LOW_SPAN) * LOW_VIEW_TEXELS, int(round(LOW_SPAN * LOW_VIEW_TEXELS * rise))), true)
	# Each layer's own shadow on itself, from above.
	for lower: bool in [false, true]:
		var shade := ShaderMaterial.new()
		shade.shader = VIEW_SHADER
		shade.set_shader_parameter("layout", (_low_lay if lower else _lay).get_texture())
		shade.set_shader_parameter("mode", 2)
		if lower:
			shade.set_shader_parameter("span", LOW_SPAN)
			shade.set_shader_parameter("high", LOW_HIGH)
			shade.set_shader_parameter("low", LOW_FLOOR)
			shade.set_shader_parameter("slab", LOW_SLAB)
		_shade_materials.append(shade)
	_shade = _drawn_once(_shade_materials[0], Vector2i.ONE * SHADE_SIZE, false)
	_low_shade = _drawn_once(_shade_materials[1], Vector2i.ONE * SHADE_SIZE, false)
	_land_material = ShaderMaterial.new()
	_land_material.shader = LAND_SHADER
	_land_material.set_shader_parameter("shore_map", shore_map)
	_land_material.set_shader_parameter("shore_reach", SHORE_REACH)
	_land = _drawn_once(_land_material, Vector2i.ONE * LAND_SIZE, true)
	_walk = ShaderMaterial.new()
	_walk.shader = WALK_SHADER
	_walk.set_shader_parameter("shore_map", shore_map)
	_walk.set_shader_parameter("shore_reach", SHORE_REACH)
	_walk.set_shader_parameter("top_layout", _lay.get_texture())
	_walk.set_shader_parameter("top_view", _view.get_texture())
	_walk.set_shader_parameter("top_cast", _cast.get_texture())
	_walk.set_shader_parameter("low_layout", _low_lay.get_texture())
	_walk.set_shader_parameter("low_view", _low_view.get_texture())
	_walk.set_shader_parameter("land_cast", _land.get_texture())
	_walk.set_shader_parameter("top_shade", _shade.get_texture())
	_walk.set_shader_parameter("low_shade", _low_shade.get_texture())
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


## A picture drawn by one material over all of it, when asked (half-float if `fine`).
func _drawn_once(material: ShaderMaterial, size: Vector2i, fine: bool) -> SubViewport:
	var made := SubViewport.new()
	made.disable_3d = true
	made.transparent_bg = true
	made.use_hdr_2d = fine
	made.size = size
	made.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var sheet := ColorRect.new()
	sheet.size = Vector2(size)
	sheet.material = material
	made.add_child(sheet)
	add_child(made)
	return made


## Whether the sea's pictures are drawn and it is on the screen.
func shown() -> bool:
	return _stage == 3


## The top clouds' layout, read back (a rendered run's checks): at each point of SPAN square, the
## top in red and green together and the underside in blue and alpha together (cloud where the top
## is over the underside), in the mock-up's heights, which lie SINK over the game's.
func layout_image() -> Image:
	return _lay.get_texture().get_image()


## A colour's display values, as the mock-up's shader mixes them.
static func _rgb(colour: Color) -> Vector3:
	return Vector3(colour.r, colour.g, colour.b)


## The camera, to both shaders, and the picture kept `share` of the view's size in pixels (the
## pixels drawn, not the canvas's units, which the window's stretch scales); and, once the layouts
## are drawn, the pictures made from them asked for, from the camera's angle.
func _process(_delta: float) -> void:
	var view := get_viewport()
	var camera := view.get_camera_3d()
	if camera == null:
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
	if _stage != 1:
		return
	# The layouts are drawn: now the views of them, from this camera's angle, and the land's shadow.
	_stage = 2
	for material: ShaderMaterial in [_view_material, _cast_material, _low_view_material, _shade_materials[0], _shade_materials[1]]:
		material.set_shader_parameter(&"u_cot", run / rise)
		material.set_shader_parameter(&"SUN", SUN_BY_SCREEN)
	_walk.set_shader_parameter(&"SUN_VIEW", SUN_BY_SCREEN)
	_land_material.set_shader_parameter(&"sun_ground", sun_across.normalized())
	for port: SubViewport in [_view, _cast, _low_view, _land, _shade, _low_shade]:
		port.render_target_update_mode = SubViewport.UPDATE_ONCE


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
