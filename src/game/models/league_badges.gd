extends RefCounted
## The league's tier badges as models, rank chevrons: insignia cast in thick beveled metal that gain rank
## with each tier. Six of the HUD's emblems, "league_1" to "league_6" (docs/reference/art-style.md,
## **Emblems**), built through emblems.gd, in a file of their own for the casting they share and no other
## emblem uses; photographed into the emblems' sheet, never drawn in the world. Each has two
## builds: the large one, and `small`, for 32 px and under, with fewer and fatter chevrons, flat surfaces
## in lighter tones and no fine parts, so the silhouette carries the tier.
##
## drifter: one fat copper chevron; prospector: two stacked chevrons in steel silver-blue; raider: three
## barbed gold chevrons; marshal: cyan energy chevrons set
## in gold under a chunky star; warlord: crimson chevrons and star between two swept blades; sovereign: the
## violet insignia under a crown, with wings and a white-hot star at its heart.
##
## Every part is a slab with a beveled face (_cast), laid out in the badge's own plane: x to the right,
## y up, z out of its face, turned a little off the camera (_frame), so the slabs' tops and right-hand
## sides show and the metal reads as thick. The chevrons of a stack are one bar repeated edge to edge in one
## plane (_stack), as rank insignia are, none in front of another.

## The badges, lowest tier first (data/online.json, league.tiers).
## Badge n is the emblem "league_<n>" (HudIcon.league_badge).
const NAMES: Array[String] = ["drifter", "prospector", "raider", "marshal", "warlord", "sovereign"]

## How far the badge's face turns to the camera's left and down off its view, as shares of a unit: toward
## the key light, its tops (the brightest edge) and its right-hand sides (the darkest) to the camera.
const TURN_LEFT := 0.3
const TURN_DOWN := 0.24
## How far a part standing a unit out of the badge drifts on the picture for that turn, to the right and
## up, taken back by _cast so parts stacked on a middle line stay on it.
const DRIFT := Vector2(0.308, 0.23)


## A badge while it is cast, knowing where each of its parts starts: a slab (_cast) with whatever is laid on
## it before the next. The bake draws the badge's ink from it: one even line where one part passes in front of
## another and along the seams of a stack of chevrons, and none inside a part (bake_emblems.gd).
class Casting extends LowPolyMesh:
	## Each part's first vertex, and how far it stands out of the badge: of two parts, the greater is in front.
	var starts := PackedInt32Array()
	var depths := PackedFloat32Array()
	## The numbers, from 1, of the parts that are bars of the badge's stack (_stack), which meet in one plane.
	var stacked := PackedInt32Array()

	## Which part vertex `vertex` belongs to, from 1.
	func part_of(vertex: int) -> int:
		return starts.bsearch(vertex, false)


## A cast metal: its face and the tones of its relief, picked by the way each side turns (tone()). All
## unlit: the badge always hangs at one angle, so its shading is drawn in its tones, each bevel one crisp
## color, where the light's warm bands gray the blues and muddy the golds. On the flat layer: the chrome
## layer's brushed lines and seams read as planks across a face this wide.
class Metal:
	var face: Surf
	## A sheen bar across the face (_sheen).
	var sheen: Surf
	## The bevels, from the brightest (turned up and left) to the darkest (turned down and right).
	var bevels: Array[Surf] = []
	## The thick sides: those turned up, and the rest.
	var side_up: Surf
	var side: Surf

	func _init(face_tint: Color, sheen_tint: Color, bevel_tints: Array[Color], side_up_tint: Color, side_tint: Color) -> void:
		face = unlit(face_tint)
		sheen = unlit(sheen_tint)
		for tint: Color in bevel_tints:
			bevels.append(unlit(tint))
		side_up = unlit(side_up_tint)
		side = unlit(side_tint)

	## The bevel's surface for a side turned toward `out`.
	func tone(out: Vector2) -> Surf:
		var up := out.dot(Vector2(-0.45, 0.89))
		return bevels[0 if up > 0.6 else (1 if up > 0.0 else (2 if up > -0.75 else 3))]

	## Out of the models' ink outline, a shell whose width on the picture varies with the way each side turns:
	## a badge's ink is drawn by the bake (Casting).
	static func unlit(tint: Color) -> Surf:
		return Surf.make(MaterialKit.Layer.FLAT, tint, 1.0, Surf.UNLIT, false, false)


static var COPPER := Metal.new(Color("ff8f45"), Color("ffb67c"),
	[Color("fff0d6"), Color("ffd0a0"), Color("d8602c"), Color("b8482a")], Color("c9562e"), Color("8f3526"))
static var STEEL := Metal.new(Color("78b8ff"), Color("bfe2ff"),
	[Color("ffffff"), Color("dcefff"), Color("5a94f0"), Color("4478dc")], Color("4f86e4"), Color("2f55b4"))
static var GOLD := Metal.new(Color("ffc42b"), Color("ffe07a"),
	[Color("fffbe0"), Color("ffeb9a"), Color("f79a1c"), Color("e27d18")], Color("ec8f1c"), Color("b5571a"))
## The top tiers' enamels, set in gold: a colored face inside a gold rim.
static var CYAN := Metal.new(Color("22d3ff"), Color("9cf3ff"), GOLD_BEVELS, Color("ec8f1c"), Color("b5571a"))
static var CRIMSON := Metal.new(Color("ff3d62"), Color("ff7d92"), GOLD_BEVELS, Color("ec8f1c"), Color("b5571a"))
static var VIOLET := Metal.new(Color("a94fff"), Color("cc8dff"), GOLD_BEVELS, Color("ec8f1c"), Color("b5571a"))
## The sovereign's plate, deep and with no rim, so it stays the ground its star shines on; and the small
## build's chevron, deep in a darker gold rim, so it does not run into the star over it.
static var PLATE := Metal.new(Color("4a18b4"), Color("4a18b4"),
	[Color("4a18b4"), Color("4a18b4"), Color("4a18b4"), Color("4a18b4")], Color("4a18b4"), Color("4a18b4"))
static var DEEP := Metal.new(Color("6a22d8"), Color("6a22d8"),
	[Color("ffc63a"), Color("ffb42a"), Color("ee8c1a"), Color("d8741a")], Color("c9701a"), Color("8f4418"))
const GOLD_BEVELS: Array[Color] = [Color("fffbe0"), Color("ffe27a"), Color("ffb42a"), Color("ee8c1a")]

## The cut stars' facets, from the brightest to the deepest, unlit.
static var CYAN_FACETS: Array[Surf] = [Metal.unlit(Color("f0feff")), Metal.unlit(Color("8ff0ff")), Metal.unlit(Color("2fcbff")),
	Metal.unlit(Color("1a96f0"))]
static var GOLD_FACETS: Array[Surf] = [Metal.unlit(Color("fffbe0")), Metal.unlit(Color("ffe680")), Metal.unlit(Color("ffc52e")),
	Metal.unlit(Color("f79a1c"))]
static var HOT_FACETS: Array[Surf] = [Metal.unlit(Color("ffffff")), Metal.unlit(Color("ffffff")), Metal.unlit(Color("ffeeff")),
	Metal.unlit(Color("f6ccff"))]
## The jewels on the sovereign's crown.
static var JEWEL := Metal.new(Color("e06bff"), Color("ffffff"),
	[Color("ffffff"), Color("f3c0ff"), Color("b13cf0"), Color("8f2bd6")], Color("9a30de"), Color("6a1fb0"))


## Builds badge `name` into `p`, the small build when `small`.
static func build(p: Parts, name: String, small: bool) -> void:
	p.upright = false
	var m := Casting.new()
	m.zoom = p.body.zoom
	m.upright = false
	p.body = m
	match name:
		"drifter":
			_drifter(m, small)
		"prospector":
			_prospector(m, small)
		"raider":
			_raider(m, small)
		"marshal":
			_marshal(m, small)
		"warlord":
			_warlord(m, small)
		"sovereign":
			_sovereign(m, small)


## One fat chevron with a rivet in each arm; small, the chevron alone.
static func _drifter(m: Casting, small: bool) -> void:
	_cast(m, _chevron(0.6, 0.42, 0.44, 0.05), Vector2.ZERO, 0.0, 0.34, 0.08, COPPER, small)
	if small:
		return
	for side: float in [-1.0, 1.0]:
		_rivet(m, Vector2(0.4 * side, -0.06), 0.34, 0.085)


## Two chevrons.
static func _prospector(m: Casting, small: bool) -> void:
	_stack(m, 2, Vector2(0, 0.41), 0.0, 0.56, 0.36, 0.38, 0.05, 0.28, 0.065, STEEL, small)


## Three chevrons with long barbs, steeper than the tiers below.
static func _raider(m: Casting, small: bool) -> void:
	_stack(m, 3, Vector2(0, 0.66), 0.0, 0.61, 0.5, 0.34, 0.2, 0.26, 0.055, GOLD, small)


## Chevrons of cyan energy set in gold under a chunky cut star; small, one chevron.
static func _marshal(m: Casting, small: bool) -> void:
	if small:
		_cast(m, _chevron(0.6, 0.36, 0.42, 0.06), Vector2(0, -0.12), 0.0, 0.28, 0.07, CYAN, true)
		_star(m, Vector2(0, 0.52), 0.32, 0.54, 0.26, CYAN_FACETS, true)
		return
	_stack(m, 2, Vector2(0, 0.1), 0.0, 0.56, 0.34, 0.33, 0.06, 0.26, 0.055, CYAN, false)
	_star(m, Vector2(0, 0.64), 0.56, 0.52, 0.26, CYAN_FACETS, false)


## Crimson chevrons and a gold star between two swept blades rising past it, each side a tall blade and,
## in the large build, a gold one under it.
static func _warlord(m: Casting, small: bool) -> void:
	# In the large build the blades' upper edge runs in right under the star's side points, so no sliver of
	# paper is left between them.
	var notch := Vector2(0.72, 0.62) if small else Vector2(0.7, 0.74)
	var root := Vector2(0.24, 0.34) if small else Vector2(0.24, 0.6)
	for side: float in [-1.0, 1.0]:
		_cast(m, _mirrored(PackedVector2Array([Vector2(0.24, -0.36), Vector2(0.82, -0.2), Vector2(1.14, 0.28),
			Vector2(1.08, 1.24), notch, root]), side), Vector2.ZERO, -0.38, 0.22,
			0.075 if small else 0.06, CRIMSON, small)
		if not small:
			_cast(m, _mirrored(PackedVector2Array([Vector2(0.24, -0.44), Vector2(0.78, -0.46), Vector2(1.18, -0.12),
				Vector2(1.36, 0.58), Vector2(0.92, 0.1), Vector2(0.24, -0.1)]), side), Vector2.ZERO, -0.08, 0.2, 0.05,
				GOLD, false)
	if small:
		_cast(m, _chevron(0.62, 0.38, 0.46, 0.06), Vector2(0, -0.24), 0.12, 0.28, 0.075, CRIMSON, true)
		_star(m, Vector2(0, 0.44), 0.44, 0.52, 0.26, GOLD_FACETS, true)
		return
	_stack(m, 2, Vector2(0, -0.03), 0.16, 0.62, 0.38, 0.4, 0.06, 0.26, 0.06, CRIMSON, false)
	_star(m, Vector2(0, 0.62), 0.46, 0.54, 0.26, GOLD_FACETS, false)


## The full insignia: violet wings of three feathers set in gold, two chevrons across its foot, a gold crown
## on top, and over them all a big white-hot star, its centerpiece; a deep violet plate behind the star only
## closes the gaps between them. Each part has a depth of its own, behind or in front of its neighbors by more
## than its thickness, so where one passes over another neither cuts it. Small: each wing one piece, one deep
## chevron, and a smaller star clear of both it and the crown on the dark plate, so they read apart.
static func _sovereign(m: Casting, small: bool) -> void:
	for side: float in [-1.0, 1.0]:
		if small:
			_cast(m, _mirrored(PackedVector2Array([Vector2(0.2, -0.4), Vector2(0.95, -0.42), Vector2(1.12, -0.02),
				Vector2(1.0, 0.02), Vector2(1.3, 0.72), Vector2(0.2, 0.42)]), side), Vector2.ZERO, -0.4, 0.2, 0.075, VIOLET, true)
			continue
		for k: int in FEATHERS.size():
			var feather: Array = FEATHERS[k]
			_cast(m, _mirrored(_feather(feather[0], float(feather[1]), float(feather[2]), 0.38), side),
				Vector2.ZERO, -0.9 + 0.24 * k, 0.18, 0.05, VIOLET, false)
	if small:
		_cast(m, PackedVector2Array([Vector2(-0.42, -0.6), Vector2(0.42, -0.6), Vector2(0.42, 0.7), Vector2(-0.42, 0.7)]),
			Vector2.ZERO, -0.12, 0.2, 0.04, PLATE, true)
		_crown(m, Vector2(0, 0.62), 0.16, true)
		_cast(m, _chevron(0.66, 0.38, 0.4, 0.06), Vector2(0, -0.7), 0.16, 0.24, 0.08, DEEP, true)
		_star(m, Vector2(0, 0.12), 0.16, 0.42, 0.2, HOT_FACETS, true)
		return
	_cast(m, PackedVector2Array([Vector2(0, -0.7), Vector2(0.48, -0.4), Vector2(0.44, 0.62), Vector2(-0.44, 0.62),
		Vector2(-0.48, -0.4)]), Vector2.ZERO, -0.1, 0.24, 0.05, PLATE, true)
	_crown(m, Vector2(0, 0.64), 0.24, false)
	_stack(m, 2, Vector2(0, -0.4), 0.24, 0.62, 0.36, 0.38, 0.06, 0.22, 0.055, VIOLET, false)
	_star(m, Vector2(0, 0.24), 0.76, 0.56, 0.2, HOT_FACETS, false)


## The sovereign's feathers, the highest and farthest back first: [root, degrees above the horizontal,
## length].
const FEATHERS := [[Vector2(0.3, 0.2), 38.0, 1.12], [Vector2(0.3, -0.04), 16.0, 1.06], [Vector2(0.28, -0.26), -6.0, 0.9]]


## A crown of three points standing on `at`: a gold band and its points, a jewel on each point.
static func _crown(m: Casting, at: Vector2, z: float, small: bool) -> void:
	_cast(m, PackedVector2Array([Vector2(-0.44, 0.0), Vector2(0.44, 0.0), Vector2(0.6, 0.56), Vector2(0.26, 0.34),
		Vector2(0, 0.74), Vector2(-0.26, 0.34), Vector2(-0.6, 0.56)]), at, z, 0.28, 0.06, GOLD, small)
	if small:
		return
	for tip: Vector2 in [Vector2(-0.58, 0.56), Vector2(0, 0.74), Vector2(0.58, 0.56)]:
		_cast(m, _hexagon(0.13), at + tip, z + 0.06, 0.24, 0.05, JEWEL, true)


## A star standing out of the badge: a gold setting `radius` to its points, and in it a star cut to a peak
## in its middle, its facets in `facets` by the way each turns.
static func _star(m: Casting, at: Vector2, z: float, radius: float, depth: float, facets: Array[Surf],
		small: bool) -> void:
	_cast(m, _star_outline(radius), at, z, depth, 0.05, GOLD, small)
	at += DRIFT * z
	var front := z + depth + 0.01
	var points := _star_outline(radius * 0.76)
	var peak := _at(at, front + radius * 0.3)
	for i: int in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var up := (b - a).orthogonal().normalized().dot(Vector2(-0.45, 0.89))
		if Vector2(b - a).orthogonal().dot(a) < 0.0:
			up = -up
		_face(m, PackedVector3Array([_at(at + a, front), _at(at + b, front), peak]), _frame().z,
			facets[0 if up > 0.6 else (1 if up > 0.0 else (2 if up > -0.6 else 3))])


## A rivet standing out of a face at `z`: a low cone cut flat, which stays where its face is (no DRIFT taken
## back).
static func _rivet(m: Casting, at: Vector2, z: float, radius: float) -> void:
	_cast(m, _hexagon(radius), at - DRIFT * z, z + 0.02, 0.05, radius * 0.4, COPPER, true)


static func _hexagon(radius: float) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for k: int in 6:
		outline.append(Vector2.from_angle(TAU * (k + 0.5) / 6.0) * radius)
	return outline


## A five-pointed star's outline, `radius` to its points and `waist` of that to its notches, one point up,
## counterclockwise.
static func _star_outline(radius: float, waist: float = 0.54) -> PackedVector2Array:
	var points := PackedVector2Array()
	for k: int in 10:
		var angle := PI * 0.5 + TAU * k / 10.0
		points.append(Vector2(cos(angle), sin(angle)) * radius * (1.0 if k % 2 == 0 else waist))
	return points


## A chevron pointing up round its middle: `half` its half width, `rise` how far its ends hang below its
## apex, `thick` its arms' height, `cut` how far the underside's ends stand in from the outer ones (a barb).
static func _chevron(half: float, rise: float, thick: float, cut: float) -> PackedVector2Array:
	var top := (rise + thick) * 0.5
	var slope := rise / half
	var low := top - thick - slope * (half - cut)
	return PackedVector2Array([Vector2(0, top), Vector2(-half, top - rise), Vector2(-half + cut, low),
		Vector2(0, top - thick), Vector2(half - cut, low), Vector2(half, top - rise)])


## `count` chevrons (_chevron's `half`, `rise`, `thick` and `cut`) in one plane, the top one at `at`: the same
## bar, each a bar's height under the one above, so they meet edge to edge, no side shows between two and none
## covers another. The bake draws the ink line along each seam.
static func _stack(m: Casting, count: int, at: Vector2, z: float, half: float, rise: float, thick: float, cut: float,
		depth: float, bevel: float, metal: Metal, plain: bool) -> void:
	for k: int in count:
		_cast(m, _chevron(half, rise, thick, cut), at + Vector2(0, -thick * k), z, depth, bevel, metal, plain)
		m.stacked.append(m.starts.size())


## A feather from `root`, `length` long toward `degrees` above the horizontal, `wide` at its shoulder.
static func _feather(root: Vector2, degrees: float, length: float, wide: float) -> PackedVector2Array:
	var along := Vector2.from_angle(deg_to_rad(degrees))
	var up := along.orthogonal() * -1.0
	return PackedVector2Array([root - up * wide * 0.5, root + along * length * 0.7 - up * wide * 0.42,
		root + along * length + up * wide * 0.5, root + along * length * 0.55 + up * wide * 0.5, root + up * wide * 0.5])


## `outline` as it is for the right side (1), mirrored for the left (-1).
static func _mirrored(outline: PackedVector2Array, side: float) -> PackedVector2Array:
	if side > 0.0:
		return outline
	var out := PackedVector2Array()
	for i: int in range(outline.size() - 1, -1, -1):
		out.append(Vector2(-outline[i].x, outline[i].y))
	return out


## A flat panel at `z` in the badge's plane.
static func _panel(m: Casting, outline: PackedVector2Array, at: Vector2, z: float, surf: Surf) -> void:
	var triangles := Geometry2D.triangulate_polygon(outline)
	for t: int in range(0, triangles.size(), 3):
		_face(m, PackedVector3Array([_at(at + outline[triangles[t]], z), _at(at + outline[triangles[t + 1]], z),
			_at(at + outline[triangles[t + 2]], z)]), _frame().z, surf)


## A slab cast in `metal`: `outline` (any simple polygon) at `at`, its back at `z`, `depth` thick, a bevel
## `bevel` wide round its face, bright where it turns up and dark where it turns down; with sheen bars
## across its face, unless `plain`. It starts a part of the badge
## (Casting). It has no back: no camera sees one.
static func _cast(m: Casting, outline: PackedVector2Array, at: Vector2, z: float, depth: float, bevel: float,
		metal: Metal, plain: bool) -> void:
	m.starts.append(m.vertex_count())
	m.depths.append(z)
	at += DRIFT * z
	var rim := _wound(outline)
	var face := _inset(rim, bevel)
	var shoulder := z + depth - bevel * 0.8
	var frame := _frame()
	_panel(m, face, at, z + depth, metal.face)
	if not plain:
		_sheen(m, face, at, z + depth + 0.006, metal.sheen)
	for i: int in rim.size():
		var j := (i + 1) % rim.size()
		var edge := (rim[j] - rim[i]).normalized()
		var out := Vector2(edge.y, -edge.x)
		var outward := frame.x * out.x + frame.y * out.y
		_face(m, PackedVector3Array([_at(at + rim[i], shoulder), _at(at + rim[j], shoulder), _at(at + face[j], z + depth),
			_at(at + face[i], z + depth)]), outward + frame.z, metal.tone(out))
		_face(m, PackedVector3Array([_at(at + rim[i], z), _at(at + rim[j], z), _at(at + rim[j], shoulder),
			_at(at + rim[i], shoulder)]), outward, metal.side_up if out.y > 0.1 else metal.side)


## The sheen bars: [where the bar crosses the badge's middle, its width], along SHEEN_ALONG.
const SHEEN_BARS := [[-0.3, 0.15], [-0.12, 0.05], [0.42, 0.1]]
const SHEEN_ALONG := Vector2(0.5, 0.866)


## Diagonal bars of light across the face `face` at `at`, the same bars over the whole badge, so they run
## on from one part to the next as one reflection.
static func _sheen(m: Casting, face: PackedVector2Array, at: Vector2, z: float, surf: Surf) -> void:
	var across := Vector2(SHEEN_ALONG.y, -SHEEN_ALONG.x)
	for bar: Array in SHEEN_BARS:
		var middle := across * float(bar[0]) - at
		var half := across * float(bar[1]) * 0.5
		var strip := PackedVector2Array([middle - half - SHEEN_ALONG * 3.0, middle + half - SHEEN_ALONG * 3.0,
			middle + half + SHEEN_ALONG * 3.0, middle - half + SHEEN_ALONG * 3.0])
		for piece: PackedVector2Array in Geometry2D.intersect_polygons(face, strip):
			_panel(m, piece, at, z, surf)


## `outline` counterclockwise.
static func _wound(outline: PackedVector2Array) -> PackedVector2Array:
	var out := outline.duplicate()
	if Geometry2D.is_polygon_clockwise(out):
		out.reverse()
	return out


## `outline` (counterclockwise) with every edge moved `by` inward.
static func _inset(outline: PackedVector2Array, by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := outline.size()
	for i: int in count:
		var before := (outline[i] - outline[(i + count - 1) % count]).normalized()
		var after := (outline[(i + 1) % count] - outline[i]).normalized()
		var a := Vector2(-before.y, before.x)
		var b := Vector2(-after.y, after.x)
		out.append(outline[i] + (a + b) * by / maxf(1.0 + a.dot(b), 0.2))
	return out


## A flat face turned to `toward`, whatever the order of its corners.
static func _face(m: Casting, corners: PackedVector3Array, toward: Vector3, surf: Surf) -> void:
	# LowPolyMesh takes corners counterclockwise from the front.
	if (corners[1] - corners[0]).cross(corners[2] - corners[0]).dot(toward) < 0.0:
		corners.reverse()
	m.polygon(corners, surf)


## A point of the badge's plane, `z` out of it, in the model's space.
static func _at(point: Vector2, z: float) -> Vector3:
	return _frame() * Vector3(point.x, point.y, z)


## The badge's axes: the camera's (IsoCamera), its face turned a little to the left and down.
static func _frame() -> Basis:
	var view := Basis.from_euler(Vector3(deg_to_rad(IsoCamera.PITCH_DEG), deg_to_rad(IsoCamera.YAW_DEG), 0.0))
	var out := (view.z - view.x * TURN_LEFT - view.y * TURN_DOWN).normalized()
	var right := view.y.cross(out).normalized()
	return Basis(right, out.cross(right), out)
