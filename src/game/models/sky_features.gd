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
## is a faceted icy nucleus round a bright core in a soft glow (comet_glow): a coma round it and a tail
## streaming from it, 3D volumes whose glow falls to nothing at their edges and along their length, a
## bright streak down the tail's middle and a faint ion tail beside it. Each galaxy and comet is a
## variant of GALAXIES and COMETS.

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
## length, how thick its glow is against the glow's radii (COMA_RADIUS, BODY_RADIUS, STREAK_RADIUS,
## ION_RADIUS), how far the whole comet is raised towards the top of its picture (towards the camera's
## up, so it sits clear of the cell's edges), and its tones: the head, the core, the coma's and the tail
## body's at the head, the body's further back, and the streak's at the head (also the ion tail's).
const COMETS := [
	{"length": 2.4, "bend": 0.16, "width": 1.05, "lift": 0.095, "tones": ["d8f2ff", "ffffff", "bfe6ff", "8fc2ea",
		"ffffff"]},
	{"length": 3.0, "bend": 0.17, "width": 1.25, "lift": 0.12, "tones": ["e6fff4", "ffffff", "b8f5e0", "7fd3bc",
		"f4fffa"]},
	{"length": 2.0, "bend": 0.08, "width": 0.9, "lift": 0.03, "tones": ["fff0dc", "fffaf0", "ffe0b8", "f0b488",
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

## A comet's head's radius. Its glow (comet_glow): the coma, a soft ball COMA_RADIUS round, set
## COMA_BEHIND back from the head along the camera's line of sight so the nucleus stays in front of it;
## the tail's body, BODY_RADIUS round where it leaves the head, fanning out by BODY_SPREAD of that by its
## end; the streak down its middle, STREAK_RADIUS round, STREAK_SHARE of the tail's length; the ion
## tail, ION_RADIUS round, ION_SHARE of the length, leaning ION_LEAN of it aside from the head, straight.
## Each part's strength at its densest (its glow's alpha where the eye looks squarely through it,
## held at 1, so a strength over 1 keeps the middle of a part solid across a share of its width and
## only its sides soft) and how sharply its glow falls to nothing towards its silhouette (the power of
## the facing), and the sides and rings a part is built of.
const HEAD_RADIUS := 0.16
const COMA_RADIUS := 0.25
const COMA_BEHIND := 0.4
const BODY_RADIUS := 0.16
const BODY_SPREAD := 0.5
const STREAK_RADIUS := 0.065
const STREAK_SHARE := 0.7
const ION_RADIUS := 0.045
const ION_SHARE := 0.95
const ION_LEAN := -0.045
const COMA_STRENGTH := 1.6
const BODY_STRENGTH := 0.9
const STREAK_STRENGTH := 1.5
const ION_STRENGTH := 0.45
const COMA_SHARP := 1.5
const BODY_SHARP := 1.2
const STREAK_SHARP := 1.0
const ION_SHARP := 1.5
const GLOW_SIDES := 16
## How far the coma's and the body's colour (the body's at the head, less further back) go towards
## white, so the glow reads lighter than a bright patch of sky behind it; how steeply the body's and the
## streak's strength falls along the tail (_glow_fall's power), and how far along the body, the streak and
## the ion tail their strength is already gone (BODY_END, STREAK_END, ION_END), so each dissolves with no
## front before its volume ends.
const COMA_WHITE := 0.45
const BODY_WHITE := 0.15
const BODY_FALL := 1.3
const BODY_END := 0.85
const STREAK_END := 0.9
const ION_END := 0.85
const STREAK_FALL := 1.0
const GLOW_RINGS := 22
## The glow's shader (glow_material), drawn only by the bake: unlit, each part's colour (COLOR.rgb) at
## its strength (COLOR.a) times its facing to the camera raised to its sharpness (UV.x), so a part is
## densest where the eye passes through its middle and nothing at its silhouette, no edge showing.
const GLOW_SHADER := """shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	ALBEDO = COLOR.rgb;
	ALPHA = clamp(COLOR.a * pow(facing, UV.x), 0.0, 1.0);
}
"""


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
	var shift := _comet_shift(index)
	var head := Surf.make(MaterialKit.Layer.FLAT, Color(tones[0] as String), 1.0, Surf.GLOSSY, false, false)
	var core := Surf.make(MaterialKit.Layer.FLAT, Color(tones[1] as String), 1.0, Surf.UNLIT, false, false)
	# The nucleus: a faceted icy ball, the core glowing through its front. Its coma and its tail are
	# its glow (comet_glow), drawn soft round it.
	m.orb(HEAD_RADIUS, 7, 5, shift + Vector3(0, 0.05, 0), head)
	m.orb(HEAD_RADIUS * 0.62, 6, 3, shift + Vector3(HEAD_RADIUS * 0.4, 0.14, -HEAD_RADIUS * 0.12), core)


## COMETS[`index`]'s glow, as one mesh's surface arrays (vertices, normals, colours, UVs, indices) in
## the frame comet() builds in, drawn with glow_material(): the coma, a soft ball behind the nucleus;
## the tail's body, a gently curving volume widening a little as it streams back, in the comet's tones,
## its strength falling along its length to nothing at its end; the streak down its middle, narrow and
## near white at the head, taking the comet's colour as it goes; and a fainter, thinner, straight ion
## tail at a small angle beside it. Each part's glow falls to nothing at its silhouette (the shader), so
## the tail has no edge, and to nothing along its length, so it has no tip.
static func comet_glow(index: int) -> Array:
	var look: Dictionary = COMETS[index]
	var tones: Array = look["tones"]
	var length: float = look["length"]
	var bend: float = look["bend"]
	var width: float = look["width"]
	var shift := _comet_shift(index)
	var tone := func(k: int) -> Color:
		return Color(tones[k] as String)
	var arrays := [PackedVector3Array(), PackedVector3Array(), PackedColorArray(), PackedVector2Array(), PackedInt32Array()]
	var to_view := Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), deg_to_rad(SystemCamera.YAW_DEG), 0.0)).z
	# The coma.
	_glow_ball(arrays, shift + Vector3(0, 0.05, 0) - to_view * COMA_BEHIND, COMA_RADIUS * width,
		Color(tone.call(2)).lerp(Color.WHITE, COMA_WHITE), COMA_STRENGTH, COMA_SHARP)
	# The body, the ion tail, then the streak, each drawn over the one before.
	var body := func(s: float) -> Array:
		return [BODY_RADIUS * width * (1.0 + BODY_SPREAD * s),
			Color(tone.call(2)).lerp(tone.call(3), minf(s * 1.4, 1.0)).lerp(Color.WHITE, BODY_WHITE * (1.0 - s)),
			BODY_STRENGTH * _glow_fall(s, BODY_FALL, BODY_END)]
	_glow_tube(arrays, shift + Vector3(0, -0.03, 0), length, bend, 0.0, body, BODY_SHARP)
	var ion := func(s: float) -> Array:
		return [ION_RADIUS * width * (1.0 + s), Color(tone.call(4)).lerp(tone.call(2), minf(s * 2.0, 1.0)),
			ION_STRENGTH * _glow_fall(s, 0.9, ION_END)]
	_glow_tube(arrays, shift + Vector3(0, 0.02, 0), length * ION_SHARE, 0.0, ION_LEAN, ion, ION_SHARP)
	var streak := func(s: float) -> Array:
		return [STREAK_RADIUS * width * (1.0 + 0.5 * s), Color(tone.call(4)).lerp(tone.call(2), smoothstep(0.33, 0.85, s)),
			STREAK_STRENGTH * _glow_fall(s, STREAK_FALL, STREAK_END)]
	_glow_tube(arrays, shift + Vector3(0, 0.04, 0), length * STREAK_SHARE, bend * 0.9, 0.0, streak, STREAK_SHARP)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = arrays[0]
	out[Mesh.ARRAY_NORMAL] = arrays[1]
	out[Mesh.ARRAY_COLOR] = arrays[2]
	out[Mesh.ARRAY_TEX_UV] = arrays[3]
	out[Mesh.ARRAY_INDEX] = arrays[4]
	return out


## The material a comet's glow is drawn with (GLOW_SHADER).
static func glow_material() -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = GLOW_SHADER
	var material := ShaderMaterial.new()
	material.shader = shader
	return material


## How far COMETS[`index`] is raised towards the top of its picture (its lift, along the camera's up),
## so it sits clear of the cell's edges.
static func _comet_shift(index: int) -> Vector3:
	var look: Dictionary = COMETS[index]
	return Basis.from_euler(Vector3(deg_to_rad(SystemCamera.PITCH_DEG), 0, 0)).y * float(look["lift"])


## A tail part's strength `s` of the way along it: rising over its first few hundredths (out of the
## coma), then falling as (1 - s / `end`) to the `power`, to nothing at `end` of its length and after.
static func _glow_fall(s: float, power: float, end: float) -> float:
	return smoothstep(0.0, 0.06, s) * pow(maxf(1.0 - s / end, 0.0), power)


## A glowing ball of `radius` at `centre`, in `colour` at `strength` and `sharp` (GLOW_SHADER), added
## to `arrays` (vertices, normals, colours, UVs, indices).
static func _glow_ball(arrays: Array, centre: Vector3, radius: float, colour: Color, strength: float, sharp: float) -> void:
	var vertices: PackedVector3Array = arrays[0]
	var normals: PackedVector3Array = arrays[1]
	var colours: PackedColorArray = arrays[2]
	var uvs: PackedVector2Array = arrays[3]
	var indices: PackedInt32Array = arrays[4]
	var first := vertices.size()
	var rings := GLOW_RINGS / 2
	for j: int in rings + 1:
		var polar := PI * j / rings
		for k: int in GLOW_SIDES + 1:
			var around := TAU * k / GLOW_SIDES
			var out := Vector3(sin(polar) * cos(around), cos(polar), sin(polar) * sin(around))
			vertices.append(centre + out * radius)
			normals.append(out)
			colours.append(Color(colour, strength))
			uvs.append(Vector2(sharp, 0.0))
	_glow_grid(indices, first, rings, GLOW_SIDES)


## A glowing tube along a spine from the head back `length`, bending `bend` of the length aside (+Z) by
## its end and leaning `lean` of it aside along the way, starting at `start`: `part.call(s)` gives, `s`
## of the way along, [its radius, its colour, its strength]; drawn at `sharp` (GLOW_SHADER), added to
## `arrays`. Its normals point straight out from the spine, so its glow is densest along its middle as
## the eye sees it.
static func _glow_tube(arrays: Array, start: Vector3, length: float, bend: float, lean: float, part: Callable, sharp: float) -> void:
	var vertices: PackedVector3Array = arrays[0]
	var normals: PackedVector3Array = arrays[1]
	var colours: PackedColorArray = arrays[2]
	var uvs: PackedVector2Array = arrays[3]
	var indices: PackedInt32Array = arrays[4]
	var first := vertices.size()
	var spine := PackedVector3Array()
	for i: int in GLOW_RINGS + 1:
		var s := float(i) / GLOW_RINGS
		spine.append(start + Vector3(-length * s, 0.0, bend * length * s * s + lean * length * s))
	for i: int in GLOW_RINGS + 1:
		var s := float(i) / GLOW_RINGS
		var onward := (spine[mini(i + 1, GLOW_RINGS)] - spine[maxi(i - 1, 0)]).normalized()
		var u := (Vector3.UP - onward * onward.dot(Vector3.UP)).normalized()
		var v := onward.cross(u)
		var here: Array = part.call(s)
		var radius: float = here[0]
		var colour: Color = here[1]
		var strength: float = here[2]
		for k: int in GLOW_SIDES + 1:
			var around := TAU * k / GLOW_SIDES
			var out := u * cos(around) + v * sin(around)
			vertices.append(spine[i] + out * radius)
			normals.append(out)
			colours.append(Color(colour, strength))
			uvs.append(Vector2(sharp, s))
	_glow_grid(indices, first, GLOW_RINGS, GLOW_SIDES)


## The triangles of a grid of (`rows` + 1) rings of (`sides` + 1) vertices from `first`, each quad as two
## triangles wound to face outwards.
static func _glow_grid(indices: PackedInt32Array, first: int, rows: int, sides: int) -> void:
	for i: int in rows:
		for k: int in sides:
			var a := first + i * (sides + 1) + k
			var b := a + 1
			var c := a + sides + 1
			var d := c + 1
			indices.append_array(PackedInt32Array([a, c, b, b, c, d]))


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
