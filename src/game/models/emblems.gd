extends RefCounted
## The HUD's emblems as models (docs/reference/art-style.md, **Emblems**): the three resources and the
## builder drone, each a chunky object on the material kit, photographed once into the emblem sheet
## that HudIcon draws on the meters, the cards' cost rows, the info panel, the loot and the result
## (docs/reference/hud.md, **Icons**). Never drawn in the world: the bake_emblems scenario renders
## them, so nothing here costs a frame. Each has two builds: the large one, and `small`, for 32 px and
## under, its fine parts left out so the silhouette carries it.
##
## metal: three steel-blue ingots stacked two and one, each with a bright bevel round its top face;
## crystal: a cluster of faceted shards, the harvester's substance, on a low violet rock; antimatter:
## an atom, a glossy indigo core in two thick pink rings crossed as an X, with yellow electrons;
## drones: the construction drone (drone.gd) simplified, its big lens to the camera between four rotors.

const DroneModels := preload("res://src/game/models/drone.gd")

## The emblems, in the sheet's order (HudIcon.EMBLEMS).
const NAMES: Array[String] = ["metal", "crystal", "antimatter", "drones"]
## Each emblem's turn in its portrait (degrees, the model turned before the camera frames it): the
## camera looks from the world's angle (IsoCamera), so the turn picks the face it sees.
const POSES := {
	"metal": Vector3(0, -18, 0),
	"crystal": Vector3(0, -10, 0),
	"antimatter": Vector3(0, 0, 0),
	"drones": Vector3(2, 45, 0),
}

## The metal: the rules' steel blue (7fb2ee) on the chrome layer (brushed), its ends darker, its top lighter
## and a near-white bevel round it, so it reads as metal and not as a grey box; the small build on the
## flat layer, whose cel bands alone carry it, a step lighter so it never reads as a dark blob.
static var INGOT_SIDE := _pair(MaterialKit.Layer.CHROME, Color("5f9ef0"), Surf.GLOSSY, 1.0, false, Color("7db9ff"))
static var INGOT_END := _pair(MaterialKit.Layer.CHROME, Color("3f74d2"), Surf.GLOSSY, 1.0, false, Color("5a93ec"))
static var INGOT_TOP := _pair(MaterialKit.Layer.CHROME, Color("9cccff"), Surf.GLOSSY, 1.0, false, Color("cfe8ff"))
static var INGOT_BEVEL := _pair(MaterialKit.Layer.FLAT, Color("e2f1ff"), Surf.GLOSSY, 1.0, false, Color("ffffff"))
static var INGOT_STAMP := Surf.make(MaterialKit.Layer.FLAT, Color("2f5cb0"))
## The crystal: the harvester's crystal layer in the rules' magenta-violet (d05cff), glossy, at a large scale so
## a facet shows a vein or two, not a mesh of them, the tallest shard lighter, on a low violet rock;
## small, flat.
static var SHARD := _pair(MaterialKit.Layer.CRYSTAL, Color("c94cff"), Surf.GLOSSY, 0.6)
static var SHARD_LIGHT := _pair(MaterialKit.Layer.CRYSTAL, Color("e79bff"), Surf.GLOSSY, 0.6)
static var ROCK := Surf.make(MaterialKit.Layer.ROCK, Color("7c6cc4"))
## The antimatter: the old icon's atom built as an object, in the rules' indigo pushed to the blue side
## so it parts from the crystal's magenta: a glossy deep indigo core with a crisp white highlight, two
## thick hot pink rings crossed as an X, lit and inked like every other part, and yellow electrons.
static var CORE := Surf.make(MaterialKit.Layer.GLASS, Color("4a5cff"), 1.0, Surf.GLOSSY, true)
static var HIGHLIGHT := Surf.make(MaterialKit.Layer.FLAT, Color("ffffff"), 1.0, Surf.UNLIT, true)
static var RING := Surf.make(MaterialKit.Layer.FLAT, Color("ff4fc8"), 1.0, Surf.GLOSSY, true)
static var ELECTRON := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.HAZARD, 1.0, Surf.GLOSSY, true)
## The drone: the construction drone's surfaces (drone.gd), its rotor blurs a plain pale cyan glow,
## which reads as spinning at a glance where the world's chasing segments read as grit, and its big lens
## an unlit cyan with a white glint.
static var BLUR := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.ENERGY.lerp(Color.WHITE, 0.45), 1.0, Surf.UNLIT,
	true)
static var LENS := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.ENERGY, 1.0, Surf.UNLIT, true)
static var GLINT := Surf.make(MaterialKit.Layer.FLAT, Color("ffffff"), 1.0, Surf.UNLIT, true)


## A surface and its small build's, on the flat layer, in `small_tint` if given: [large, small].
static func _pair(layer: int, tint: Color, flags: int, uv_scale: float = 1.0,
		smooth: bool = false, small_tint: Color = Color.TRANSPARENT) -> Array[Surf]:
	return [Surf.make(layer, tint, uv_scale, flags, smooth),
		Surf.make(MaterialKit.Layer.FLAT, tint if small_tint.a == 0.0 else small_tint, 1.0, flags, smooth)]


## Builds emblem `name` into `p`, the small build when `small`.
static func build(p: Parts, name: String, small: bool) -> void:
	p.upright = false
	match name:
		"metal":
			_metal(p.body, small)
		"crystal":
			_crystal(p.body, small)
		"antimatter":
			_antimatter(p.body, small)
		"drones":
			_drone(p.body, small)


## Three ingots along X, two side by side and one on top of them; small, one chunky ingot, its light top,
## bevel and stamp facing the camera, as the old icon's ingot.
static func _metal(m: LowPolyMesh, small: bool) -> void:
	var size := Vector3(1.0, 0.28, 0.42)
	var s := 1 if small else 0
	if small:
		_ingot(m, Vector3.ZERO, Vector3(1.0, 0.36, 0.6), s, true)
		return
	_ingot(m, Vector3(0, 0, -0.23), size, s, true)
	_ingot(m, Vector3(0, 0, 0.23), size, s, true)
	_ingot(m, Vector3(0.04, size.y, 0), size, s, true)


## An ingot along X standing at `foot`, `size` its foot's length, height and width: a frustum whose
## sides lean in, its ends darker, a bright bevel round its top face, and, when `stamped`, a dark
## mark pressed into the top. `s` picks the surfaces' build (0 large, 1 small).
static func _ingot(m: LowPolyMesh, foot: Vector3, size: Vector3, s: int, stamped: bool) -> void:
	var lean := 0.09
	var bevel := 0.06
	var shoulder := size.y * 0.74
	var rings: Array[PackedVector3Array] = []
	for level: Array in [[0.0, 0.0], [shoulder, lean * shoulder / size.y], [size.y, lean + bevel]]:
		var y: float = level[0]
		var inset: float = level[1]
		var hx := size.x * 0.5 - inset
		var hz := size.z * 0.5 - inset
		var ring := PackedVector3Array()
		for corner: Vector2 in [Vector2(-hx, -hz), Vector2(hx, -hz), Vector2(hx, hz), Vector2(-hx, hz)]:
			ring.append(foot + Vector3(corner.x, y, corner.y))
		rings.append(ring)
	var centre := foot + Vector3(0, size.y * 0.5, 0)
	for k: int in 4:
		var j := (k + 1) % 4
		# Corners 1-2 and 3-0 are the ends, across X.
		var side: Surf = (INGOT_END if k % 2 == 1 else INGOT_SIDE)[s]
		_face(m, PackedVector3Array([rings[0][k], rings[0][j], rings[1][j], rings[1][k]]), centre, side)
		_face(m, PackedVector3Array([rings[1][k], rings[1][j], rings[2][j], rings[2][k]]), centre, INGOT_BEVEL[s])
	_face(m, rings[2], centre, INGOT_TOP[s])
	if stamped:
		var top := foot + Vector3(0, size.y + 0.004, 0)
		var half := Vector2(size.x * 0.16, size.z * 0.09)
		var stamp := PackedVector3Array()
		for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
				Vector2(-half.x, half.y)]:
			stamp.append(top + Vector3(corner.x, 0, corner.y))
		_face(m, stamp, centre, INGOT_STAMP)


## A flat face facing away from `centre`, whatever the order of its corners.
static func _face(m: LowPolyMesh, corners: PackedVector3Array, centre: Vector3, surf: Surf) -> void:
	var middle := Vector3.ZERO
	for corner: Vector3 in corners:
		middle += corner
	middle /= corners.size()
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0])
	if normal.dot(middle - centre) < 0.0:
		corners.reverse()
	m.polygon(corners, surf)


## Each shard: [x, z, height, radius, tilt x, tilt z], tallest first; the small build keeps the first
## three, a little fatter.
const SHARDS := [
	[0.0, 0.0, 1.0, 0.2, -4.0, 6.0],
	[-0.2, 0.02, 0.7, 0.16, 6.0, 30.0],
	[0.18, -0.06, 0.62, 0.15, -14.0, -28.0],
	[0.06, 0.2, 0.42, 0.12, 30.0, -8.0],
	[-0.14, -0.18, 0.4, 0.11, -30.0, 14.0],
]


## A cluster of faceted shards on a low rock, the tallest in the middle; small, three fatter shards
## and no rock.
static func _crystal(m: LowPolyMesh, small: bool) -> void:
	var s := 1 if small else 0
	if not small:
		m.lathe(PackedVector2Array([
			Vector2(0.34, 0.0), Vector2(0.36, 0.05), Vector2(0.26, 0.12), Vector2(0.0, 0.14),
		]), 7, Vector3(0, -0.04, 0), ROCK)
	for k: int in (3 if small else SHARDS.size()):
		var shard: Array = SHARDS[k]
		var height: float = shard[2]
		var radius: float = float(shard[3]) * (1.25 if small else 1.0)
		m.lathe(PackedVector2Array([
			Vector2(radius * 0.85, 0), Vector2(radius, height * 0.2), Vector2(radius, height * 0.7), Vector2(0, height),
		]), 6, Vector3(shard[0], 0.04, shard[1]), (SHARD_LIGHT if k == 0 else SHARD)[s],
			Vector3(shard[4], 15.0 * k, shard[5]))


## The antimatter's rings: how open each shows (its axis's share along the camera's view, so it passes in
## front of the core and behind it), and how far each leans on screen: one each way, so the two cross as
## an X, the atom's mark, never one near-level band round a ball.
const ORBIT_OPEN := 0.36
const ORBIT_LEANS: Array[float] = [45.0, -45.0]


## An atom: a glossy indigo core with a white highlight, two thick pink rings crossed round it as an X and
## a yellow electron on each; small, the core larger, the rings fatter, no electrons.
static func _antimatter(m: LowPolyMesh, small: bool) -> void:
	var view := Basis.from_euler(Vector3(deg_to_rad(IsoCamera.PITCH_DEG), deg_to_rad(IsoCamera.YAW_DEG), 0.0))
	var centre := Vector3(0, 0.5, 0)
	var core := 0.38 if small else 0.3
	var radius := 0.5
	var thick := 0.07 if small else 0.06
	m.orb(core, 12, 7, centre, CORE)
	for k: int in ORBIT_LEANS.size():
		var lean := deg_to_rad(ORBIT_LEANS[k] + 90.0)
		var across := view.x * cos(lean) + view.y * sin(lean)
		var axis := (view.z * ORBIT_OPEN + across * sqrt(1.0 - ORBIT_OPEN * ORBIT_OPEN)).normalized()
		var right := axis.cross(view.z).normalized()
		var turn := Basis(right, axis, right.cross(axis))
		Parts.torus(m, radius, thick, 16, 5, centre - axis * thick, RING, turn.get_euler() * (180.0 / PI))
		if not small:
			m.orb(0.07, 8, 4, centre + turn * Parts.around(radius, 110.0 + 180.0 * k, 0.0), ELECTRON)
	if not small:
		var light := (view.z * 0.6 + view.y * 0.55 - view.x * 0.55).normalized()
		m.orb(0.06, 6, 3, centre + light * core, HIGHLIGHT)


## The construction drone (drone.gd), simplified for its picture: a larger saucer under its army-orange
## top and glass canopy, a big glowing lens on its nose with a glint (the old icon's eye, which made it
## read at once), four rotors on struts at the diagonals in plain cream guards round pale blur discs; no
## hazard bands, which turn to noise at meter size, and no tool arm. Small: fewer sides, fatter guards.
static func _drone(m: LowPolyMesh, small: bool) -> void:
	var base := DroneModels.BASE
	var sides := 8 if small else 12
	var body := 1.35
	m.lathe(PackedVector2Array([
		Vector2(0, 0), Vector2(0.1, 0) * body, Vector2(0.2, 0.05) * body, Vector2(0.21, 0.09) * body,
	]), sides, base, Parts.HULL_LIGHT_ROUND)
	m.lathe(PackedVector2Array([Vector2(0.21, 0.09) * body, Vector2(0.15, 0.14) * body, Vector2(0, 0.15) * body]), sides,
		base, DroneModels.TOP)
	m.dome(0.1, 0.09, 8, 3, base + Vector3(0, 0.15 * body - 0.01, 0), Parts.GLASS)
	var nose := base + Vector3(0, 0.09 * body, 0.2 * body)
	m.orb(0.12 if small else 0.105, 8, 4, nose, LENS)
	if not small:
		m.orb(0.032, 6, 3, nose + Vector3(-0.04, 0.05, 0.08), GLINT)
	var guard := 1.2 if small else 1.0
	for k: int in 4:
		var degrees := 45.0 + 90.0 * k
		var hub := base + Parts.around(0.4, degrees, 0.06)
		m.strut(base + Parts.around(0.2, degrees, 0.04), hub - Vector3(0, 0.03, 0), 0.06, Parts.ROD)
		m.ring(0.105 * guard, 0.15 * guard, 0.06, sides, hub - Vector3(0, 0.02, 0), Parts.HULL_LIGHT_ROUND)
		m.disc(0.105 * guard, sides, hub + Vector3(0, 0.035, 0), BLUR)
