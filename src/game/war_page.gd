class_name WarPage
extends VBoxContainer
## The war's page of the alliance's panel (AlliancePanel; docs/reference/hud.md, **Alliance**): how the player's alliance stands with wars, in the
## states of OnlineShapes.WAR_STATE. Without a war, the sizes there are and Start war for a leader or an officer; the
## search; and the war itself: both sides with their stars, the phase and what is left of it, and one list of three, the
## enemies' bases, the player's own side, and what was done to the player's base.
##
## It shows a state as it is given and knows no client: its signals say what is wanted. The rows are AllianceList's, built when
## what they show changes; a second only moves the words that count down (tick). Its layout containers and rows are
## IGNORE, and a row's button passes a drag on, so that it scrolls the list.

## Start war pressed, for a war of `size` a side; Cancel, for the search; Retry.
signal started(size: int)
signal canceled
signal retry_pressed
## A base of the other side's (WAR_BASE) to be looked at, and a defense (WAR_DEFENSE) to be shown again.
signal base_pressed(base: Dictionary)
signal replay_pressed(defense: Dictionary)

enum Show { ENEMIES, TEAM, DEFENSES }

const LOADING := "Loading..."
const FAILED := "Couldn't load the war"
const CHOOSE := "Choose a war size"
const SIZE := "%d vs %d"
const START := "Start war"
const NEW := "New war"
const BACK := "Back"
const TOO_FEW := "You need at least %d members to start a war"
const NO_WAR := "No active war"
const WHO_STARTS := "Your leader or an officer can start one"
const SEARCHING := "Searching..."
const CANCEL := "Cancel"
const ASK_TITLE := "Start a %d vs %d war?"
const ASK_WORDS := "Your top %d members by league points will fight."
const LISTS: Array[String] = ["Enemies", "Our team", "Defenses"]
const SCOUT := "Scout"
const ATTACK := "Attack"
const ATTACKED := "Attacked"
const REPLAY := "Replay"
const REWARD := "Your reward"
const NO_REWARD := "No reward"
## A phase's heading and the line under it, which says how long there is.
const PHASES := {
	WarRules.PREP: ["Preparation", OnlineText.BATTLE_STARTS],
	WarRules.BATTLE: ["Battle Day", "War ends in %s"],
	WarRules.COUNTING: ["Final battles", "Waiting for final results"],
}
## A result's word, and the strip it stands on.
const RESULTS := {
	WarRules.WON: ["Victory", &"ReplayNote"],
	WarRules.LOST: ["Defeat", &"AlertNote"],
	WarRules.DRAWN: ["Draw", &"PendingNote"],
}

const SIZE_BUTTON := Vector2(120, 56)
const BIG_BUTTON := Vector2(250, 72)
const LIST_BUTTON := Vector2(120, 56)
const ROW_BUTTON := Vector2(140, 56)
## Where the reason stands in the room of a Replay that cannot be.
const OLDER_AT := Vector2(18, 7)
const NEW_BUTTON := Vector2(140, 56)
const EMBLEM := 56.0
const MIDDLE_WIDTH := 244.0
const SCORE_STAR := Vector2(28, 28)
const REWARD_ICON := Vector2(28, 28)
const ROW_STAR := 22.0
const STAR_GAP := 3.0
const ROW_ICON := 24.0
const PLACE_WIDTH := 34.0
const CC_WIDTH := 60.0
const PERCENT_WIDTH := 58.0
const USED_WIDTH := 46.0
const EARNED_WIDTH := 22.0
const AGO_WIDTH := 84.0
const GAP := 10

var _catalog: Catalog
## The stamp of today's rules: a defense fought by others cannot be shown again.
var _battle_rules: String = ""
var _state: Dictionary = {}
var _me: String = ""
## Whether the player may start a war and end a search, and how many members there are for one.
var _may_start: bool = false
var _members: int = 0
var _now: int = 0
## Why the state is not there, in words, "" while it is waited for.
var _failure: String = ""
## Whether the sizes show over a war that has ended.
var _is_choosing: bool = false
var _size: int = 0
var _shown: Show = Show.ENEMIES
## The base being looked at, its player's id, and the defense being fetched, its attack's, "" for none; and the lists'
## buttons by either.
var _looking: String = ""
var _fetching: String = ""
var _buttons: Dictionary[String, Button] = {}

var _choice: VBoxContainer
var _choice_words: Label
var _size_row: Control
var _sizes: Dictionary[int, Button] = {}
var _start: Button
var _back: Button
var _search: VBoxContainer
var _search_size: Label
var _cancel: Button
var _war: VBoxContainer
var _sides: Array[Dictionary] = []
var _phase: Label
var _until: Label
var _left: Label
var _result: PanelContainer
var _result_word: Label
var _reward: HBoxContainer
var _reward_word: Label
var _reward_chips: Dictionary[String, Label] = {}
var _tabs: Array[Button] = []
var _new: Button
var _rows: AllianceList


func _init(catalog: Catalog) -> void:
	_catalog = catalog
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", GAP)
	_build_choice()
	_build_search()
	_build_war()
	_rows = AllianceList.new(_row)
	_rows.retry_pressed.connect(func() -> void: retry_pressed.emit())
	add_child(_rows)


# --- What it shows --------------------------------------------------------------

## `state` as OnlineWars holds it, {} while there is none, for `failure` in words when it could not be had; the player `me`,
## whether they `may_start` a war, and the alliance's `members`.
func show_state(state: Dictionary, failure: String, me: String, may_start: bool, members: int) -> void:
	var was: Dictionary = _state.get("war", {})
	if state.get("phase") != WarRules.ENDED or (state["war"] as Dictionary).get("war_id") != was.get("war_id"):
		_is_choosing = false
	# One who may no more start a war is back at the one there was.
	_is_choosing = _is_choosing and may_start
	if (state.get("war", {}) as Dictionary).get("war_id") != was.get("war_id"):
		_shown = Show.ENEMIES
		_rows.scroll_to_top()
	_state = state
	_failure = failure
	_me = me
	_may_start = may_start
	_members = members
	_render()


func set_battle_rules(battle_rules: String) -> void:
	_battle_rules = battle_rules


## As the page is turned to: from its lists' top, and past the sizes of a war that is not started.
func open() -> void:
	_is_choosing = false
	_shown = Show.ENEMIES
	_rows.scroll_to_top()


## Each second, at `now`.
func tick(now: int) -> void:
	if now == _now:
		return
	_now = now
	_count_down()


## The base of `user_id` is being looked at, "" for none: its button says so and cannot be pressed.
func set_looking(user_id: String) -> void:
	_retitle(_looking, false)
	_looking = user_id
	_retitle(user_id, true)


## The battle of the attack `attack_id` is being fetched, "" for none: the same of its Replay.
func set_fetching(attack_id: String) -> void:
	_retitle(_fetching, false)
	_fetching = attack_id
	_retitle(attack_id, true)


func _retitle(key: String, is_waiting: bool) -> void:
	if _buttons.has(key) and is_instance_valid(_buttons[key]):
		_buttons[key].text = LOADING if is_waiting else str(_buttons[key].get_meta(&"word"))
		_buttons[key].disabled = is_waiting or _buttons[key].get_meta(&"word") == ATTACKED


func _phase_now() -> String:
	return _state.get("phase", "")


func _render() -> void:
	var phase := _phase_now()
	var war: Dictionary = _state.get("war", {})
	var is_free := phase == WarRules.NONE or _is_choosing
	# With too few members only what stands over a war has the page's own buttons, for the way back to it.
	_choice.visible = is_free and _may_start and (_members >= _least() or _is_choosing)
	_search.visible = phase == WarRules.SEARCHING
	_war.visible = not is_free and not war.is_empty()
	_rows.visible = not _choice.visible and not _search.visible
	if _choice.visible:
		_render_sizes()
	elif _search.visible:
		_search_size.text = SIZE % [int(_state["size"]), int(_state["size"])]
		_cancel.visible = _may_start
	elif _war.visible:
		_render_war(war)
	elif _state.is_empty():
		if _failure != "":
			_rows.show_words(AllianceList.Shown.FAILED, "%s\n%s" % [FAILED, _failure])
		else:
			_rows.show_words(AllianceList.Shown.LOADING, LOADING)
	else:
		_rows.show_words(AllianceList.Shown.EMPTY, TOO_FEW % _least() if _may_start else "%s\n%s" % [NO_WAR, WHO_STARTS])


func _least() -> int:
	return int((_catalog.online["war"]["sizes"] as Array).min())


func _render_sizes() -> void:
	var are_too_few := _members < _least()
	_choice_words.text = TOO_FEW % _least() if are_too_few else CHOOSE
	_size_row.visible = not are_too_few
	_start.visible = not are_too_few
	if _size == 0 or _size > _members:
		_size = 0
		for size: int in _sizes:
			_size = size if size <= _members else _size
	for size: int in _sizes:
		_sizes[size].disabled = size > _members
		_sizes[size].theme_type_variation = &"TabSelected" if size == _size else &"TabButton"
	_back.visible = _is_choosing


func _render_war(war: Dictionary) -> void:
	var phase := _phase_now()
	var is_over := phase == WarRules.ENDED
	for i: int in 2:
		var side: Dictionary = war[["mine", "theirs"][i]]
		(_sides[i]["emblem"] as AllianceEmblem).emblem = side["emblem"]
		(_sides[i]["name"] as Label).text = RaidTargets.one_line(side["name"])
		(_sides[i]["stars"] as Label).text = str(int(side["stars"]))
		(_sides[i]["destruction"] as Label).text = share(int(side["destruction"]), int(war["size"]))
		(_sides[i]["score"] as Control).visible = phase != WarRules.PREP
	_phase.visible = not is_over
	_until.visible = not is_over
	_result.visible = is_over
	if is_over:
		var look: Array = RESULTS[war["result"]]
		_result.theme_type_variation = look[1]
		_result_word.text = look[0]
		_result_word.add_theme_color_override("font_color", Hud.TEXT if look[1] == &"AlertNote" else Hud.INK)
	else:
		_phase.text = PHASES[phase][0]
	_left.visible = phase == WarRules.PREP and not war["in_war"] or phase == WarRules.BATTLE
	_left.text = OnlineText.attacks_left(int(war["attacks_left"])) if war["in_war"] else OnlineText.reason(WarRules.ERR_NOT_IN_WAR, "")
	_reward.visible = is_over
	var is_paid := false
	for res: String in _reward_chips:
		var amount := int((war["reward"] as Dictionary).get(res, 0))
		_reward_chips[res].text = "+" + Format.short(amount)
		(_reward_chips[res].get_parent().get_parent() as Control).visible = amount > 0
		is_paid = is_paid or amount > 0
	_reward_word.text = REWARD if is_paid else NO_REWARD
	_new.visible = is_over and _may_start
	var defenses: Array = war["defenses"]
	if defenses.is_empty() and _shown == Show.DEFENSES:
		_shown = Show.ENEMIES
	for i: int in _tabs.size():
		_tabs[i].theme_type_variation = &"TabSelected" if i == _shown else &"TabButton"
	_tabs[Show.DEFENSES].visible = not defenses.is_empty()
	_tabs[Show.DEFENSES].text = "%s %s" % [LISTS[Show.DEFENSES], Format.badge(defenses.size())]
	_rows.show_items(_items(war), "")
	_count_down()


## The rows of the list that shows, each with all that its row shows.
func _items(war: Dictionary) -> Array:
	var items := []
	if _shown == Show.DEFENSES:
		for defense: Dictionary in war["defenses"]:
			items.append(defense.merged({"list": _shown}))
		return items
	var roster: Array = war["mine" if _shown == Show.TEAM else "theirs"]["roster"]
	for i: int in roster.size():
		var base: Dictionary = roster[i]
		items.append(base.merged({"list": _shown, "place": i + 1, "most": int(war["attacks"]), "word": _word_for(war, base)}))
	return items


## What an enemy's button reads, "" for none.
func _word_for(war: Dictionary, base: Dictionary) -> String:
	if _phase_now() == WarRules.PREP:
		return SCOUT
	if _phase_now() != WarRules.BATTLE:
		return ""
	if base["hit"]:
		return ATTACKED
	return ATTACK if war["in_war"] and int(war["attacks_left"]) > 0 else SCOUT


## The words that change with the time alone.
func _count_down() -> void:
	if not _war.visible:
		return
	var war: Dictionary = _state["war"]
	var phase := _phase_now()
	if PHASES.has(phase):
		var words: String = PHASES[phase][1]
		if phase != WarRules.COUNTING:
			words = words % Format.duration(int(war["battle_at" if phase == WarRules.PREP else "ends_at"]) - _now)
		if _until.text != words:
			_until.text = words
	if _shown == Show.DEFENSES:
		for row: Node in _rows.rows():
			var ago := row.get_meta(&"ago") as Label
			var words := Format.ago(_now - int(row.get_meta(&"at")))
			if ago.text != words:
				ago.text = words


## A side's destruction over the `size` of the war, to a decimal, so that what breaks a tie can be seen.
static func share(destruction: int, size: int) -> String:
	var tenths := destruction * 10 / maxi(1, size)
	return "%d.%d%%" % [tenths / 10, tenths % 10]


## How the player stands to attack the base of `user_id` in the war `war_id` as `state` has it, at `now`: {"words", "can"}, a
## line for its sheet, and whether they can.
static func aim_at(state: Dictionary, war_id: String, user_id: String, now: int) -> Dictionary:
	var war: Dictionary = state.get("war", {})
	if war.get("war_id") != war_id or state["phase"] != WarRules.PREP and state["phase"] != WarRules.BATTLE:
		return {"words": OnlineText.REASONS[WarRules.ERR_OVER], "can": false}
	if state["phase"] == WarRules.PREP:
		return {"words": OnlineText.BATTLE_STARTS % Format.duration(int(war["battle_at"]) - now), "can": false}
	if not war["in_war"]:
		return {"words": OnlineText.REASONS[WarRules.ERR_NOT_IN_WAR], "can": false}
	if (war["theirs"]["roster"] as Array).any(func(base: Dictionary) -> bool: return base["user_id"] == user_id and base["hit"]):
		return {"words": OnlineText.REASONS[WarRules.ERR_ATTACKED], "can": false}
	var left := int(war["attacks_left"])
	return {"words": OnlineText.attacks_left(left), "can": left > 0}


# --- Rows ---------------------------------------------------------------------------

func _row(item: Dictionary) -> Control:
	var is_own: bool = item["list"] == Show.TEAM and item["user_id"] == _me
	var row := PanelContainer.new()
	row.theme_type_variation = &"LeagueOwnRow" if is_own else &"LeagueRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size.y = AlliancePanel.ROW_HEIGHT
	var cells := AlliancePanel.box(row, HBoxContainer.new(), 8)
	var words := &"InkCardCostSmall" if is_own else &"InfoDetail"
	if item["list"] == Show.DEFENSES:
		_defense_cells(row, cells, item, words)
		return row
	AlliancePanel.cell(cells, str(item["place"]), words, PLACE_WIDTH).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	AlliancePanel.cell(cells, RaidTargets.one_line(item["name"]), words, 0.0)
	AlliancePanel.cell(cells, "CC %d" % int(item["cc"]), words, CC_WIDTH)
	if item["list"] == Show.TEAM:
		_icon(cells, "army", ROW_ICON)
		AlliancePanel.cell(cells, "%d / %d" % [int(item["attacks"]), int(item["most"])], words, USED_WIDTH)
		_icon(cells, "star", ROW_ICON)
		AlliancePanel.cell(cells, str(int(item["earned"])), words, EARNED_WIDTH)
		return row
	_result_cells(cells, item, words)
	if item["word"] != "":
		var act := _act(cells, item["word"], item["user_id"], &"RevengeButton" if item["word"] == ATTACK else &"TabButton", _looking)
		act.pressed.connect(func() -> void: base_pressed.emit(item))
	return row


func _defense_cells(row: Control, cells: Control, defense: Dictionary, words: StringName) -> void:
	AlliancePanel.cell(cells, RaidTargets.one_line(defense["name"]), words, 0.0)
	_result_cells(cells, defense, words)
	Hud.spacer(cells, Vector2(4, 0))
	row.set_meta(&"at", int(defense["at"]))
	row.set_meta(&"ago", AlliancePanel.cell(cells, Format.ago(_now - int(defense["at"])), words, AGO_WIDTH))
	if defense["battle_rules"] == _battle_rules and _battle_rules != "":
		_act(cells, REPLAY, defense["attack_id"], &"ReplayButton", _fetching).pressed.connect(func() -> void: replay_pressed.emit(defense))
	elif defense["battle_rules"] != "":
		_older(cells)
	else:
		# Nobody was deployed, so there is no battle to show.
		Hud.spacer(cells, ROW_BUTTON)


## Why a defense cannot be shown again, in Replay's place: the Battle log's words on its strip.
static func _older(cells: Control) -> void:
	var room := Hud.spacer(cells, ROW_BUTTON)
	var art := TargetSheet.Art.new()
	room.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var why := AlliancePanel.label(room, BattleLogRow.OLDER_RULES, &"LogReason")
	why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	why.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	why.position = OLDER_AT
	why.size = ROW_BUTTON - 2.0 * OLDER_AT
	art.add_slab(why, Hud.ALERT, Hud.STRIP_BORDER, Vector2.ZERO, Vector2(8, 2))


## The stars and the destruction, of a base's best attack or of a defense.
func _result_cells(cells: Control, result: Dictionary, words: StringName) -> void:
	var stars := Stars.new()
	stars.won = int(result["stars"])
	cells.add_child(stars)
	AlliancePanel.cell(cells, "%d%%" % int(result["destruction"]), words, PERCENT_WIDTH).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


## A row's button, which `key` names: it reads LOADING while that is `waited` for.
func _act(cells: Control, word: String, key: String, variation: StringName, waited: String) -> Button:
	var act := AlliancePanel.button(cells, word, ROW_BUTTON, variation)
	act.mouse_filter = Control.MOUSE_FILTER_PASS
	act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	act.set_meta(&"word", word)
	_buttons[key] = act
	_retitle(key, key == waited)
	return act


static func _icon(parent: Control, kind: String, side: float) -> void:
	var icon := HudIcon.new()
	icon.kind = kind
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(icon)


## Three stars in a row, `won` of them in their colors, in one draw call.
class Stars:
	extends Control

	var won: int = 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(3.0 * ROW_STAR + 2.0 * STAR_GAP, ROW_STAR)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var pen := HudIcon.Pen.new()
		for k: int in 3:
			HudIcon.paint(pen, "star", Rect2(Vector2(k * (ROW_STAR + STAR_GAP), 0.0), Vector2.ONE * ROW_STAR),
				Color.TRANSPARENT if k < won else BattleHud.UNWON)
		pen.draw(self)


# --- Queries for the harness ------------------------------------------------------

func list() -> AllianceList:
	return _rows


func list_button(of: Show) -> Button:
	return _tabs[of]


func list_buttons() -> Array[Button]:
	return _tabs


func size_button(size: int) -> Button:
	return _sizes[size]


func start_button() -> Button:
	return _start


func back_button() -> Button:
	return _back


func cancel_button() -> Button:
	return _cancel


func new_button() -> Button:
	return _new


## The button of the enemy `user_id` or of the defense of an attack, null for none.
func row_button(key: String) -> Button:
	return _buttons[key] if _buttons.has(key) and is_instance_valid(_buttons[key]) else null


## Every word over the rows that shows.
func lines() -> PackedStringArray:
	var found := PackedStringArray()
	for part: Control in [_choice, _search, _war]:
		for node: Node in part.find_children("*", "", true, false):
			if (node is Label or node is Button) and (node as Control).is_visible_in_tree():
				found.append(str(node.get("text")))
	return found


# --- Building -----------------------------------------------------------------------

func _build_choice() -> void:
	_choice = _middle(24)
	_choice_words = _heading(_choice, CHOOSE)
	var sizes := AlliancePanel.box(_choice, HBoxContainer.new(), 14)
	_size_row = sizes
	sizes.alignment = BoxContainer.ALIGNMENT_CENTER
	for value: Variant in _catalog.online["war"]["sizes"]:
		var size := int(value)
		_sizes[size] = AlliancePanel.button(sizes, SIZE % [size, size], SIZE_BUTTON, &"TabButton")
		_sizes[size].pressed.connect(func() -> void:
			_size = size
			_render_sizes())
	var foot := AlliancePanel.box(_choice, HBoxContainer.new(), 24)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	_back = AlliancePanel.button(foot, BACK, Vector2(150, 72), &"BarButton")
	_back.pressed.connect(func() -> void:
		_is_choosing = false
		_render())
	_start = AlliancePanel.button(foot, START, BIG_BUTTON, &"ConfirmButton")
	_start.pressed.connect(func() -> void: started.emit(_size))


func _build_search() -> void:
	_search = _middle(18)
	_heading(_search, SEARCHING)
	_search_size = AlliancePanel.label(_search, "", &"InfoName")
	_search_size.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cancel = AlliancePanel.button(_search, CANCEL, Vector2(210, 72), &"BarButton")
	_cancel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_cancel.pressed.connect(func() -> void: canceled.emit())


func _build_war() -> void:
	_war = AlliancePanel.box(self, VBoxContainer.new(), GAP) as VBoxContainer
	var head := AlliancePanel.box(_war, HBoxContainer.new(), 8)
	_build_side(head, false)
	var middle := AlliancePanel.box(head, VBoxContainer.new(), 0)
	middle.custom_minimum_size.x = MIDDLE_WIDTH
	middle.alignment = BoxContainer.ALIGNMENT_CENTER
	_phase = _centered(middle, &"InfoTitle")
	_until = _centered(middle, &"InfoDetail")
	_left = _centered(middle, &"InfoNext")
	_result = PanelContainer.new()
	_result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	middle.add_child(_result)
	_result_word = AlliancePanel.label(_result, "", &"ReplayText")
	_build_side(head, true)
	_build_reward()
	var chips := AlliancePanel.box(_war, HBoxContainer.new(), 12)
	for word: String in LISTS:
		var tab := AlliancePanel.button(chips, word, LIST_BUTTON, &"TabButton")
		tab.pressed.connect(_turn_to.bind(_tabs.size()))
		_tabs.append(tab)
	Hud.spacer(chips, Vector2.ZERO).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_new = AlliancePanel.button(chips, NEW, NEW_BUTTON, &"ReplayButton")
	_new.pressed.connect(func() -> void:
		_is_choosing = true
		_render())


## One side of the head, its emblem at the page's edge.
func _build_side(parent: Control, is_right: bool) -> void:
	var side := AlliancePanel.box(parent, HBoxContainer.new(), 10)
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var emblem := AllianceEmblem.new(EMBLEM)
	var words := AlliancePanel.box(side, VBoxContainer.new(), 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.alignment = BoxContainer.ALIGNMENT_CENTER
	side.add_child(emblem)
	if not is_right:
		side.move_child(emblem, 0)
	var name_label := AlliancePanel.cell(words, "", &"SectorHeading", 0.0)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if is_right else HORIZONTAL_ALIGNMENT_LEFT
	var score := AlliancePanel.box(words, HBoxContainer.new(), 8)
	score.alignment = BoxContainer.ALIGNMENT_END if is_right else BoxContainer.ALIGNMENT_BEGIN
	_icon(score, "star", SCORE_STAR.x)
	var stars := AlliancePanel.label(score, "", &"BattleFigure")
	var destruction := AlliancePanel.label(score, "", &"InfoDetail")
	destruction.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sides.append({"emblem": emblem, "name": name_label, "score": score, "stars": stars, "destruction": destruction})


func _build_reward() -> void:
	_reward = AlliancePanel.box(_war, HBoxContainer.new(), 14) as HBoxContainer
	_reward.alignment = BoxContainer.ALIGNMENT_CENTER
	_reward_word = AlliancePanel.label(_reward, "", &"SectorHeading")
	_reward_word.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for res: String in _catalog.resources:
		var chip := PanelContainer.new()
		chip.theme_type_variation = &"BattleLootChip"
		chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_reward.add_child(chip)
		var row := AlliancePanel.box(chip, HBoxContainer.new(), 6)
		_icon(row, res, REWARD_ICON.x)
		_reward_chips[res] = AlliancePanel.label(row, "", &"BattleAmount")


func _turn_to(list_now: Show) -> void:
	_shown = list_now
	_rows.scroll_to_top()
	_render()


## A column in the middle of the page.
func _middle(separation: int) -> VBoxContainer:
	var column := AlliancePanel.box(self, VBoxContainer.new(), separation) as VBoxContainer
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return column


static func _heading(parent: Control, words: String) -> Label:
	var heading := AlliancePanel.label(parent, words, &"BattleHeading")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return heading


static func _centered(parent: Control, variation: StringName) -> Label:
	var words := AlliancePanel.label(parent, "", variation)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return words
