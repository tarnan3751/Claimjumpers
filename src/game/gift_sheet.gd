class_name GiftSheet
extends ColorRect
## The units to give for another member's request (docs/reference/hud.md, **Alliance**, **Units**), over the alliance's panel: a card for
## each type standing in the player's army, with its picture, the housing one takes and a stepper; what is chosen against
## the room the request has left and the most a gift may be; Donate and Cancel. A step that would pass either, or what there
## is of a type, cannot be taken.
##
## It shows plain values and asks for nothing itself. What there is to give and the room may change while it is open
## (set_army, set_room): then what is chosen goes down to what there still is, and Donate says when it is more than the room.
## While the gift is on its way the units in it count as gone already, so the sheet stays as it was until that is over; after one
## with no answer, until it is known whether it was taken.

signal chosen(units: Dictionary)
signal canceled
## Pictures that are not there yet: ModelPreview's keys.
signal wanted_pictures(keys: PackedStringArray)

const COLUMNS := 4
const CELL_WIDTH := 226.0
const PICTURE := 60.0
const STEP_SIZE := Vector2(56, 56)
const ACTION_SIZE := Vector2(200, 72)
## Donate's: wide enough for "Donating...", so it stays as it is while the units are on their way.
const DONATE_SIZE := Vector2(228, 72)
const STEP_TEXT := 46
const CELL_HEIGHT := 150.0
## The rows of cells in view, the fewest and the most; past those the list scrolls.
const ROWS := [1, 3]
const NONE := "No units to donate"
## In the same place, with units there but each too big for the room or the limit.
const NONE_FIT := "Your units are too big"

var _catalog: Catalog
var _pictures: ModelPreview
## The request: {"user_id", "name", "asked_at"}, and the housing it has room for.
var _request: Dictionary = {}
var _room: int = 0
## The units there are to give, {unit: count}, and the level each stands at.
var _army: Dictionary = {}
var _levels: Dictionary = {}
## The same as last heard, which a gift on its way keeps from being shown.
var _heard: Array[Dictionary] = [{}, {}]
var _units: Dictionary = {}
var _is_giving: bool = false
## Whether units are on their way (set_army); and whether the sheet's own gift may be among them, so that the army stays as it
## was when Donate was pressed.
var _is_on_way: bool = false
var _is_held: bool = false
var _refusal: String = ""
var _card: PanelContainer
var _title: Label
var _list: ScrollContainer
var _grid: GridContainer
var _none: Label
var _cells: Dictionary[String, Dictionary] = {}
var _of_room: Label
var _of_gift: Label
var _note: Label
var _cancel: Button
var _give: Button


## Call once, inside the HUD's theme; `pictures` the HUD's.
func setup(catalog: Catalog, pictures: ModelPreview) -> void:
	_catalog = catalog
	_pictures = pictures
	color = BattleHud.BACKDROP
	mouse_filter = Control.MOUSE_FILTER_STOP
	_card = PanelContainer.new()
	add_child(_card)
	_card.set_anchors_preset(Control.PRESET_CENTER, true)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := AlliancePanel.box(_card, VBoxContainer.new(), 10)
	_title = AlliancePanel.label(column, "", &"BattleTitle")
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	column.add_child(scroll)
	_list = scroll
	_grid = GridContainer.new()
	_grid.columns = COLUMNS
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for gap: String in ["h_separation", "v_separation"]:
		_grid.add_theme_constant_override(gap, 8)
	scroll.add_child(_grid)
	_none = AlliancePanel.label(scroll, NONE, &"BattleHeading")
	_none.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_none.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_none.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var foot := AlliancePanel.box(column, HBoxContainer.new(), 18)
	var sums := AlliancePanel.box(foot, VBoxContainer.new(), 0)
	sums.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sums.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_of_room = AlliancePanel.label(sums, "", &"InfoDetail")
	_of_gift = AlliancePanel.label(sums, "", &"InfoDetail")
	_note = AlliancePanel.label(foot, "", &"FormError")
	_note.custom_minimum_size.x = 250
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cancel = AlliancePanel.button(foot, "Cancel", ACTION_SIZE, &"BarButton")
	_cancel.pressed.connect(func() -> void: canceled.emit())
	_give = AlliancePanel.button(foot, "Donate", DONATE_SIZE, &"CommitButton")
	_give.pressed.connect(func() -> void:
		_is_giving = true
		_is_held = true
		_refusal = ""
		_show()
		chosen.emit(_units.duplicate()))
	pictures.rendered.connect(_on_rendered)
	visible = false


# --- What it shows --------------------------------------------------------------

## Opens for `request`, one of OnlineDonations.requests.
func open(request: Dictionary) -> void:
	_request = request
	_units = {}
	_is_giving = false
	_is_held = false
	_refusal = ""
	_title.text = "Donate to %s" % RaidTargets.one_line(request["name"])
	visible = true
	_army = {}
	_take_army()
	set_room(int(request["room"]) - int(request["given"]))


func close() -> void:
	visible = false


func request() -> Dictionary:
	return _request if visible else {}


## Whether it is open for the request `user_id` made at `asked_at`.
func is_for(user_id: String, asked_at: int) -> bool:
	return visible and _request["user_id"] == user_id and int(_request["asked_at"]) == asked_at


func is_giving() -> bool:
	return _is_giving


## What there is to give, and at which levels it stands; `is_on_way` while units are on their way, which are not in it.
func set_army(army: Dictionary, levels: Dictionary, is_on_way: bool = false) -> void:
	_heard = [army.duplicate(), levels.duplicate()]
	_is_on_way = is_on_way
	_is_held = _is_giving or _is_held and is_on_way
	if visible and not _is_held:
		_take_army()


## Shows what was heard last of the army, with no more chosen of a type than there is.
func _take_army() -> void:
	if _heard[0] == _army and _heard[1] == _levels and not _cells.is_empty():
		return
	var had := _army.keys()
	_army = _heard[0]
	_levels = _heard[1]
	for unit: String in _units.keys():
		_units[unit] = mini(_units[unit], _army.get(unit, 0))
		if _units[unit] == 0:
			_units.erase(unit)
	if _army.keys() != had or _cells.is_empty():
		_build_cells()
	_show()


## The housing the request has room for now.
func set_room(room: int) -> void:
	_room = room
	_show()


## The gift was refused, or not answered, for `why` in words. With its units on their way still, what is chosen stands.
func refuse(why: String) -> void:
	_is_giving = false
	_is_held = _is_on_way
	_refusal = why
	if not _is_held:
		_take_army()
	_show()


## The most housing that can be given: the request's room, or a gift's limit.
func _most() -> int:
	return mini(_room, int(_catalog.online["donations"]["giver_housing"]))


func _show() -> void:
	if not visible:
		return
	var housing := DonationRules.housing_of(_catalog, _units)
	var giver_most: int = _catalog.online["donations"]["giver_housing"]
	_none.text = NONE if _army.is_empty() else NONE_FIT
	_none.visible = _units.is_empty() and not _army.keys().any(func(unit: String) -> bool: return _catalog.unit_housing(unit) <= _most())
	_grid.visible = not _none.visible
	for unit: String in _cells:
		var cell := _cells[unit]
		var count: int = _units.get(unit, 0)
		(cell["count"] as Label).text = "%d / %d" % [count, int(_army.get(unit, 0))]
		(cell["less"] as Button).disabled = count == 0 or _is_giving
		(cell["more"] as Button).disabled = _is_giving or count >= int(_army.get(unit, 0)) or housing + _catalog.unit_housing(unit) > _most()
		(cell["root"] as Control).theme_type_variation = &"GiftCellChosen" if count > 0 else &"GiftCell"
	for sum: Array in [[_of_room, "Housing needed %d / %d" % [housing, _room], _room], [_of_gift, "Donation limit %d / %d" % [housing, giver_most], giver_most]]:
		var label: Label = sum[0]
		label.text = sum[1]
		label.theme_type_variation = &"InfoNext" if housing >= int(sum[2]) else &"InfoDetail"
	var is_too_much := housing > _most() and not _is_giving
	_note.text = _refusal if _refusal != "" else OnlineText.donation_reason(DonationRules.ERR_TOO_LARGE) if is_too_much else ""
	_give.text = "Donating..." if _is_giving else "Donate"
	_give.disabled = _is_giving or _units.is_empty() or is_too_much


func _step(unit: String, by: int) -> void:
	var count: int = int(_units.get(unit, 0)) + by
	if count > 0:
		_units[unit] = count
	else:
		_units.erase(unit)
	_refusal = ""
	_show()


func _build_cells() -> void:
	for cell: Node in _grid.get_children():
		_grid.remove_child(cell)
		cell.queue_free()
	_cells = {}
	var missing := PackedStringArray()
	for unit: String in _catalog.unit_types():
		if _army.has(unit):
			_cells[unit] = _build_cell(unit)
			_show_picture(unit)
			if _cells[unit]["picture"].texture == null:
				missing.append(_key_of(unit))
	var rows := clampi(ceili(float(_cells.size()) / COLUMNS), ROWS[0], ROWS[1])
	_list.custom_minimum_size = Vector2(COLUMNS * (CELL_WIDTH + 8), rows * CELL_HEIGHT)
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	if not missing.is_empty():
		wanted_pictures.emit(missing)


func _build_cell(unit: String) -> Dictionary:
	var root := PanelContainer.new()
	root.theme_type_variation = &"GiftCell"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.custom_minimum_size.x = CELL_WIDTH
	_grid.add_child(root)
	var column := AlliancePanel.box(root, VBoxContainer.new(), 2)
	var head := AlliancePanel.box(column, HBoxContainer.new(), 6)
	var picture := TextureRect.new()
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.custom_minimum_size = Vector2.ONE * PICTURE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	head.add_child(picture)
	var words := AlliancePanel.box(head, VBoxContainer.new(), 0)
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	AlliancePanel.label(words, _catalog.unit_name(unit), &"InfoDetail")
	AlliancePanel.label(words, "Housing %d" % _catalog.unit_housing(unit), &"CardCount")
	var row := AlliancePanel.box(column, HBoxContainer.new(), 4)
	var less := AlliancePanel.button(row, "-", STEP_SIZE, &"TabButton")
	var count := AlliancePanel.label(row, "", &"InfoDetail")
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var more := AlliancePanel.button(row, "+", STEP_SIZE, &"ReplayButton")
	for button: Button in [less, more]:
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.add_theme_font_size_override("font_size", STEP_TEXT)
	Hud.spacer(column, Vector2(0, 3))
	less.pressed.connect(_step.bind(unit, -1))
	more.pressed.connect(_step.bind(unit, 1))
	return {"root": root, "picture": picture, "count": count, "less": less, "more": more}


func _key_of(unit: String) -> String:
	return ModelPreview.unit_key(unit, UnitModels.tier_of(_catalog, unit, int(_levels.get(unit, 1))))


func _show_picture(unit: String) -> void:
	var texture := _pictures.texture_of(_key_of(unit))
	(_cells[unit]["picture"] as TextureRect).texture = Hud.framed(texture, Hud.TILE_CROP) if texture != null else null


func _on_rendered(key: String, _texture: Texture2D) -> void:
	if not visible:
		return
	for unit: String in _cells:
		if _key_of(unit) == key:
			_show_picture(unit)


# --- Queries for the harness ------------------------------------------------------

func card() -> Control:
	return _card


## A type's card: {"root", "picture", "count", "less", "more"}, {} for none.
func cell(unit: String) -> Dictionary:
	return _cells.get(unit, {})


func units() -> Dictionary:
	return _units


func give_button() -> Button:
	return _give


func cancel_button() -> Button:
	return _cancel


## What it says beside its cards: the two sums and the note.
func texts() -> PackedStringArray:
	return PackedStringArray([_title.text, _of_room.text, _of_gift.text, _note.text])


## The line in the cards' place, "" with any.
func message() -> String:
	return _none.text if _none.visible else ""
