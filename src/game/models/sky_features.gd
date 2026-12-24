extends RefCounted
## The far features of the system screen's sky as models (docs/reference/art-style.md, **The far
## features**): ringed worlds, spiral galaxies and comets, each built on the material kit and
## photographed once by the bake_sky_features scenario into the sheet the sky draws them from
## (SpaceBackdrop.FEATURE_SHEET), so none is ever drawn in the world or costs a frame.
##
## The worlds are target planets of the system's own kit (planets.gd, PlanetModels.world_data) from
## WORLD_SEEDS, whose plans have a ring and no moon, built without a colony: seen far off, they are
## of the same family as the targets in front of them. A galaxy is a disc seen at a slant, its arms
## raised ridges leaving a domed, glowing nucleus through a halo in its colours and tapering over
## their outer third to sharp points, star knots along them and a dark dust lane beside each. A comet
## is a faceted icy head round a bright core with a tail of faceted plumes of volume behind it, each a
## long prism whose sides take a tone apiece by the light, as the head's facets do: a large outer
## plume bending aside, a side plume leaning the other way and a bright inner flame in front of them,
## ending in three points. Each galaxy and comet is a variant of GALAXIES and COMETS.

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
const COMET_HEAD_AT := 0.86

## Each galaxy: how many arms, how far they wind (turns from the core to the rim), how far the disc
## leans back from the camera past the view's own slant (degrees), how far it is turned about the
## camera's line of sight (degrees, so its long axis slopes on the screen), its seed for the knots, and
## its tones: the disc, the inner disc, the arms' lit face, their shadowed face, the crest (also the
## pale the core's glow steps through towards the arms), the dust, the bulge, the heart, the knots. The sky shows each at the turn it was baked at, so its lit faces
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
## length, how thick its plumes are against OUTER_RADIUS's and INNER_RADIUS's, how far the whole comet
## is raised towards the top of its picture (towards the camera's up, so it sits clear of the cell's
## edges), and its tones: the head, the core, the plumes' from the brightest (the brightest also the
## coma's), the inner plume's lit one.
const COMETS := [
	{"length": 2.4, "bend": 0.16, "width": 1.05, "lift": 0.08, "tones": ["d8f2ff", "ffffff", "bfe6ff", "8fc2ea", "5f8fc8",
		"ffffff"]},
	{"length": 3.0, "bend": 0.17, "width": 1.25, "lift": 0.13, "tones": ["e6fff4", "ffffff", "b8f5e0", "7fd3bc", "4f9f9a",
		"f4fffa"]},
	{"length": 2.0, "bend": 0.08, "width": 0.9, "lift": 0.03, "tones": ["fff0dc", "fffaf0", "ffe0b8", "f0b488", "c07a6a",
		"fffaf0"]},
]

## A galaxy's nucleus (its disc's radius 1): a domed bulge NUCLEUS_RADIUS across and NUCLEUS_TOP high,
## in NUCLEUS_SIDES and NUCLEUS_RINGS, its steps (NUCLEUS_STEPS, from the outside in) domes of x its
## radius, shifted y of its radius towards the light, z of its height high; round it a halo
## HALO_RADIUS across, the bulge going HALO_MIX of the way to the pale. Every flat round step of the
## core has ROUND_SIDES sides.
const NUCLEUS_RADIUS := 0.2
const NUCLEUS_TOP := 0.15
const NUCLEUS_SIDES := 32
const NUCLEUS_RINGS := 7
const NUCLEUS_STEPS: Array[Vector3] = [Vector3(1.0, 0.0, 1.0), Vector3(0.8, 0.18, 1.06), Vector3(0.52, 0.36, 1.1)]
const HALO_RADIUS := 0.27
const HALO_MIX := 0.7
const ROUND_SIDES := 48
## A deeper tone's saturation and value against its own (_deeper).
const DEEPER_SATURATION := 1.25
const DEEPER_VALUE := 0.85
## A galaxy's arm: from ARM_ROOT out, under the nucleus, to ARM_TIP; ROOT_WIDTH of its width at its
## root, growing to its whole by WIDE_AT, flared by ROOT_FLARE of its width where it leaves the halo
## (falling off over FLARE_SPREAD either side); in the halo's colour over the halo, then in BLEND_STEPS
## unlit steps from the halo's colour to its own tones out to BLEND_TO, then in its own; tapering over
## its outer TAPER share to a point (its width and height times 1 - t^TAPER_POWER, t from 0 to 1 over
## the taper); its steps ROOT_STEP apart over its root and ARM_STEPS even ones past its glow; its ink
## growing in over INK_IN past the glow and thinning over the last TIP_INK, none where thinner than
## INK_LEAST.
const ARM_ROOT := 0.1
const ARM_TIP := 0.97
const ROOT_WIDTH := 0.2
const ROOT_FLARE := 0.55
const FLARE_SPREAD := 0.06
const WIDE_AT := 0.42
const BLEND_STEPS := 10
const BLEND_TO := 0.42
const TAPER := 0.33
const TAPER_POWER := 1.8
const ARM_STEPS := 22
const ROOT_STEP := 0.0125
const INK_IN := 0.1
const TIP_INK := 0.15
const INK_LEAST := 0.3

## A comet's head's radius; its plumes' widest radii (the outer one's, the side one's, the inner
## one's), the side and inner plumes' lengths against the outer one's, the side one's lean away from
## the outer one's bend (of its length), where the inner one starts (x, behind the head) and how far
## each lies above the head's middle (below for the outer and side ones, so the head and the coma
## stay in front of them); a plume's sides (the inner flame's), its steps along it and its twist over
## its length (radians).
const HEAD_RADIUS := 0.16
const OUTER_RADIUS := 0.29
const SIDE_RADIUS := 0.2
const INNER_RADIUS := 0.16
const SIDE_SHARE := 0.8
const INNER_SHARE := 0.6
const SIDE_LEAN := -0.07
const INNER_START := -0.22
const OUTER_DROP := -0.16
const SIDE_DROP := -0.1
const INNER_RISE := 0.06
const PLUME_SIDES := 8
const FLAME_SIDES := 6
const PLUME_STEPS := 16
const PLUME_TWIST := 0.35
## A strip of a plume's facets facing the camera less squarely than this counts as seen edge-on
## (_plume).
const PLUME_EDGE_ON := 0.25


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
	var unlit := func(tone: Color) -> Surf:
		return Surf.make(MaterialKit.Layer.FLAT, tone, 1.0, Surf.UNLIT, false, false)
	var disc: Surf = surf.call(0, Surf.LIT, false)
	var inner: Surf = surf.call(1, Surf.LIT, false)
	var lit: Surf = surf.call(2)
	var shade: Surf = surf.call(3)
	var lit_bare: Surf = surf.call(2, Surf.LIT, false)
	var shade_bare: Surf = surf.call(3, Surf.LIT, false)
	var crest: Surf = surf.call(4, Surf.UNLIT, false)
	var dust: Surf = surf.call(5, Surf.LIT, false)
	var knot: Surf = surf.call(8, Surf.UNLIT, false)
	# The core's glow, unlit and uninked: the nucleus, the halo round it, and the steps along each arm's
	# root from the halo's colour to the arm's lit and shaded tones, so no line, edge or jump in colour
	# shows where an arm leaves the core.
	var bulge_tone := Color(tones[6] as String)
	var halo_tone := bulge_tone.lerp(Color(tones[4] as String), HALO_MIX)
	var halo: Surf = unlit.call(halo_tone)
	var blend_lit: Array[Surf] = []
	var blend_shade: Array[Surf] = []
	for k: int in BLEND_STEPS:
		var t := float(k + 1) / (BLEND_STEPS + 1)
		blend_lit.append(unlit.call(halo_tone.lerp(Color(tones[2] as String), t)))
		blend_shade.append(unlit.call(halo_tone.lerp(Color(tones[3] as String), t)))
	var lean := Vector3(-float(look["lean"]), 0, 0)
	var to_camera := Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), 0, 0)).z
	var turn := Basis(to_camera, deg_to_rad(float(look["roll"]))) * Basis.from_euler(lean * PI / 180.0)
	var at := func(p: Vector3) -> Vector3:
		return turn * p
	var to_light := -PlanetModels.SUN.normalized()
	# The disc's glow: its outer part, a flat lifted tone, and a brighter inner one; the halo round the
	# nucleus over them; the arms run out past them over open space.
	for glow: Array in [[0.62, 0.0, disc], [0.36, 0.004, inner], [HALO_RADIUS, 0.005, halo]]:
		var ring := PackedVector3Array()
		for k: int in ROUND_SIDES:
			var angle := TAU * k / ROUND_SIDES
			ring.append(at.call(Vector3(cos(angle) * float(glow[0]), float(glow[1]), sin(angle) * float(glow[0]))))
		_level(m, ring, turn.y, glow[2])
	# The nucleus: a domed bulge in three steps of its glow, each a dome a little taller than the one
	# under it, smaller and shifted towards the light (NUCLEUS_STEPS): the bulge, the bulge going half
	# way to the heart, and the pale heart, each in the glow's own hue and brighter than the one under
	# it, so the heart lies where the light falls and every step's edge is a smooth curve.
	var local_light := turn.inverse() * to_light
	var toward := Vector3(local_light.x, 0.0, local_light.z).normalized()
	var step_tones: Array[Color] = [bulge_tone, bulge_tone.lerp(Color(tones[7] as String), 0.5), Color(tones[7] as String)]
	for k: int in NUCLEUS_STEPS.size():
		var step := NUCLEUS_STEPS[k]
		var shift := toward * NUCLEUS_RADIUS * step.y
		m.dome(NUCLEUS_RADIUS * step.x, NUCLEUS_TOP * step.z, roundi(NUCLEUS_SIDES * maxf(step.x, 0.75)), NUCLEUS_RINGS,
			turn * (shift + Vector3(0, 0.006, 0)), unlit.call(step_tones[k]), turn.get_euler() * (180.0 / PI))
	# The arms: ridges leaving the nucleus along their curve, narrow, and widening out of it, each face
	# of a ridge lit or shaded by the light, its crest a bright line along its inner half, a dark lane
	# beside it, knots along it. An arm's root lies under the nucleus and comes out of it over the
	# halo in the halo's colour, takes the glow's steps to its own tones, then its own faces, its ink
	# line growing in after them; it keeps its width over most of its length and tapers over its outer
	# TAPER to a point.
	var arms: int = look["arms"]
	var wind: float = look["wind"]
	var rng := SeededRng.new(int(look["seed"]))
	# Each step's distance out: close over the root, the glow's steps exactly, then even.
	var radii := PackedFloat32Array()
	var root_steps := ceili((HALO_RADIUS - ARM_ROOT) / ROOT_STEP)
	for k: int in root_steps:
		radii.append(lerpf(ARM_ROOT, HALO_RADIUS, float(k) / root_steps))
	for k: int in BLEND_STEPS:
		radii.append(lerpf(HALO_RADIUS, BLEND_TO, float(k) / BLEND_STEPS))
	for k: int in ARM_STEPS + 1:
		radii.append(lerpf(BLEND_TO, ARM_TIP, float(k) / ARM_STEPS))
	var steps := radii.size() - 1
	for a: int in arms:
		var phase := TAU * a / arms
		var tops := PackedVector3Array()
		var lefts := PackedVector3Array()
		var rights := PackedVector3Array()
		var spans := PackedFloat32Array()
		for i: int in steps + 1:
			var r := radii[i]
			# The spiral's own parameter (0 where the old arms began, 0.17 out, 1 at the tip) and how
			# far along the arm's body and its taper the step is.
			var s := (r - 0.17) / (ARM_TIP - 0.17)
			var u := clampf(s, 0.0, 1.0)
			var angle := phase + s * wind * TAU
			var centre := Vector3(cos(angle) * r, 0.0, sin(angle) * r)
			var onward := Vector3(-sin(angle), 0.0, cos(angle)) * r * wind * TAU + Vector3(cos(angle), 0.0, sin(angle)) * (ARM_TIP - 0.17)
			var across := onward.cross(Vector3.UP).normalized()
			# Widening out of the nucleus, and flared where it leaves the halo, so its edges meet the
			# halo's rim along a curve and no corner shows where an arm leaves it steeply.
			var widen := lerpf(ROOT_WIDTH, 1.0, smoothstep(ARM_ROOT, WIDE_AT, r)) \
				+ ROOT_FLARE * exp(-pow((r - HALO_RADIUS) / FLARE_SPREAD, 2.0))
			var taper := 1.0 - pow(clampf((u - (1.0 - TAPER)) / TAPER, 0.0, 1.0), TAPER_POWER)
			var half := (0.1 * (1.0 - 0.55 * u) + 0.02) * widen * taper
			var height := (0.075 * (1.0 - 0.75 * u) + 0.008) * widen * taper
			tops.append(at.call(centre + Vector3(0, 0.007 + height, 0)))
			lefts.append(at.call(centre - across * half + Vector3(0, 0.007, 0)))
			rights.append(at.call(centre + across * half + Vector3(0, 0.007, 0)))
			spans.append(u)
		for i: int in steps:
			var middle := (radii[i] + radii[i + 1]) * 0.5
			var faces := [PackedVector3Array([lefts[i], lefts[i + 1], tops[i + 1], tops[i]]),
				PackedVector3Array([tops[i], tops[i + 1], rights[i + 1], rights[i]])]
			if middle < HALO_RADIUS:
				for face: PackedVector3Array in faces:
					_level(m, face, turn.y, halo)
				continue
			if middle < BLEND_TO:
				var k := mini(int((middle - HALO_RADIUS) / (BLEND_TO - HALO_RADIUS) * BLEND_STEPS), BLEND_STEPS - 1)
				for face: PackedVector3Array in faces:
					_ridge_face(m, face, turn.y, blend_lit[k], blend_shade[k])
				continue
			# The ink line grows in over INK_IN past the glow and thins out over the last TIP_INK, so
			# the point stays the arm's colour; a face whose line would be thinner than INK_LEAST has
			# none (a line of no width lies on the face and fights it).
			m.ink = minf(clampf((middle - BLEND_TO) / INK_IN, 0.0, 1.0), clampf((ARM_TIP - middle) / TIP_INK, 0.0, 1.0))
			var inked := m.ink >= INK_LEAST
			for face: PackedVector3Array in faces:
				_ridge_face(m, face, turn.y, lit if inked else lit_bare, shade if inked else shade_bare)
		m.ink = 1.0
		# The dust lane: a dark strip beside the ridge's outer edge, swelling and narrowing again.
		var lane_steps := PackedInt32Array()
		for i: int in steps + 1:
			if radii[i] >= BLEND_TO and spans[i] <= 0.72:
				lane_steps.append(i)
		for k: int in lane_steps.size() - 1:
			var i := lane_steps[k]
			var j := lane_steps[k + 1]
			var wide_i := 0.035 * sin(PI * k / (lane_steps.size() - 1))
			var wide_j := 0.035 * sin(PI * (k + 1) / (lane_steps.size() - 1))
			var out_i := (rights[i] - lefts[i]).normalized()
			var out_j := (rights[j] - lefts[j]).normalized()
			_quad(m, rights[i], rights[j], rights[j] + out_j * wide_j - turn.y * 0.001, rights[i] + out_i * wide_i - turn.y * 0.001,
				turn.y, dust)
		# The crest: a thin bright strip along the ridge's top, over its inner half past the glow,
		# swelling from nothing and narrowing to nothing.
		var crest_points := PackedVector3Array()
		var crest_across := PackedVector3Array()
		var crest_widths := PackedFloat32Array()
		var crest_steps := PackedInt32Array()
		for i: int in steps + 1:
			if radii[i] >= BLEND_TO and spans[i] <= 0.62:
				crest_steps.append(i)
		for k: int in crest_steps.size():
			var i := crest_steps[k]
			crest_points.append(tops[i] + turn.y * 0.003)
			crest_across.append((rights[i] - lefts[i]).normalized())
			crest_widths.append(0.03 * sqrt(sin(PI * k / (crest_steps.size() - 1))) * (1.0 - spans[i]))
		m.ribbon(crest_points, crest_across, crest_widths, turn.y, crest)
		# Knots: small bright stars along the arm.
		for k: int in 4:
			var i := rng.range_int(crest_steps[0] + 1, steps - 3)
			var side := (rng.range_int(0, 100) - 50) / 100.0
			var spot := tops[i].lerp(lefts[i] if side < 0.0 else rights[i], absf(side))
			m.orb(0.022 + 0.012 * rng.range_int(0, 2), 6, 3, spot + turn.y * 0.01, knot)


## Builds COMETS[`index`] into `m`: its head at the origin, its tail along -X lying level, facing up.
static func comet(m: LowPolyMesh, index: int) -> void:
	var look: Dictionary = COMETS[index]
	var tones: Array = look["tones"]
	var length: float = look["length"]
	var bend: float = look["bend"]
	var width: float = look["width"]
	# The whole comet raised `lift` towards the top of its picture, so it sits clear of the cell's edges.
	var shift := Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), 0, 0)).y * float(look["lift"])
	var head := Surf.make(MaterialKit.Layer.FLAT, Color(tones[0] as String), 1.0, Surf.GLOSSY, false, false)
	var coma := Surf.make(MaterialKit.Layer.FLAT, Color(tones[2] as String), 1.0, Surf.UNLIT, false, false)
	var core := Surf.make(MaterialKit.Layer.FLAT, Color(tones[1] as String), 1.0, Surf.UNLIT, false, false)
	# The tail: faceted plumes of volume, built like the head, each a long prism whose sides run its
	# length, each side one tone by the light on it. The outer plume, growing out from behind the head
	# and the coma to their width, bending aside as it trails to a point; a side plume, shorter, leaning
	# the other way to a point of its own; and the inner flame, bright and shorter still, riding in
	# front of them, so the tail ends in three points of different lengths.
	var tone := func(k: int) -> Color:
		return Color(tones[k] as String)
	var deep: Array[Color] = [tone.call(2), tone.call(3), tone.call(4)]
	_plume(m, 0.0, length, bend, 0.0, OUTER_RADIUS * width, OUTER_DROP, _plume_tones(deep), PLUME_SIDES, shift)
	_plume(m, 0.0, length * SIDE_SHARE, bend * 0.5, SIDE_LEAN, SIDE_RADIUS * width, SIDE_DROP, _plume_tones(deep), PLUME_SIDES,
		shift)
	_plume(m, INNER_START, length * INNER_SHARE, bend * 0.8, 0.0, INNER_RADIUS * width, INNER_RISE,
		_plume_tones([tone.call(5), tone.call(5).lerp(tone.call(2), 0.5), tone.call(2)]), FLAME_SIDES, shift, 0.25)
	# The head: a bright coma round a faceted icy ball, the core glowing through its front.
	m.disc(HEAD_RADIUS * 1.7, 12, shift + Vector3(0, 0.04, 0), coma)
	m.orb(HEAD_RADIUS, 7, 5, shift + Vector3(0, 0.05, 0), head)
	m.orb(HEAD_RADIUS * 0.62, 6, 3, shift + Vector3(HEAD_RADIUS * 0.4, 0.14, -HEAD_RADIUS * 0.12), core)


## A comet plume's facets' surfaces from its three tones (lit, middle, shaded), unlit, so each facet
## is one flat tone to its edge, its shaded tone made a little deeper and more saturated.
static func _plume_tones(tones: Array[Color]) -> Array[Surf]:
	var surfs: Array[Surf] = []
	for k: int in 3:
		var each := _deeper(tones[k]) if k == 2 else tones[k]
		surfs.append(Surf.make(MaterialKit.Layer.FLAT, each, 1.0, Surf.UNLIT, false, false))
	return surfs


## A plume's radius `s` of the way along it, against its widest: swelling out of the head over its
## first share, widest about a third along, then narrowing along a curve to nothing.
static func _plume_radius(s: float, swell: float = 0.12) -> float:
	return sqrt(minf(s / swell, 1.0)) * (0.78 + 0.22 * sin(minf(s / 0.35, 1.0) * PI * 0.5)) * (1.0 - pow(s, 2.2))


## A comet's plume: a faceted prism of `sides` sides along a spine from `start` (x, the head's middle
## at 0) back to `length` behind the head, `rise` above it, bending `bend` of the length aside (+Z) by
## its end and leaning `lean` of it aside along the way, `radius` round at its widest (_plume_radius),
## twisting PLUME_TWIST over its length, all moved by `shift`. Each side is one strip of facets from head to tip in one
## tone: of the strips the camera sees squarely enough (PLUME_EDGE_ON), ranked by how squarely each as
## a whole faces the light, the first third `tones[0]`, the last third `tones[2]`, the rest `tones[1]`;
## a strip seen edge-on takes `tones[1]` too, as at the silhouette it is a sliver under a pixel wide and
## shaded would draw a dark line round the tail.
static func _plume(m: LowPolyMesh, start: float, length: float, bend: float, lean: float, radius: float, rise: float,
		tones: Array[Surf], sides: int, shift: Vector3, swell: float = 0.12) -> void:
	var to_light := -PlanetModels.SUN.normalized()
	var to_view := Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), deg_to_rad(SystemCamera.YAW_DEG), 0.0)).z
	var spine := PackedVector3Array()
	var rings: Array[PackedVector3Array] = []
	for i: int in PLUME_STEPS + 1:
		var s := float(i) / PLUME_STEPS
		spine.append(shift + Vector3(lerpf(start, -length, s), rise, bend * length * s * s + lean * length * s))
	for i: int in PLUME_STEPS + 1:
		var s := float(i) / PLUME_STEPS
		var onward := (spine[mini(i + 1, PLUME_STEPS)] - spine[maxi(i - 1, 0)]).normalized()
		var u := (Vector3.UP - onward * onward.dot(Vector3.UP)).normalized()
		var v := onward.cross(u)
		var ring := PackedVector3Array()
		for k: int in sides:
			var angle := TAU * (k + 0.5) / sides + PLUME_TWIST * s
			ring.append(spine[i] + (u * cos(angle) + v * sin(angle)) * radius * _plume_radius(s, swell))
		rings.append(ring)
	# Each strip's facing: its facets' normals summed, each weighted by its area.
	var facings: Array[Vector3] = []
	for k: int in sides:
		var facing := Vector3.ZERO
		for i: int in PLUME_STEPS:
			var a := rings[i][k]
			var b := rings[i][(k + 1) % sides]
			var c := rings[i + 1][(k + 1) % sides]
			var d := rings[i + 1][k]
			var normal := (c - a).cross(d - b)
			var out := (a + b + c + d) * 0.25 - (spine[i] + spine[i + 1]) * 0.5
			facing += normal if normal.dot(out) >= 0.0 else -normal
		facings.append(facing.normalized())
	# The strips the camera sees squarely enough (PLUME_EDGE_ON), from the one facing the light most
	# squarely: the first third lit, the last third deep, the rest, and every strip seen edge-on or
	# not at all, the middle tone.
	var seen: Array[int] = []
	for k: int in sides:
		if facings[k].dot(to_view) > PLUME_EDGE_ON:
			seen.append(k)
	seen.sort_custom(func(a: int, b: int) -> bool: return facings[a].dot(to_light) > facings[b].dot(to_light))
	var share := maxi(seen.size() / 3, 1)
	for k: int in sides:
		var rank := seen.find(k)
		var tone: Surf = tones[1]
		if rank >= 0 and rank < share:
			tone = tones[0]
		elif rank >= seen.size() - share and seen.size() > share:
			tone = tones[2]
		for i: int in PLUME_STEPS:
			var a := rings[i][k]
			var b := rings[i][(k + 1) % sides]
			var c := rings[i + 1][(k + 1) % sides]
			var d := rings[i + 1][k]
			var out := ((a + b + c + d) * 0.25 - (spine[i] + spine[i + 1]) * 0.5).normalized()
			_level(m, PackedVector3Array([a, b, d]), out, tone)
			_level(m, PackedVector3Array([b, c, d]), out, tone)


## `tone` deepened and made more saturated: a shaded side's colour, never grey.
static func _deeper(tone: Color) -> Color:
	return Color.from_hsv(tone.h, minf(tone.s * DEEPER_SATURATION, 1.0), tone.v * DEEPER_VALUE)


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
