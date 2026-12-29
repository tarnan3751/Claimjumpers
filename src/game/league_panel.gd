class_name LeaguePanel
extends ColorRect
## The league (docs/reference/hud.md, **League**): a card in the middle of the screen over the dimmed base. At its
## left where the player stands: their league, their points, how far the next league is, what a win pays in this one
## and their place. At its right the board, its top or the players around this one, a row each, the player's in yellow.
## Built in code and styled by the HUD's theme. It shows plain values, the player's card and LeagueRules.board's answer,
## and asks for nothing itself: whoever opens it asks for the board, and says when it came or that it did not.
##
## The rows are built when a board comes or another tab is chosen, never per frame. Itself it is the dimmer, a STOP over
## the whole screen; its layout containers and rows are IGNORE, so a drag on a row scrolls the list.

## Retry pressed, on a board that could not be had.
signal retry_pressed
signal closed

enum Tab { TOP, AROUND }
## What is at the right: the rows, or in their place a line for a board that is still to come, could not be had, or has
## no place for this player.
enum Shown { ROWS, LOADING, FAILED, UNRANKED }

## Reaches past the safe area it is laid out in, to the screen's edges.
const OVERSCAN := 400.0
const SIZE := Vector2(1080, 620)
const STANDING_WIDTH := 300.0
const COLUMN_GAP := 28
const ROW_HEIGHT := 46.0
const ROW_GAP := 4
## A row's columns: the place, the Command Center, the league's badge (ROW_MARK, its small build) and name, and the
## points; the player's name has the rest.
const PLACE_WIDTH := 78.0
const CC_WIDTH := 66.0
const ROW_MARK := 28.0
const LEAGUE_WIDTH := 118.0
const POINTS_WIDTH := 92.0
## The standing's badge, its large build.
const MARK := 60.0
const METER_HEIGHT := 30.0
const TAB_SIZES: Array[Vector2] = [Vector2(110, 56), Vector2(180, 56)]
const TAB_WORDS: Array[String] = ["Top", "My rank"]
const RETRY_SIZE := Vector2(190, 72)
const LOADING := "Loading..."
const FAILED := "Couldn't load the league"
const UNRANKED := "Reach Command Center %d\nto get ranked"

var _catalog: Catalog
var _player: Dictionary = {}
var _board: Dictionary = {}
var _tab: Tab = Tab.TOP
var _shown: Shown = Shown.LOADING
var _why: String = ""
## The list is still to be scrolled to where its tab opens, once there are rows: since the panel opened or another tab was
## chosen. A newer board of the same tab leaves it where the player has it.
var _to_place: bool = true
var _card: PanelContainer
var _badge: HudIcon
var _name: Label
var _points: Label
var _meter: Control
var _fill: Panel
var _next: Label
var _bonus: Label
var _next_bonus: Label
var _place: Label
var _tabs: Array[Button] = []
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _message: Control
var _words: Label
var _retry: Button
var _close: Button


## Call once, inside the HUD's theme: the league of `catalog`'s online rules.
func setup(catalog: Catalog) -> void:
	_catalog = catalog
	color = BattleHud.BACKDROP
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = -OVERSCAN
	offset_top = -OVERSCAN
	offset_right = OVERSCAN
	offset_bottom = OVERSCAN
	_card = PanelContainer.new()
	_card.custom_minimum_size = SIZE
	add_child(_card)
	_card.set_anchors_preset(Control.PRESET_CENTER, true)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	var columns := _box(_card, HBoxContainer.new(), COLUMN_GAP)
	_build_standing(columns)
	_build_board(columns)
	visible = false


# --- What it shows --------------------------------------------------------------

## Opens on what is known: the player's card and the last board there was; else it waits for one.
func open(player: Dictionary) -> void:
	visible = true
	_tab = Tab.TOP
	_to_place = true
	show_standing(player)
	_show(Shown.LOADING if _board.is_empty() else Shown.ROWS)


## The player's own card, as the server last gave it (OnlineClient.player).
func show_standing(player: Dictionary) -> void:
	_player = player
	var points := clampi(int(player.get("points", 0)), 0, RaidTargets.MOST_POINTS)
	var tier := LeagueRules.tier_of(_catalog, points)
	var tiers: Array = _catalog.online["league"]["tiers"]
	var next := LeagueRules.next_at(_catalog, points)
	var from := int(tiers[tier - 1]["points"])
	_badge.show_icon(HudIcon.league_badge(tier))
	_name.text = LeagueRules.name_of(_catalog, tier)
	_points.text = "%s points" % Format.amount(points)
	_meter.visible = next > 0
	_fill.size.x = maxf(METER_HEIGHT, (STANDING_WIDTH - Hud.SHADOW_SMALL.x) * float(points - from) / maxi(1, next - from))
	_next.text = "%s points to %s" % [Format.amount(next - points), LeagueRules.name_of(_catalog, tier + 1)] if next > 0 \
		else "Highest league"
	_bonus.text = "Up to %d%% of your storage capacity" % int(tiers[tier - 1]["bonus_pct"])
	_next_bonus.visible = next > 0
	if next > 0:
		_next_bonus.text = "%s league: up to %d%%" % [LeagueRules.name_of(_catalog, tier + 1), int(tiers[tier]["bonus_pct"])]
	_show_place()


## A board has come (LeagueRules.board).
func show_board(board: Dictionary) -> void:
	_board = board
	_show_place()
	if visible:
		_show(Shown.ROWS)


## No board came, for `why`, words a player reads.
func show_failed(why: String) -> void:
	_why = why
	if visible:
		_show(Shown.FAILED)


## A board is being asked for again.
func show_loading() -> void:
	_show(Shown.LOADING)


## Whether it is open on a board that did not come.
func is_failed() -> bool:
	return visible and _shown == Shown.FAILED


func _show_place() -> void:
	var me: Dictionary = _board.get("me", {})
	_place.visible = not _board.is_empty() and _shown != Shown.UNRANKED
	_place.text = "Rank %s" % Format.amount(int(me["rank"])) if not me.is_empty() else UNRANKED % _least_cc()


func _least_cc() -> int:
	return int(_catalog.online["matchmaking"]["min_cc"])


func _show(shown: Shown) -> void:
	if shown == Shown.ROWS and _tab == Tab.AROUND and (_board["me"] as Dictionary).is_empty():
		shown = Shown.UNRANKED
	_shown = shown
	for tab: int in _tabs.size():
		_tabs[tab].theme_type_variation = &"TabSelected" if tab == _tab else &"TabButton"
	_scroll.visible = shown == Shown.ROWS
	_message.visible = shown != Shown.ROWS
	_retry.visible = shown == Shown.FAILED
	# The line in the rows' place says what the standing's would.
	_place.visible = not _board.is_empty() and shown != Shown.UNRANKED
	match shown:
		Shown.ROWS:
			_fill_rows(_board["top" if _tab == Tab.TOP else "around"])
		Shown.LOADING:
			_words.text = LOADING
		Shown.FAILED:
			_words.text = "%s\n%s" % [FAILED, _why] if _why != "" else FAILED
		Shown.UNRANKED:
			_words.text = UNRANKED % _least_cc()


func _fill_rows(places: Array) -> void:
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()
	for place: Dictionary in places:
		_add_row(place, place["user_id"] == _player.get("user_id"))
	if _to_place:
		_to_place = false
		_place_list.call_deferred()


## Scrolls the list to where its tab opens: the top at its first row, the player's part with their row in the middle.
## Deferred, as the list has its height only once it is laid out, which it is not while a message shows in its place.
func _place_list() -> void:
	var own := own_row()
	var at := 0 if _tab == Tab.TOP or own == null \
		else roundi(own.get_index() * (ROW_HEIGHT + ROW_GAP) - (_scroll.size.y - ROW_HEIGHT) / 2.0)
	_scroll.set_deferred(&"scroll_vertical", at)


# --- Queries for the harness ------------------------------------------------------

func card() -> Control:
	return _card


func close_button() -> Button:
	return _close


func retry_button() -> Button:
	return _retry


func tab_button(tab: Tab) -> Button:
	return _tabs[tab]


func shown() -> Shown:
	return _shown


func list() -> ScrollContainer:
	return _scroll


## The rows as they read, each its words from the left; and the player's own, null when it is not among them.
func row_texts() -> Array[PackedStringArray]:
	var texts: Array[PackedStringArray] = []
	for row: Node in _rows.get_children():
		texts.append(_texts(row))
	return texts


func own_row() -> Control:
	for row: Node in _rows.get_children():
		if (row as Control).theme_type_variation == &"LeagueOwnRow":
			return row as Control
	return null


## The badge beside the league's name, and the rows' own, from the first row.
func badge() -> HudIcon:
	return _badge


func row_badges() -> Array[HudIcon]:
	var badges: Array[HudIcon] = []
	for icon: Node in _rows.find_children("*", "HudIcon", true, false):
		badges.append(icon as HudIcon)
	return badges


## Every line that shows of the player's standing, and the line in the rows' place.
func standing() -> PackedStringArray:
	return PackedStringArray([_name.text, _points.text, _next.text, _bonus.text, _place.text])


func next_bonus() -> String:
	return _next_bonus.text if _next_bonus.visible else ""


func place_line() -> Label:
	return _place


func message() -> String:
	return _words.text if _message.visible else ""


static func _texts(root: Node) -> PackedStringArray:
	var texts := PackedStringArray()
	for label: Node in root.find_children("*", "Label", true, false):
		texts.append((label as Label).text)
	return texts


# --- Building -----------------------------------------------------------------------

func _build_standing(parent: Control) -> void:
	var column := _box(parent, VBoxContainer.new(), 6)
	column.custom_minimum_size.x = STANDING_WIDTH
	var title := _label(column, "League", &"InfoTitle")
	title.rotation_degrees = Hud.NAME_TURN
	Hud.spacer(column, Vector2(0, 6))
	var head := _box(column, HBoxContainer.new(), 14)
	_badge = _add_badge(head, MARK)
	_name = _label(head, "", &"InfoName")
	_points = _label(column, "", &"BattleFigure")
	Hud.spacer(column, Vector2(0, 4))
	_meter = Hud.spacer(column, Vector2(STANDING_WIDTH, METER_HEIGHT))
	var trough := Panel.new()
	trough.theme_type_variation = &"MeterTrough"
	trough.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.add_child(trough)
	trough.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fill = Panel.new()
	_fill.theme_type_variation = &"LeagueFill"
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_meter.add_child(_fill)
	_fill.size.y = METER_HEIGHT - Hud.SHADOW_SMALL.y
	_next = _label(column, "", &"CardCount")
	Hud.spacer(column, Vector2(0, 14))
	_label(column, "Win bonus", &"SectorHeading")
	_bonus = _label(column, "", &"InfoDetail")
	_bonus.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_next_bonus = _label(column, "", &"InfoNext")
	Hud.spacer(column, Vector2(0, 14))
	_place = _label(column, "", &"SectorHeading")
	_place.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_board(parent: Control) -> void:
	var column := _box(parent, VBoxContainer.new(), 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := _box(column, HBoxContainer.new(), 12)
	for tab: int in TAB_WORDS.size():
		var button := _button(head, TAB_WORDS[tab], TAB_SIZES[tab], &"TabButton")
		button.pressed.connect(_on_tab.bind(tab))
		_tabs.append(button)
	var room := Hud.spacer(head, Vector2.ZERO)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close = _button(head, "", Hud.CLOSE_SIZE, &"CloseButton")
	Hud.add_cross(_close)
	_close.pressed.connect(func() -> void: closed.emit())
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_scroll)
	_rows = _box(_scroll, VBoxContainer.new(), ROW_GAP)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_message = _box(column, VBoxContainer.new(), 24)
	_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	(_message as VBoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	_words = _label(_message, "", &"BattleHeading")
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_retry = _button(_message, "Retry", RETRY_SIZE, &"ConfirmButton")
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.pressed.connect(func() -> void:
		show_loading()
		retry_pressed.emit())


func _on_tab(tab: Tab) -> void:
	_tab = tab
	_to_place = true
	# A board waited for, or that did not come, is no more there on the other tab.
	_show(Shown.ROWS if _shown == Shown.ROWS or _shown == Shown.UNRANKED else _shown)


## A player's row: their place, name, Command Center, league and points, on yellow for the player's own.
func _add_row(place: Dictionary, is_mine: bool) -> void:
	var row := PanelContainer.new()
	row.theme_type_variation = &"LeagueOwnRow" if is_mine else &"LeagueRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size.y = ROW_HEIGHT
	_rows.add_child(row)
	var cells := _box(row, HBoxContainer.new(), 8)
	var words := &"InkCardCostSmall" if is_mine else &"InfoDetail"
	_cell(cells, Format.amount(int(place["rank"])), words, PLACE_WIDTH).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var name_label := _cell(cells, RaidTargets.one_line(place["name"]), words, 0.0)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cell(cells, "CC %d" % int(place["cc"]), words, CC_WIDTH)
	_add_badge(cells, ROW_MARK).show_icon(HudIcon.league_badge(int(place["tier"])))
	_cell(cells, LeagueRules.name_of(_catalog, int(place["tier"])), words, LEAGUE_WIDTH)
	_cell(cells, Format.amount(mini(int(place["points"]), RaidTargets.MOST_POINTS)), words, POINTS_WIDTH).horizontal_alignment = \
		HORIZONTAL_ALIGNMENT_RIGHT


## Room for a league's badge, `side` across, in a row; its league is for show_icon to say.
static func _add_badge(parent: Control, side: float) -> HudIcon:
	var icon := HudIcon.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(icon)
	return icon


## A label cut with an ellipsis at its cell's width.
func _cell(parent: Control, text: String, variation: StringName, width: float) -> Label:
	var label := _label(parent, text, variation)
	label.custom_minimum_size.x = width
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label


static func _box(parent: Control, box: BoxContainer, separation: int) -> BoxContainer:
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", separation)
	parent.add_child(box)
	return box


static func _label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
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
