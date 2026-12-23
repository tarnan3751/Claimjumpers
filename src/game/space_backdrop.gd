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
## where, the far features (spiral galaxies, a ringed world and its colours), the comet, and the shift
## of every layer's stars and noise. The same seed and opening view always give the same sky; set_seed() turns a backdrop to
## another seed's sky by setting its uniforms alone (the system view does at every scan).
##
## Places are in each plane's own coordinates (backdrop.gdshader's) and measured from its clear
## middle (clear_middle()): where the ray from the opening view's camera through the home planet meets
## the plane. The clouds keep MID_CLEAR (on the middle plane; scaled by PLANE_SCALE on the others)
## from it and the far features FAR_CLEAR, so the home planet at the opening framing sits on open
## stars wherever that framing looks; the system view passes the opening view (set_seed()'s `eye`).
## The quad's reach follows what the camera can see (reach_for(), cover()).

## How far below the system's plane the quad lies.
const DEPTH := 6.0
const SHADER := preload("res://src/game/backdrop.gdshader")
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
const COMET_LENGTH := Vector2(4.0, 5.5)
## How many more turns the comet may take to keep off the far features, how far (far-plane units) it
## keeps from their reach, and how that is tested: points along it, from COMET_HEAD_REACH (middle-plane
## units) before its head, past its coma, to its tail's end; a galaxy's reach and the ringed world's
## (its ring's), in their radii.
const COMET_TRIES := 4
const COMET_CLEAR := 2.0
const COMET_SAMPLES := 10
const COMET_HEAD_REACH := 0.5
const GALAXY_REACH := 1.15
const WORLD_REACH := 2.1
## The galaxies' radii and the ringed world's radius on the far plane.
const GALAXY_RADIUS := Vector2(4.2, 5.6)
const WORLD_RADIUS := Vector2(1.8, 2.3)
## The ringed world's families, its lit and its shadow side: dusty gold, rose, sea teal and ice blue,
## muted towards the sky as a planet far off is, none in the home planet's violet.
const WORLD_TONES: Array[Array] = [
	[Color("7d6c58"), Color("45383f")],
	[Color("7f5a68"), Color("472d40")],
	[Color("4f7379"), Color("263f55")],
	[Color("677c9b"), Color("2c3a5e")],
]

## The far features' pictures (src/game/models/sky_features.gd, baked by the bake_sky_features
## scenario): the sheet, committed with its `.import` (mipmaps on), its size, and its cells, each sized
## to its kind's picture (FEATURE_CELLS: worlds, galaxies, comets), FEATURE_GUTTER apart and on
## multiples of it, so mipmaps down to the eighth never blend one picture into the next: six worlds a
## row in the first two rows, six galaxies a row in the next two, the three comets in the last.
const FEATURE_SHEET := "res://assets/textures/sky_features.png"
const FEATURE_SHEET_SIZE := Vector2i(1024, 688)
const FEATURE_CELLS: Array[Vector2i] = [Vector2i(160, 128), Vector2i(160, 144), Vector2i(320, 96)]
const FEATURE_GUTTER := 8
## How many rows of cells each kind takes.
const FEATURE_ROWS: Array[int] = [2, 2, 1]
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
## any camera looking at the origin down the system camera's axis, by default).
static func set_seed(backdrop: Node3D, seed: int, eye: Vector3 = OPENING_EYE) -> void:
	_apply(material_of(backdrop), seed, eye)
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
## at `eye` sees it (clear_middle()).
static func _apply(material: ShaderMaterial, seed: int, eye: Vector3) -> void:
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
	var far_turn := TAU * _unit(rng)
	for k: int in features:
		var kind: int = kinds.pop_at(rng.range_int(0, kinds.size() - 1))
		var angle := far_turn + PI * k + 0.8 * (_unit(rng) - 0.5)
		var distance := FAR_CLEAR + FAR_SPREAD * _unit(rng)
		var at := far_middle + Vector2(cos(angle), sin(angle)) * distance
		if kind == 2:
			world = Vector4(at.x, at.y, lerpf(WORLD_RADIUS.x, WORLD_RADIUS.y, _unit(rng)), lerpf(0.25, 0.4, _unit(rng)))
		else:
			galaxies[kind] = Vector4(at.x, at.y, lerpf(GALAXY_RADIUS.x, GALAXY_RADIUS.y, _unit(rng)), TAU * _unit(rng))
	# The comet, on three skies in five, its tail pointing away from the origin.
	var comet := Vector4.ZERO
	var comet_angle := TAU * _unit(rng)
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
	material.set_shader_parameter("galaxies", galaxies)
	material.set_shader_parameter("world", world)
	material.set_shader_parameter("cloud_count", deep + middle_count + wisps)
	material.set_shader_parameter("wisp_first", deep + middle_count)
	material.set_shader_parameter("offset", Vector2(_unit(rng), _unit(rng)))
	# Each cloud's density at its densest, drawn after everything else, so every sky keeps the clouds,
	# features and stars it had.
	var opacity := PackedFloat32Array()
	for k: int in CLOUDS:
		opacity.append(lerpf(CLOUD_OPACITY.x, CLOUD_OPACITY.y, _unit(rng)))
	material.set_shader_parameter("cloud_opacity", opacity)
	var world_tones: Array = WORLD_TONES[rng.range_int(0, WORLD_TONES.size() - 1)]
	material.set_shader_parameter("world_lit", world_tones[0])
	material.set_shader_parameter("world_shade", world_tones[1])
	# The comet kept off the far features as the opening view sees them: up to COMET_TRIES more turns
	# round the middle plane's clear middle, drawn after every other draw, and no comet if it still
	# crosses one.
	var tries := 0
	while comet.w > 0.0 and tries < COMET_TRIES and _comet_crosses(comet, eye, galaxies, world):
		var comet_turn := TAU * _unit(rng)
		comet = Vector4(comet_middle.x + cos(comet_turn) * comet_distance, comet_middle.y + sin(comet_turn) * comet_distance,
			comet_turn + 0.5 * (_unit(rng) - 0.5), comet_length)
		tries += 1
	if comet.w > 0.0 and _comet_crosses(comet, eye, galaxies, world):
		comet = Vector4.ZERO
	material.set_shader_parameter("comet", comet)
	var near_middle := clear_middle(eye, LAYER_DEPTHS[0])
	material.set_shader_parameter("clear", Vector4(near_middle.x, near_middle.y, middles[1].x, middles[1].y))


## Whether `comet` (the shader's: head, tail's angle, length, on the middle plane) comes within
## COMET_CLEAR far units of a far feature's reach as a camera at `eye` sees them: points along it, from
## before its head to its tail's end, carried to the far plane along the eye's rays.
static func _comet_crosses(comet: Vector4, eye: Vector3, galaxies: PackedVector4Array, world: Vector4) -> bool:
	var reaches: Array[Vector3] = []
	for galaxy: Vector4 in galaxies:
		if galaxy.z > 0.0:
			reaches.append(Vector3(galaxy.x, galaxy.y, galaxy.z * GALAXY_REACH))
	if world.z > 0.0:
		reaches.append(Vector3(world.x, world.y, world.z * WORLD_REACH))
	var along := Vector2(cos(comet.z), sin(comet.z))
	var head := Vector2(comet.x, comet.y)
	for k: int in COMET_SAMPLES + 1:
		var at := _mid_to_far(eye, head + along * lerpf(-COMET_HEAD_REACH, comet.w, float(k) / COMET_SAMPLES))
		for reach: Vector3 in reaches:
			if at.distance_to(Vector2(reach.x, reach.y)) < reach.z + COMET_CLEAR:
				return true
	return false


## A point of the middle plane (its coordinates) where the ray from `eye` through it meets the far
## plane, in the far plane's coordinates (scaled by FAR_SCALE, as the shader's).
static func _mid_to_far(eye: Vector3, at: Vector2) -> Vector2:
	var mid: float = LAYER_DEPTHS[2]
	var far: float = LAYER_DEPTHS[4]
	var point := Vector3(at.x, -mid, at.y - mid * BACK)
	var hit := eye + (point - eye) * ((eye.y + far) / (eye.y + mid))
	return Vector2(hit.x, hit.z + far * BACK) * FAR_SCALE


static func _unit(rng: SeededRng) -> float:
	return rng.range_int(0, 65535) / 65535.0
