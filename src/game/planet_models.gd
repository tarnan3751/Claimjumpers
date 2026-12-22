class_name PlanetModels
extends RefCounted
## The planets of the system screen and the space behind them (docs/reference/art-style.md,
## **Planets**): the home planet, whose colony grows with the Command Center; a target planet, its
## look, its size and its reach its seed's; and the backdrop. Each comes back as a node at the
## origin, pole up (+Y), the size asked, its body and its ink outline set with their materials.
## Everything on it that moves (the slow spin, a ring's drift, a moon's or satellite's orbit, a
## lamp's blink, a glow's pulse) moves in the vertex shader on the animation clock: no script runs
## per frame.
##
## The builders are in src/game/models/planets.gd; this file turns what they make into nodes. The
## same arguments always give the same planet. A planet is lit by one light shining along SUN, the
## system's sun, which the system view points its DirectionalLight3D along.
##
## Building is array work, a few milliseconds a target and more for the home planet, too slow for
## a screen to build seven in a frame: home_data() and target_data() do that work and touch no node
## or resource, so they may run on a worker thread (WorkerThreadPool, as ModelPreview's pictures
## are built), and node() makes the meshes and the node from it on the main thread, a fraction of a
## millisecond. home() and target() are the two in turn; home() keeps the home planet's meshes a
## level and look, so after the first it costs only the node.
##
## A planet's body is one MeshInstance3D: its own parts on the kit's toon material, a target's
## colony in a second surface on the rival colony's material (the faction tint, MaterialKit.rival),
## and any hologram parts in a third on the hologram material (none today); its outline
## a second instance on MaterialKit.ink_floating, which is not clamped at the ground, so the lower
## half keeps its line. At most four draws a planet, and the body's surfaces into the shadow map. A
## target's axial tilt is the two instances' (PlanetData.tilt), so it costs nothing.

const Builders := preload("res://src/game/models/planets.gd")

## The direction the system's one light shines along, unit length: from the upper left of a camera
## looking down at the system from +Z, and from behind it, so the side of a planet the camera sees
## is lit, its pole (where the colony stands) in the lit band, and its terminator a crescent of the
## mid and shadow bands, the shadow's halftone in it, down its right side.
const SUN := Vector3(0.5503, -0.6003, -0.5803)
## The ways a planet can be drawn, for the look study (the planet_gallery scenario): INKED, the
## chosen look and the default, facets and the full ink line; HEAVY, a heavier line on fewer, larger facets; SMOOTH,
## the same facets of paint shaded as a smooth sphere, a thinner line, a clean curved terminator.
enum Look { INKED, HEAVY, SMOOTH }
## The look the game draws its planets in, every call's default: the chosen one. The study's
## variants are passed explicitly; no shipped path reads mutable state for it.
const LOOK := Look.INKED
## The radii a target is drawn for: target() clamps to them, and everything on a target, its colony
## included, keeps its proportion to the radius across them. TARGET_SIZES holds the radii
## target_radius() gives.
const TARGET_RADII := Vector2(0.4, 1.3)
const TARGET_SIZES := Vector2(0.45, 1.25)
## On every planet's node: how far from its centre anything of it reaches over its whole motion
## (its rings, its moons' and satellites' orbits, a bobbing halo), world units, worked out from its
## vertices: at most target_reach() for a target (never past MAX_TARGET_REACH times its radius) and
## HOME_REACH for the home planet, which placement spaces planets by.
const REACH_META := "reach"
const MAX_TARGET_REACH := Builders.MAX_TARGET_REACH
## The home planet's radius, and how far its ring and satellites reach from its centre, world units:
## it is built at radius 1 (Builders.HOME_REACH 1.6 at that scale) and scaled up.
const HOME_RADIUS := 1.2
const HOME_REACH := Builders.HOME_REACH * HOME_RADIUS
## How far a BOB part rises: mirrors BOB_HEIGHT in effects.gdshaderinc, which moves it (the
## planet_gallery scenario checks the two agree).
const BOB_HEIGHT := 0.08
## The backdrop keeps a circle of this radius round the origin, behind the home planet, clear of
## nebula plates, so the home planet always sits on plain space.
const BACKDROP_CLEAR := 3.0
## How far a planet's culling box (custom_aabb) stands past its reach, for its ink line.
const BOX_MARGIN := 0.2
## How far below the system's plane the backdrop lies.
const BACKDROP_DEPTH := 6.0
const BACKDROP_SHADER := preload("res://src/game/backdrop.gdshader")
## The backdrop's nebula plates: how many at most (the shader's array), their colours (magenta, teal
## and deep blue, deep and dark: none in the home planet's violet, and nothing behind the planets is
## as bright as their lit sides) and the stars' tint.
const PLATES := 7
const PLATE_COLOURS: Array[Color] = [Color("5a1d55"), Color("164c56"), Color("1b3566"), Color("124a3e"),
	Color("6a1d47")]
const STAR_TINT := Color("a8c8d8")
## Empty space behind the stars and plates, the backdrop's base colour and the colour the system
## view clears to: an indigo of the game's violet family, well lighter than the ink rather than the
## base's near-black sky, so the planets' ink line shows round them against it, as on a printed page.
const SPACE := Color("27234f")

## A planet's surface arrays, worked out by home_data() or target_data(), for node(): its own
## opaque parts, a target's colony, the holograms of both, the outline of both, its reach and its
## axial tilt.
class PlanetData:
	var name := ""
	var opaque: Array = []
	var colony: Array = []
	var holo: Array = []
	var outline: Array = []
	var reach := 1.0
	var tilt := Basis()

## The home planet's data by "level:look", and its meshes ([body, outline]) likewise; each target
## seed's reach as a share of its radius (target_reach). The data and the shares are guarded, as a
## worker thread may ask for them; the meshes are made on the main thread only.
static var _home_data: Dictionary[String, PlanetData] = {}
static var _home_meshes: Dictionary[String, Array] = {}
static var _shares: Dictionary[int, float] = {}
static var _guard := Mutex.new()


## Draws the backdrop's material once, so its shader compiles before the screen opens, the one new
## shader the planets bring (they draw with the kit's toon, ink and hologram shaders, a planet's
## outline on a ShaderMaterial of the ink shader with another uniform value and its colony on the
## rival one, no new variant): a quad a thousandth of a unit across one unit along -Z from `parent`
## (put it under the camera, so the quad is in view and draws), freed 0.2 s later. Main thread.
static func warm(parent: Node) -> void:
	var root := backdrop(0, 0.001)
	var quad := root.get_child(0) as MeshInstance3D
	root.remove_child(quad)
	root.free()
	quad.position = Vector3(0, 0, -1)
	quad.rotation_degrees = Vector3(90, 0, 0)
	parent.add_child(quad)
	parent.get_tree().create_timer(0.2).timeout.connect(quad.queue_free)


## The home planet at Command Center `cc_level` (clamped to 1 to 10), radius HOME_RADIUS: the base's
## violet ground and the colony on it round the north pole, a step a level, in `look` (the chosen
## one unless the study asks). Main thread.
static func home(cc_level: int, look: Look = LOOK) -> Node3D:
	var cc := clampi(cc_level, 1, 10)
	var key := "%d:%d" % [cc, look]
	var data := home_data(cc, look)
	if not _home_meshes.has(key):
		_home_meshes[key] = [_body(data), _outline(data)]
	var meshes: Array = _home_meshes[key]
	return _node("Home", meshes[0], meshes[1], data.reach, data.tilt)


## A target planet of `radius` (target_radius(seed) as the screen draws it) from `seed`: its body,
## palette, tilt, rings, moons and the rest from the seed (art-style.md, **Planets**), a rival colony
## round its pole fortified by `band` ("easy", "even", "hard") and dark and smoking when `cleared`.
## `kind` (RaidTarget's "outpost" or "player") draws the same for now. What a target holds is not
## drawn: its label and sheet say it. `radius` is clamped to TARGET_RADII. Main thread.
static func target(seed: int, radius: float, band: String, kind: String, cleared: bool,
		look: Look = LOOK) -> Node3D:
	return node(target_data(seed, radius, band, kind, cleared, look))


## home()'s array work, kept a level and look: any thread.
static func home_data(cc_level: int, look: Look = LOOK) -> PlanetData:
	var cc := clampi(cc_level, 1, 10)
	var key := "%d:%d" % [cc, look]
	_guard.lock()
	var data: PlanetData = _home_data.get(key, null)
	_guard.unlock()
	if data == null:
		data = _data("Home", Builders.build_home(cc, style(look)), HOME_RADIUS)
		_guard.lock()
		_home_data[key] = data
		_guard.unlock()
	return data


## target()'s array work: any thread.
static func target_data(seed: int, radius: float, band: String, kind: String, cleared: bool,
		look: Look = LOOK) -> PlanetData:
	var r := clampf(radius, TARGET_RADII.x, TARGET_RADII.y)
	return _data("Target %s" % kind, Builders.build_target(seed, r, band, cleared, style(look)))


## The radius `seed`'s target planet is drawn at, world units: its body's size (in TARGET_SIZES,
## giants large, rocks and shattered worlds small). Replays the seed's plan, builds nothing: any
## thread.
static func target_radius(seed: int) -> float:
	return Builders.plan(seed).size


## How far from its centre anything of `seed`'s target planet at `radius` reaches over its whole
## motion, world units (its rings or belt, its moons' orbits, its colony): about 1.3 to 2 times the
## radius without moons, up to MAX_TARGET_REACH times it with them. The node's REACH_META never
## exceeds it. Replays the seed's plan once and keeps its share, so after the first call a seed costs
## a lookup: any thread.
static func target_reach(seed: int, radius: float) -> float:
	var r := clampf(radius, TARGET_RADII.x, TARGET_RADII.y)
	_guard.lock()
	var share: float = _shares.get(seed, -1.0)
	_guard.unlock()
	if share < 0.0:
		share = Builders.plan(seed).reach
		_guard.lock()
		_shares[seed] = share
		_guard.unlock()
	return share * r


## The node of a planet whose arrays home_data() or target_data() worked out. Main thread.
static func node(data: PlanetData) -> Node3D:
	return _node(data.name, _body(data), _outline(data), data.reach, data.tilt)


## The space behind the system from `seed`: a starfield and comic nebula plates (halftone, ink-edged)
## on one plane BACKDROP_DEPTH below the system's, `extent` world units from the origin each way along
## x and z. One draw, unlit, casting nothing; nothing on it is brighter than a planet.
static func backdrop(seed: int, extent: float) -> Node3D:
	var rng := SeededRng.new(seed)
	var plates := PackedVector4Array()
	var colours := PackedColorArray()
	var count := rng.range_int(4, PLATES)
	for k: int in PLATES:
		var angle := TAU * (k + 0.6 * _unit(rng)) / PLATES
		var size := extent * (0.1 + 0.1 * _unit(rng))
		# The lobes reach 1.29 times a plate's radius: its nearest stays outside BACKDROP_CLEAR.
		var distance := BACKDROP_CLEAR + 1.3 * size + extent * 0.45 * _unit(rng)
		plates.append(Vector4(cos(angle) * distance, sin(angle) * distance, size if k < count else 0.0,
			TAU * _unit(rng)))
		colours.append(PLATE_COLOURS[rng.range_int(0, PLATE_COLOURS.size() - 1)])
	var material := ShaderMaterial.new()
	material.shader = BACKDROP_SHADER
	material.set_shader_parameter("space", SPACE)
	material.set_shader_parameter("ink_color", MaterialKit.INK)
	material.set_shader_parameter("star_tint", STAR_TINT)
	material.set_shader_parameter("plates", plates)
	material.set_shader_parameter("plate_colors", colours)
	material.set_shader_parameter("seed", float(seed % 9973))
	var mesh := ArrayMesh.new()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-extent, 0, -extent), Vector3(extent, 0, -extent),
		Vector3(extent, 0, extent), Vector3(-extent, 0, -extent), Vector3(extent, 0, extent), Vector3(-extent, 0, extent)])
	arrays[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, material)
	var instance := MeshInstance3D.new()
	instance.name = "Backdrop"
	instance.mesh = mesh
	instance.position = Vector3(0, -BACKDROP_DEPTH, 0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root := Node3D.new()
	root.name = "Backdrop"
	root.add_child(instance)
	return root


## The builders' style for `look`.
static func style(look: Look = LOOK) -> Builders.Style:
	var chosen := Builders.Style.new()
	match look:
		Look.HEAVY:
			chosen.home_frequency = 4
			chosen.target_frequency = 3
			chosen.ink = 1.8
			chosen.colony_ink = 1.1
		Look.SMOOTH:
			chosen.smooth = true
			chosen.ink = 0.75
			chosen.colony_ink = 0.55
	return chosen


## What the builders made, as surface arrays.
static func _data(name: String, built: Builders.Built, scale: float = 1.0) -> PlanetData:
	var data := PlanetData.new()
	data.name = name
	data.opaque = built.world.to_arrays()
	data.holo = built.world.holo_arrays()
	data.outline = built.world.to_outline_arrays()
	if built.colony != null:
		data.colony = built.colony.to_arrays()
		data.holo = LowPolyMesh.append_arrays(data.holo, built.colony.holo_arrays())
		data.outline = LowPolyMesh.append_arrays(data.outline, built.colony.to_outline_arrays())
	if scale != 1.0:
		for arrays: Array in [data.opaque, data.colony, data.holo, data.outline]:
			_scale(arrays, scale)
	data.reach = maxf(_reach(data.opaque), maxf(_reach(data.colony), _reach(data.holo)))
	data.tilt = built.tilt
	return data


## Scales surface arrays' vertices about the centre by `scale`, in place (copies, as the arrays may
## share their buffers with the mesh that made them): every part's pivot is the centre, so its motion
## needs nothing more.
static func _scale(arrays: Array, scale: float) -> void:
	if arrays.is_empty():
		return
	var vertices: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for i: int in vertices.size():
		vertices[i] *= scale
	arrays[Mesh.ARRAY_VERTEX] = vertices


## How far from the centre the vertices of `arrays` lie, at most: every part of a planet turns about
## its centre, so that is its reach over its whole motion, but for a bobbing part, which rises
## effects.gdshaderinc's BOB height (0.08) more.
static func _reach(arrays: Array) -> float:
	if arrays.is_empty():
		return 0.0
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var flags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	var reach := 0.0
	for i: int in vertices.size():
		reach = maxf(reach, vertices[i].length() + (BOB_HEIGHT if int(flags[i].y) & Surf.BOB else 0.0))
	return reach


## The body: the planet's own opaque parts on the toon material, a target's colony on the rival
## material, and the holograms of both on the hologram material, a surface each that has any.
static func _body(data: PlanetData) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	_surface(mesh, data.opaque, MaterialKit.toon())
	_surface(mesh, data.colony, MaterialKit.rival())
	_surface(mesh, data.holo, MaterialKit.holo())
	return mesh


## The outline of the planet and its colony together, on the floating ink; null when nothing is
## outlined.
static func _outline(data: PlanetData) -> ArrayMesh:
	var mesh := LowPolyMesh.outline_mesh(data.outline)
	if mesh != null:
		mesh.surface_set_material(0, MaterialKit.ink_floating())
	return mesh


static func _surface(mesh: ArrayMesh, arrays: Array, material: Material) -> void:
	if arrays.is_empty() or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
		return
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, LowPolyMesh.format_of(arrays))
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)


## The culling box of a planet whose parts reach `reach` from its centre: a cube round that sphere
## BOX_MARGIN wider, for the ink line pushed out past the body.
static func bounds_of(reach: float) -> AABB:
	return AABB(-Vector3.ONE * (reach + BOX_MARGIN), Vector3.ONE * (reach + BOX_MARGIN) * 2.0)


## A planet's node: the body and its outline (casting no shadow), each tilted by `tilt` and bounded
## by `reach` all round so nothing orbiting is culled, and REACH_META.
static func _node(name: String, body: ArrayMesh, outline: ArrayMesh, reach: float, tilt: Basis) -> Node3D:
	var root := Node3D.new()
	root.name = name
	root.set_meta(REACH_META, reach)
	var bounds := bounds_of(reach)
	var instance := MeshInstance3D.new()
	instance.name = "Body"
	instance.mesh = body
	instance.basis = tilt
	instance.custom_aabb = bounds
	root.add_child(instance)
	if outline != null:
		var ink := MeshInstance3D.new()
		ink.name = "Outline"
		ink.mesh = outline
		ink.basis = tilt
		ink.custom_aabb = bounds
		ink.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ink)
	return root


static func _unit(rng: SeededRng) -> float:
	return rng.range_int(0, 65535) / 65535.0
