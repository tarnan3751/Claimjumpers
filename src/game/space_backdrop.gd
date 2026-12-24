class_name SpaceBackdrop
extends RefCounted
## The space behind the planetary system (docs/reference/art-style.md, **Planets**): a comic
## splash page's sky in five planes stacked at five depths below the system (LAYER_DEPTHS: near
## sparkles, wisps, middle clouds and stars, deep clouds, the far stars and features), so they slide
## at their own rates as the view pans and zooms, drawn by backdrop.gdshader on one quad DEPTH below
## the system's plane, and the colour the system view clears to. One draw,
## unlit, casting nothing; nothing on it is as bright as a planet's lit side.
##
## Everything in it that differs from sky to sky comes from a seed through SeededRng: the clouds'
## count, planes, sizes, shapes, places, colours and densities, whether a star river crosses it and
## where, the far features (spiral galaxies, a ringed world, a comet: which, where and which of their
## pictures, src/game/models/sky_features.gd's, baked into FEATURE_SHEET), and the shift of every
## layer's stars and noise. The same seed and opening view always give the same sky; set_seed() turns a backdrop to
## another seed's sky by setting its uniforms alone (the system view does at every scan).
##
## Places are in each plane's own coordinates (backdrop.gdshader's) and measured from its clear
## middle (clear_middle()): where the ray from the opening view's camera through the home planet meets
## the plane. The clouds keep MID_CLEAR (on the middle plane; scaled by PLANE_SCALE on the others)
## from it and the far features FAR_CLEAR, so the home planet at the opening framing sits on open
## stars wherever that framing looks; the system view passes the opening view (set_seed()'s `eye`)
## and its planets, which the far features keep clear of where they can, all of them on its screen.
## The quad's reach follows what the camera can see (reach_for(), cover()).

## How far below the system's plane the quad lies.
const DEPTH := 6.0
const SHADER := preload("res://src/game/backdrop.gdshader")
const Features := preload("res://src/game/models/sky_features.gd")
## The depths of the sky's planes below the system's, mirroring backdrop.gdshader's NEAR_DEPTH,
## WISP_DEPTH, MID_DEPTH, DEEP_DEPTH and FAR_DEPTH (the system_sky scenario checks they agree): on the
## screen a plane D deep moves h / (h + D) as far as the planets do, h the camera's height.
const LAYER_DEPTHS: Array[float] = [3.0, 8.0, 16.0, 32.0, 90.0]
const LAYER_NAMES: Array[String] = ["near", "wisps", "middle", "deep", "far"]
## The cloud planes' depths (deep, middle, wisps: LAYER_DEPTHS' third, second and first), the far
## plane's coordinates' scale (the shader's FAR_SCALE) and the cotangent of the camera's pitch (its
## BACK), each plane's coordinates shifted by its depth times BACK along z.
const CLOUD_DEPTHS: Array[float] = [32.0, 16.0, 8.0]
const FAR_SCALE := 0.6667
const BACK := 0.57735
## A camera looking at the origin down the system camera's axis: every plane's clear middle is then
## its origin.
const OPENING_EYE := Vector3(0.0, 1.0, BACK)
## The widest screen the quad is sized for (wider than 21:9), and how far past the farthest screen
## corner's ray it reaches.
const WIDEST_ASPECT := 2.4
const COVER_ROOM := 6.0
## The tiling noise the clouds, the river and the base's patches are shaped from (tools/gen_textures.gd).
const NOISE_TEXTURE := "res://assets/textures/space_noise.png"
## Empty space, the backdrop's base colour and the colour the system view clears to: an indigo of
## the game's violet family, well lighter than the ink rather than the base's near-black sky, so the
## planets' ink line shows round them against it, as on a printed page; its deeper patches; the
## lifted tone of the river and the far features; the stars' two tints.
const SPACE := Color("27234f")
const SPACE_DEEP := Color("1c193f")
const SPACE_LIFT := Color("332e66")
const STAR_COOL := Color("b0c8d8")
const STAR_WARM := Color("d8c49c")
## The clouds' colour families, each its outer, middle and core tone: magenta, teal, deep blue,
## ember and green, deep and dark, none in the home planet's violet, the core well under a planet's
## lit side so a pale planet on a cloud still stands out.
const CLOUD_TONES: Array[Array] = [
	[Color("3f1638"), Color("5a1f4e"), Color("6a2257")],
	[Color("142f44"), Color("1a4553"), Color("1c535e")],
	[Color("19244f"), Color("223567"), Color("26396b")],
	[Color("3a1a33"), Color("57253a"), Color("6a2c38")],
	[Color("12333a"), Color("1a4a47"), Color("1f584d")],
]
## How many clouds at most (the shader's arrays) and at least.
const CLOUDS := 6
const CLOUDS_LEAST := 4
## The clouds' kinds, by radius on the middle plane (world units) and how many times longer than
## wide: one or two large, the rest small or long (stretched, bent and ragged).
const LARGE := Vector2(7.0, 10.0)
const SMALL := Vector2(3.4, 5.0)
const LONG := Vector2(3.4, 4.8)
const LONG_STRETCH := Vector2(2.0, 3.0)
## The wisps: thin, long and ragged, on the plane nearest the system.
const WISP := Vector2(1.6, 2.4)
const WISP_STRETCH := Vector2(3.0, 4.0)
## The scale of each cloud plane (deep, middle, wisps) against the middle: its depth's distance from
## a camera at the opening framing (about 17 units over the system) against the middle's, so a
## cloud of a size, and the clear circle, look alike on the screen on every plane.
const PLANE_SCALE: Array[float] = [1.48, 1.0, 0.76]
## How far the deep clouds' tones fall towards SPACE_DEEP, so they sit back.
const DEEP_FADE := 0.35
## How much of the sky behind it a cloud hides at its densest, the least and the most (it thins to
## nothing at its edge).
const CLOUD_OPACITY := Vector2(0.55, 0.9)
## How far past its radius (along its long axis) a cloud reaches at most: where its field can last
## reach the shader's EDGE, the gas's outer end, with the noise at its highest.
const CLOUD_REACH := 1.06
## The circle round each layer's origin the clouds (middle plane) and the far features (far plane)
## keep out of, and how much farther out they may lie.
const MID_CLEAR := 5.5
const MID_SPREAD := 6.0
const FAR_CLEAR := 20.0
const FAR_SPREAD := 10.0
## The star river: its chance in three of crossing a sky, how far its middle line passes from the
## far plane's origin, and its half width.
const RIVER_CHANCE := 2
const RIVER_OFF := Vector2(9.0, 18.0)
const RIVER_WIDTH := Vector2(2.6, 4.2)
## The comet: its chance in five, its distance from the middle plane's origin and its length.
const COMET_CHANCE := 3
const COMET_DISTANCE := Vector2(10.0, 14.0)
const COMET_LENGTH := Vector2(7.0, 9.6)
## The shares of its length a comet is tried at, in turn, where its whole length finds no room.
const COMET_FIT_LENGTHS: Array[float] = [1.0, 0.8, 0.65, 0.5]
## How far from level (radians, all told) a far feature or the comet may lie round its clear middle,
## to its right or its left.
const SIDE_SPREAD := 1.0
## How far (radians, all told) each far feature's own draw turns it off the side's angle.
const FEATURE_JITTER := 0.6
## The most a far world's body may be on the screen, as a share of the smallest target's on its sky, and
## how much more haze it takes than the other far features (backdrop.gdshader's feature_haze), so
## nobody takes it for a target.
const WORLD_SHARE := 0.5
const WORLD_HAZE := 0.18
## How many pixels a far feature's picture keeps from the screen's edge, a label, the HUD's plates, a
## planet and another feature's picture.
const ROOM_MARGIN := 6.0
## The turns round its clear middle (radians) a far feature tries, in order, its drawn angle first; and
## the shares of its drawn distance it tries them at, in order.
const FIT_TURNS: Array[float] = [0.0, 0.3, -0.3, 0.6, -0.6, 0.9, -0.9, 1.25, -1.25, PI, PI - 0.3, PI + 0.3, PI - 0.6,
	PI + 0.6, PI - 0.9, PI + 0.9, PI - 1.25, PI + 1.25, 1.6, -1.6]
const FIT_REACHES: Array[float] = [1.0, 1.25, 0.8, 1.5, 0.65, 1.8]
## The galaxies' radii and the ringed world's radius on the far plane.
const GALAXY_RADIUS := Vector2(4.2, 5.6)
const WORLD_RADIUS := Vector2(1.5, 1.9)
## How far the far plane is squeezed on the screen from top to bottom: the sine of the camera's pitch.
const PLANE_SQUASH := 0.866

## The far features' pictures (src/game/models/sky_features.gd, baked by the bake_sky_features
## scenario): the sheet, committed with its `.import` (mipmaps on), its size, and its cells, each sized
## to its kind's picture (FEATURE_CELLS: worlds, galaxies, comets), FEATURE_GUTTER apart and on
## multiples of it, so mipmaps down to the eighth never blend one picture into the next: six worlds a
## row in the first two rows, six galaxies a row in the next two, the six comets two a row in the last
## three.
const FEATURE_SHEET := "res://assets/textures/sky_features.png"
const FEATURE_SHEET_SIZE := Vector2i(1024, 944)
const FEATURE_CELLS: Array[Vector2i] = [Vector2i(160, 128), Vector2i(160, 144), Vector2i(480, 112)]
const FEATURE_GUTTER := 8
## How many rows of cells each kind takes.
const FEATURE_ROWS: Array[int] = [2, 2, 3]
enum { FEATURE_WORLD, FEATURE_GALAXY, FEATURE_COMET }

## Mixed into a seed before its sky is drawn from it.
const SKY_SALT := 0x5C1E5EED

static var _noise: ImageTexture


## The backdrop of `seed`: a quad `extent` world units from the origin each way along x and z,
## DEPTH below the system's plane. One draw, unlit, casting nothing.
static func make(seed: int, extent: float) -> Node3D:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("noise", noise_texture())
	material.set_shader_parameter("features_sheet", load(FEATURE_SHEET))
	material.set_shader_parameter("space", SPACE)
	material.set_shader_parameter("space_deep", SPACE_DEEP)
	material.set_shader_parameter("space_lift", SPACE_LIFT)
	material.set_shader_parameter("ink_color", MaterialKit.INK)
	material.set_shader_parameter("star_cool", STAR_COOL)
	material.set_shader_parameter("star_warm", STAR_WARM)
	_apply(material, seed, OPENING_EYE)
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, -1), Vector3(1, 0, -1), Vector3(1, 0, 1),
		Vector3(-1, 0, -1), Vector3(1, 0, 1), Vector3(-1, 0, 1)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = "Backdrop"
	instance.mesh = mesh
	instance.position = Vector3(0, -DEPTH, 0)
	instance.scale = Vector3(extent, 1.0, extent)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root := Node3D.new()
	root.name = "Backdrop"
	root.set_meta(&"seed", seed)
	root.add_child(instance)
	return root


## Turns `backdrop` (made by make()) to the sky of `seed`, its uniforms alone, its clear circles
## round the home planet as the camera at `eye` sees it (the opening view's position; OPENING_EYE,
## any camera looking at the origin down the system camera's axis, by default), its far features
## placed in the Room a camera at `fit_eye` (`eye` when none) leaves on a screen `screen` units across
## clear of `planets` (x, z on the system's plane, reach), the rectangles `blocked` and the far world
## under WORLD_SHARE of a target of radius `smallest`; with `show_features` false the far features'
## uniforms are left as they are (the system view fades them out, then fits them).
static func set_seed(backdrop: Node3D, seed: int, eye: Vector3 = OPENING_EYE,
		planets: PackedVector3Array = PackedVector3Array(), blocked: Array[Rect2] = [], screen: Vector2 = Vector2.ZERO,
		show_features: bool = true, smallest: float = 0.0, fit_eye: Vector3 = Vector3.ZERO) -> void:
	_apply(material_of(backdrop), seed, eye, planets, blocked, screen, show_features, smallest, fit_eye)
	backdrop.set_meta(&"seed", seed)
	backdrop.set_meta(&"eye", eye)


## The position of the system camera looking at `focus` from `distance` (SystemCamera's tilt).
static func eye_of(focus: Vector3, distance: float) -> Vector3:
	return focus + _camera_basis().z * distance


## The middle of the clear circle on the plane `depth` below the system's, in that plane's
## coordinates (backdrop.gdshader's): where the ray from a camera at `eye` through the home planet
## (the origin) meets the plane.
static func clear_middle(eye: Vector3, depth: float) -> Vector2:
	var hit := eye - eye * ((eye.y + depth) / eye.y)
	return Vector2(hit.x, hit.z + depth * BACK)


## How far from the origin the quad must reach, each way along x and z, for every view the system
## camera can take: looking at any point of `bounds` (world x, z) from as far as `widest`, on a screen
## as wide as `aspect` or WIDEST_ASPECT, whichever is wider. Each screen corner's ray meets the quad's
## plane inside it, with COVER_ROOM to spare.
static func reach_for(bounds: Rect2, widest: float, aspect: float) -> float:
	var basis := _camera_basis()
	var half := tan(deg_to_rad(SystemCamera.FOV_DEG) * 0.5)
	var wide := maxf(aspect, WIDEST_ASPECT)
	var reach := 0.0
	for focus: Vector2 in [bounds.position, bounds.end, Vector2(bounds.position.x, bounds.end.y),
			Vector2(bounds.end.x, bounds.position.y)]:
		var eye := eye_of(Vector3(focus.x, 0.0, focus.y), widest)
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
			var ray := (basis.x * corner.x * half * wide + basis.y * corner.y * half - basis.z).normalized()
			var hit := eye + ray * ((eye.y + DEPTH) / -ray.y)
			reach = maxf(reach, maxf(absf(hit.x), absf(hit.z)))
	return reach + COVER_ROOM


## Sets how far `backdrop`'s quad reaches from the origin each way (reach_for()).
static func cover(backdrop: Node3D, extent: float) -> void:
	(backdrop.get_child(0) as Node3D).scale = Vector3(extent, 1.0, extent)


## How far `backdrop`'s quad reaches from the origin each way.
static func extent_of(backdrop: Node3D) -> float:
	return (backdrop.get_child(0) as Node3D).scale.x


static func _camera_basis() -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), deg_to_rad(SystemCamera.YAW_DEG), 0.0))


## The cell of the far feature `index` of `kind` (FEATURE_WORLD, FEATURE_GALAXY, FEATURE_COMET) in the
## sheet, pixels.
static func feature_cell(kind: int, index: int) -> Rect2i:
	var size := FEATURE_CELLS[kind]
	var step := size + Vector2i.ONE * FEATURE_GUTTER
	var top := FEATURE_GUTTER
	for before: int in kind:
		top += (FEATURE_CELLS[before].y + FEATURE_GUTTER) * FEATURE_ROWS[before]
	var across := (FEATURE_SHEET_SIZE.x - FEATURE_GUTTER) / step.x
	return Rect2i(Vector2i(FEATURE_GUTTER + (index % across) * step.x, top + (index / across) * step.y), size)


## The seed of the sky `backdrop` shows.
static func seed_of(backdrop: Node3D) -> int:
	return backdrop.get_meta(&"seed", 0)


## The eye `backdrop`'s sky was laid out for (set_seed()).
static func eye_of_sky(backdrop: Node3D) -> Vector3:
	return backdrop.get_meta(&"eye", OPENING_EYE)


## The shader material of a backdrop make() made.
static func material_of(backdrop: Node3D) -> ShaderMaterial:
	return (backdrop.get_child(0) as MeshInstance3D).mesh.surface_get_material(0) as ShaderMaterial


## Draws the backdrop's material once, so its shader compiles before the screen opens, the one new
## shader the system screen brings (the planets draw with the kit's toon, ink and hologram shaders, a
## planet's outline on a ShaderMaterial of the ink shader with another uniform value and its colony on
## the rival one, no new variant): a quad a thousandth of a unit across one unit along -Z from
## `parent` (put it under the camera, so the quad is in view and draws), freed 0.2 s later. Main
## thread.
static func warm(parent: Node) -> void:
	var root := make(0, 0.001)
	var quad := root.get_child(0) as MeshInstance3D
	root.remove_child(quad)
	root.free()
	quad.position = Vector3(0, 0, -1)
	quad.rotation_degrees = Vector3(90, 0, 0)
	parent.add_child(quad)
	parent.get_tree().create_timer(0.2).timeout.connect(quad.queue_free)


## The noise texture, loaded once, with its mipmaps.
static func noise_texture() -> ImageTexture:
	if _noise == null:
		var image := (load(NOISE_TEXTURE) as Image).duplicate() as Image
		image.generate_mipmaps()
		_noise = ImageTexture.create_from_image(image)
	return _noise


## Sets every uniform that follows the seed, every place round its plane's clear middle as the camera
## at `eye` sees it (clear_middle()), the far features and the comet clear of `planets` (x, z on the
## system's plane, reach) where they can be.
static func _apply(material: ShaderMaterial, seed: int, eye: Vector3,
		planets: PackedVector3Array = PackedVector3Array(), blocked: Array[Rect2] = [], screen: Vector2 = Vector2.ZERO,
		show_features: bool = true, smallest: float = 0.0, fit_eye: Vector3 = Vector3.ZERO) -> void:
	var middles: Array[Vector2] = []
	for depth: float in CLOUD_DEPTHS:
		middles.append(clear_middle(eye, depth))
	var far_middle := clear_middle(eye, LAYER_DEPTHS[4]) * FAR_SCALE
	var comet_middle := middles[1]
	# The seed spread over all 32 bits first: xorshift's first draws from small, close seeds are close.
	var rng := SeededRng.new(((seed ^ SKY_SALT) * 2654435761) & 0xFFFFFFFF)
	rng.next_u32()
	# The clouds, back to front: one or two deep ones, large and dark; then the middle ones, one of
	# them large on half the skies, the rest small or long; then none to two wisps. Each plane's sizes
	# and distances are its own depth's (PLANE_SCALE), so they look alike in size on the screen; the
	# deep and middle clouds each take a slice of the circle from a turn of the seed's, so open sky
	# stays between them, and overlap across the planes.
	var deep := rng.range_int(1, 2)
	var wisps := rng.range_int(0, 2)
	var middle_count := rng.range_int(CLOUDS_LEAST, CLOUDS) - deep - wisps
	if middle_count < 1:
		wisps -= 1 - middle_count
		middle_count = 1
	var big_middle := rng.chance(1, 2)
	var clouds := PackedVector4Array()
	var shapes := PackedVector4Array()
	var outer := PackedColorArray()
	var middle := PackedColorArray()
	var core := PackedColorArray()
	var turn := TAU * _unit(rng)
	var sliced := deep + middle_count
	for k: int in CLOUDS:
		var plane := 0 if k < deep else 1 if k < deep + middle_count else 2
		var depth: float = PLANE_SCALE[plane]
		var radius := 0.0
		var shape := Vector4(TAU * _unit(rng), 1.0, 0.0, 0.2 * _unit(rng))
		if plane == 0 or (k == deep and big_middle):
			radius = lerpf(LARGE.x, LARGE.y, _unit(rng))
		elif plane == 2:
			radius = lerpf(WISP.x, WISP.y, _unit(rng))
			shape.y = lerpf(WISP_STRETCH.x, WISP_STRETCH.y, _unit(rng))
			shape.z = lerpf(-0.4, 0.4, _unit(rng))
			shape.w = lerpf(0.8, 1.0, _unit(rng))
		elif rng.chance(1, 2):
			radius = lerpf(LONG.x, LONG.y, _unit(rng))
			shape.y = lerpf(LONG_STRETCH.x, LONG_STRETCH.y, _unit(rng))
			shape.z = lerpf(-0.35, 0.35, _unit(rng))
			shape.w = lerpf(0.5, 1.0, _unit(rng))
		else:
			radius = lerpf(SMALL.x, SMALL.y, _unit(rng))
		var slice := k if plane < 2 else rng.range_int(0, maxi(sliced - 1, 0))
		var angle := turn + TAU * (slice + 0.15 + 0.7 * _unit(rng)) / maxf(sliced, 1)
		var distance := MID_CLEAR + CLOUD_REACH * radius * shape.y + MID_SPREAD * _unit(rng)
		var shown := k < deep + middle_count + wisps
		clouds.append(Vector4(middles[plane].x + cos(angle) * distance * depth, middles[plane].y + sin(angle) * distance * depth,
			radius * depth if shown else 0.0, plane))
		shapes.append(shape)
		var tones: Array = CLOUD_TONES[rng.range_int(0, CLOUD_TONES.size() - 1)]
		var fade := DEEP_FADE if plane == 0 else 0.0
		outer.append((tones[0] as Color).lerp(SPACE_DEEP, fade))
		middle.append((tones[1] as Color).lerp(SPACE_DEEP, fade))
		core.append((tones[2] as Color).lerp(SPACE_DEEP, fade))
	# The river, on two skies in three: its line's angle, its offset from the far plane's origin.
	var river := Vector4.ZERO
	var river_angle := TAU * _unit(rng)
	var river_off := lerpf(RIVER_OFF.x, RIVER_OFF.y, _unit(rng))
	var river_width := lerpf(RIVER_WIDTH.x, RIVER_WIDTH.y, _unit(rng))
	if rng.chance(RIVER_CHANCE, 3):
		river = Vector4(far_middle.x - sin(river_angle) * river_off, far_middle.y + cos(river_angle) * river_off, river_angle,
			river_width)
	# The far features: one or two of a spiral galaxy, a second galaxy and the ringed world, each on
	# its own side of the far plane's origin.
	var features := rng.range_int(1, 2)
	var kinds: Array[int] = [0, 1, 2]
	var galaxies := PackedVector4Array([Vector4.ZERO, Vector4.ZERO])
	var world := Vector4.ZERO
	# To the left or the right of the home planet, where the wide screen has room for a feature
	# under the header and above the bottom edge.
	var far_turn := _side(_unit(rng))
	for k: int in features:
		var kind: int = kinds.pop_at(rng.range_int(0, kinds.size() - 1))
		var angle := far_turn + PI * k + FEATURE_JITTER * (_unit(rng) - 0.5)
		var distance := FAR_CLEAR + FAR_SPREAD * _unit(rng)
		var at := far_middle + Vector2(cos(angle), sin(angle)) * distance
		if kind == 2:
			# Its .w, the tilt the shader's ring once took, is drawn still and unused, so what follows
			# keeps its draws.
			world = Vector4(at.x, at.y, lerpf(WORLD_RADIUS.x, WORLD_RADIUS.y, _unit(rng)), lerpf(0.25, 0.4, _unit(rng)))
		else:
			galaxies[kind] = Vector4(at.x, at.y, lerpf(GALAXY_RADIUS.x, GALAXY_RADIUS.y, _unit(rng)), 0.0)
			# Its turn's draw, kept so what follows stays: a galaxy shows at the turn it was baked at, lit
			# as the scene is; the pictures' own turns and tilts vary them.
			_unit(rng)
	# The comet, on three skies in five, its tail pointing away from the origin.
	var comet := Vector4.ZERO
	var comet_angle := _side(_unit(rng))
	var comet_distance := lerpf(COMET_DISTANCE.x, COMET_DISTANCE.y, _unit(rng))
	var comet_length := lerpf(COMET_LENGTH.x, COMET_LENGTH.y, _unit(rng))
	if rng.chance(COMET_CHANCE, 5):
		comet = Vector4(comet_middle.x + cos(comet_angle) * comet_distance, comet_middle.y + sin(comet_angle) * comet_distance,
			comet_angle + 0.5 * (_unit(rng) - 0.5), comet_length)
	material.set_shader_parameter("clouds", clouds)
	material.set_shader_parameter("cloud_shapes", shapes)
	material.set_shader_parameter("cloud_outer", outer)
	material.set_shader_parameter("cloud_mid", middle)
	material.set_shader_parameter("cloud_core", core)
	material.set_shader_parameter("river", river)
	material.set_shader_parameter("cloud_count", deep + middle_count + wisps)
	material.set_shader_parameter("wisp_first", deep + middle_count)
	material.set_shader_parameter("offset", Vector2(_unit(rng), _unit(rng)))
	# Each cloud's density at its densest, drawn after everything else, so every sky keeps the clouds,
	# features and stars it had.
	var opacity := PackedFloat32Array()
	for k: int in CLOUDS:
		opacity.append(lerpf(CLOUD_OPACITY.x, CLOUD_OPACITY.y, _unit(rng)))
	material.set_shader_parameter("cloud_opacity", opacity)
	# Which ringed world's picture (in the draw that once picked its tones, so what follows stays).
	var world_picture := rng.range_int(0, Features.WORLD_SEEDS.size() - 1)
	# Which galaxies' and comet's pictures, drawn after everything else.
	var galaxy_pictures: Array[int] = [rng.range_int(0, Features.GALAXIES.size() - 1),
		rng.range_int(0, Features.GALAXIES.size() - 1)]
	if galaxy_pictures[1] == galaxy_pictures[0]:
		galaxy_pictures[1] = (galaxy_pictures[0] + 1) % Features.GALAXIES.size()
	var comet_picture := rng.range_int(0, Features.COMET_COUNT - 1)
	# Each far feature and the comet fitted into the room the opening view leaves (Room): the world
	# first, then the galaxies, then the comet, each kept clear of those placed before it; one that
	# finds no clear place is left out of the sky.
	var room_eye := eye if fit_eye == Vector3.ZERO else fit_eye
	var room := Room.new(room_eye, screen, planets, blocked, smallest)
	world = room.place(world, Features.WORLD_FRAME, _tall(FEATURE_WORLD), far_middle, true)
	for k: int in 2:
		galaxies[k] = room.place(galaxies[k], Features.GALAXY_FRAME, _tall(FEATURE_GALAXY), far_middle, false)
	comet = room.place_comet(comet, comet_middle)
	# The far features as the shader draws them: [galaxy, galaxy, world, comet], each its middle on
	# the far plane, half its picture's width and its turn on the screen, and its cell.
	var placed := PackedVector4Array()
	var cells := PackedVector4Array()
	for k: int in 2:
		var galaxy := galaxies[k]
		placed.append(Vector4(galaxy.x, galaxy.y, galaxy.z * Features.GALAXY_FRAME, galaxy.w))
		cells.append(_cell_uv(FEATURE_GALAXY, galaxy_pictures[k]))
	placed.append(Vector4(world.x, world.y, world.z * Features.WORLD_FRAME, 0.0))
	cells.append(_cell_uv(FEATURE_WORLD, world_picture))
	# Carried to the far plane through the eye it was fitted for, as Room checked it.
	placed.append(_comet_feature(comet, room_eye))
	cells.append(_cell_uv(FEATURE_COMET, comet_picture))
	var near_middle := clear_middle(eye, LAYER_DEPTHS[0])
	material.set_shader_parameter("clear", Vector4(near_middle.x, near_middle.y, middles[1].x, middles[1].y))
	if not show_features:
		# The far features as they are, for the system view to fade out before fit_sky places them.
		return
	material.set_shader_parameter("features", placed)
	material.set_shader_parameter("feature_cells", cells)
	var tall := PackedFloat32Array()
	for cell: Vector4 in cells:
		tall.append(cell.w * FEATURE_SHEET_SIZE.y / maxf(cell.z * FEATURE_SHEET_SIZE.x, 0.001))
	material.set_shader_parameter("feature_tall", tall)
	material.set_shader_parameter("feature_haze", PackedFloat32Array([0.0, 0.0, WORLD_HAZE, 0.0]))
	# The comet is drawn in its picture's own colours; the galaxies and the world are muted by distance.
	material.set_shader_parameter("feature_plain", PackedFloat32Array([0.0, 0.0, 0.0, 1.0]))


## A kind's picture's height against its width (FEATURE_CELLS).
static func _tall(kind: int) -> float:
	return float(FEATURE_CELLS[kind].y) / FEATURE_CELLS[kind].x


## Where the world point `point` shows on a screen `screen` units across of a camera at `eye`
## (SystemCamera's tilt and field of view), from its top left corner.
static func screen_point(eye: Vector3, point: Vector3, screen: Vector2) -> Vector2:
	var basis := _camera_basis()
	var to := point - eye
	var ahead := maxf(-to.dot(basis.z), 0.001)
	var half := tan(deg_to_rad(SystemCamera.FOV_DEG) * 0.5) * ahead
	var at := Vector2(to.dot(basis.x) / (half * screen.x / screen.y), to.dot(basis.y) / half)
	return Vector2((at.x * 0.5 + 0.5) * screen.x, (0.5 - at.y * 0.5) * screen.y)


## A cell of the sheet (feature_cell) in the sheet's shares: (u, v, width, height).
static func _cell_uv(kind: int, index: int) -> Vector4:
	var cell := feature_cell(kind, index)
	var size := Vector2(FEATURE_SHEET_SIZE)
	return Vector4(cell.position.x / size.x, cell.position.y / size.y, cell.size.x / size.x, cell.size.y / size.y)


## `comet` (head, tail's angle and length on the middle plane, as placed) carried to the far plane along
## the rays of a camera at `eye`, as the shader draws its picture: the middle of the picture, half its
## width (it spans its length COMET_FRAME each way, its head COMET_HEAD_AT of the way along) and its
## turn on the screen (the picture's +x, its head's side, pointing from its tail to its head, the far
## plane's slant (PLANE_SQUASH) taken into account); all zero for none.
static func _comet_feature(comet: Vector4, eye: Vector3) -> Vector4:
	if comet.w <= 0.0:
		return Vector4.ZERO
	var head_mid := Vector2(comet.x, comet.y)
	var head := _mid_to_far(eye, head_mid)
	var tail := _mid_to_far(eye, head_mid + Vector2(cos(comet.z), sin(comet.z)) * comet.w)
	var length := head.distance_to(tail)
	var forward := (head - tail) / maxf(length, 0.001)
	var width := 2.0 * Features.COMET_FRAME * length
	var middle := head - forward * (Features.COMET_HEAD_AT - 0.5) * width
	return Vector4(middle.x, middle.y, width * 0.5, atan2(forward.y * PLANE_SQUASH, forward.x))


## A point of the middle plane (its coordinates) where the ray from `eye` through it meets the far
## plane, in the far plane's coordinates (scaled by FAR_SCALE, as the shader's).
static func _mid_to_far(eye: Vector3, at: Vector2) -> Vector2:
	var mid: float = LAYER_DEPTHS[2]
	var far: float = LAYER_DEPTHS[4]
	var point := Vector3(at.x, -mid, at.y - mid * BACK)
	var hit := eye + (point - eye) * ((eye.y + far) / (eye.y + mid))
	return Vector2(hit.x, hit.z + far * BACK) * FAR_SCALE


## The room the opening view leaves the far features (_apply): the screen `screen` pixels (16:9 at 1280
## by 720 when none is given) of a camera at `eye`, less the planets' bodies and reaches (`planets`: x, z
## on the system's plane, reach) and the rectangles `blocked` (screen pixels: the planets' labels and
## the HUD's plates), a margin of ROOM_MARGIN pixels round each and round the screen's edge, and the
## pictures placed so far. A far feature's picture is placed only where all of it, the whole picture's
## box, lies in that room.
class Room:
	var eye: Vector3
	var screen: Vector2
	var planets: Array[Vector3] = []
	var blocked: Array[Rect2] = []
	var taken: Array[Rect2] = []
	## The home planet's middle on the screen, and how far from it the targets stand at most (their
	## middles plus their reaches): the ring a far world keeps out of where it can.
	var home := Vector2.ZERO
	var ring := 0.0
	## The most a far world's body's radius may be on the screen, pixels: WORLD_SHARE of the smallest
	## target's (none when no target is given).
	var world_most := INF

	func _init(at_eye: Vector3, size: Vector2, planet_list: PackedVector3Array, rects: Array[Rect2],
			smallest: float) -> void:
		eye = at_eye
		screen = size if size.x > 0.0 else Vector2(1280, 720)
		blocked = rects
		home = to_px(Vector3.ZERO)
		if smallest > 0.0:
			world_most = (to_px(SpaceBackdrop._camera_basis().x * smallest) - home).length() * SpaceBackdrop.WORLD_SHARE
		for planet: Vector3 in planet_list:
			var middle := to_px(Vector3(planet.x, 0.0, planet.y))
			var reach := (to_px(Vector3(planet.x, 0.0, planet.y) + SpaceBackdrop._camera_basis().x * planet.z) - middle).length()
			planets.append(Vector3(middle.x, middle.y, reach))
			if not is_zero_approx(planet.x) or not is_zero_approx(planet.y):
				ring = maxf(ring, middle.distance_to(home) + reach)

	## Where the world point `point` shows on the screen, pixels from its top left corner.
	func to_px(point: Vector3) -> Vector2:
		return SpaceBackdrop.screen_point(eye, point, screen)

	## Where the point `at` of the far plane shows on the screen, pixels.
	func far_px(at: Vector2) -> Vector2:
		var depth: float = SpaceBackdrop.LAYER_DEPTHS[4]
		return to_px(Vector3(at.x / SpaceBackdrop.FAR_SCALE, -depth, at.y / SpaceBackdrop.FAR_SCALE - depth * SpaceBackdrop.BACK))

	## The box on the screen of a picture `half` far units wide each way and `tall` times as high,
	## upright round the far plane's point `at`, as the shader draws it.
	func box(at: Vector2, half: float, tall: float) -> Rect2:
		var middle := far_px(at)
		var across := far_px(at + Vector2(half, 0.0)).distance_to(middle)
		return Rect2(middle - Vector2(across, across * tall), Vector2(across, across * tall) * 2.0)

	## Whether all of `rect` lies in the room.
	func clear(rect: Rect2) -> bool:
		var inside := Rect2(Vector2.ZERO, screen).grow(-SpaceBackdrop.ROOM_MARGIN)
		if not inside.encloses(rect):
			return false
		var wider := rect.grow(SpaceBackdrop.ROOM_MARGIN)
		for other: Rect2 in blocked + taken:
			if wider.intersects(other):
				return false
		for planet: Vector3 in planets:
			var nearest := Vector2(clampf(planet.x, wider.position.x, wider.end.x), clampf(planet.y, wider.position.y, wider.end.y))
			if nearest.distance_to(Vector2(planet.x, planet.y)) < planet.z:
				return false
		return true

	## `feature` (middle x, z on the far plane, radius, turn) placed in the room, its picture `frame`
	## of its radius each way and `tall` times as high: the first clear place of FIT_TURNS round the
	## far plane's clear middle `middle` (its drawn angle first) at each of FIT_REACHES of its drawn
	## distance (no nearer than FAR_CLEAR); with `outside_ring` (the far world), only beyond the targets'
	## ring. None (radius 0) where nothing is clear, or for none.
	func place(feature: Vector4, frame: float, tall: float, middle: Vector2, outside_ring: bool) -> Vector4:
		if feature.z <= 0.0:
			return Vector4.ZERO
		var at := Vector2(feature.x, feature.y)
		var angle := (at - middle).angle()
		var distance := (at - middle).length()
		for reach: float in SpaceBackdrop.FIT_REACHES:
			for turn: float in SpaceBackdrop.FIT_TURNS:
				var tried := middle + Vector2(cos(angle + turn), sin(angle + turn)) * maxf(distance * reach, SpaceBackdrop.FAR_CLEAR)
				var radius := feature.z
				if outside_ring:
					# A far world no larger on the screen than world_most.
					var unit := far_px(tried + Vector2(1.0, 0.0)).distance_to(far_px(tried))
					radius = minf(radius, world_most / maxf(unit, 0.001))
				var rect := box(tried, radius * frame, tall)
				if outside_ring and rect.get_center().distance_to(home) - rect.size.x * 0.5 < ring:
					continue
				if clear(rect):
					taken.append(rect)
					return Vector4(tried.x, tried.y, radius, feature.w)
		return Vector4.ZERO

	## `comet` (head, tail's angle and length on the middle plane) placed in the room: its head at the
	## first clear place of FIT_TURNS round the middle plane's clear middle `middle` at each of
	## FIT_REACHES of its drawn distance, its tail turned with it, away from the home planet; where its
	## whole length finds no room, the same again at each of COMET_FIT_LENGTHS of it (a narrow screen
	## has less room for its long picture). None where nothing is clear, or for none.
	func place_comet(comet: Vector4, middle: Vector2) -> Vector4:
		if comet.w <= 0.0:
			return Vector4.ZERO
		var head := Vector2(comet.x, comet.y)
		var angle := (head - middle).angle()
		var lean := comet.z - angle
		var distance := (head - middle).length()
		for share: float in SpaceBackdrop.COMET_FIT_LENGTHS:
			for reach: float in SpaceBackdrop.FIT_REACHES:
				for turn: float in SpaceBackdrop.FIT_TURNS:
					var tried := middle + Vector2(cos(angle + turn), sin(angle + turn)) * distance * reach
					var placed := Vector4(tried.x, tried.y, angle + turn + lean, comet.w * share)
					var picture := SpaceBackdrop._comet_feature(placed, eye)
					var rect := _comet_box(picture)
					if clear(rect):
						taken.append(rect)
						return placed
		return Vector4.ZERO

	## The box on the screen round a comet's picture (the shader's features[3]): the picture's own box,
	## half its width and its height round its middle, turned as the shader turns it, bounded.
	func _comet_box(picture: Vector4) -> Rect2:
		var middle := far_px(Vector2(picture.x, picture.y))
		var across := far_px(Vector2(picture.x + picture.z, picture.y)).distance_to(middle)
		var along := Vector2(cos(picture.w), sin(picture.w)) * across
		var up := Vector2(-sin(picture.w), cos(picture.w)) * across * SpaceBackdrop._tall(SpaceBackdrop.FEATURE_COMET)
		var bound := Rect2(middle + along + up, Vector2.ZERO)
		for corner: Vector2 in [middle + along - up, middle - along + up, middle - along - up]:
			bound = bound.expand(corner)
		return bound

## An angle round a plane's clear middle from a unit draw `unit`: to the right (its first half) or the
## left (its second), within SIDE_SPREAD of level, so what is placed there keeps to the wide screen's
## sides, clear of the header and the bottom edge.
static func _side(unit: float) -> float:
	var half := 0.0 if unit < 0.5 else PI
	return half + SIDE_SPREAD * (fmod(unit * 2.0, 1.0) - 0.5)


static func _unit(rng: SeededRng) -> float:
	return rng.range_int(0, 65535) / 65535.0
