class_name AllianceForm
extends VBoxContainer
## The alliance panel's form (AlliancePanel): to found an alliance, its name, description, emblem and who may join, with
## what it costs; or, for its leader, to change what may be changed. What is typed is checked as it is typed by the rules
## themselves (AllianceRules.check_name, check_description), and the button at its foot is disabled with the reason
## beside it until everything will do. The fields come first, in the panel's upper half, where a phone's keyboard
## leaves them in view.

## The button pressed: {"name", "description", "open", "emblem"}.
signal submitted(wanted: Dictionary)

const FIELD_HEIGHT := 56.0
const TEXT_HEIGHT := 88.0
const CHOICE_SIZE := Vector2(150, 56)
const EMBLEM := 64.0
const SUBMIT_SIZE := Vector2(210, 72)
const COST_ICON := Vector2(30, 30)
const GOOD_NAME := "%d to %d letters, digits, spaces and %s"
const WHO := "Who may join"

var _catalog: Catalog
var _is_founding: bool
var _open: bool = true
var _emblem: Dictionary = {"shape": 0, "colour": 0}
## Why the base cannot found one, "" when it can; and the resources it is short of.
var _why_not: String = ""
var _short: Array = []
var _is_held: bool = false
var _name: LineEdit
var _name_note: Label
var _name_count: Label
var _text: TextEdit
var _text_count: Label
var _choices: Array[Button] = []
var _picture: AllianceEmblem
var _costs: Dictionary[String, Label] = {}
var _reason: Label
var _submit: Button


func _init(catalog: Catalog, is_founding: bool) -> void:
	_catalog = catalog
	_is_founding = is_founding
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 4)
	if is_founding:
		_build_name()
	_build_text()
	Hud.spacer(self, Vector2(0, 2))
	if is_founding:
		_build_emblem(AlliancePanel.box(self, HBoxContainer.new(), 14))
		Hud.spacer(self, Vector2(0, 6))
	var choice := AlliancePanel.box(self, HBoxContainer.new(), 14)
	AlliancePanel.label(choice, WHO, &"SettingsLabel").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for i: int in 2:
		var button := AlliancePanel.button(choice, ["Anyone", "By asking"][i], CHOICE_SIZE, &"TabButton")
		button.pressed.connect(func() -> void:
			_open = i == 0
			_check())
		_choices.append(button)
	var room := Hud.spacer(self, Vector2.ZERO)
	room.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_foot()
	_check()


# --- What it shows --------------------------------------------------------------

## Empty for another alliance to be founded, or as `alliance` has it, to be changed.
func fill(alliance: Dictionary = {}) -> void:
	if _is_founding:
		_name.text = ""
	_text.text = alliance.get("description", "")
	_open = alliance.get("open", true)
	_check()


## Why the base cannot found one now, "" when it can, and which resources it lacks for it.
func set_means(why_not: String, short: Array) -> void:
	if why_not == _why_not and short == _short:
		return
	_why_not = why_not
	_short = short
	for res: String in _costs:
		if short.has(res):
			_costs[res].add_theme_color_override("font_color", Hud.SHORT)
		else:
			_costs[res].remove_theme_color_override("font_color")
	_check()


func wanted() -> Dictionary:
	return {"name": AllianceRules.trimmed(_name.text) if _is_founding else "", "description": _text.text.strip_edges(), "open": _open,
		"emblem": _emblem.duplicate()}


## The reason it cannot be sent, "" when it can.
func problem() -> String:
	if _why_not != "":
		return _why_not
	var error := AllianceRules.check_description(_catalog, _text.text.strip_edges())
	if _is_founding and error == "":
		if _name.text.strip_edges() == "":
			return "Give it a name"
		error = AllianceRules.check_name(_catalog, _name.text)
	return OnlineText.alliance_reason(error) if error != "" else ""


## While something is being done (AlliancePanel._do) the button waits, whatever is typed or changes meanwhile.
func hold(held: bool) -> void:
	_is_held = held
	_check()


func _check() -> void:
	var rules: Dictionary = _catalog.online["alliance"]
	if _is_founding:
		var error := AllianceRules.check_name(_catalog, _name.text) if _name.text.strip_edges() != "" else ""
		_name_note.text = OnlineText.alliance_reason(error) if error == AllianceRules.ERR_WORDS \
			else GOOD_NAME % [int(rules["name_min"]), int(rules["name_max"]), " ".join((rules["name_symbols"] as String).split(""))]
		_name_note.theme_type_variation = &"FormError" if error != "" else &"CardReason"
		_name_count.text = "%d / %d" % [_name.text.length(), int(rules["name_max"])]
	_text_count.text = "%d / %d" % [_text.text.length(), int(rules["description_max"])]
	for i: int in 2:
		_choices[i].theme_type_variation = &"TabSelected" if _open == (i == 0) else &"TabButton"
	var why := problem()
	_reason.text = why
	_submit.disabled = why != "" or _is_held


func _on_text_changed() -> void:
	# One line, whatever a keyboard's Return or a paste brings, and no longer than the rules have it.
	var most: int = _catalog.online["alliance"]["description_max"]
	var text := _text.text.replace("\r", "").replace("\n", " ").replace("\t", " ").left(most)
	if text != _text.text:
		var column := _caret()
		_text.text = text
		_text.set_caret_column(mini(column, text.length()))
	_check()


## The caret's place in the text as one line.
func _caret() -> int:
	var at := _text.get_caret_column()
	for line: int in _text.get_caret_line():
		at += _text.get_line(line).length() + 1
	return at


# --- Queries for the harness ------------------------------------------------------

func name_field() -> LineEdit:
	return _name


func text_field() -> TextEdit:
	return _text


func submit_button() -> Button:
	return _submit


func choice_button(open: bool) -> Button:
	return _choices[0 if open else 1]


func reason() -> String:
	return _reason.text


# --- Building -----------------------------------------------------------------------

func _build_name() -> void:
	_name = LineEdit.new()
	_name.placeholder_text = "Name"
	_name.max_length = int(_catalog.online["alliance"]["name_max"])
	_name.custom_minimum_size.y = FIELD_HEIGHT
	_name.context_menu_enabled = false
	_name.text_changed.connect(func(_new: String) -> void: _check())
	add_child(_name)
	var under := AlliancePanel.box(self, HBoxContainer.new(), 8)
	_name_note = AlliancePanel.label(under, "", &"CardReason")
	_name_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_count = AlliancePanel.label(under, "", &"CardCount")


func _build_text() -> void:
	_text = TextEdit.new()
	_text.placeholder_text = "What it is about"
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.custom_minimum_size.y = TEXT_HEIGHT
	_text.context_menu_enabled = false
	_text.text_changed.connect(_on_text_changed)
	add_child(_text)
	_text_count = AlliancePanel.label(self, "", &"CardCount")
	_text_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## The emblem, and a button each for its mark and its colour, which go on to the next.
func _build_emblem(parent: Control) -> void:
	_picture = AllianceEmblem.new(EMBLEM)
	_picture.emblem = _emblem
	parent.add_child(_picture)
	for part: Array in [["shape", "Mark", "emblem_shapes"], ["colour", "Colour", "emblem_colours"]]:
		var button := AlliancePanel.button(parent, part[1], Vector2(100, 56), &"TabButton")
		button.pressed.connect(func() -> void:
			_emblem[part[0]] = (int(_emblem[part[0]]) + 1) % int(_catalog.online["alliance"][part[2]])
			_picture.queue_redraw())


## Its cost, the reason it cannot be sent, and the button.
func _build_foot() -> void:
	var foot := AlliancePanel.box(self, HBoxContainer.new(), 12)
	if _is_founding:
		var cost: Dictionary = _catalog.online["alliance"]["cost"]
		for res: String in cost:
			var chip := PanelContainer.new()
			chip.theme_type_variation = &"BattleLootChip"
			chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			foot.add_child(chip)
			var row := AlliancePanel.box(chip, HBoxContainer.new(), 6)
			var icon := HudIcon.new()
			icon.kind = res
			icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			icon.custom_minimum_size = COST_ICON
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(icon)
			_costs[res] = AlliancePanel.label(row, Format.amount(int(cost[res])), &"BattleLoot")
	_reason = AlliancePanel.label(foot, "", &"FormError")
	_reason.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_reason.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_submit = AlliancePanel.button(foot, "Create" if _is_founding else "Save", SUBMIT_SIZE, &"CommitButton" if _is_founding else &"ConfirmButton")
	_submit.pressed.connect(func() -> void: submitted.emit(wanted()))
