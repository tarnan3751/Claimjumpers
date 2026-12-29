extends RefCounted
## The HUD's emblems as models (docs/reference/art-style.md, **Emblems**): the three resources, the
## builder drone, the three abilities the Nanite Foundry makes and the league's six badges, each a
## chunky object on the material kit, photographed once into the emblem sheet that HudIcon draws on the
## meters, the cards' cost rows, the info panel, the loot and the result (docs/reference/hud.md,
## **Icons**). Never drawn in the world: the bake_emblems scenario renders them, so nothing here costs a
## frame. Each has two builds: the large one, and `small`, for 32 px and under, its fine parts left out
## so the silhouette carries it.
##
## metal: three steel-blue ingots stacked two and one, each with a bright bevel round its top face;
## crystal: a cluster of faceted shards, the harvester's substance, on a low violet rock; antimatter:
## an atom, a glossy indigo core in two thick pink rings crossed as an X, with yellow electrons;
## drones: the construction drone (drone.gd) simplified, its big lens to the camera between four rotors;
## swarm (the repair swarm): a green nanite with a white cross among smaller ones; emp (the EMP burst): a
## blue charge wound with copper coils, thick white-hot bolts sheathed in cyan leaping off its glowing
## cap, standing on its shock wave; strike (the orbital strike): a long red-nosed warhead diving on a big flame at the strike
## marker on the ground; league_1 to league_6, the league's tiers' badges, rank chevrons in thick beveled
## metal, are built in league_badges.gd.

const DroneModels := preload("res://src/game/models/drone.gd")
const LeagueBadges := preload("res://src/game/models/league_badges.gd")

## The emblems, in the sheet's order (HudIcon.EMBLEMS).
const NAMES: Array[String] = ["metal", "crystal", "antimatter", "drones", "swarm", "emp", "strike",
	"league_1", "league_2", "league_3", "league_4", "league_5", "league_6"]
## Each emblem's turn in its portrait (degrees, the model turned before the camera frames it): the
## camera looks from the world's angle (IsoCamera), so the turn picks the face it sees.
const POSES := {
	"metal": Vector3(0, -18, 0),
	"crystal": Vector3(0, -10, 0),
	"antimatter": Vector3(0, 0, 0),
	"drones": Vector3(2, 45, 0),
	"swarm": Vector3(0, 0, 0),
	"emp": Vector3(0, 0, 0),
	"strike": Vector3(0, 0, 0),
	"league_1": Vector3(0, 0, 0),
	"league_2": Vector3(0, 0, 0),
	"league_3": Vector3(0, 0, 0),
	"league_4": Vector3(0, 0, 0),
	"league_5": Vector3(0, 0, 0),
	"league_6": Vector3(0, 0, 0),
}

## The metal: the rules' steel blue (7fb2ee) on the chrome layer (brushed), its ends darker, its top lighter
## and a near-white bevel round it, so it reads as metal and not as a gray box; the small build on the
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
## The repair swarm: nanite green (the swarm's dome and motes in battle), its face lighter, a white cross.
static var NANITE := Surf.make(MaterialKit.Layer.PLATE, Color("4fd63a"), 1.0, Surf.GLOSSY)
static var NANITE_FACE := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.NANITE_GREEN, 1.0, Surf.GLOSSY)
static var CROSS := Surf.make(MaterialKit.Layer.FLAT, Color("ffffff"), 1.0, Surf.UNLIT)
## The EMP burst: the charge's electric blue body (glossy, lit) between light blue steel caps, its copper
## coils, its cap's unlit cyan glow and white-hot heart; the bolts white-hot on their faces and electric
## cyan on their sides, unlit, so they stand clear of the tray's yellow; the shock disc's blue and its
## yellow rings, unlit, lying on the ground.
static var BOLT_FACE := Surf.make(MaterialKit.Layer.FLAT, Color("f2fdff"), 1.0, Surf.UNLIT)
static var BOLT_SIDE := Surf.make(MaterialKit.Layer.FLAT, Color("2aa8ff"), 1.0, Surf.UNLIT)
static var CHARGE_BODY := Surf.make(MaterialKit.Layer.FLAT, Color("2f80ff"), 1.0, Surf.GLOSSY, true)
static var CHARGE_CAP := Surf.make(MaterialKit.Layer.FLAT, Color("a9bfe8"), 1.0, Surf.GLOSSY, true)
static var COIL := Surf.make(MaterialKit.Layer.FLAT, Color("e2793a"), 1.0, Surf.GLOSSY, true)
static var CHARGE_GLOW := Surf.make(MaterialKit.Layer.FLAT, Color("78e4ff"), 1.0, Surf.UNLIT, true)
static var CHARGE_HOT := Surf.make(MaterialKit.Layer.FLAT, Color("f2feff"), 1.0, Surf.UNLIT, true)
static var SHOCK := Surf.make(MaterialKit.Layer.FLAT, Color("3a76ff"), 1.0, Surf.UNLIT, true)
static var PULSE_RING := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.HAZARD, 1.0, Surf.UNLIT, true)
## The orbital strike: a cream warhead banded and nosed in the defense red, a white-hot tip, an orange and
## yellow flame, unlit, and the strike marker's red ring.
static var WARHEAD := Surf.make(MaterialKit.Layer.HULL, MaterialKit.HULL_LIGHT, 1.0, Surf.GLOSSY, true)
static var WARHEAD_BAND := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.DEFENSE, 1.0, Surf.GLOSSY, true)
static var HOT := Surf.make(MaterialKit.Layer.FLAT, Color("fff6d8"), 1.0, Surf.UNLIT, true)
static var FLAME := Surf.make(MaterialKit.Layer.FLAT, Color("ff8a1f"), 1.0, Surf.UNLIT, true)
static var FLAME_CORE := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.HAZARD, 1.0, Surf.UNLIT, true)
## The fins: the nose's defense red, matt so no highlight washes them pink, a darker red on their edges.
static var FIN := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.DEFENSE, 1.0, Surf.LIT)
static var FIN_SIDE := Surf.make(MaterialKit.Layer.FLAT, Color("a3182b"), 1.0, Surf.LIT)
static var TARGET := Surf.make(MaterialKit.Layer.FLAT, Color("ff3b5c"), 1.0, Surf.UNLIT, true)
static var MARK_RING := Surf.make(MaterialKit.Layer.FLAT, Color("fff4f6"), 1.0, Surf.UNLIT, true)
## The strike's exhaust in three bands, unlit: an outer red-orange flame, the orange in it and the
## yellow-white core.
static var FLAME_OUTER := Surf.make(MaterialKit.Layer.FLAT, Color("ff5a1a"), 1.0, Surf.UNLIT, true)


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
		"swarm":
			_swarm(p.body, small)
		"emp":
			_emp(p.body, small)
		"strike":
			_strike(p.body, small)
		"league_1", "league_2", "league_3", "league_4", "league_5", "league_6":
			LeagueBadges.build(p, LeagueBadges.NAMES[int(name.trim_prefix("league_")) - 1], small)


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
	var center := foot + Vector3(0, size.y * 0.5, 0)
	for k: int in 4:
		var j := (k + 1) % 4
		# Corners 1-2 and 3-0 are the ends, across X.
		var side: Surf = (INGOT_END if k % 2 == 1 else INGOT_SIDE)[s]
		_face(m, PackedVector3Array([rings[0][k], rings[0][j], rings[1][j], rings[1][k]]), center, side)
		_face(m, PackedVector3Array([rings[1][k], rings[1][j], rings[2][j], rings[2][k]]), center, INGOT_BEVEL[s])
	_face(m, rings[2], center, INGOT_TOP[s])
	if stamped:
		var top := foot + Vector3(0, size.y + 0.004, 0)
		var half := Vector2(size.x * 0.16, size.z * 0.09)
		var stamp := PackedVector3Array()
		for corner: Vector2 in [Vector2(-half.x, -half.y), Vector2(half.x, -half.y), Vector2(half.x, half.y),
				Vector2(-half.x, half.y)]:
			stamp.append(top + Vector3(corner.x, 0, corner.y))
		_face(m, stamp, center, INGOT_STAMP)


## A flat face facing away from `center`, whatever the order of its corners.
static func _face(m: LowPolyMesh, corners: PackedVector3Array, center: Vector3, surf: Surf) -> void:
	var middle := Vector3.ZERO
	for corner: Vector3 in corners:
		middle += corner
	middle /= corners.size()
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0])
	if normal.dot(middle - center) < 0.0:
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
	var center := Vector3(0, 0.5, 0)
	var core := 0.38 if small else 0.3
	var radius := 0.5
	var thick := 0.07 if small else 0.06
	m.orb(core, 12, 7, center, CORE)
	for k: int in ORBIT_LEANS.size():
		var lean := deg_to_rad(ORBIT_LEANS[k] + 90.0)
		var across := view.x * cos(lean) + view.y * sin(lean)
		var axis := (view.z * ORBIT_OPEN + across * sqrt(1.0 - ORBIT_OPEN * ORBIT_OPEN)).normalized()
		var right := axis.cross(view.z).normalized()
		var turn := Basis(right, axis, right.cross(axis))
		Parts.torus(m, radius, thick, 16, 5, center - axis * thick, RING, turn.get_euler() * (180.0 / PI))
		if not small:
			m.orb(0.07, 8, 4, center + turn * Parts.around(radius, 110.0 + 180.0 * k, 0.0), ELECTRON)
	if not small:
		var light := (view.z * 0.6 + view.y * 0.55 - view.x * 0.55).normalized()
		m.orb(0.06, 6, 3, center + light * core, HIGHLIGHT)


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


## The abilities (data/abilities.json, by their effect, the HudIcon kinds "swarm", "emp", "strike"),
## each what the ability does, in the colors the battle shows it in (battle-view.md, `ABILITY`).


## The camera's basis: the world's angle (IsoCamera), which the abilities face their faces to.
static func _view() -> Basis:
	return Basis.from_euler(Vector3(deg_to_rad(IsoCamera.PITCH_DEG), deg_to_rad(IsoCamera.YAW_DEG), 0.0))


## A point `at` (x right, y up) in the plane facing the camera through `center`.
static func _on_screen(center: Vector3, at: Vector2) -> Vector3:
	var view := _view()
	return center + view.x * at.x + view.y * at.y


## The swarm's smaller nanites: [where on the screen round the big one, its size, its lean (_tilted)];
## the small build's two, larger.
const MOTES := [[Vector2(0.5, 0.42), 0.15, Vector2(-0.6, 0.3)], [Vector2(-0.52, 0.26), 0.12, Vector2(0.5, 0.5)],
	[Vector2(0.42, -0.42), 0.11, Vector2(0.2, -0.7)], [Vector2(-0.24, 0.56), 0.08, Vector2(-0.3, -0.6)]]
const SMALL_MOTES := [[Vector2(0.52, 0.4), 0.17, Vector2(-0.6, 0.3)], [Vector2(-0.55, 0.22), 0.14, Vector2(0.5, 0.5)]]


## The repair swarm: a chunky nanite, a green hexagon turned three quarters to the camera with a white
## cross on its face, and smaller nanites tumbling round it, the swarm; small, the nanite larger and two
## round it.
static func _swarm(m: LowPolyMesh, small: bool) -> void:
	var center := Vector3(0, 0.5, 0)
	var big := 0.42 if small else 0.36
	_nanite(m, center, big, _tilted(0.5, 0.35), true)
	for mote: Array in (SMALL_MOTES if small else MOTES):
		var lean: Vector2 = mote[2]
		_nanite(m, _on_screen(center, mote[0]), float(mote[1]), _tilted(lean.x, lean.y), false)


## A direction from the camera's view leaned `x` to the right and `y` up (shares of a unit): a part
## facing it turns that much of its side to the camera.
static func _tilted(x: float, y: float) -> Vector3:
	var view := _view()
	return (view.z + view.x * x + view.y * y).normalized()


## A nanite: a six-sided slab `radius` across its corners, its face along `facing`, in nanite green with
## a lighter face, and, when `marked`, a white cross standing proud of the face.
static func _nanite(m: LowPolyMesh, at: Vector3, radius: float, facing: Vector3, marked: bool) -> void:
	var depth := radius * 0.6
	var turn := Parts.facing(facing)
	m.prism(radius, radius, depth, 6, at - facing * depth * 0.5, NANITE, turn)
	m.prism(radius * 0.78, radius * 0.78, 0.02, 6, at + facing * (depth * 0.5), NANITE_FACE, turn)
	if not marked:
		return
	var face := at + facing * (depth * 0.5 + 0.015)
	var arm := radius * 1.0
	var bar := radius * 0.32
	m.box(Vector3(arm, 0.07, bar), face, CROSS, turn)
	m.box(Vector3(bar, 0.07, arm), face, CROSS, turn)


## The EMP's bolt, in its own plane (x right, y up, a unit tall about): the old icon's zigzag, its tip
## down and left (_bolt).
const BOLT := [Vector2(-0.06, 0.62), Vector2(0.3, 0.62), Vector2(0.08, 0.14), Vector2(0.28, 0.14),
	Vector2(-0.22, -0.64), Vector2(-0.04, -0.06), Vector2(-0.26, -0.06)]
## The bolts leaping off the EMP's cap, and the small build's. Each: [where it leaves the cap, across the screen from the cap's middle; its direction in degrees, from
## the right, counterclockwise; its length]: one hero bolt straight up off the cap and two small ones out of
## its sides, each with clear air round it.
const EMP_BOLTS := [[0.0, 80.0, 0.95], [-0.24, 165.0, 0.46], [0.24, 15.0, 0.42]]
const SMALL_EMP_BOLTS := [[0.0, 80.0, 0.95]]


## The EMP burst: a solid charge seen three-quarter on, standing on its shock wave. A chunky blue canister
## between light steel caps, wound with thin copper coil bands, a big glowing cyan cap with a white-hot
## heart, and thick white and cyan lightning bolts leaping off the cap (_bolt, EMP_BOLTS): one big one
## upward and a small one out of each side, none crossing another; all on a blue shock disc lying on the
## ground ringed in yellow, as the strike stands over its marker; small, one coil band, one inner ring
## fewer and the big bolt alone.
static func _emp(m: LowPolyMesh, small: bool) -> void:
	var foot := Vector3.ZERO
	m.disc(0.7, 16, foot, SHOCK)
	m.ring(0.5, 0.62, 0.02, 16, foot, PULSE_RING)
	if not small:
		m.ring(0.3, 0.36, 0.025, 10, foot, PULSE_RING)
	foot += Vector3(0, 0.03, 0)
	m.lathe(PackedVector2Array([Vector2(0.3, 0.0), Vector2(0.34, 0.04), Vector2(0.34, 0.11), Vector2(0.29, 0.13),
		Vector2(0.0, 0.13)]), 10, foot, CHARGE_CAP)
	m.lathe(PackedVector2Array([Vector2(0.28, 0.0), Vector2(0.28, 0.42), Vector2(0.0, 0.42)]), 10,
		foot + Vector3(0, 0.13, 0), CHARGE_BODY)
	for y: float in ([0.28] if small else [0.2, 0.36]):
		m.ring(0.28, 0.31, 0.045, 10, foot + Vector3(0, y, 0), COIL)
	m.lathe(PackedVector2Array([Vector2(0.31, 0.0), Vector2(0.31, 0.06), Vector2(0.24, 0.1), Vector2(0.0, 0.1)]), 10,
		foot + Vector3(0, 0.55, 0), CHARGE_CAP)
	var cap := foot + Vector3(0, 0.63, 0)
	m.dome(0.28, 0.25, 10, 3, cap, CHARGE_GLOW)
	m.orb(0.09, 6, 3, cap + Vector3(-0.07, 0.2, 0.08), CHARGE_HOT)
	var view := _view()
	for bolt: Array in (SMALL_EMP_BOLTS if small else EMP_BOLTS):
		var from := cap + Vector3(0, 0.14, 0) + view.x * float(bolt[0])
		var length: float = bolt[2]
		_bolt(m, from, float(bolt[1]), length, 0.2 if length > 0.6 else 0.14)


## A thick lightning bolt leaping out of `from`, `length` long, toward `degrees` on the screen (from the
## right, counterclockwise): the old icon's zigzag (BOLT) as a slab `depth` thick, turned off the camera so
## its thickness shows, its root at `from` and its tip outward.
static func _bolt(m: LowPolyMesh, from: Vector3, degrees: float, length: float, depth: float) -> void:
	var view := _view()
	var turn := deg_to_rad(degrees)
	var out := view.x * cos(turn) + view.y * sin(turn)
	var across := view.x * -sin(turn) + view.y * cos(turn)
	# The bolt's own up (its root) points back at `from`; its right across it, turned for thickness.
	var right := (across * cos(0.7) + view.z * sin(0.7)).normalized()
	var scale := length / 1.26
	var outline := PackedVector2Array()
	for point: Vector2 in BOLT:
		outline.append(point * scale)
	_slab(m, outline, from + out * length * 0.5, right, -out, depth, BOLT_FACE, BOLT_SIDE)


## A flat shape extruded `depth` thick: `outline` (any simple polygon, in `right` and `up`, round `at`),
## its face toward right × up's normal in `face`, its back and its sides in `side`.
static func _slab(m: LowPolyMesh, outline: PackedVector2Array, at: Vector3, right: Vector3, up: Vector3,
		depth: float, face: Surf, side: Surf) -> void:
	var normal := right.cross(up).normalized()
	var front := PackedVector3Array()
	var back := PackedVector3Array()
	for point: Vector2 in outline:
		var on := at + right * point.x + up * point.y
		front.append(on + normal * depth * 0.5)
		back.append(on - normal * depth * 0.5)
	var triangles := Geometry2D.triangulate_polygon(outline)
	for t: int in range(0, triangles.size(), 3):
		var a := triangles[t]
		var b := triangles[t + 1]
		var c := triangles[t + 2]
		_face(m, PackedVector3Array([front[a], front[b], front[c]]), at - normal, face)
		_face(m, PackedVector3Array([back[a], back[b], back[c]]), at + normal, side)
	# Each side faces out of the outline: its 2D normal by the outline's winding.
	var area := 0.0
	for i: int in outline.size():
		area += outline[i].cross(outline[(i + 1) % outline.size()])
	var winding := 1.0 if area > 0.0 else -1.0
	for i: int in outline.size():
		var j := (i + 1) % outline.size()
		var edge := outline[j] - outline[i]
		var out2 := Vector2(edge.y, -edge.x).normalized() * winding
		var out := right * out2.x + up * out2.y
		var middle := (front[i] + front[j] + back[i] + back[j]) * 0.25
		_face(m, PackedVector3Array([front[i], front[j], back[j], back[i]]), middle - out * 0.01, side)


## The orbital strike: a long cream warhead, its red nose clearly down and forward, diving out of the sky
## at the strike marker the battle paints on the ground (a red disc ringed in white round a white
## bull's-eye, lying flat, a clear drop under the nose); big red fins at its tail and a big flame licking
## back behind them (_exhaust); small, no band, the flame plainer.
static func _strike(m: LowPolyMesh, small: bool) -> void:
	var view := _view()
	var dive := (-view.y * 0.72 - view.x * 0.62 + view.z * 0.1).normalized()
	var length := 1.1
	var r := 0.17
	var tip := Vector3(0, 0.5, 0) + Vector3(view.x.x, 0.0, view.x.z) * -0.05
	var tail := tip - dive * length
	var turn := Parts.facing(dive)
	m.lathe(PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(r * 0.8, 0.0), Vector2(r, 0.08), Vector2(r, length * 0.66),
	]), 10, tail, WARHEAD, turn)
	m.lathe(PackedVector2Array([Vector2(r, 0.0), Vector2(r * 0.82, length * 0.14), Vector2(r * 0.4, length * 0.27),
		Vector2(0.0, length * 0.34)]), 10, tail + dive * length * 0.66, WARHEAD_BAND, turn)
	if not small:
		m.ring(r - 0.005, r + 0.02, 0.06, 10, tail + dive * length * 0.42, WARHEAD_BAND, turn)
	m.orb(0.06, 6, 3, tip, HOT)
	# Four swept fins, each a flat red triangle standing out of the tail, so none reads as a line.
	for k: int in 4:
		var side := LowPolyMesh.turn(Vector3(cos(PI * 0.5 * k + 0.4), 0, sin(PI * 0.5 * k + 0.4)), turn)
		_slab(m, PackedVector2Array([Vector2(0.34, 0.0), Vector2(0.02, 0.0), Vector2(-0.06, 0.24)]),
			tail + side * r * 0.9, dive, side, 0.05, FIN, FIN_SIDE)
	_exhaust(m, tail, -dive, r, view, small)
	var mark := Vector3(tip.x, 0.0, tip.z) + Vector3(dive.x, 0.0, dive.z) * 0.25
	m.disc(0.4, 16, mark, TARGET)
	m.ring(0.24, 0.31, 0.02, 16, mark, MARK_RING)
	m.disc(0.11, 10, mark + Vector3(0, 0.025, 0), MARK_RING)


## The strike's exhaust out of the tail at `tail`, blowing along `back`: a big flame flaring wider than
## the body and licking back in tongues, in three bands (red-orange, orange, a yellow core with a hot
## white heart), the inner bands standing toward the camera so each shows; small, the flame and its core
## alone. No loose sparks: a tiny separate bit takes its own ring of the sticker's edge.
static func _exhaust(m: LowPolyMesh, tail: Vector3, back: Vector3, r: float, view: Basis, small: bool) -> void:
	var turn := Parts.facing(back)
	m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 1.25, 0.06), Vector2(r * 1.55, 0.2),
		Vector2(r * 1.1, 0.42), Vector2(r * 0.5, 0.58), Vector2(0.0, 0.66)]), 10, tail, FLAME_OUTER, turn)
	# The inner bands stand a little toward the camera, so each shows inside the one round it.
	m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 1.05, 0.06), Vector2(r * 1.15, 0.2),
		Vector2(r * 0.7, 0.42), Vector2(0.0, 0.54)]), 10, tail + back * 0.02 + view.z * r * 0.55, FLAME, turn)
	m.lathe(PackedVector2Array([Vector2(0.0, 0.0), Vector2(r * 0.7, 0.05), Vector2(r * 0.55, 0.2),
		Vector2(0.0, 0.36)]), 8, tail + back * 0.04 + view.z * r * 1.05, FLAME_CORE, turn)
	if small:
		return
	m.orb(r * 0.35, 6, 3, tail + back * 0.1 + view.z * r * 1.4, HOT)
	# Tongues licking back off the flame's sides.
	var aside := back.cross(view.z).normalized()
	for tongue: Array in [[1.0, 0.18, 0.34], [-1.0, 0.24, 0.3], [0.4, 0.36, 0.26]]:
		var from := tail + back * float(tongue[1]) + aside * float(tongue[0]) * r * 0.9
		var to := from + (back * 0.8 + aside * float(tongue[0]) * 0.45).normalized() * float(tongue[2])
		m.cone(r * 0.42, from.distance_to(to), 6, from, FLAME_OUTER, Parts.facing(to - from))
