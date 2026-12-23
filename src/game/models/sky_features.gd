extends RefCounted
## The far features of the system screen's sky as models (docs/reference/art-style.md, **The far
## features**): ringed worlds, spiral galaxies and comets, each built on the material kit and
## photographed once by the bake_sky_features scenario into the sheet the sky draws them from
## (SpaceBackdrop.FEATURE_SHEET), so none is ever drawn in the world or costs a frame.
##
## The worlds are target planets of the system's own kit (planets.gd, PlanetModels.world_data) from
## WORLD_SEEDS, whose plans have a ring and no moon, built without a colony: seen far off, they are
## of the same family as the targets in front of them. A galaxy is a disc seen at a slant, its arms
## raised ridges winding out of a bulged core, star knots along them and a dark dust lane beside
## each. A comet is a faceted icy head round a bright core with a tail of blades fanning back from it,
## a bright streak down its middle. Each galaxy and comet is a variant of GALAXIES and COMETS.

const Builders := preload("res://src/game/models/planets.gd")

## The ringed worlds' target seeds, each a different body (giant, molten, ocean, ice, fungal,
## desert, rock, crystal), every plan with a ring and no moon.
const WORLD_SEEDS: Array[int] = [13, 23, 116, 234, 225, 38, 35, 181]
## A world's picture spans this many of its radii each way from its centre: room for its ring.
const WORLD_FRAME := 2.1
## A galaxy's picture spans this many of its disc's radius each way.
const GALAXY_FRAME := 1.06
## A comet's picture is twice as wide as tall, its head COMET_HEAD_AT of the way along it from its
## tail's end, and spans COMET_FRAME of its length each way along it.
const COMET_FRAME := 0.6
const COMET_HEAD_AT := 0.88

## Each galaxy: how many arms, how far they wind (turns from the core to the rim), how far the disc
## leans back from the camera past the view's own slant (degrees), how far it is turned about the
## camera's line of sight (degrees, so its long axis slopes on the screen), its seed for the knots, and
## its tones: the disc, the inner disc, the arms' lit face, their shadowed face, the crest, the dust,
## the bulge, the heart, the knots. The sky shows each at the turn it was baked at, so its lit faces
## agree with the scene's light; the four families come twice, at other turns and tilts.
const GALAXIES := [
	{"arms": 2, "wind": 0.95, "lean": 30.0, "roll": 0.0, "seed": 11, "tones": ["3a4084", "5c66b8", "8f9ff0", "4a55b0", "c8d4ff", "141236",
		"ffe2a8", "fffbe8", "dff0ff"]},
	{"arms": 3, "wind": 0.7, "lean": 18.0, "roll": -20.0, "seed": 23, "tones": ["573048", "84506a", "f0ad82", "a8566a", "ffd8b0", "1d0f22",
		"ffd27a", "fff6dc", "ffe9c8"]},
	{"arms": 2, "wind": 1.25, "lean": 42.0, "roll": 14.0, "seed": 37, "tones": ["1f5258", "2f7c80", "6adccf", "2f8890", "c6fff4", "0a1d24",
		"e8ffd8", "ffffff", "d8fffa"]},
	{"arms": 4, "wind": 0.6, "lean": 24.0, "roll": -8.0, "seed": 41, "tones": ["443486", "6a58b4", "bda6f6", "6f58bd", "eadcff", "18122f",
		"ffc7e6", "fff0fa", "f2e6ff"]},
	{"arms": 3, "wind": 0.8, "lean": 36.0, "roll": 28.0, "seed": 53, "tones": ["3a4084", "5c66b8", "8f9ff0", "4a55b0", "c8d4ff",
		"141236", "ffe2a8", "fffbe8", "dff0ff"]},
	{"arms": 2, "wind": 1.1, "lean": 26.0, "roll": 34.0, "seed": 67, "tones": ["573048", "84506a", "f0ad82", "a8566a", "ffd8b0",
		"1d0f22", "ffd27a", "fff6dc", "ffe9c8"]},
	{"arms": 4, "wind": 0.55, "lean": 22.0, "roll": -30.0, "seed": 71, "tones": ["1f5258", "2f7c80", "6adccf", "2f8890", "c6fff4",
		"0a1d24", "e8ffd8", "ffffff", "d8fffa"]},
	{"arms": 2, "wind": 1.0, "lean": 40.0, "roll": 22.0, "seed": 83, "tones": ["443486", "6a58b4", "bda6f6", "6f58bd", "eadcff",
		"18122f", "ffc7e6", "fff0fa", "f2e6ff"]},
]
## Each comet: its tail's length (the head's radius 0.16), how far its tail bends aside over that
## length, how wide its fan opens (radians each side), and its tones: the head, the core, the fan's blades
## from the brightest (the brightest also the coma's), the streak.
const COMETS := [
	{"length": 2.4, "bend": 0.16, "spread": 0.16, "tones": ["d8f2ff", "ffffff", "bfe6ff", "8fc2ea", "5f8fc8",
		"ffffff"]},
	{"length": 3.0, "bend": 0.17, "spread": 0.12, "tones": ["e6fff4", "ffffff", "b8f5e0", "7fd3bc", "4f9f9a",
		"f4fffa"]},
	{"length": 2.0, "bend": 0.08, "spread": 0.22, "tones": ["fff0dc", "fffaf0", "ffe0b8", "f0b488", "c07a6a",
		"fffaf0"]},
]

const HEAD_RADIUS := 0.16


## A ringed world's surface arrays (PlanetModels.PlanetData) for WORLD_SEEDS[`index`], at radius 1.
static func world(index: int) -> PlanetModels.PlanetData:
	return PlanetModels.world_data(WORLD_SEEDS[index], 1.0)


## Builds GALAXIES[`index`] into `m`: a disc of radius 1 lying level (its normal +Y), leaned back by its
## lean about X.
static func galaxy(m: LowPolyMesh, index: int) -> void:
	var look: Dictionary = GALAXIES[index]
	var tones: Array = look["tones"]
	var surf := func(k: int, flags: int = Surf.LIT, outline: bool = true) -> Surf:
		return Surf.make(MaterialKit.Layer.FLAT, Color(tones[k] as String), 1.0, flags, false, outline)
	var disc: Surf = surf.call(0, Surf.LIT, false)
	var inner: Surf = surf.call(1, Surf.LIT, false)
	var lit: Surf = surf.call(2)
	var shade: Surf = surf.call(3)
	var crest: Surf = surf.call(4, Surf.UNLIT, false)
	var dust: Surf = surf.call(5, Surf.LIT, false)
	var bulge: Surf = surf.call(6, Surf.UNLIT)
	var heart: Surf = surf.call(7, Surf.UNLIT, false)
	var knot: Surf = surf.call(8, Surf.UNLIT, false)
	var lean := Vector3(-float(look["lean"]), 0, 0)
	var to_camera := Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), 0, 0)).z
	var turn := Basis(to_camera, deg_to_rad(float(look["roll"]))) * Basis.from_euler(lean * PI / 180.0)
	var at := func(p: Vector3) -> Vector3:
		return turn * p
	# The disc's glow: its inner part, a flat lifted tone, and a brighter inner one round the core; the
	# arms run out past it over open space.
	var outer_ring := PackedVector3Array()
	var inner_ring := PackedVector3Array()
	for k: int in 28:
		var angle := TAU * k / 28.0
		outer_ring.append(at.call(Vector3(cos(angle) * 0.62, 0.0, sin(angle) * 0.62)))
		inner_ring.append(at.call(Vector3(cos(angle) * 0.36, 0.004, sin(angle) * 0.36)))
	_level(m, outer_ring, turn.y, disc)
	_level(m, inner_ring, turn.y, inner)
	# The arms: ridges winding out from the core, each face of a ridge lit or shaded by the light,
	# its crest a bright line on its inner half, a dark lane beside it, knots along it.
	var arms: int = look["arms"]
	var wind: float = look["wind"]
	var rng := SeededRng.new(int(look["seed"]))
	var steps := 22
	for a: int in arms:
		var phase := TAU * a / arms
		var tops := PackedVector3Array()
		var lefts := PackedVector3Array()
		var rights := PackedVector3Array()
		var lanes := PackedVector3Array()
		for i: int in steps + 1:
			var s := float(i) / steps
			var angle := phase + s * wind * TAU
			var r := 0.17 + 0.8 * s
			var centre := Vector3(cos(angle) * r, 0.0, sin(angle) * r)
			var onward := Vector3(-sin(angle), 0.0, cos(angle)) * r * wind * TAU + Vector3(cos(angle), 0.0, sin(angle)) * 0.8
			var across := onward.cross(Vector3.UP).normalized()
			var half := 0.1 * (1.0 - 0.55 * s) + 0.02
			var height := 0.075 * (1.0 - 0.75 * s) + 0.008
			tops.append(at.call(centre + Vector3(0, height, 0)))
			lefts.append(at.call(centre - across * half + Vector3(0, 0.006, 0)))
			rights.append(at.call(centre + across * half + Vector3(0, 0.006, 0)))
			lanes.append(at.call(centre + across * (half + 0.03) + Vector3(0, 0.005, 0)))
		for i: int in steps:
			_ridge_face(m, PackedVector3Array([lefts[i], lefts[i + 1], tops[i + 1], tops[i]]), turn.y, lit, shade)
			_ridge_face(m, PackedVector3Array([tops[i], tops[i + 1], rights[i + 1], rights[i]]), turn.y, lit, shade)
			if i < steps * 0.7:
				var a0 := rights[i]
				var a1 := rights[i + 1]
				_quad(m, a0, a1, lanes[i + 1], lanes[i], turn.y, dust)
		# The crest: a thin bright strip along the ridge's top, over its inner two thirds.
		var crest_points := PackedVector3Array()
		var crest_across := PackedVector3Array()
		var crest_widths := PackedFloat32Array()
		for i: int in int(steps * 0.66) + 1:
			crest_points.append(tops[i] + turn.y * 0.003)
			crest_across.append((rights[i] - lefts[i]).normalized())
			crest_widths.append(0.03 * (1.0 - float(i) / steps))
		m.ribbon(crest_points, crest_across, crest_widths, turn.y, crest)
		# Knots: small bright stars along the arm.
		for k: int in 4:
			var i := rng.range_int(4, steps - 3)
			var side := (rng.range_int(0, 100) - 50) / 100.0
			var spot := tops[i].lerp(lefts[i] if side < 0.0 else rights[i], absf(side))
			m.orb(0.022 + 0.012 * rng.range_int(0, 2), 6, 3, spot + turn.y * 0.01, knot)
	# The core: a glowing bulge and a pale heart, round from every side.
	m.orb(0.2, 12, 6, Vector3.ZERO, bulge)
	# The heart stands out of the bulge towards the system camera, so it shows as a pale middle.
	m.orb(0.12, 10, 5, to_camera * 0.1, heart)


## Builds COMETS[`index`] into `m`: its head at the origin, its tail along -X lying level, facing up.
static func comet(m: LowPolyMesh, index: int) -> void:
	var look: Dictionary = COMETS[index]
	var tones: Array = look["tones"]
	var length: float = look["length"]
	var bend: float = look["bend"]
	var spread: float = look["spread"]
	var head := Surf.make(MaterialKit.Layer.FLAT, Color(tones[0] as String), 1.0, Surf.GLOSSY, false, false)
	var coma := Surf.make(MaterialKit.Layer.FLAT, Color(tones[2] as String), 1.0, Surf.UNLIT, false, false)
	var core := Surf.make(MaterialKit.Layer.FLAT, Color(tones[1] as String), 1.0, Surf.UNLIT, false, false)
	var blades: Array[Surf] = []
	for k: int in 3:
		blades.append(Surf.make(MaterialKit.Layer.FLAT, Color(tones[2 + k] as String), 1.0, Surf.UNLIT, false, k == 2))
	var streak := Surf.make(MaterialKit.Layer.FLAT, Color(tones[5] as String), 1.0, Surf.UNLIT, false, false)
	# The fan: blades from the widest and darkest at the back to the narrowest and brightest on top,
	# each tapering from the head to its tip, bending aside as it trails.
	var fans := [[2, 1.0, 1.0], [1, 0.82, 0.62], [0, 0.6, 0.34]]
	for k: int in fans.size():
		var fan: Array = fans[k]
		var surf: Surf = blades[fan[0]]
		var reach: float = float(fan[1]) * length
		var open: float = spread * float(fan[2]) * 2.2
		var points := PackedVector3Array()
		var across := PackedVector3Array()
		var widths := PackedFloat32Array()
		var steps := 10
		for i: int in steps + 1:
			var s := float(i) / steps
			var x := -reach * s
			var z := bend * length * s * s
			points.append(Vector3(x, 0.01 * k, z))
			across.append(Vector3(0, 0, 1))
			widths.append(maxf(HEAD_RADIUS * 2.0 * (1.0 - s * 0.2) + reach * open * s * (1.0 - s) * 2.0, 0.0) * (1.0 - pow(s, 3.0)))
		m.ribbon(points, across, widths, Vector3.UP, surf)
	# The streak: a narrow bright blade down the middle.
	var points := PackedVector3Array()
	var across := PackedVector3Array()
	var widths := PackedFloat32Array()
	for i: int in 9:
		var s := float(i) / 8.0
		points.append(Vector3(-length * 0.72 * s, 0.035, bend * length * 0.72 * 0.72 * s * s))
		across.append(Vector3(0, 0, 1))
		widths.append(HEAD_RADIUS * 0.5 * (1.0 - s))
	m.ribbon(points, across, widths, Vector3.UP, streak)
	# The head: a bright coma round a faceted icy ball, the core glowing through its front.
	m.disc(HEAD_RADIUS * 1.7, 12, Vector3(0, 0.04, 0), coma)
	m.orb(HEAD_RADIUS, 7, 5, Vector3(0, 0.05, 0), head)
	m.orb(HEAD_RADIUS * 0.62, 6, 3, Vector3(HEAD_RADIUS * 0.4, 0.14, -HEAD_RADIUS * 0.12), core)


## A level face (a convex ring of corners) facing `up`.
static func _level(m: LowPolyMesh, corners: PackedVector3Array, up: Vector3, surf: Surf) -> void:
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0])
	if normal.dot(up) < 0.0:
		corners.reverse()
	m.polygon(corners, surf)


## A face of an arm's ridge, facing `up`'s side: in `lit` where it faces the system's light, else in
## `shade`, so the ridge reads as a form even before the toon's bands.
static func _ridge_face(m: LowPolyMesh, corners: PackedVector3Array, up: Vector3, lit: Surf, shade: Surf) -> void:
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0]).normalized()
	if normal.dot(up) < 0.0:
		normal = -normal
	_level(m, corners, up, lit if normal.dot(-PlanetModels.SUN.normalized()) > 0.3 else shade)


## A four-cornered face facing `up`'s side.
static func _quad(m: LowPolyMesh, a: Vector3, b: Vector3, c: Vector3, d: Vector3, up: Vector3, surf: Surf) -> void:
	_level(m, PackedVector3Array([a, b, c, d]), up, surf)
