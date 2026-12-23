class_name OutpostDesigns
extends RefCounted
## The outpost designs' geometry (docs/reference/expeditions.md, **The designs**): from what a
## field's outpost must hold inside its walls, the hull, the rooms and the wall segments of a
## design, as a Plan for OutpostGenerator to build. Pure logic, integers only, no draws: the
## generator draws the design, its turn and mirror and its centre, and passes them in.
##
## Each design is drawn in a canonical frame, its special side on top (v = 0): the keep's thin
## side, the horseshoe's mouth; the twin's two compounds side by side, A on the left. The frame is
## then mirrored (u flipped) and turned a quarter `turn` times clockwise onto the field, so the
## special side faces top, right, bottom or left.
##
##   fort       a 3x3 grid of rooms, the core room in the middle;
##   keep       a 3x3 grid, the core room in the top middle: one wall line (and a skin wall
##              SKIN cells out) on the thin side, two rows of rooms on the deep side;
##   horseshoe  a 3x3 grid, the core room in the middle, the top middle room a court with no
##              hull wall (the mouth) and closed walls to its neighbours;
##   twin       two walled compounds CHANNEL cells apart, each split by one wall line into an
##              inner room by the channel and an outer room: A's inner room the core, B's the
##              storages;
##   compact    the fallback when a design's walls are not affordable: one hull, split by one
##              line (budgeted for, and built unless a room would stand empty) into the core room
##              on top and a room below.

## The least free cells round a hull to the margin box, so the belt has room.
const BELT_MIN := 3
## The free cells between the twin's two compounds.
const CHANNEL := 3
## The least interior side of a room outside the core.
const MIN_ROOM := 3
## How far out the keep's skin wall stands from the thin side.
const SKIN := 2

## What a design must hold inside its walls, in cells (each already with the generator's slack).
class Needs:
	extends RefCounted
	## The Command Center's side; the largest defence's side inside.
	var cc: int = 0
	var largest: int = 0
	## The core room's contents (the Command Center and the core defences), and all inside.
	var core: int = 0
	var inner: int = 0
	## The compact's core room holds the Command Center and the support only: their area, and the
	## largest support's side.
	var support: int = 0
	var support_largest: int = 0
	## The twin's: compound A (the core and A's defences) and B (the storages and B's), and
	## B's inner room (the storages).
	var a: int = 0
	var b: int = 0
	var storages: int = 0
	## What stands outside the walls (the belt, the deposits, the forward defences), which the
	## hulls leave room for.
	var belt: int = 0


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
	## The horseshoe's court, inside its walls; empty otherwise.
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


var _frame_origin: Vector2i
var _frame_size: Vector2i
var _turn: int = 0
var _mirror: int = 0


## The plan of `design` round `centre` inside `box`, or null when the design does not fit.
static func make(design: String, box: Rect2i, centre: Vector2i, turn: int, mirror: int, needs: Needs) -> Plan:
	var designs := OutpostDesigns.new()
	designs._turn = turn
	designs._mirror = mirror
	match design:
		"keep":
			return designs._keep(box, centre, needs)
		"horseshoe":
			return designs._grid(box, centre, needs, true)
		"twin":
			return designs._twin(box, centre, needs)
		"compact":
			return designs._compact(box, centre, needs)
	return designs._grid(box, centre, needs, false)


## The smallest n with n * n >= value.
static func ceil_sqrt(value: int) -> int:
	if value <= 0:
		return 0
	var root := BattleMath.isqrt(value)
	return root if root * root >= value else root + 1


# --- The designs -----------------------------------------------------------------

## The fort, or with `court` the horseshoe: a 3x3 grid, the core in the middle; outer rooms `o`
## wide round a core `c` wide.
func _grid(box: Rect2i, centre: Vector2i, needs: Needs, court: bool) -> Plan:
	var room := _room(box, needs)
	var c := _core_side(needs)
	var o := MIN_ROOM
	while _grid_usable(c, o, court) < needs.inner - needs.core and c + 2 * (o + 1) + 4 <= room:
		o += 1
	var side := c + 2 * o + 4
	if side > mini(box.size.x, box.size.y):
		return null
	var plan := Plan.new()
	plan.design = "horseshoe" if court else "fort"
	_place_frame(box, centre, Vector2i(side, side), -1)
	var u: Array[int] = [0, o + 1, o + c + 2, side - 1]
	var core := Rect2i(u[1], u[1], c + 2, c + 2)
	plan.hulls.append(_rect(Rect2i(0, 0, side, side)))
	plan.core = _rect(core)
	plan.cc_cell = _rect(Rect2i(u[1] + 1, u[1] + 1, needs.cc, needs.cc)).position
	# The core's four sides.
	plan.essential.append(_hseg(u[1], u[1], u[2]))
	plan.essential.append(_vseg(u[2], u[1], u[2]))
	plan.essential.append(_hseg(u[2], u[1], u[2]))
	plan.essential.append(_vseg(u[1], u[1], u[2]))
	# The radial walls, a pair a side, clockwise from the top.
	var radials: Array[Array] = [
		[_vseg(u[1], 0, u[1]), _vseg(u[2], 0, u[1])],
		[_hseg(u[1], u[2], u[3]), _hseg(u[2], u[2], u[3])],
		[_vseg(u[2], u[2], u[3]), _vseg(u[1], u[2], u[3])],
		[_hseg(u[2], 0, u[1]), _hseg(u[1], 0, u[1])],
	]
	for s: int in 4:
		for segment: Array in radials[s]:
			if court and s == 0:
				plan.essential.append(segment)
			else:
				plan.optional.append(segment)
	if court:
		plan.court = _rect(Rect2i(u[1] + 1, 1, c, o))
		for x: int in range(u[1] + 1, u[2]):
			plan.mouth.append(_cell(Vector2i(x, 0)))
	plan.tracks.append([_rect(core.grow(-1)), _rect(core.grow((o + 1) / 2)),
		_rect(Rect2i(0, 0, side, side).grow(-2))])
	return plan


## The keep: a 3x3 grid, the core in the top middle; rows `d` deep under it, columns `o` wide
## beside it.
func _keep(box: Rect2i, centre: Vector2i, needs: Needs) -> Plan:
	var room := _room(box, needs)
	var c := _core_side(needs)
	var o := MIN_ROOM
	var d := MIN_ROOM
	var grow_deep := true
	while _keep_usable(c, o, d) < needs.inner - needs.core:
		var deeper := c + 2 * (d + 1) + 4 <= room
		var wider := c + 2 * (o + 1) + 4 <= room
		if not deeper and not wider:
			break
		if (grow_deep and deeper) or not wider:
			d += 1
		else:
			o += 1
		grow_deep = not grow_deep
	var size := Vector2i(c + 2 * o + 4, c + 2 * d + 4)
	if maxi(size.x, size.y) > mini(box.size.x, box.size.y):
		return null
	var plan := Plan.new()
	plan.design = "keep"
	_place_frame(box, centre, size, 0)
	var u: Array[int] = [0, o + 1, o + c + 2, size.x - 1]
	var v: Array[int] = [0, c + 1, c + d + 2, size.y - 1]
	var core := Rect2i(u[1], 0, c + 2, c + 2)
	var hull := Rect2i(Vector2i.ZERO, size)
	plan.hulls.append(_rect(hull))
	plan.core = _rect(core)
	plan.cc_cell = _rect(Rect2i(u[1] + 1, 1, needs.cc, needs.cc)).position
	plan.essential.append(_vseg(u[1], 0, v[1]))
	plan.essential.append(_vseg(u[2], 0, v[1]))
	plan.essential.append(_hseg(v[1], u[1], u[2]))
	for segment: Array in [_hseg(v[1], 0, u[1]), _hseg(v[1], u[2], u[3]), _vseg(u[1], v[1], v[2]),
			_vseg(u[2], v[1], v[2]), _hseg(v[2], u[1], u[2]), _hseg(v[2], 0, u[1]), _hseg(v[2], u[2], u[3]),
			_vseg(u[1], v[2], v[3]), _vseg(u[2], v[2], v[3])]:
		plan.optional.append(segment)
	plan.extras.append(_hseg(-SKIN, u[1] - 1, u[2] + 1))
	plan.tracks.append([_rect(core.grow(-1)), _rect(core.grow((d + 1) / 2).intersection(hull.grow(-1))),
		_rect(hull.grow(-2))])
	return plan


## The twin: compounds A and B, each `h` tall inside, with a partition by the channel.
func _twin(box: Rect2i, centre: Vector2i, needs: Needs) -> Plan:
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
	var size := Vector2i(wa + CHANNEL + wb, h + 2)
	if size.x > room or size.y > room:
		return null
	var plan := Plan.new()
	plan.design = "twin"
	_place_frame(box, centre, size, -1)
	var hull_a := Rect2i(0, 0, wa, h + 2)
	var hull_b := Rect2i(wa + CHANNEL, 0, wb, h + 2)
	plan.hulls.append(_rect(hull_a))
	plan.hulls.append(_rect(hull_b))
	var core := Rect2i(a1 + 1, 0, a2 + 2, h + 2)
	plan.core = _rect(core)
	plan.cc_cell = _rect(Rect2i(wa - 1 - needs.cc, 1 + (h - needs.cc) / 2, needs.cc, needs.cc)).position
	plan.optional.append(_vseg(a1 + 1, 0, h + 1))
	plan.optional.append(_vseg(hull_b.position.x + b2 + 1, 0, h + 1))
	var store := Rect2i(hull_b.position.x + 1, 1, b2, h)
	plan.tracks.append([_rect(core.grow(-1)), _rect(hull_a.grow(-2)), _rect(hull_a.grow(-2))])
	plan.tracks.append([_rect(store), _rect(hull_b.grow(-2)), _rect(hull_b.grow(-2))])
	return plan


## The compact fallback: the core room on top, one room `d` deep below it.
func _compact(box: Rect2i, centre: Vector2i, needs: Needs) -> Plan:
	var room := _room(box, needs)
	var c := maxi(needs.cc + (needs.support_largest + 1 if needs.support_largest > 0 else 2), ceil_sqrt(needs.support))
	var w := maxi(c, ceil_sqrt(needs.inner))
	var d := maxi(MIN_ROOM, _ceil_div(maxi(0, needs.inner - needs.support), w))
	var size := Vector2i(w + 2, c + d + 3)
	if size.x > room or size.y > room:
		size = Vector2i(mini(size.x, room), mini(size.y, room))
		d = size.y - c - 3
		if d < 1 or size.x < c + 2:
			return null
	var plan := Plan.new()
	plan.design = "compact"
	_place_frame(box, centre, size, -1)
	var hull := Rect2i(Vector2i.ZERO, size)
	var core := Rect2i(0, 0, size.x, c + 2)
	plan.hulls.append(_rect(hull))
	plan.core = _rect(core)
	plan.cc_cell = _rect(Rect2i((size.x - needs.cc) / 2, 1, needs.cc, needs.cc)).position
	plan.deferred.append(_hseg(c + 1, 0, size.x - 1))
	var below := Rect2i(1, c + 2, size.x - 2, size.y - c - 3)
	plan.tracks.append([_rect(core.grow(-1)), _rect(below), _rect(below)])
	return plan


# --- Sizes -------------------------------------------------------------------------

## The longest side a hull may grow to: inside the box less the belt's least depth, and leaving
## the belt the room it needs.
static func _room(box: Rect2i, needs: Needs) -> int:
	var free := maxi(0, box.size.x * box.size.y - needs.belt)
	return mini(mini(box.size.x, box.size.y) - 2 * BELT_MIN, maxi(BattleMath.isqrt(free), 4 * MIN_ROOM + 4))

## The core room's inner side: the Command Center beside the largest core defence with a cell
## between, or the room its contents need, whichever is larger.
static func _core_side(needs: Needs) -> int:
	return maxi(needs.cc + maxi(needs.largest, 1) + 1, ceil_sqrt(needs.core))


## The free cells of a 3x3 grid's outer rooms (less the court's).
static func _grid_usable(c: int, o: int, court: bool) -> int:
	var rooms := 8 * o * o + 4 * o * c
	return rooms - (o * c if court else 0)


static func _keep_usable(c: int, o: int, d: int) -> int:
	return 2 * o * c + 2 * (2 * o + c) * d


static func _ceil_div(value: int, by: int) -> int:
	return maxi(0, (value + by - 1) / by)


# --- The frame -----------------------------------------------------------------------

## Fixes where the canonical frame of `size` lands: centred on `centre`, inside the box less the
## belt where it fits (else the box), turned. `push` is the canonical side pushed to the box's
## edge (0, the top: the keep's thin side), -1 for none.
func _place_frame(box: Rect2i, centre: Vector2i, size: Vector2i, push: int) -> void:
	_frame_size = size
	var field_size := size if _turn % 2 == 0 else Vector2i(size.y, size.x)
	var inner := box.grow(-BELT_MIN)
	var bounds := inner if inner.size.x >= field_size.x and inner.size.y >= field_size.y else box
	var origin := centre - field_size / 2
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
