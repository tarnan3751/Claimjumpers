class_name DefenseReport
extends ColorRect
## What happened to the base while the player was away (docs/reference/hud.md, **Defense report**): a card in
## the middle of the screen over the dimmed base, with how many attacks there were, what the base lost, its
## resources and its reinforcements, the league points they moved, the shield standing now, and two buttons, the Battle log and Close. Built in code
## and styled by the HUD's theme; it shows plain values (show_report) and changes nothing. The HUD says when.
##
## Itself it is the dimmer, a STOP over the whole screen, so nothing under the card is touched; its layout
## containers are IGNORE.

signal log_pressed
signal closed

## Reaches past the safe area it is laid out in, to the screen's edges.
const OVERSCAN := 400.0
const WIDTH := 640.0
const TITLE := "While you were away"
const NOTHING_LOST := "Nothing lost"
const UNITS_LOST := "Reinforcements lost: %d"
const LOG_SIZE := Vector2(250, 72)
const CLOSE_SIZE := Vector2(190, 72)
const LOOT_ICON := Vector2(34, 34)
const SHIELD_ICON := Vector2(30, 30)

var _card: PanelContainer
var _count: Label
var _lost: Dictionary[String, Label] = {}
var _nothing: Label
var _units: Control
var _units_text: Label
var _points: Label
var _shield: Control
var _shield_text: Label
var _log_button: Button
var _close_button: Button


## Call once, inside the HUD's theme: the report of a base of `catalog`.
func setup(catalog: Catalog) -> void:
	color = BattleHud.BACKDROP
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = -OVERSCAN
	offset_top = -OVERSCAN
	offset_right = OVERSCAN
	offset_bottom = OVERSCAN
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(WIDTH, 0)
	add_child(_card)
	_card.set_anchors_preset(Control.PRESET_CENTER, true)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 14)
	_card.add_child(column)
	var title := _line(column, TITLE, &"InfoName")
	title.rotation_degrees = Hud.NAME_TURN
	title.pivot_offset_ratio = Vector2(0.5, 0.5)
	_count = _line(column, "", &"BattleHeading")
	var chips := _row(column, 16)
	for res: String in catalog.resources:
		_lost[res] = _amount_chip(chips, res)
	_nothing = _line(chips, NOTHING_LOST, &"BattleResultDim")
	_units = _strip(column, &"BattleLootChip")
	var units_row := _row(_units, 8)
	_icon(units_row, "army", LOOT_ICON)
	_units_text = _line(units_row, "", &"BattleLoot")
	var points := _strip(column, &"ReplayNote")
	_points = _line(points, "", &"BattleLoot")
	_shield = _strip(column, &"ShieldNote")
	var shield_row := _row(_shield, 8)
	_icon(shield_row, "shield", SHIELD_ICON)
	_shield_text = _line(shield_row, "", &"ShieldText")
	Hud.spacer(column, Vector2(0, 4))
	var buttons := _row(column, 24)
	_close_button = _button(buttons, "Close", CLOSE_SIZE, &"BarButton")
	_close_button.pressed.connect(func() -> void: closed.emit())
	_log_button = _button(buttons, "Battle log", LOG_SIZE, &"ConfirmButton")
	_log_button.pressed.connect(func() -> void: log_pressed.emit())
	visible = false


## Those of `rows` the report can read, every part it shows being of its type: what a server sent may hold anything.
static func readable(rows: Array) -> Array:
	return rows.filter(func(row: Variant) -> bool:
		return typeof(row) == TYPE_DICTIONARY and typeof(row.get("points")) == TYPE_INT \
			and typeof(row.get("lost")) == TYPE_DICTIONARY \
			and (row["lost"] as Dictionary).values().all(func(amount: Variant) -> bool: return typeof(amount) == TYPE_INT) \
			and (not row.has("reinforcements") or BattleLogRow.are_units(row["reinforcements"])))


## Shows the defenses of `rows`, all of them readable (OnlineClient.untold_defenses) all together, what the base lost to them, and
## the shield that stands until `shield_until`, as of `now`.
func show_report(rows: Array, shield_until: int, now: int) -> void:
	_count.text = count_text(rows.size())
	var points := 0
	for row: Dictionary in rows:
		points += int(row["points"])
	var any := false
	for res: String in _lost:
		var lost := 0
		for row: Dictionary in rows:
			lost += int((row["lost"] as Dictionary).get(res, 0))
		_lost[res].text = Format.amount(-lost)
		(_lost[res].get_parent().get_parent() as Control).visible = lost > 0
		any = any or lost > 0
	var units := 0
	for row: Dictionary in rows:
		units += BattleLogRow.units_lost(row)
	_units.visible = units > 0
	_units_text.text = UNITS_LOST % units
	_nothing.visible = not any and units == 0
	(_nothing.get_parent() as Control).visible = any or _nothing.visible
	_points.text = "%+d league points" % points
	tick(shield_until, now)
	visible = true


## How many attacks there were, in words.
static func count_text(count: int) -> String:
	return "Your base was attacked" + ("" if count == 1 else " twice" if count == 2 else " %d times" % count)


## The shield's time left, each second while the report shows; its strip goes as the shield ends.
func tick(shield_until: int, now: int) -> void:
	_shield.visible = shield_until > now
	var text := "Shield: " + Format.duration(shield_until - now)
	if _shield.visible and _shield_text.text != text:
		_shield_text.text = text


# --- Queries for the harness ------------------------------------------------------

func card() -> Control:
	return _card


func log_button() -> Button:
	return _log_button


func close_button() -> Button:
	return _close_button


## Every line that shows, top to bottom.
func lines() -> PackedStringArray:
	var found := PackedStringArray()
	for node: Node in _card.find_children("*", "Label", true, false):
		var label := node as Label
		if label.is_visible_in_tree():
			found.append(label.text)
	return found


# --- Building -----------------------------------------------------------------------

## A resource's chip as a battle's result has them: its emblem and an amount.
func _amount_chip(parent: Control, res: String) -> Label:
	var chip := _strip(parent, &"BattleLootChip")
	var row := _row(chip, 6)
	_icon(row, res, LOOT_ICON)
	return _line(row, "", &"BattleLoot")


static func _icon(parent: Control, kind: String, side: Vector2) -> void:
	var icon := HudIcon.new()
	icon.kind = kind
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(icon)


static func _strip(parent: Control, variation: StringName) -> PanelContainer:
	var strip := PanelContainer.new()
	strip.theme_type_variation = variation
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	parent.add_child(strip)
	return strip


static func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


static func _line(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(label)
	return label


static func _button(parent: Control, text: String, size: Vector2, variation: StringName) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.custom_minimum_size = size
	button.focus_mode = Control.FOCUS_NONE
	parent.add_child(button)
	return button
