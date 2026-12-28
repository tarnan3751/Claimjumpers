class_name RequestCard
extends PanelContainer
## A member's request for units among the chat's lines (docs/reference/hud.md, **Alliance**, **Units**): who asks, how much of
## the room asked for is given, in housing, and for how long it is open, with Donate for a member who may; closed, a quiet
## word for why in its place. It shows what it is told (show_as) and knows no rule.
##
## Its height is the same whatever it shows, so one that changes moves nothing in the list.

signal give_pressed

const WIDTH := 560.0
const BAR_HEIGHT := 30.0
const MARK := 44.0
const ACTION_SIZE := Vector2(120, 56)
const CLOSED_ALPHA := 0.7

var _shown: Dictionary = {}
var _title: Label
var _time: Label
var _bar: Control
var _fill: Panel
var _amount: Label
var _give: Button
var _word: Label


## `is_own`: the player's, at the right on yellow as their lines are.
func _init(title: String, is_own: bool) -> void:
	theme_type_variation = &"ChatOwnRow" if is_own else &"ChatRow"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.x = WIDTH
	size_flags_horizontal = Control.SIZE_SHRINK_END if is_own else Control.SIZE_SHRINK_BEGIN
	var cells := AlliancePanel.box(self, HBoxContainer.new(), 12)
	var mark := HudIcon.new()
	mark.kind = "army"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = Vector2.ONE * MARK
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cells.add_child(mark)
	var parts := AlliancePanel.box(cells, VBoxContainer.new(), 4)
	parts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := AlliancePanel.box(parts, HBoxContainer.new(), 8)
	_title = AlliancePanel.label(head, title, &"InkCardCostSmall" if is_own else &"InfoNext")
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_time = AlliancePanel.label(head, "", &"InkCardTime" if is_own else &"CardCount")
	_bar = Hud.spacer(parts, Vector2(0, BAR_HEIGHT))
	for look: StringName in [&"MeterTrough", &"LeagueFill"]:
		_fill = Panel.new()
		_fill.theme_type_variation = look
		_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bar.add_child(_fill)
		if look == &"MeterTrough":
			_fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bar.resized.connect(_draw_fill)
	_amount = AlliancePanel.label(_bar, "", &"ProgressText")
	_amount.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_amount.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var room := Hud.spacer(cells, ACTION_SIZE + Hud.SHADOW_SMALL)
	_give = AlliancePanel.button(room, "Donate", ACTION_SIZE, &"ReplayButton")
	_give.size = ACTION_SIZE
	_give.mouse_filter = Control.MOUSE_FILTER_PASS
	_give.pressed.connect(func() -> void: give_pressed.emit())
	_word = AlliancePanel.label(room, "", &"InkCardTime" if is_own else &"CardCount")
	_word.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


## `what`: {"given", "room", "time": in words, "word": in Donate's place, "" for none, "is_open", "can_give"}.
func show_as(what: Dictionary) -> void:
	if what == _shown:
		return
	_shown = what
	_time.text = what["time"]
	_amount.text = "%d / %d" % [what["given"], what["room"]]
	_give.visible = what["can_give"]
	_word.text = what["word"]
	_word.visible = not what["can_give"]
	modulate.a = 1.0 if what["is_open"] else CLOSED_ALPHA
	_draw_fill()


func _draw_fill() -> void:
	var share := clampf(float(_shown.get("given", 0)) / maxi(1, _shown.get("room", 1)), 0.0, 1.0)
	_fill.visible = share > 0.0
	_fill.size = Vector2(maxf(BAR_HEIGHT, (_bar.size.x - Hud.SHADOW_SMALL.x) * share), BAR_HEIGHT - Hud.SHADOW_SMALL.y)


# --- Queries for the harness ------------------------------------------------------

func give_button() -> Button:
	return _give


## What it says: {"title", "amount", "time", "word"}.
func texts() -> Dictionary:
	return {"title": _title.text, "amount": _amount.text, "time": _time.text, "word": _word.text if _word.visible else ""}
