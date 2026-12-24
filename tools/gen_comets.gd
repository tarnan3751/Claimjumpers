extends SceneTree
## Draws the system sky's six comets into the far features' sheet
## (assets/textures/sky_features.png, the cells SpaceBackdrop.feature_cell gives the comets), by
## the same arithmetic as the mock-up the maintainer approved (docs/plans/changes-2026-12-24.md):
## nothing is photographed and nothing is modelled, every pixel is worked out. Run it after an import,
## from the project root:
##
##   $GODOT --headless --path . -s res://tools/gen_comets.gd
##
## A comet, in its cell (CELL pixels, its head's middle at HEAD, the head RADIUS pixels round):
## - the outer cloud, which starts OUTER_FRONT head radii in front of the head with a rounded nose,
##   a little wider than the head, widens all the way down the tail and fades; dim, in the comet's
##   deeper colour;
## - the bright cloud round the head, white-hot, reaching well beyond the rock and drawn out behind it;
## - the inner cloud, bright behind the head and a little narrower than it, tapering to a point,
##   fading towards its tip and soft at its edges;
## - the head: a round-ish rock, the space inside ROCK_CUTS flat cuts whose facings are spread over a
##   sphere and jittered, each at its own distance, so its sides are uneven polygons; over it the ice,
##   a shell standing ICE_THICK proud of the rock and kept inside a ring of slanted cuts (the cap) and
##   inside smaller rings leaning out from it (its tongues), chipped into facets; lit in flat comic
##   steps, with a thin ink line round it and where the ice meets the rock;
## - the bright cloud once more, over the rock at VEIL of its strength, so the head sits inside it.
## The clouds are sampled once a pixel; the head's box (FINE head radii each way) FINE_SAMPLES by
## FINE_SAMPLES times a pixel, since only the head has hard edges.
##
## COMETS: each comet's colour (LOOKS), its ice cap (0 the cap with tongues, 1 the heavier one) and
## the seed its rock and ice are rolled from. The rolls come from SeededRng, so a run gives the same
## pictures byte for byte. The worlds' and galaxies' cells are left as they are.

const Features := preload("res://src/game/models/sky_features.gd")

const SHEET := "res://assets/textures/sky_features.png"
const CELL := Vector2i(480, 112)
const HEAD := Vector2(422.0, 52.0)
const RADIUS := 17.0
const FINE := 2.0
const FINE_SAMPLES := 4
const VEIL := 0.7

const COMETS := [
	{"look": "blue", "cap": 0, "seed": 140},
	{"look": "mint", "cap": 1, "seed": 225},
	{"look": "amber", "cap": 0, "seed": 288},
	{"look": "blue", "cap": 1, "seed": 138},
	{"look": "mint", "cap": 0, "seed": 201},
	{"look": "amber", "cap": 1, "seed": 312},
]
## A colour's tail length (pixels), how far it bends over that length (a share of it), how far down
## the tail the inner cloud runs, its light and deep colours, its rock's three tones (lit, middle,
## shaded), its ice's two tints (under white) and its ink.
const LOOKS := {
	"blue": {"length": 395.0, "bend": 0.028, "inner": 0.62, "light": "bfe6ff", "deep": "4f7fd6",
		"rock": ["8296b4", "566a8c", "33415f"], "ice": ["cfeeff", "7fb6e6"], "ink": "1f2a44"},
	"mint": {"length": 406.0, "bend": 0.032, "inner": 0.6, "light": "c2f7e4", "deep": "3fa596",
		"rock": ["86a39c", "567a74", "33524f"], "ice": ["d6fff0", "7fd0bc"], "ink": "1c3a3a"},
	"amber": {"length": 375.0, "bend": 0.018, "inner": 0.64, "light": "ffe3bd", "deep": "d98a55",
		"rock": ["b99273", "8a6248", "573a2a"], "ice": ["fff2dc", "e8bc8c"], "ink": "3a2418"},
}

## The outer cloud: how far in front of the head it starts, its half-width at the head and how much
## it gains by the tail's end (head radii), its strength and how fast that falls along the tail.
const OUTER_FRONT := 1.55
const OUTER_HALF := 1.3
const OUTER_WIDEN := 1.25
const OUTER_STRENGTH := 0.72
const OUTER_FALL := 1.25
## The bright cloud: how far it reaches ahead of, behind and across the head (head radii).
const GLOW_AHEAD := 1.55
const GLOW_BEHIND := 2.6
const GLOW_ACROSS := 1.5
## The inner cloud: its half-width at the head (head radii), its taper's power, where along it its
## fade begins and where across it its soft edge begins.
const INNER_HALF := 0.9
const INNER_TAPER := 0.7
const INNER_FULL := 0.3
const INNER_SOLID := 0.4

## The rock: its cuts, how far their facings are jittered, how deep the deepest cut goes, how it is
## squashed, and how it is turned to the camera (degrees about x, then y).
const ROCK_CUTS := 46
const ROCK_JITTER := 0.2
const ROCK_ROUGH := 0.075
const ROCK_SQUASH := Vector3(1.0, 0.92, 0.96)
const ROCK_TURN := Vector2(24.0, -32.0)
## The ice, by cap: how far it stands proud of the rock, how far out the cap's ring of cuts lies, how
## many cuts and chips the cap takes and how many tongues run from it. The cap's axis.
const ICE_THICK: Array[float] = [0.13, 0.15]
const ICE_REACH: Array[float] = [0.34, 0.2]
const ICE_CUTS: Array[int] = [8, 9]
const ICE_CHIPS: Array[int] = [18, 22]
const ICE_TONGUES: Array[int] = [3, 4]
const CAP_AXIS := Vector3(0.3, 0.62, 0.72)
const ASIDE := Vector3(0.3, 0.2, 1.0)
## The sun (ahead of the comet and above), the bright cloud behind the head, and the side light the
## ice glints in.
const KEY := Vector3(0.55, 0.6, 0.58)
const BACK := Vector3(-0.85, -0.1, 0.35)
const GLINT := Vector3(-0.5, 0.75, 0.45)

# The comet being drawn.
var _light: Vector3
var _deep: Vector3
var _length: float
var _bend: float
var _inner: float
# A sample's colour so far, premultiplied, and its cover.
var _r: float
var _g: float
var _b: float
var _a: float
# The bright cloud at the last sample.
var _glow: float


func _initialize() -> void:
	var path := ProjectSettings.globalize_path(SHEET)
	var sheet := Image.load_from_file(path)
	if sheet == null:
		push_error("gen_comets: no sheet at %s" % SHEET)
		quit(1)
		return
	sheet.convert(Image.FORMAT_RGBA8)
	if COMETS.size() != Features.COMET_COUNT:
		push_error("gen_comets: %d comets here, %d in the game" % [COMETS.size(), Features.COMET_COUNT])
		quit(1)
		return
	for index: int in COMETS.size():
		var cell := SpaceBackdrop.feature_cell(SpaceBackdrop.FEATURE_COMET, index)
		if cell.size != CELL:
			push_error("gen_comets: the sheet's comet cell is %s, not %s" % [cell.size, CELL])
			quit(1)
			return
		sheet.blit_rect(_comet(index), Rect2i(Vector2i.ZERO, CELL), cell.position)
		var cap: int = COMETS[index]["cap"]
		print("gen_comets: comet %d (%s, cap %s, seed %d)" % [index, COMETS[index]["look"], "AB"[cap], COMETS[index]["seed"]])
	if sheet.save_png(path) != OK:
		push_error("gen_comets: could not write %s" % SHEET)
		quit(1)
		return
	print("gen_comets: wrote %s" % SHEET)
	quit(0)


## The game's random numbers for a comet: SeededRng from `seed_value`, mixed and run in.
static func _rng(seed_value: int) -> SeededRng:
	var rng := SeededRng.new((seed_value * 2654435761) & 0xFFFFFFFF)
	for k: int in 4:
		rng.next_u32()
	return rng


static func _unit(rng: SeededRng) -> float:
	return rng.next_u32() / 4294967296.0


## A near-normal draw of deviation `sigma`.
static func _normal(rng: SeededRng, sigma: float) -> float:
	return (_unit(rng) + _unit(rng) + _unit(rng) + _unit(rng) - 2.0) * 1.7320508 * sigma


static func _rgb(code: String) -> Vector3:
	return Vector3(code.substr(0, 2).hex_to_int(), code.substr(2, 2).hex_to_int(), code.substr(4, 2).hex_to_int()) / 255.0


static func _soft(from: float, to: float, t: float) -> float:
	var c := clampf((t - from) / (to - from), 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


## `v` (0 to 1) held in `steps` flat comic steps.
static func _bands(v: float, steps: int) -> float:
	return floorf(clampf(v, 0.0, 0.9999) * steps) / (steps - 1)


func _over(colour: Vector3, cover: float) -> void:
	var a := clampf(cover, 0.0, 1.0)
	_r = colour.x * a + _r * (1.0 - a)
	_g = colour.y * a + _g * (1.0 - a)
	_b = colour.z * a + _b * (1.0 - a)
	_a = a + _a * (1.0 - a)


## The three clouds at (x, y) of the cell, laid over one another into the sample; the bright cloud's
## strength there kept in _glow.
func _clouds(x: float, y: float) -> void:
	_r = 0.0
	_g = 0.0
	_b = 0.0
	_a = 0.0
	# Along the tail, s runs 0 at the head's middle to 1 at the tail's end; v is the distance across
	# it from a centre line that bends gently.
	var s := (HEAD.x - x) / _length
	var behind := maxf(s, 0.0)
	var v := y - (HEAD.y + _bend * _length * behind * behind)
	var front := OUTER_FRONT * RADIUS / _length
	if s > -front:
		var ahead := maxf(-s, 0.0) / front
		var nose := sqrt(clampf(1.0 - ahead * ahead, 0.0, 1.0))
		var half := RADIUS * OUTER_HALF * nose + pow(behind, 0.9) * RADIUS * OUTER_WIDEN
		var u := v / maxf(half, 0.001)
		var across := pow(clampf(1.0 - u * u, 0.0, 1.0), 0.9)
		var along := 1.0 if s < 0.0 else pow(clampf(1.0 - s, 0.0, 1.0), OUTER_FALL)
		var near := clampf(1.0 - s * 2.2, 0.0, 1.0)
		_over(_deep + (_light - _deep) * (near * near * 0.35), OUTER_STRENGTH * across * along)
	var gx := (x - HEAD.x) / (RADIUS * (GLOW_BEHIND if x < HEAD.x else GLOW_AHEAD))
	var gy := (y - HEAD.y) / (RADIUS * GLOW_ACROSS)
	_glow = exp(-(gx * gx + gy * gy) * 1.9)
	_over(_light + (Vector3.ONE - _light) * clampf(_glow * 1.6, 0.0, 1.0), clampf(_glow * 1.5, 0.0, 1.0) * 0.95)
	if s > 0.0:
		var s1 := s / _inner
		var half1 := RADIUS * INNER_HALF * pow(clampf(1.0 - s1, 0.0, 1.0), INNER_TAPER)
		var u1 := absf(v) / maxf(half1, 0.001)
		var cover := (1.0 - _soft(INNER_SOLID, 1.0, u1)) * (1.0 - _soft(INNER_FULL, 1.0, s1))
		_over(Vector3.ONE + (_light - Vector3.ONE) * pow(clampf(s1 * 1.25, 0.0, 1.0), 1.3), cover)


## The rock's cuts for `seed_value`: [facings (x, y, z each), distances], in head radii, turned to the
## camera.
static func _rock(seed_value: int) -> Array:
	var rng := _rng(seed_value)
	var facings := PackedFloat64Array()
	var away := PackedFloat64Array()
	var raw: Array[Vector3] = []
	for i: int in ROCK_CUTS:
		var phi := acos(1.0 - 2.0 * (i + 0.5) / ROCK_CUTS)
		var theta := PI * (1.0 + sqrt(5.0)) * (i + 0.5)
		var n := Vector3(cos(theta) * sin(phi), sin(theta) * sin(phi), cos(phi))
		n += Vector3(_normal(rng, ROCK_JITTER), _normal(rng, ROCK_JITTER), _normal(rng, ROCK_JITTER))
		raw.append(n)
	var ax := deg_to_rad(ROCK_TURN.x)
	var ay := deg_to_rad(ROCK_TURN.y)
	for i: int in ROCK_CUTS:
		var n := raw[i]
		var x := n.x
		var y := n.y
		var z := n.z
		var size := sqrt(x * x + y * y + z * z)
		x /= size
		y /= size
		z /= size
		var d := 1.0 - ROCK_ROUGH * pow(_unit(rng), 1.3) * 1.5
		# Squashed: a little wider than tall and deep.
		x /= ROCK_SQUASH.x
		y /= ROCK_SQUASH.y
		z /= ROCK_SQUASH.z
		size = sqrt(x * x + y * y + z * z)
		x /= size
		y /= size
		z /= size
		d /= size
		# Turned about y, then about x.
		var tx := cos(ay) * x + sin(ay) * z
		var tz := -sin(ay) * x + cos(ay) * z
		var ty := cos(ax) * y - sin(ax) * tz
		tz = sin(ax) * y + cos(ax) * tz
		facings.append(tx)
		facings.append(ty)
		facings.append(tz)
		away.append(d)
	return [facings, away]


## One piece of ice's own cuts, after the rock's moved out: a ring of `cuts` slanted cuts round `axis`,
## `reach` out, then `chips` chips. [facings, distances, cuts].
static func _ice_piece(axis: Vector3, reach: float, cuts: int, chips: int, thick: float, rng: SeededRng) -> Array:
	var facings := PackedFloat64Array()
	var away := PackedFloat64Array()
	var s1 := axis.cross(ASIDE).normalized()
	var s2 := axis.cross(s1)
	for k: int in cuts:
		var a := TAU * k / cuts + _unit(rng) * 0.5
		var tilt := (axis + (s1 * cos(a) + s2 * sin(a)) * (0.3 + 0.5 * _unit(rng))).normalized()
		facings.append(-tilt.x)
		facings.append(-tilt.y)
		facings.append(-tilt.z)
		away.append(-(reach + 0.14 * _unit(rng) - 0.05))
	for k: int in chips:
		var c := (axis + Vector3(_normal(rng, 0.5), _normal(rng, 0.5), _normal(rng, 0.5))).normalized()
		facings.append(c.x)
		facings.append(c.y)
		facings.append(c.z)
		away.append(1.0 + thick - 0.03 - 0.12 * _unit(rng))
	return [facings, away, cuts]


## The picture of COMETS[`index`], CELL pixels, straight alpha.
func _comet(index: int) -> Image:
	var look: Dictionary = LOOKS[COMETS[index]["look"]]
	var cap: int = COMETS[index]["cap"]
	var seed_value: int = COMETS[index]["seed"]
	_light = _rgb(look["light"])
	_deep = _rgb(look["deep"])
	_length = look["length"]
	_bend = look["bend"]
	_inner = look["inner"]
	var rock_hi := _rgb(look["rock"][0])
	var rock_mid := _rgb(look["rock"][1])
	var rock_lo := _rgb(look["rock"][2])
	var ice_mid := _rgb(look["ice"][0])
	var ice_lo := _rgb(look["ice"][1])
	var ink := _rgb(look["ink"])
	var key := KEY.normalized()
	var back := BACK.normalized()
	var glint := GLINT.normalized()
	# The rock, and the ice's pieces: the cap, then its tongues.
	var rock := _rock(seed_value)
	var rock_n: PackedFloat64Array = rock[0]
	var rock_d: PackedFloat64Array = rock[1]
	var thick := ICE_THICK[cap]
	var rng := _rng(seed_value + 7)
	var axis := CAP_AXIS.normalized()
	var side := axis.cross(ASIDE).normalized()
	var other := axis.cross(side)
	var pieces: Array[Array] = [_ice_piece(axis, ICE_REACH[cap], ICE_CUTS[cap], ICE_CHIPS[cap], thick, rng)]
	for k: int in ICE_TONGUES[cap]:
		var a := TAU * (k + 0.3 * _unit(rng)) / ICE_TONGUES[cap] + 0.9
		var lean := (axis + (side * cos(a) + other * sin(a)) * (0.75 + 0.25 * _unit(rng))).normalized()
		var reach := 0.72 + 0.08 * _unit(rng)
		pieces.append(_ice_piece(lean, reach, 5, 5, thick, rng))
	# How far each facet's light is shifted: the rock's, then each piece's in turn (the rock's cuts
	# moved out first, then its own).
	var vary_rng := _rng(seed_value + 3)
	var rock_vary := PackedFloat64Array()
	for i: int in ROCK_CUTS:
		rock_vary.append(_normal(vary_rng, 0.07))
	var ice_vary: Array[PackedFloat64Array] = []
	for piece: Array in pieces:
		var shifts := PackedFloat64Array()
		for i: int in ROCK_CUTS + (piece[1] as PackedFloat64Array).size():
			shifts.append(_normal(vary_rng, 0.16))
		ice_vary.append(shifts)

	# The head's box, FINE_SAMPLES samples a pixel: each sample's colour, whether the head is there
	# and whether it is ice.
	var fine := FINE_SAMPLES
	var x0 := int(ceil(HEAD.x - RADIUS * FINE - 0.5))
	var x1 := int(floor(HEAD.x + RADIUS * FINE - 0.5))
	var y0 := int(ceil(HEAD.y - RADIUS * FINE - 0.5))
	var y1 := int(floor(HEAD.y + RADIUS * FINE - 0.5))
	if absf(x0 + 0.5 - HEAD.x) >= RADIUS * FINE:
		x0 += 1
	if absf(x1 + 0.5 - HEAD.x) >= RADIUS * FINE:
		x1 -= 1
	if absf(y0 + 0.5 - HEAD.y) >= RADIUS * FINE:
		y0 += 1
	if absf(y1 + 0.5 - HEAD.y) >= RADIUS * FINE:
		y1 -= 1
	var fw := (x1 - x0 + 1) * fine
	var fh := (y1 - y0 + 1) * fine
	var solid := PackedByteArray()
	var icy := PackedByteArray()
	var tone := PackedVector3Array()
	solid.resize(fw * fh)
	icy.resize(fw * fh)
	tone.resize(fw * fh)
	for fy: int in fh:
		var y := y0 + (fy + 0.5) / fine
		if absf(y - HEAD.y) >= RADIUS * 1.5:
			continue
		var oy := -(y - HEAD.y) / RADIUS
		for fx: int in fw:
			var x := x0 + (fx + 0.5) / fine
			if absf(x - HEAD.x) >= RADIUS * 1.5:
				continue
			var ox := (x - HEAD.x) / RADIUS
			# The ray runs down -z from z = 5. The rock, and the rock moved out by the ice's thickness
			# (the shell), entered and left together: a cut facing the ray is entered, one facing
			# away is left.
			var rock_in := -INF
			var rock_out := INF
			var rock_side := 0
			var shell_in := -INF
			var shell_out := INF
			var shell_side := 0
			var rock_miss := false
			var shell_miss := false
			for i: int in ROCK_CUTS:
				var nz := rock_n[i * 3 + 2]
				var reach := ox * rock_n[i * 3] + oy * rock_n[i * 3 + 1] + 5.0 * nz
				var nd := -nz
				if absf(nd) < 1e-9:
					rock_miss = rock_miss or reach > rock_d[i]
					shell_miss = shell_miss or reach > rock_d[i] + thick
					continue
				var t := (rock_d[i] - reach) / nd
				var t_shell := (rock_d[i] + thick - reach) / nd
				if nd < 0.0:
					if t > rock_in:
						rock_in = t
						rock_side = i
					if t_shell > shell_in:
						shell_in = t_shell
						shell_side = i
				else:
					rock_out = minf(rock_out, t)
					shell_out = minf(shell_out, t_shell)
			var hit_rock := rock_in < rock_out and not rock_miss
			# The nearest piece of ice the ray enters.
			var ice_at := INF
			var hit_ice := false
			var ice_normal := Vector3.ZERO
			var under := false
			var ice_shift := 0.0
			if not shell_miss:
				for p: int in pieces.size():
					var own_n: PackedFloat64Array = pieces[p][0]
					var own_d: PackedFloat64Array = pieces[p][1]
					var t_in := shell_in
					var t_out := shell_out
					var entered := shell_side
					var miss := false
					for i: int in own_d.size():
						var nz := own_n[i * 3 + 2]
						var reach := ox * own_n[i * 3] + oy * own_n[i * 3 + 1] + 5.0 * nz
						var nd := -nz
						if absf(nd) < 1e-9:
							miss = miss or reach > own_d[i]
							continue
						var t := (own_d[i] - reach) / nd
						if nd < 0.0:
							if t > t_in:
								t_in = t
								entered = ROCK_CUTS + i
						else:
							t_out = minf(t_out, t)
					if miss or not t_in < t_out:
						continue
					hit_ice = true
					if t_in < ice_at:
						ice_at = t_in
						if entered < ROCK_CUTS:
							ice_normal = Vector3(rock_n[entered * 3], rock_n[entered * 3 + 1], rock_n[entered * 3 + 2])
						else:
							var j := (entered - ROCK_CUTS) * 3
							ice_normal = Vector3(own_n[j], own_n[j + 1], own_n[j + 2])
						var cuts: int = pieces[p][2]
						under = entered >= ROCK_CUTS and entered < ROCK_CUTS + cuts
						ice_shift = ice_vary[p][entered]
			if not hit_rock and not hit_ice:
				continue
			var at := fy * fw + fx
			solid[at] = 1
			var is_ice := hit_ice and (not hit_rock or ice_at < rock_in - 1e-4)
			if is_ice:
				icy[at] = 1
				var shine := clampf(0.5 + 0.5 * ice_normal.dot(glint) + ice_shift, 0.0, 1.0)
				var step := _bands(shine * 1.02, 5)
				var colour := ice_lo + (ice_mid - ice_lo) * clampf(step * 2.0, 0.0, 1.0) + (Vector3.ONE - ice_mid) * clampf(step * 2.0 - 1.0, 0.0, 1.0)
				tone[at] = ice_lo * 0.9 if under else colour
			else:
				var normal := Vector3(rock_n[rock_side * 3], rock_n[rock_side * 3 + 1], rock_n[rock_side * 3 + 2])
				var lit := clampf(normal.dot(key) + rock_vary[rock_side], 0.0, 1.0)
				var rim := clampf(normal.dot(back), 0.0, 1.0)
				var step := _bands(lit * 1.15, 4)
				var colour := rock_lo + (rock_mid - rock_lo) * clampf(step * 2.0, 0.0, 1.0) + (rock_hi - rock_mid) * clampf(step * 2.0 - 1.0, 0.0, 1.0)
				# The bright cloud lights its back.
				tone[at] = colour + (_light - colour) * (_bands(rim, 3) * 0.5)
	# The thin ink line: round the head (what two rounds of wearing its outline back take off), and
	# on the ice where it meets bare rock.
	var worn := solid.duplicate()
	for wear: int in maxi(1, int(fine * 0.55)):
		var next := worn.duplicate()
		for fy: int in fh:
			for fx: int in fw:
				var at := fy * fw + fx
				if worn[at] == 0:
					continue
				if fx == 0 or fy == 0 or fx == fw - 1 or fy == fh - 1 or worn[at - 1] == 0 or worn[at + 1] == 0 or worn[at - fw] == 0 or worn[at + fw] == 0:
					next[at] = 0
		worn = next
	for fy: int in fh:
		for fx: int in fw:
			var at := fy * fw + fx
			if solid[at] == 0:
				continue
			if worn[at] == 0:
				tone[at] = ink
			if icy[at] == 1:
				var bare := false
				for near: int in [at - 1, at + 1, at - fw, at + fw]:
					if near >= 0 and near < fw * fh and solid[near] == 1 and icy[near] == 0:
						bare = true
				if bare:
					tone[at] = tone[at] * 0.35 + ink * 0.65

	# The picture: the clouds once a pixel; in the head's box every sample, with the head laid over
	# the clouds and the bright cloud once more over the head.
	var bytes := PackedByteArray()
	bytes.resize(CELL.x * CELL.y * 4)
	for py: int in CELL.y:
		for px: int in CELL.x:
			var r := 0.0
			var g := 0.0
			var b := 0.0
			var a := 0.0
			if px >= x0 and px <= x1 and py >= y0 and py <= y1:
				for sy: int in fine:
					for sx: int in fine:
						var fx := (px - x0) * fine + sx
						var fy := (py - y0) * fine + sy
						_clouds(x0 + (fx + 0.5) / fine, y0 + (fy + 0.5) / fine)
						var at := fy * fw + fx
						if solid[at] == 1:
							_over(tone[at], 1.0)
							_over(_light + (Vector3.ONE - _light) * clampf(_glow * 1.6, 0.0, 1.0), clampf(_glow * 1.5, 0.0, 1.0) * 0.95 * VEIL)
						r += _r
						g += _g
						b += _b
						a += _a
				var samples := float(fine * fine)
				r /= samples
				g /= samples
				b /= samples
				a /= samples
			else:
				_clouds(px + 0.5, py + 0.5)
				r = _r
				g = _g
				b = _b
				a = _a
			var at := (py * CELL.x + px) * 4
			if a > 1e-4:
				bytes[at] = int(clampf(r / a, 0.0, 1.0) * 255.0 + 0.5)
				bytes[at + 1] = int(clampf(g / a, 0.0, 1.0) * 255.0 + 0.5)
				bytes[at + 2] = int(clampf(b / a, 0.0, 1.0) * 255.0 + 0.5)
			else:
				# A clear texel takes the outer cloud's colour, so filtering and mipmaps blend the
				# picture's edge only with its own colour.
				bytes[at] = int(_deep.x * 255.0 + 0.5)
				bytes[at + 1] = int(_deep.y * 255.0 + 0.5)
				bytes[at + 2] = int(_deep.z * 255.0 + 0.5)
			bytes[at + 3] = int(clampf(a, 0.0, 1.0) * 255.0 + 0.5)
	return Image.create_from_data(CELL.x, CELL.y, false, Image.FORMAT_RGBA8, bytes)
