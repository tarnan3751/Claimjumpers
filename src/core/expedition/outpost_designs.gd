class_name OutpostDesigns
extends RefCounted
## The outpost designs' geometry (docs/reference/expeditions.md, **The designs**): from what a
## field's outpost must hold inside its walls, the hull, the rooms and the wall segments of a
## design, as a Plan for OutpostGenerator to build. Pure logic, integers only, no draws: the
## generator draws the design, its turn and mirror and its center, and passes them in.
##
## A design is a Template: a grid of cells, each a room's id, its columns and rows sized to the
## contents; its walls stand on the borders between rooms (_emit), the core room's, the court's and
## a key room's essential, the rest optional. Each design has VARIANTS templates. Each is drawn in a
## canonical frame, its special side on top (v = 0): the keep's thin side, the horseshoe's mouth;
## the twin's two compounds side by side, A on the left. The frame is then mirrored (u flipped) and
## turned a quarter `turn` times clockwise onto the field, so the special side faces top, right,
## bottom or left.
##
##   fort       a 3x3 grid of rooms, the core room in the middle;
##   keep       a 3x3 grid, the core room in the top middle: one wall line (and a skin wall
##              SKIN cells out) on the thin side, two rows of rooms on the deep side;
##   horseshoe  a 3x3 grid, the core room in the middle, the top middle room a court with no
##              hull wall (the mouth) and closed walls to its neighbors;
##   twin       two walled compounds CHANNEL cells apart, each split by one wall line into an
##              inner room by the channel and an outer room: A's inner room the core, B's the
##              storages (or B one room stacked below A);
##   citadel    three rings: a small core room (the Command Center and the support), an inner
##              ring round it against the hull's top side (never a plain rectangle), and the yard
##              round it on the other three; the rings sit in a corner, along the whole top, over
##              a yard split in two, or centered over a gate court. Every line between them is
##              essential and the hull's gaps out of line with the core, so the Command Center is
##              three wall lines in from three sides;
##   pinwheel   the core room, the rooms round it spokes turning one way, every spoke's line
##              essential and each spoke given a defense first, the hull's gaps never in line with
##              the core room, so no straight line in crosses fewer than two wall lines;
##   bastions   a 3x3 body, the core in the middle, and two to four small walled pods (their own
##              hulls, with no gaps) POD_GAP cells off its corners or flanks, each holding one
##              defense;
##   courtyard  a 3x3 grid with a closed court inside it (no mouth), walled all round and empty
##              but for traps, the core room in a corner beside it;
##   compact    the fallback when a design's walls are not affordable: one hull, split by one
##              line (budgeted for, and built unless a room would stand empty) into the core room
##              on top and a room below.

## The least free cells round a hull to the margin box, so the belt has room.
const BELT_MIN := 3
## How many variants each design and the compact have.
const VARIANTS := 4
## The free cells between a bastion's pod and the body.
const POD_GAP := 2
## The free cells between the twin's two compounds.
const CHANNEL := 3
## The least interior side of a room outside the core.
const MIN_ROOM := 3
## How far out the keep's skin wall stands from the thin side.
const SKIN := 2

## What a design must hold inside its walls, in cells (each already with the generator's slack).
class Needs:
	extends RefCounted
	## The Command Center's side; the largest defense's side inside.
	var cc: int = 0
	var largest: int = 0
	## The core room's contents (the Command Center and the core defenses), and all inside.
	var core: int = 0
	var inner: int = 0
	## The compact's core room holds the Command Center and the support only: their area, and the
	## largest support's side.
	var support: int = 0
	var support_largest: int = 0
	## The twin's: compound A (the core and A's defenses) and B (the storages and B's), and
	## B's inner room (the storages).
	var a: int = 0
	var b: int = 0
	var storages: int = 0
	## What stands outside the walls (the belt, the deposits, the forward defenses), which the
	## hulls leave room for.
	var belt: int = 0
	## The storages inside.
	var stores: int = 0
	## The middle and outer defenses inside, which the bastions' pods may take one each, and the
	## largest of them.
	var pods: int = 0
	var pod_largest: int = 0


## A design laid out on the field: everything in field cells.
class Plan:
	extends RefCounted
	## The design built: one of Catalog.OUTPOST_DESIGNS or "compact".
	var design: String = ""
	## The hulls' rectangles, walls included (the twin's A first).
	var hulls: Array[Rect2i] = []
	## The core room, walls included; and where the Command Center's footprint goes.
	var core: Rect2i = Rect2i()
	var cc_cell: Vector2i = Vector2i.ZERO
	## The court (the horseshoe's, the courtyard's, the twin's corridor), inside its walls; empty
	## otherwise.
	var court: Rect2i = Rect2i()
	## The hull cells left open as the horseshoe's mouth.
	var mouth: Array[Vector2i] = []
	## Wall segments (each an Array of Vector2i): those the design needs, those it adds while
	## walls last, each whole or not at all, and the extras after them (the keep's skin).
	var essential: Array[Array] = []
	## Segments the walls are budgeted for, as the essential ones, but laid with the optional ones
	## once the rooms are filled, and only when no room is left empty (the compact's line).
	var deferred: Array[Array] = []
	var optional: Array[Array] = []
	var extras: Array[Array] = []
	## Per hull: its tracks [core, middle, outer], rectangles whose borders hold the slots of
	## what stands at that depth.
	var tracks: Array[Array] = []
	## The design's variant (1 to VARIANTS).
	var variant: int = 1
	## The vault's inside, where the storages go first; empty for none.
	var vault: Rect2i = Rect2i()
	## Per hull: whether it takes the band's wall gaps (a bastion's pod does not).
	var hull_gaps: Array[bool] = []
	## The hulls after the first that are pods, a defense each (the bastions'); and how many hulls,
	## from the first, the middle and outer defenses are dealt round (the twin's two).
	var pods: int = 0
	var deal: int = 1
	## Whether the hulls' gaps keep out of line with the core room (the pinwheel's), so no gap opens
	## a straight lane to it.
	var gaps_off_core: bool = false
	## Inside a room each that must hold a building (the pinwheel's spokes): the room's largest
	## cell of the grid, inside its walls, for one middle or outer defense first.
	var fill: Array[Rect2i] = []
	## Whether the core room holds the Command Center and the support only, its other defenses in
	## the middle (the compact's and the citadel's).
	var small_core: bool = false


## A design's rooms on one hull, in the canonical frame: a grid of cells, each a room's id, the
## columns' and rows' widths by kind. Walls stand on every border between two rooms; the borders of
## the core room, of the court and of the `key` rooms are essential, the rest optional (or, with
## `deferred`, budgeted for and laid once the rooms are filled, unless a room would stand empty).
class Template:
	extends RefCounted
	## Each column's and row's kind: "C" the core's side, "O" an outer room's (grown to the
	## contents), "D" a deep room's (grown in turn with "O"), "K" the least room's, "M" the larger
	## of the core's side and an outer room's.
	var cols: PackedStringArray = []
	var rows: PackedStringArray = []
	## By row, each column's room id: CORE, COURT, or a room's id.
	var cells: Array[PackedInt32Array] = []
	var key: PackedInt32Array = []
	var deferred: bool = false
	## The core room's borders optional, as any room's (the twin's compound A).
	var open_core: bool = false
	## The hull's side (0 top, 1 right, 2 bottom, 3 left) the court opens on as a mouth, -1 none.
	var mouth: int = -1
	## The hull's sides with a skin wall SKIN cells out along the core room.
	var skins: PackedInt32Array = []
	## A hull with no core: the room whose interior is its first track (the twin's storages).
	var store: int = -1
	## The room whose interior is the middle and outer tracks (the compact's room below), -1 for
	## the rings round the core.
	var track_room: int = -1
	## A room the storages go to first (its walls optional, so it stands only when they fill it,
	## unless it is a key room: the fort's strongroom band, the keep's strongroom wing), -1 none.
	var vault: int = -1
	## The rooms its essential lines close besides the core and the court, which need a building
	## each: the least middle and outer defenses (with the storages, `stored`) the design takes.
	var rooms: int = 1
	var stored: bool = true
	## Whether the hull's gaps keep out of line with the core room (Plan.gaps_off_core).
	var gaps_off_core: bool = false
	## Whether each key room gets a defense first (Plan.fill).
	var fill: bool = false
	## Whether the core room holds the Command Center and the support only, as the compact's
	## (Plan.small_core): the citadel's, so its rings stay small in a wide yard.
	var small_core: bool = false


const CORE := 0
const COURT := -2


var _frame_origin: Vector2i
var _frame_size: Vector2i
var _turn: int = 0
var _mirror: int = 0


## The plan of `design`'s `variant` round `center` inside `box`, or null when it does not fit.
static func make(design: String, variant: int, box: Rect2i, center: Vector2i, turn: int, mirror: int,
		needs: Needs) -> Plan:
	var designs := OutpostDesigns.new()
	designs._turn = turn
	designs._mirror = mirror
	var plan: Plan
	match design:
		"twin":
			plan = designs._twin(variant, box, center, needs)
		"keep":
			plan = designs._single("keep", _template("keep", variant), box, center, needs, 0)
		"bastions":
			var body := _grid("OCO", "OCO", ["111", "2H3", "444"])
			match variant:
				2:
					plan = designs._bastions(body, [] as Array[int], true, box, center, needs)
				3:
					plan = designs._bastions(body, [0, 2] as Array[int], false, box, center, needs)
				4:
					body.skins = PackedInt32Array([2])
					plan = designs._bastions(body, [0, 1, 3] as Array[int], false, box, center, needs)
				_:
					plan = designs._bastions(body, [0, 1, 2, 3] as Array[int], false, box, center, needs)
		_:
			plan = designs._single(design, _template(design, variant), box, center, needs, -1)
	if plan != null:
		plan.variant = variant
	return plan


## The smallest n with n * n >= value.
static func ceil_sqrt(value: int) -> int:
	if value <= 0:
		return 0
	var root := BattleMath.isqrt(value)
	return root if root * root >= value else root + 1


# --- The templates -------------------------------------------------------------------

## A template from its columns' and rows' kinds and rows of marks ("H" the core, "C" the court, a
## digit a room).
static func _grid(cols: String, rows: String, lines: Array[String]) -> Template:
	var t := Template.new()
	for k: int in cols.length():
		t.cols.append(cols[k])
	for k: int in rows.length():
		t.rows.append(rows[k])
	for line: String in lines:
		var row := PackedInt32Array()
		for k: int in line.length():
			var mark := line[k]
			row.append(CORE if mark == "H" else (COURT if mark == "C" else mark.to_int()))
		t.cells.append(row)
	return t


## Design `design`'s template number `variant` (1 to VARIANTS; docs/reference/expeditions.md,
## **The designs**, draws each).
static func _template(design: String, variant: int) -> Template:
	var t: Template
	match design:
		"keep":
			match variant:
				2:
					# The core in a corner, two rooms wrapping it in nested Ls, their lines standing,
					# skins on both its open sides.
					t = _grid("COO", "CDD", ["H12", "112", "222"])
					t.key = PackedInt32Array([1, 2])
					t.rooms = 2
					t.skins = PackedInt32Array([0, 3])
				3:
					# One deep row only, and skins on both flanks of the core.
					t = _grid("OCO", "CD", ["1H2", "345"])
					t.skins = PackedInt32Array([0, 1, 3])
				4:
					# A strongroom wing: a walled vault for the storages down the whole of one side.
					t = _grid("DOCO", "CDD", ["91H2", "9345", "9678"])
					t.vault = 9
					t.key = PackedInt32Array([9])
					t.skins = PackedInt32Array([0])
				_:
					t = _grid("OCO", "CDD", ["1H2", "345", "678"])
					t.skins = PackedInt32Array([0])
		"horseshoe":
			match variant:
				2:
					# The court in a corner, its mouth on the top.
					t = _grid("OCO", "OCO", ["C12", "3H4", "567"])
				3:
					# A front yard: the whole top row a court, open along its length, the least deep.
					t = _grid("OCO", "KCD", ["CCC", "1H2", "345"])
				4:
					# A long court two rooms deep, the core at its end.
					t = _grid("OCO", "OOCO", ["1C2", "3C4", "5H6", "789"])
				_:
					t = _grid("OCO", "OCO", ["1C2", "3H4", "567"])
			t.mouth = 0
		"citadel":
			# Three rings: the core room, an inner ring round it against the hull's top side, and
			# the outer ring, the yard, round it on the other three, so the Command Center is
			# three wall lines in from three sides. The variants differ at the scale of the whole
			# base, where the rings sit along the top and how the yard lies, and in the inner
			# ring's shape, never a plain rectangle.
			var rooms := 2
			match variant:
				2:
					# Rings along the whole top: the inner ring a T whose bar spans the hull, a deep
					# yard below.
					t = _grid("OKCKO", "KCKO", ["22222", "12H21", "12221", "11111"])
				3:
					# Two yards: the rings centered on the top, the yard split in two by a long wall
					# from the inner ring down to the hull.
					t = _grid("OKCKO", "KCKO", ["12223", "12H23", "12223", "11333"])
					t.key = PackedInt32Array([1, 3])
					rooms = 3
				4:
					# A keep centered on the top: a small ring, the yard deep on three sides, a gate
					# court between the core and the yard.
					t = _grid("OKCKO", "KCKO", ["12221", "12H21", "11C11", "11111"])
				_:
					# Rings in a corner: the inner ring against the top and a thin strip of yard from
					# the side, the yard deep beyond; the inner ring stepped where it faces the yard.
					t = _grid("KKCKO", "KCKO", ["12221", "12H21", "12211", "11111"])
			if t.key.is_empty():
				t.key = PackedInt32Array([1])
			# The inner ring takes the middle defenses, the outer the outer ones: one of each at
			# least, and each ring room one first.
			t.rooms = rooms
			t.small_core = true
			t.stored = false
			t.fill = true
			t.gaps_off_core = true
		"pinwheel":
			match variant:
				2:
					# Three spokes: one room an L round two sides.
					t = _grid("OCO", "OCO", ["112", "3H2", "322"])
				3:
					# Four hooked spokes, each an L round the next, the core off center.
					t = _grid("OCOO", "OCOO", ["1112", "4H22", "4432", "4333"])
				4:
					# The core off center, spokes of two lengths and a hooked room by the core.
					t = _grid("OCOO", "OCOO", ["1112", "4H32", "4332", "4555"])
				_:
					t = _grid("OCO", "OCO", ["112", "4H2", "433"])
			# Every spoke's line stands, each spoke a room with something in it, and no gap lines
			# up with the core: a breach leads round, never straight in.
			t.key = _rooms_of(t)
			t.rooms = t.key.size()
			t.gaps_off_core = true
			t.fill = true
		"courtyard":
			match variant:
				2:
					# A long court across the middle.
					t = _grid("CKKO", "CKO", ["H123", "4CC5", "6789"])
				3:
					# Three big rooms round the court.
					t = _grid("COO", "COO", ["H11", "3C1", "322"])
				4:
					# A small court by the core.
					t = _grid("CKO", "CKO", ["H12", "3C4", "567"])
				_:
					t = _grid("COO", "COO", ["H12", "3C4", "567"])
		"compact":
			match variant:
				2:
					# The core in a corner, the other room an L round it.
					t = _grid("CO", "CD", ["H1", "11"])
				3:
					# The core across the top, two rooms below it.
					t = _grid("CO", "CD", ["HH", "12"])
				4:
					# The core in a corner, a room beside it and a long one below both.
					t = _grid("CO", "CD", ["H1", "22"])
				_:
					t = _grid("M", "CD", ["H", "1"])
					t.track_room = 1
			t.deferred = true
		_:
			match variant:
				2:
					# A cross: tall side rooms, the corners theirs.
					t = _grid("OCO", "OCO", ["123", "1H3", "143"])
				3:
					# Lopsided: a deep side and a thin one.
					t = _grid("DCK", "OCO", ["123", "4H5", "678"])
				4:
					# A strongroom band: a walled vault for the storages across the whole base, between
					# the core's rooms and the back rooms.
					t = _grid("OCO", "OCDO", ["123", "4H5", "999", "678"])
					t.vault = 9
					t.key = PackedInt32Array([9])
				_:
					t = _grid("OCO", "OCO", ["123", "4H5", "678"])
	return t


# --- The designs -----------------------------------------------------------------

## A one-hull design: its outer columns and rows grown in turn until its rooms hold the contents
## (or the hull reaches the room the belt leaves), then laid on the frame; `push` the canonical
## side pushed to the box's edge (the keep's thin side), -1 none.
func _single(design: String, t: Template, box: Rect2i, center: Vector2i, needs: Needs, push: int) -> Plan:
	var compact := design == "compact"
	if not compact and needs.pods + (needs.stores if t.stored else 0) < t.rooms:
		return null
	var sizes := _size(t, needs, Vector2i.ONE * _room(box, needs), compact or t.small_core)
	var size := _extent(t, sizes)
	if maxi(size.x, size.y) > mini(box.size.x, box.size.y):
		return null
	var plan := Plan.new()
	plan.design = design
	plan.gaps_off_core = t.gaps_off_core
	plan.small_core = compact or t.small_core
	_place_frame(box, center, size, push)
	_emit(plan, t, Vector2i.ZERO, _band(t.cols, sizes), _band(t.rows, sizes), needs)
	return plan


## The bands' sizes of template `t`: the core's side, then its outer and deep bands grown in turn
## until its rooms hold the contents, or the hull reaches `room` (each axis).
func _size(t: Template, needs: Needs, room: Vector2i, compact: bool) -> Dictionary:
	var c := _compact_core(needs) if compact else _core_side(needs)
	var need := needs.inner - (needs.support if compact else needs.core)
	var sizes := {"C": c, "O": MIN_ROOM, "D": MIN_ROOM, "K": MIN_ROOM}
	var kinds := t.cols + t.rows
	var grows: Array[String] = []
	if kinds.has("O") or kinds.has("M"):
		grows.append("O")
	if kinds.has("D"):
		grows.append("D")
	var next := 0
	while not grows.is_empty() and _usable(t, sizes) < need:
		var kind := grows[next % grows.size()]
		sizes[kind] = int(sizes[kind]) + 1
		var extent := _extent(t, sizes)
		if extent.x > room.x or extent.y > room.y:
			sizes[kind] = int(sizes[kind]) - 1
			grows.erase(kind)
		else:
			next += 1
	return sizes


## The bastions: a body (template `t`) and one-room pods, each a hull of its own a defense fills,
## POD_GAP cells off the body: at the corners `corners` lists (0 top left, then clockwise), or
## with `flanks` beside the middle of the left and right sides. As many pods as `needs.pods`
## allows, two at least, or null.
func _bastions(t: Template, corners: Array[int], flanks: bool, box: Rect2i, center: Vector2i,
		needs: Needs) -> Plan:
	var count := (2 if flanks else corners.size())
	if needs.pods < 2:
		return null
	if count > needs.pods:
		corners = corners.slice(0, needs.pods)
		count = needs.pods
	# The body's rooms keep a building past the pods': a storage or a defense.
	if needs.stores + needs.pods - count < 1:
		return null
	var side := maxi(MIN_ROOM, needs.pod_largest) + 2
	var pad := side + POD_GAP
	var room := _room(box, needs)
	var sizes := _size(t, needs, Vector2i(room - 2 * pad, room - (0 if flanks else 2 * pad)), false)
	var body := _extent(t, sizes)
	var size := body + Vector2i(2 * pad, 0 if flanks else 2 * pad)
	if maxi(size.x, size.y) > mini(box.size.x, box.size.y) or body.x < MIN_ROOM or body.y < MIN_ROOM:
		return null
	var plan := Plan.new()
	plan.design = "bastions"
	_place_frame(box, center, size, -1)
	var origin := Vector2i(pad, 0 if flanks else pad)
	_emit(plan, t, origin, _band(t.cols, sizes), _band(t.rows, sizes), needs)
	var pods: Array[Vector2i] = []
	if flanks:
		var y := origin.y + (body.y - side) / 2
		pods = [Vector2i(0, y), Vector2i(size.x - side, y)]
	else:
		var spots: Array[Vector2i] = [Vector2i(0, 0), Vector2i(size.x - side, 0),
			Vector2i(size.x - side, size.y - side), Vector2i(0, size.y - side)]
		for corner: int in corners:
			pods.append(spots[corner])
	for at: Vector2i in pods:
		var hull := Rect2i(at, Vector2i(side, side))
		plan.hulls.append(_rect(hull))
		plan.tracks.append([_rect(hull.grow(-1)), _rect(hull.grow(-1)), _rect(hull.grow(-1))])
		plan.hull_gaps.append(false)
	plan.pods = pods.size()
	return plan


## The twin: compounds A and B, each `h` tall inside, with a partition by the channel. Its
## variants: 2, B one room stacked below A across the channel; 3, B set half its height down; 4, a walled corridor across the channel,
## a court, joining the two.
func _twin(variant: int, box: Rect2i, center: Vector2i, needs: Needs) -> Plan:
	# Compound B holds the storages or every second middle and outer defense.
	if needs.stores == 0 and needs.pods < 2:
		return null
	var room := _room(box, needs)
	var h := maxi(2 * MIN_ROOM, ceil_sqrt(maxi(needs.a, needs.b)))
	h = maxi(h, needs.cc + 2)
	var widths: Array[int] = []
	while true:
		var a2 := maxi(needs.cc + needs.largest + 1, _ceil_div(needs.core, h))
		var a1 := maxi(MIN_ROOM, _ceil_div(needs.a - needs.core, h))
		var b2 := maxi(MIN_ROOM, _ceil_div(needs.storages, h))
		var b1 := maxi(MIN_ROOM, _ceil_div(needs.b - needs.storages, h))
		widths = [a1, a2, b1, b2]
		if a1 + a2 + b1 + b2 + 6 + CHANNEL <= room or h + 1 + 2 > room:
			break
		h += 1
	var a1: int = widths[0]
	var a2: int = widths[1]
	var b1: int = widths[2]
	var b2: int = widths[3]
	var wa := a1 + a2 + 3
	var wb := b1 + b2 + 3
	var drop := (h + 2) / 2 if variant == 3 else 0
	var size := Vector2i(wa + CHANNEL + wb, h + 2 + drop)
	# Variant 2 stacks B, one room as wide as A, below A across the channel.
	var hb := 0
	if variant == 2:
		hb = maxi(MIN_ROOM, _ceil_div((b1 + b2 + 1) * h, wa - 2))
		size = Vector2i(wa, h + 2 + CHANNEL + hb + 2)
	if size.x > room or size.y > room:
		return null
	var plan := Plan.new()
	plan.design = "twin"
	_place_frame(box, center, size, -1)
	var a := _grid("OC", "C", ["1H"])
	a.open_core = true
	var b := _grid("CO", "C", ["23"])
	b.store = 2
	_emit(plan, a, Vector2i.ZERO, [a1, a2] as Array[int], [h] as Array[int], needs)
	if variant == 2:
		b = _grid("C", "C", ["2"])
		b.store = 2
		_emit(plan, b, Vector2i(0, h + 2 + CHANNEL), [wa - 2] as Array[int], [hb] as Array[int], needs)
	else:
		_emit(plan, b, Vector2i(wa + CHANNEL, drop), [b2, b1] as Array[int], [h] as Array[int], needs)
	plan.deal = 2
	if variant == 4:
		# The corridor: two walls across the channel, the hulls its ends.
		plan.essential.append(_hseg(0, wa - 1, wa + CHANNEL))
		plan.essential.append(_hseg(h + 1, wa - 1, wa + CHANNEL))
		plan.court = _rect(Rect2i(wa, 1, CHANNEL, h))
	return plan


## Lays template `t` as a hull at the canonical `origin`, its columns and rows `col_sizes` and
## `row_sizes` wide: the hull, its wall segments by class, the core room and the Command Center's
## place, the court and its mouth, the skins, the tracks (the middle one half the band beside the
## core round it).
func _emit(plan: Plan, t: Template, origin: Vector2i, col_sizes: Array[int], row_sizes: Array[int],
		needs: Needs) -> void:
	var u: Array[int] = [origin.x]
	for size: int in col_sizes:
		u.append(u[u.size() - 1] + size + 1)
	var v: Array[int] = [origin.y]
	for size: int in row_sizes:
		v.append(v[v.size() - 1] + size + 1)
	var nc := col_sizes.size()
	var nr := row_sizes.size()
	var hull := Rect2i(origin, Vector2i(u[nc] - u[0] + 1, v[nr] - v[0] + 1))
	plan.hulls.append(_rect(hull))
	plan.hull_gaps.append(true)
	if t.fill:
		for id: int in t.key:
			var best := Rect2i()
			for j: int in nr:
				for i: int in nc:
					if t.cells[j][i] == id and col_sizes[i] * row_sizes[j] > best.get_area():
						best = Rect2i(u[i] + 1, v[j] + 1, col_sizes[i], row_sizes[j])
			plan.fill.append(_rect(best))
	# The middle track: half the width of the band beside the core room out from it.
	var reach := 0
	for j: int in nr:
		for i: int in nc:
			if t.cells[j][i] == CORE and reach == 0:
				var beside := i - 1 if i > 0 else i + 1
				if beside < nc and beside >= 0:
					reach = (col_sizes[beside] + 1) / 2
	# The walls between rooms: one segment per run of borders between the same two rooms on a line.
	for i: int in range(1, nc):
		var j := 0
		while j < nr:
			var a := t.cells[j][i - 1]
			var b := t.cells[j][i]
			if a == b:
				j += 1
				continue
			var j1 := j
			while j1 + 1 < nr and t.cells[j1 + 1][i - 1] == a and t.cells[j1 + 1][i] == b:
				j1 += 1
			_class(plan, t, a, b, _vseg(u[i], v[j], v[j1 + 1]))
			j = j1 + 1
	for j: int in range(1, nr):
		var i := 0
		while i < nc:
			var a := t.cells[j - 1][i]
			var b := t.cells[j][i]
			if a == b:
				i += 1
				continue
			var i1 := i
			while i1 + 1 < nc and t.cells[j - 1][i1 + 1] == a and t.cells[j][i1 + 1] == b:
				i1 += 1
			_class(plan, t, a, b, _hseg(v[j], u[i], u[i1 + 1]))
			i = i1 + 1
	var core := _bounds(t, CORE, u, v)
	if core.has_area():
		plan.core = _rect(core)
		plan.cc_cell = _rect(Rect2i(core.position + Vector2i.ONE, Vector2i(needs.cc, needs.cc))).position
		for side: int in t.skins:
			plan.extras.append(_skin(side, core, hull))
	if t.vault >= 0:
		plan.vault = _rect(_bounds(t, t.vault, u, v).grow(-1))
	var court := _bounds(t, COURT, u, v)
	if court.has_area():
		plan.court = _rect(court.grow(-1))
		if t.mouth >= 0:
			for cell: Vector2i in _border_of(court, t.mouth):
				if _on_border(hull, cell):
					plan.mouth.append(_cell(cell))
	var outer := hull.grow(-2)
	if core.has_area() and t.track_room >= 0:
		var room := _bounds(t, t.track_room, u, v).grow(-1)
		plan.tracks.append([_rect(core.grow(-1)), _rect(room), _rect(room)])
	elif core.has_area():
		plan.tracks.append([_rect(core.grow(-1)), _rect(core.grow(reach).intersection(hull.grow(-1))),
			_rect(outer)])
	else:
		var store := _bounds(t, t.store, u, v)
		var first := store.grow(-1) if store.has_area() else outer
		plan.tracks.append([_rect(first), _rect(outer), _rect(outer)])


## Files a segment between rooms `a` and `b`: essential by the court, the core or a key room;
## with `deferred` every line but the court's is deferred.
static func _class(plan: Plan, t: Template, a: int, b: int, segment: Array) -> void:
	if a == COURT or b == COURT:
		plan.essential.append(segment)
	elif t.deferred:
		plan.deferred.append(segment)
	elif ((a == CORE or b == CORE) and not t.open_core) or t.key.has(a) or t.key.has(b):
		plan.essential.append(segment)
	else:
		plan.optional.append(segment)


## Every room id of template `t` but the core and the court, ascending.
static func _rooms_of(t: Template) -> PackedInt32Array:
	var ids := PackedInt32Array()
	for row: PackedInt32Array in t.cells:
		for id: int in row:
			if id != CORE and id != COURT and not ids.has(id):
				ids.append(id)
	ids.sort()
	return ids


## The canonical rectangle, walls included, round every cell of room `id`; empty for none.
static func _bounds(t: Template, id: int, u: Array[int], v: Array[int]) -> Rect2i:
	var low := Vector2i(1 << 20, 1 << 20)
	var high := Vector2i(-1, -1)
	for j: int in t.cells.size():
		for i: int in t.cells[j].size():
			if t.cells[j][i] == id:
				low = Vector2i(mini(low.x, i), mini(low.y, j))
				high = Vector2i(maxi(high.x, i), maxi(high.y, j))
	if high.x < 0:
		return Rect2i()
	return Rect2i(u[low.x], v[low.y], u[high.x + 1] - u[low.x] + 1, v[high.y + 1] - v[low.y] + 1)


## The cells of `rect`'s side `side` between its corners (corners left out).
static func _border_of(rect: Rect2i, side: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	match side:
		0, 2:
			var y := rect.position.y if side == 0 else rect.end.y - 1
			for x: int in range(rect.position.x + 1, rect.end.x - 1):
				cells.append(Vector2i(x, y))
		_:
			var x := rect.end.x - 1 if side == 1 else rect.position.x
			for y: int in range(rect.position.y + 1, rect.end.y - 1):
				cells.append(Vector2i(x, y))
	return cells


static func _on_border(rect: Rect2i, cell: Vector2i) -> bool:
	return cell.x == rect.position.x or cell.y == rect.position.y or cell.x == rect.end.x - 1 \
		or cell.y == rect.end.y - 1


## A skin wall SKIN cells out from the hull's side `side`, along the core room and a cell past it.
func _skin(side: int, core: Rect2i, hull: Rect2i) -> Array:
	match side:
		0:
			return _hseg(hull.position.y - SKIN, core.position.x - 1, core.end.x)
		1:
			return _vseg(hull.end.x - 1 + SKIN, core.position.y - 1, core.end.y)
		2:
			return _hseg(hull.end.y - 1 + SKIN, core.position.x - 1, core.end.x)
	return _vseg(hull.position.x - SKIN, core.position.y - 1, core.end.y)


# --- Sizes -------------------------------------------------------------------------

## The longest side a hull may grow to: inside the box less the belt's least depth, and leaving
## the belt the room it needs.
static func _room(box: Rect2i, needs: Needs) -> int:
	var free := maxi(0, box.size.x * box.size.y - needs.belt)
	return mini(mini(box.size.x, box.size.y) - 2 * BELT_MIN, maxi(BattleMath.isqrt(free), 4 * MIN_ROOM + 4))

## The core room's inner side: the Command Center beside the largest core defense with a cell
## between, or the room its contents need, whichever is larger.
static func _core_side(needs: Needs) -> int:
	return maxi(needs.cc + maxi(needs.largest, 1) + 1, ceil_sqrt(needs.core))


## The free cells of the template's rooms but the core and the court, at `sizes`.
static func _usable(t: Template, sizes: Dictionary) -> int:
	var cols := _band(t.cols, sizes)
	var rows := _band(t.rows, sizes)
	var area := 0
	for j: int in rows.size():
		for i: int in cols.size():
			var id := t.cells[j][i]
			if id != CORE and id != COURT:
				area += cols[i] * rows[j]
	return area


## The hull's canonical size at `sizes`, walls included.
static func _extent(t: Template, sizes: Dictionary) -> Vector2i:
	var cols := _band(t.cols, sizes)
	var rows := _band(t.rows, sizes)
	var w := cols.size() + 1
	for size: int in cols:
		w += size
	var h := rows.size() + 1
	for size: int in rows:
		h += size
	return Vector2i(w, h)


## Each band's width by its kind at `sizes`.
static func _band(kinds: PackedStringArray, sizes: Dictionary) -> Array[int]:
	var widths: Array[int] = []
	for kind: String in kinds:
		if kind == "M":
			widths.append(maxi(int(sizes["C"]), int(sizes["O"])))
		else:
			widths.append(int(sizes[kind]))
	return widths


## The compact's core room side: the Command Center and the support only.
static func _compact_core(needs: Needs) -> int:
	return maxi(needs.cc + (needs.support_largest + 1 if needs.support_largest > 0 else 2), ceil_sqrt(needs.support))


static func _ceil_div(value: int, by: int) -> int:
	return maxi(0, (value + by - 1) / by)


# --- The frame -----------------------------------------------------------------------

## Fixes where the canonical frame of `size` lands: centered on `center`, inside the box less the
## belt where it fits (else the box), turned. `push` is the canonical side pushed to the box's
## edge (0, the top: the keep's thin side), -1 for none.
func _place_frame(box: Rect2i, center: Vector2i, size: Vector2i, push: int) -> void:
	_frame_size = size
	var field_size := size if _turn % 2 == 0 else Vector2i(size.y, size.x)
	var inner := box.grow(-BELT_MIN)
	var bounds := inner if inner.size.x >= field_size.x and inner.size.y >= field_size.y else box
	var origin := center - field_size / 2
	origin = origin.clamp(bounds.position, bounds.end - field_size)
	if push == 0:
		match _turn:
			0:
				origin.y = bounds.position.y
			1:
				origin.x = bounds.end.x - field_size.x
			2:
				origin.y = bounds.end.y - field_size.y
			_:
				origin.x = bounds.position.x
	_frame_origin = origin


## A canonical cell on the field: mirrored, then turned a quarter `turn` times clockwise.
func _cell(at: Vector2i) -> Vector2i:
	var w := _frame_size.x
	var h := _frame_size.y
	var u := at.x if _mirror == 0 else w - 1 - at.x
	var v := at.y
	match _turn:
		1:
			return _frame_origin + Vector2i(h - 1 - v, u)
		2:
			return _frame_origin + Vector2i(w - 1 - u, h - 1 - v)
		3:
			return _frame_origin + Vector2i(v, w - 1 - u)
	return _frame_origin + Vector2i(u, v)


## A canonical rectangle on the field.
func _rect(rect: Rect2i) -> Rect2i:
	if not rect.has_area():
		return Rect2i()
	var a := _cell(rect.position)
	var b := _cell(rect.end - Vector2i.ONE)
	var low := Vector2i(mini(a.x, b.x), mini(a.y, b.y))
	var high := Vector2i(maxi(a.x, b.x), maxi(a.y, b.y))
	return Rect2i(low, high - low + Vector2i.ONE)


## The cells of the canonical row `v` from `u0` to `u1`, both included, on the field.
func _hseg(v: int, u0: int, u1: int) -> Array:
	var cells := []
	for u: int in range(u0, u1 + 1):
		cells.append(_cell(Vector2i(u, v)))
	return cells


func _vseg(u: int, v0: int, v1: int) -> Array:
	var cells := []
	for v: int in range(v0, v1 + 1):
		cells.append(_cell(Vector2i(u, v)))
	return cells
