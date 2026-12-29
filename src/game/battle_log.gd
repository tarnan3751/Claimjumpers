class_name BattleLog
extends PanelContainer
## The Battle log (docs/reference/hud.md, **Battle log**): the battles kept, newest first, a paper
## card each in a strip that scrolls sideways, each with a Replay button. It is docked on the
## screen's bottom edge in the build panel's shape and place; the HUD builds it, slides it and gives
## it its rows. It shows plain values (BattleLogRow) and knows nothing of where they come from.
##
## - Across the top, "BATTLE LOG" and the close button.
## - A card, turned one way or the other as the build cards are: on its raid orange header block the
##   three stars and the destruction; the name of what was attacked on an ink strip across the
##   block's foot; who it is and how long ago; the loot; and Replay, or, for a battle that cannot be
##   replayed, a grayed Replay beside the reason on an alert red strip.
##   An attack on another player has its header in the players' green, as their planets' labels are, and
##   its Replay reads LOADING while the battle is fetched (set_fetching). A defense against another player's
##   attack has its header in the shield's blue, their name on the strip, the stars they won and what was lost, the
##   reinforcements after the resources.
##   While it can be avenged, Revenge stands beside Replay, in the raids' orange; it reads LOADING while its raider is
##   looked at (set_looking), and once it has been taken a strip says so.
## - With no battle, a line that says so.
##
## The cards are built when the rows change (show_rows), never per frame; tick() only moves the "ago"
## words, each set when it reads differently.
##
## The panel stops every touch on it. Its layout containers and its cards take none, so a drag on a
## card scrolls the strip; a Replay button PASSes, so a drag that starts on one does too.

## Replay pressed on the card of `row`.
signal replay_pressed(row: BattleLogRow)
## Revenge pressed on the card of `row`, a defense that can be avenged.
signal revenge_pressed(row: BattleLogRow)
signal closed

const CARD_SIZE := Vector2(288, 224)
## A card's variation by its battle's kind (BattleLogRow.Kind, card_variation).
const CARDS: Array[String] = ["LogCard", "PlayerLogCard", "DefenseLogCard"]
## The card's header block, inside its border, and the room at the card's sides.
const HEADER := 72.0
const SIDE := 14.0
## A star, and between two; the destruction's column at the block's right.
const STAR := 46.0
const STAR_GAP := 3
const FIGURE_WIDTH := 112.0
## Where the name's strip, the line under it, the loot and the button lie, down from the card's top;
## the widest a name may be before it is cut.
const NAME_TOP := 67.0
const NAME_MAX := 228.0
const LINE_TOP := 101.0
const LOOT_TOP := 125.0
const LOOT_HEIGHT := 26.0
const BUTTON_TOP := 156.0
## The loot's row, the first of these that keeps inside the card's sides, else the last: each its figures' variation, its
## emblems' side, the gap between the row's parts and the room more between two resources. The third holds three hundreds of
## thousands; the last three of the widest figures there are, hundreds of millions.
const LOOT_FITS: Array[Array] = [
	[&"InkCardCostSmall", 24.0, 4, 2.0],
	[&"InkCardCostSmall", 20.0, 2, 2.0],
	[&"LogLootSmall", 20.0, 1, 2.0],
	[&"LogLootSmall", 16.0, 0, 3.0],
]
const REPLAY_HEIGHT := 56.0
const REPLAY := "Replay"
const LOADING := "Loading"
const REVENGE := "Revenge"
const REVENGED := "Revenge used"
## Replay's width beside something else, why it is refused, Revenge or that it has been taken; and between it and
## Revenge.
const REFUSED_WIDTH := 124.0
const BUTTON_GAP := 9.0
const EMPTY_TITLE := "No battles yet"
const EMPTY_TEXT := "Your attacks and defenses will show up here"

## Hears a Replay button's touches, given before the first rows: the HUD buzzes when a disabled one
## is tapped, as it does for a build card.
var heard: Callable

var _catalog: Catalog
var _inset: MarginContainer
var _close: Button
## The cards' row and its scroll, and what shows in their place with no battle.
var _strip: Control
var _cards: HBoxContainer
var _scroll: ScrollContainer
var _empty: Control
var _rows: Array[BattleLogRow] = []
## The attack whose battle is being fetched (BattleLogRow.attack_id), "" for none.
var _fetching: String = ""
## The defense whose raider is being looked at, "" for none.
var _looking: String = ""
## Per row: its card, its Replay, its Revenge (null for none) and its "ago" words.
var _card_list: Array[Control] = []
var _replays: Array[Button] = []
var _revenges: Array[Button] = []
var _agos: Array[Label] = []
var _loots: Array[HBoxContainer] = []


## Call once, before the first rows: the log of `catalog`'s battles in the HUD's `ui`.
func setup(catalog: Catalog, ui: Theme) -> void:
	_catalog = catalog
	theme = ui
	theme_type_variation = &"BuildPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_inset = MarginContainer.new()
	_inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_inset)
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	_inset.add_child(column)

	var head := MarginContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("margin_left", Hud.STRIP_ROOM[0])
	head.add_theme_constant_override("margin_right", Hud.STRIP_ROOM[0] - 2)
	column.add_child(head)
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(header)
	var title := _label(header, "Battle log", &"InfoName")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title.rotation_degrees = Hud.NAME_TURN
	_close = Button.new()
	_close.theme_type_variation = &"CloseButton"
	_close.custom_minimum_size = Hud.CLOSE_SIZE
	_close.focus_mode = Control.FOCUS_NONE
	Hud.add_cross(_close)
	_close.pressed.connect(func() -> void: closed.emit())
	header.add_child(_close)

	_cards = Hud.card_strip(column, self)
	_scroll = _cards.get_parent().get_parent() as ScrollContainer
	_strip = _scroll.get_parent() as Control
	var none := VBoxContainer.new()
	none.mouse_filter = Control.MOUSE_FILTER_IGNORE
	none.alignment = BoxContainer.ALIGNMENT_CENTER
	none.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(none)
	_label(none, EMPTY_TITLE, &"InfoTitle").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(none, EMPTY_TEXT, &"CardCount").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty = none
	show_rows([], 0)


## The panel's content's padding, which keeps it in the safe area.
func inset() -> MarginContainer:
	return _inset


## Shows `rows` in their order, a card each, their times as of `now` (unix seconds); the strip goes
## back to its start.
func show_rows(rows: Array[BattleLogRow], now: int) -> void:
	_rows = rows
	for card: Control in _card_list:
		_cards.remove_child(card)
		card.queue_free()
	_card_list.clear()
	_replays.clear()
	_revenges.clear()
	_loots.clear()
	_agos.clear()
	for i: int in rows.size():
		_add_card(rows[i], i % 2)
	_strip.visible = not rows.is_empty()
	_empty.visible = rows.is_empty()
	_scroll.scroll_horizontal = 0
	tick(now)


## The battle of the attack `attack_id` is being fetched, "" for none: its card's Replay says so and cannot be
## pressed.
func set_fetching(attack_id: String) -> void:
	_fetching = attack_id
	for i: int in _rows.size():
		_show_replay(i)


func _show_replay(i: int) -> void:
	var fetching := _fetching != "" and _rows[i].attack_id == _fetching
	_replays[i].text = LOADING if fetching else REPLAY
	_replays[i].disabled = fetching or not _rows[i].replayable


## The raider of the defense `attack_id` is being looked at, "" for none: its card's Revenge says so and cannot be
## pressed.
func set_looking(attack_id: String) -> void:
	_looking = attack_id
	for i: int in _rows.size():
		_show_revenge(i)


func _show_revenge(i: int) -> void:
	if _revenges[i] == null:
		return
	var looking := _looking != "" and _rows[i].attack_id == _looking
	_revenges[i].text = LOADING if looking else REVENGE
	_revenges[i].disabled = looking


## The time moved to `now`: each card's "ago" words, set when they read differently.
func tick(now: int) -> void:
	for i: int in _rows.size():
		var text := Format.ago(now - _rows[i].at)
		if _agos[i].text != text:
			_agos[i].text = text


# --- Queries for the harness ------------------------------------------------------

func close_button() -> Button:
	return _close


func rows() -> Array[BattleLogRow]:
	return _rows


## The card of row `index`, its Replay, and every text on it in order (the destruction, the name, who
## it is, how long ago, the loot, the button's word and the reason when it is refused).
func card(index: int) -> Control:
	return _card_list[index]


func replay_button(index: int) -> Button:
	return _replays[index]


## Its loot's row, and whether that keeps inside the card's sides.
func loot_row(index: int) -> Control:
	return _loots[index]


func loot_fits(index: int) -> bool:
	return _loots[index].get_combined_minimum_size().x <= CARD_SIZE.x - 2.0 * SIDE


## Its Revenge, null when there is none to press.
func revenge_button(index: int) -> Button:
	return _revenges[index]


func card_lines(index: int) -> PackedStringArray:
	var lines := PackedStringArray()
	for node: Node in _card_list[index].find_children("*", "", true, false):
		if node is Label:
			lines.append((node as Label).text)
		elif node is Button:
			lines.append((node as Button).text)
	return lines


## Whether the panel says there is no battle; the cards' strip.
func is_empty() -> bool:
	return _empty.visible


func strip() -> ScrollContainer:
	return _scroll


# --- Building -----------------------------------------------------------------------

## The card of `row` at the strip's end, turned one way or, `alternate` 1, the other: its shape a
## theme's box (card_variation), its content turned with it, and what it draws under its words one drawing
## (TargetSheet.Art).
func _add_card(row: BattleLogRow, alternate: int) -> void:
	var card := Control.new()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size = CARD_SIZE
	_cards.add_child(card)
	_card_list.append(card)
	var shape := Panel.new()
	shape.theme_type_variation = card_variation(alternate, row.kind)
	shape.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(shape)
	shape.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var face := Control.new()
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(face)
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_top = Hud.CARD_DROP * alternate
	face.offset_bottom = Hud.CARD_DROP * alternate
	face.rotation_degrees = Hud.CARD_TURNS[alternate]
	face.pivot_offset_ratio = Vector2(0.5, 0.5)
	var art := TargetSheet.Art.new()
	face.add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var stars := _row(face, Rect2(SIDE, Hud.BORDER, CARD_SIZE.x - 2.0 * SIDE - FIGURE_WIDTH, HEADER - 6.0), STAR_GAP)
	for k: int in 3:
		art.add_icon(Hud.spacer(stars, Vector2.ONE * STAR), "star", Color.TRANSPARENT if k < row.stars else BattleHud.UNWON)
	var figure := VBoxContainer.new()
	figure.mouse_filter = Control.MOUSE_FILTER_IGNORE
	figure.alignment = BoxContainer.ALIGNMENT_CENTER
	figure.add_theme_constant_override("separation", -6)
	face.add_child(figure)
	figure.position = Vector2(CARD_SIZE.x - SIDE - FIGURE_WIDTH, Hud.BORDER)
	figure.size = Vector2(FIGURE_WIDTH, HEADER - 10.0)
	_label(figure, "%d%%" % row.destruction, &"LogFigure").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label(figure, "destroyed", &"LogFigureWord").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	_add_name(face, art, row.title)
	var line := _row(face, Rect2(SIDE, LINE_TOP, CARD_SIZE.x - 2.0 * SIDE, 20), 8)
	var who := _label(line, row.subtitle, &"InkCardTime")
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.clip_text = true
	who.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_agos.append(_label(line, "", &"InkCardTime"))

	var figures := _figures(row)
	var fit := _loot_fit(figures)
	if row.units > 0 and _loot_width(figures, fit) > CARD_SIZE.x - 2.0 * SIDE:
		# A fourth figure beside three wide ones: whole thousands make the room.
		figures = _figures(row, 1000)
		fit = _loot_fit(figures)
	var loot := _row(face, Rect2(SIDE, LOOT_TOP, CARD_SIZE.x - 2.0 * SIDE, LOOT_HEIGHT), fit[2])
	_loots.append(loot)
	for res: String in figures:
		if loot.get_child_count() > 0:
			Hud.spacer(loot, Vector2(fit[3], 0))
		art.add_icon(Hud.spacer(loot, Vector2.ONE * float(fit[1])), res)
		_label(loot, figures[res], fit[0])
	if figures.is_empty():
		_label(loot, "Nothing lost" if row.kind == BattleLogRow.Kind.DEFENSE else "No loot", &"InkCardTime")

	var width := CARD_SIZE.x - 2.0 * SIDE - Hud.SHADOW_SMALL.x
	var avenged := row.revenge == BattleLogRow.Revenge.TAKEN
	var alone := row.replayable and row.revenge == BattleLogRow.Revenge.NONE
	var replay := _card_button(face, REPLAY, &"ReplayButton", Rect2(SIDE, BUTTON_TOP, width if alone else REFUSED_WIDTH, REPLAY_HEIGHT))
	replay.pressed.connect(func() -> void: replay_pressed.emit(row))
	_replays.append(replay)
	_show_replay(_replays.size() - 1)
	var revenge: Button = null
	if row.revenge == BattleLogRow.Revenge.OPEN:
		var from := REFUSED_WIDTH + BUTTON_GAP
		revenge = _card_button(face, REVENGE, &"RevengeButton", Rect2(SIDE + from, BUTTON_TOP, width - from, REPLAY_HEIGHT))
		revenge.pressed.connect(func() -> void: revenge_pressed.emit(row))
	_revenges.append(revenge)
	_show_revenge(_revenges.size() - 1)
	if revenge == null and not alone:
		# A battle too old to replay says so first: the button beside it is refused for it.
		var why := _label(face, row.reason if not row.replayable else REVENGED, &"LogReason" if not row.replayable else &"InkLockText")
		why.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		why.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		why.position = Vector2(SIDE + REFUSED_WIDTH + 22.0, BUTTON_TOP + 4.0)
		why.size = Vector2(width - REFUSED_WIDTH - 32.0, REPLAY_HEIGHT - 8.0)
		if avenged and row.replayable:
			why.position.y += 6.0
			why.size.y -= 12.0
		art.add_slab(why, Hud.GOLD if avenged and row.replayable else Hud.ALERT, Hud.STRIP_BORDER, Vector2.ZERO, Vector2(8, 2))


## What `row` took or lost, by icon, each amount from `step` on rounded up to a multiple of it.
func _figures(row: BattleLogRow, step: int = 1) -> Dictionary[String, String]:
	var figures: Dictionary[String, String] = {}
	for res: String in row.loot:
		if row.loot[res] != 0:
			var amount := row.loot[res] if row.loot[res] < step else (row.loot[res] + step - 1) / step * step
			figures[res] = Format.compact(-amount if row.kind == BattleLogRow.Kind.DEFENSE else amount)
	if row.units > 0:
		figures["army"] = "-%d" % row.units
	return figures


## The first of LOOT_FITS that `figures` fit the card with, by their icon; the last when none does.
func _loot_fit(figures: Dictionary[String, String]) -> Array:
	for fit: Array in LOOT_FITS:
		if _loot_width(figures, fit) <= CARD_SIZE.x - 2.0 * SIDE:
			return fit
	return LOOT_FITS[-1]


## How wide the loot's row of `figures` is by `fit`, one of LOOT_FITS.
func _loot_width(figures: Dictionary[String, String], fit: Array) -> float:
	var parts := maxi(0, figures.size() * 3 - 1)
	var width := float(fit[2]) * maxi(0, parts - 1) + float(fit[3]) * maxi(0, figures.size() - 1) + float(fit[1]) * figures.size()
	for res: String in figures:
		width += ceilf(theme.get_font("font", fit[0]).get_string_size(figures[res], HORIZONTAL_ALIGNMENT_LEFT, -1,
			theme.get_font_size("font_size", fit[0])).x)
	return width


## A button on a card, `rect` of its face: PASSes a drag to the strip, its touches heard (`heard`).
func _card_button(face: Control, text: String, variation: StringName, rect: Rect2) -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.gui_input.connect(heard.bind(button))
	face.add_child(button)
	button.position = rect.position
	button.size = rect.size
	return button


## What was attacked, or who attacked, on its ink strip across the header block's foot, turned as a build card's name
## is; one wider than NAME_MAX is cut with an ellipsis.
func _add_name(face: Control, art: TargetSheet.Art, text: String) -> void:
	var name_label := _label(face, text, &"InkCardName")
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var width := theme.get_font("font", &"InkCardName").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		theme.get_font_size("font_size", &"InkCardName")).x
	if width > NAME_MAX:
		width = NAME_MAX
		name_label.clip_text = true
		name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	name_label.offset_left = -ceilf(width / 2.0)
	name_label.offset_right = ceilf(width / 2.0)
	name_label.offset_top = NAME_TOP
	name_label.rotation_degrees = Hud.NAME_TURN
	name_label.pivot_offset_ratio = Vector2(0.5, 0.5)
	art.add_slab(name_label, Hud.INK, 0.0, Vector2.ZERO, Vector2(Hud.NAME_PAD[0], Hud.NAME_PAD[1]))


## A card's variation in the theme (Hud._make_theme) for a battle of `kind`, turned one way or, `alternate` 1,
## the other.
static func card_variation(alternate: int, kind: BattleLogRow.Kind = BattleLogRow.Kind.RAID) -> StringName:
	return StringName("%s%d" % [CARDS[kind], alternate])


## A centered row of `separation` over `rect` of `parent`.
func _row(parent: Control, rect: Rect2, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	row.position = rect.position
	row.size = rect.size
	return row


func _label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	parent.add_child(label)
	return label
