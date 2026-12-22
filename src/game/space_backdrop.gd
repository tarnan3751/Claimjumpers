class_name SpaceBackdrop
extends RefCounted
## The space behind the planetary system (docs/reference/art-style.md, **Planets**): a starfield and
## comic nebula plates (halftone, ink-edged) on one plane DEPTH below the system's, drawn by
## backdrop.gdshader, and the colour the system view clears to. One draw, unlit, casting nothing;
## nothing on it is brighter than a planet. The same seed always gives the same sky.

## The backdrop keeps a circle of this radius round the origin, behind the home planet, clear of
## nebula plates, so the home planet always sits on plain space.
const CLEAR := 3.0
## How far below the system's plane the backdrop lies.
const DEPTH := 6.0
const SHADER := preload("res://src/game/backdrop.gdshader")
## The nebula plates: how many at most (the shader's array), their colours (magenta, teal and deep
## blue, deep and dark: none in the home planet's violet, and nothing behind the planets is as
## bright as their lit sides) and the stars' tint.
const PLATES := 7
const PLATE_COLOURS: Array[Color] = [Color("5a1d55"), Color("164c56"), Color("1b3566"), Color("124a3e"),
	Color("6a1d47")]
const STAR_TINT := Color("a8c8d8")
## Empty space behind the stars and plates, the backdrop's base colour and the colour the system
## view clears to: an indigo of the game's violet family, well lighter than the ink rather than the
## base's near-black sky, so the planets' ink line shows round them against it, as on a printed page.
const SPACE := Color("27234f")


## The space behind the system from `seed`: a starfield and comic nebula plates (halftone, ink-edged)
## on one plane DEPTH below the system's, `extent` world units from the origin each way along x and
## z. One draw, unlit, casting nothing; nothing on it is brighter than a planet.
static func make(seed: int, extent: float) -> Node3D:
	var rng := SeededRng.new(seed)
	var plates := PackedVector4Array()
	var colours := PackedColorArray()
	var count := rng.range_int(4, PLATES)
	for k: int in PLATES:
		var angle := TAU * (k + 0.6 * _unit(rng)) / PLATES
		var size := extent * (0.1 + 0.1 * _unit(rng))
		# The lobes reach 1.29 times a plate's radius: its nearest stays outside CLEAR.
		var distance := CLEAR + 1.3 * size + extent * 0.45 * _unit(rng)
		plates.append(Vector4(cos(angle) * distance, sin(angle) * distance, size if k < count else 0.0,
			TAU * _unit(rng)))
		colours.append(PLATE_COLOURS[rng.range_int(0, PLATE_COLOURS.size() - 1)])
	var material := ShaderMaterial.new()
	material.shader = SHADER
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
	instance.position = Vector3(0, -DEPTH, 0)
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var root := Node3D.new()
	root.name = "Backdrop"
	root.add_child(instance)
	return root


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


static func _unit(rng: SeededRng) -> float:
	return rng.range_int(0, 65535) / 65535.0
