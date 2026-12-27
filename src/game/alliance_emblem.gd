class_name AllianceEmblem
extends Control
## An alliance's emblem (docs/reference/hud.md, **Alliance**): a plate in one of eight colours with one of twelve marks
## in paper on it, both in ink outlines as the HUD's icons are. `emblem` is as it is stored, {"shape", "colour"}, two
## indices from 0 (online.json's `alliance`); one past the marks or the colours here takes them round again. One draw
## call, drawn when it is built, resized or given another.

const COLOURS: Array[Color] = [Color("ff4a2e"), Color("ff8a1f"), Color("ffc21a"), Color("2fc95a"), Color("3e8bff"), Color("a04dff"),
	Color("ff5fb0"), Color("57506b")]
## The plate and where the marks stand on it, in the pen's 40 units (HudIcon.BOX).
const PLATE: PackedVector2Array = [Vector2(4, 7), Vector2(13, 6), Vector2(20, 2), Vector2(27, 6), Vector2(36, 7), Vector2(35, 23),
	Vector2(29, 32), Vector2(20, 38), Vector2(11, 32), Vector2(5, 23)]
const CENTRE := Vector2(20, 19)
## How far each colour goes towards white at the plate's top left.
const LIGHT := 0.35

var emblem: Dictionary = {}:
	set(value):
		emblem = value
		queue_redraw()


func _init(side: float = 40.0) -> void:
	custom_minimum_size = Vector2.ONE * side
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if emblem.is_empty():
		return
	var pen := HudIcon.Pen.new()
	pen.fit(Rect2(Vector2.ZERO, size))
	var colour := COLOURS[int(emblem["colour"]) % COLOURS.size()]
	pen.shadow = true
	pen.shape(PLATE, colour)
	pen.shadow = false
	pen.shape(PLATE, colour)
	pen.facet([Vector2(4, 7), Vector2(13, 6), Vector2(20, 2), Vector2(24, 4.3), Vector2(8, 27.5), Vector2(5, 23)], colour.lerp(Color.WHITE, LIGHT))
	pen.outline(PLATE)
	var at := mark(int(emblem["shape"]))
	pen.shape(at, Hud.PAPER)
	pen.outline(at)
	pen.draw(self)


## The outline of mark `shape`, in the pen's units.
static func mark(shape: int) -> PackedVector2Array:
	match shape % 12:
		0:
			return _star(5, 11.0, 5.0)
		1:
			return _star(4, 12.0, 4.5)
		2:
			return _star(3, 12.0, 6.0)
		3:
			return _star(2, 12.0, 7.5)
		4:
			return _star(8, 11.5, 7.0)
		5:
			return _star(12, 9.5, 9.5)
		6:
			return _placed([-3.5, -10, 3.5, -10, 3.5, -3.5, 10, -3.5, 10, 3.5, 3.5, 3.5, 3.5, 10, -3.5, 10, -3.5, 3.5, -10, 3.5, -10, -3.5,
				-3.5, -3.5])
		7:
			return _placed([0, -10, 10, 1, 10, 9, 0, -1, -10, 9, -10, 1])
		8:
			return _placed([3, -12, -8, 2, -1, 2, -4, 12, 8, -3, 1, -3])
		9:
			return _placed([0, -11, 9, -1, 4, -1, 4, 10, -4, 10, -4, -1, -9, -1])
		10:
			return _placed([-9, -9, 9, -9, 2.5, 0, 9, 9, -9, 9, -2.5, 0])
	return _placed([4, -10, -3, -10, -8, -5, -9, 2, -6, 8, 0, 11, 7, 9, 1, 5, -1, 0, 0, -5])


## A star of `points` points, one of them up.
static func _star(points: int, outer: float, inner: float) -> PackedVector2Array:
	var at := PackedVector2Array()
	for i: int in points * 2:
		at.append(CENTRE + Vector2.UP.rotated(PI * i / points) * (outer if i % 2 == 0 else inner))
	return at


static func _placed(numbers: PackedFloat32Array) -> PackedVector2Array:
	var at := PackedVector2Array()
	for i: int in range(0, numbers.size(), 2):
		at.append(CENTRE + Vector2(numbers[i], numbers[i + 1]))
	return at
