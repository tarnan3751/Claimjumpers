class_name BattleHud
extends CanvasLayer
## The attack HUD (docs/reference/hud.md, **Battle HUD**; docs/reference/battle-view.md), built in
## code in the base HUD's theme (Hud.ui_theme), in its Ink and Action look: it reads the battle
## (BattleView and its sim) and reports presses to the view; it never changes the sim itself.
##
## - Top left, a slanted caption box: the time left (seconds_left), the destruction and the three
##   stars, yellow once won and in the trough's color until.
## - Top center, a paper chip per resource: the loot taken so far, after its icon.
## - Top right: the speed button (1x, 2x: BattleView.speed) and End, which asks before it
##   surrenders.
## - Along the bottom, the deploy tray, docked across the screen's whole width: a card per unit type
##   the attacker brought, then, after an ink divider, a card per ability, in one strip that scrolls
##   sideways and fades where it is cut (Hud.StripFade). A card shows its picture (ModelPreview, the
##   unit at the attacker's level's tier) or its emblem on its header block, its name on a slanted
##   strip and how many are left on a yellow chip, and, of units that other players lent, how many of those are
##   left on a paper chip over its top edge until they are spent, the first of their type to go; a press selects it (BattleView.select_unit,
##   select_ability) or, pressed again, lets it go. The first type is selected at the start, raised
##   with a cyan border and a cyan name strip; a type run out is let go and its card turns gray.
## - When the battle ends, the result over the battle dimmed with ink: a banner, yellow for a
##   victory and red for a defeat, the stars, the destruction, the loot (kept on a defeat), a tile
##   per unit type deployed and per ability used, each with its count on a chip, and Return, which
##   leaves the battle (BattleView.leave). It fits the safe area whole: the tiles wrap.
## - A toast for a refused deploy or cast, the base's caption box with the refusal's mark
##   (ToastKind).
##
## An attack on another player (BattleView.Mode.PLAYER) shows its result at once from the battle here, a
## strip under the stars saying that it is being confirmed; settle() then sets what the server decided in
## the same places, and call_off() takes the result back when the attack does not count.
##
## A replay's HUD (BattleView.Mode.REPLAY) has no tray and asks nothing: Exit in End's place leaves at
## once, a paper plate at the bottom center says REPLAY, the result carries the same plate on its
## banner's corner, and its one button reads Back; one that did not end as its battle did says so
## under the stars (DIFFERS_TEXT).
##
## Its sounds (docs/reference/audio.md, **Battle**), through the view's Audio: a star won, the loot
## rising, each of the last ten seconds, the speed toggled, End asking, a refusal's toast, and the
## result's sting with its banner.
##
## Everything sits inside the device's safe area (Hud.safe_area); the tray and the dims reach the
## screen's edges, their content padded into it. Layout containers take no touch, so the field under
## them gets it; the panels and buttons take theirs. Text is set only when what it shows changed, on
## the view's `stepped`.

## A toast's kind, which picks its mark: the alert for a refusal, the information mark for anything
## else (Hud.TOAST_MARKS, in Hud.ToastKind's order).
enum ToastKind { INFO, REFUSAL }

## A deploy card's states, which pick its variation (Hud.deploy_variation).
const READY := 0
const SELECTED := 1
const SPENT := 2
## A deploy card, its header block, how far the selected one rises and its cyan border; the
## picture on the block, a unit's or an ability's emblem alike.
const CARD_SIZE := Vector2(112, 132)
const CARD_HEADER := 80.0
const CARD_LIFT := 8.0
const SELECTED_BORDER := 5.0
const PICTURE_SIZE := Vector2(70, 70)
## A card's name: its top, the widest it may be, the strip round it and its turn; the variations it
## tries, the widest first (spread letters, then tight, then 17 px), until one fits NAME_ROOM.
const NAME_TOP := 76.0
const NAME_ROOM := 94.0
const NAME_PAD: Array[float] = [9.0, 2.0, 9.0, 1.0]
const NAME_TURN := -2.0
const NAME_FITS: Array[StringName] = [&"DeployName", &"DeployNameTight", &"DeployNameSmall"]
## The count's chip: its text's lower right corner from the card's, the room round the text, its
## border and shadow.
const COUNT_AT := Vector2(-4, -6)
const CHIP_PAD := Vector2(7, 1)
const CHIP_BORDER := 3.0
const CHIP_SHADOW := Vector2(3, 3)
## The chip of a type's units that others gave: its text's upper left corner from the card's, over its top
## edge (as far as the strip has room for with the card raised) and past its left one, into the gap between two cards,
## so that it covers no more than a corner of the picture's head; and the room round it.
const LENT_AT := Vector2(-3, -4)
const LENT_PAD := Vector2(6, 2)
## The tray's cards: between two, the room round them in the strip (left, top, right, bottom: the
## raised card and the bursts above, the shadows and turns below), the divider between the units
## and the abilities.
const CARD_GAP := 12
const TRAY_ROOM: Array[int] = [18, 14, 18, 12]
const DIVIDER := 4
## A star in the status box.
const STAR_SIZE := Vector2(34, 34)
## A resource's icon on a loot chip, at the top and on the result.
const LOOT_ICON := Vector2(28, 28)
const RESULT_LOOT_ICON := Vector2(34, 34)
## The result: the panel's width at most, the banner (its turn, and how far the slab behind it
## lies), the stars (each, the gap between, the middle one's rise and scale), the unwon stars' dim
## violet, the tiles (their picture or emblem, their turns, the gap between
## and before the abilities), the chip's reach past a tile's corner, Return.
const RESULT_WIDTH := 780.0
const BANNER_SIZE := Vector2(560, 84)
const BANNER_TURN := -2.0
const BANNER_SLAB := Vector2(9, 9)
const RESULT_STAR := 80.0
const STAR_GAP_PX := 16.0
const STAR_RISE := 10.0
const STAR_SCALE := 1.14
const UNWON := Color("3b3480")
const TILE_SIZE := Vector2(72, 72)
const TILE_PICTURE := Vector2(60, 60)
## An ability's picture on a result tile: smaller than a unit's, since an emblem's picture reaches past
## its square (HudIcon.EMBLEM_GROW) where a unit's stops at its rect, so it keeps inside the tile's paper
## as a unit's does, about as large.
const TILE_EMBLEM := Vector2(48, 48)
const TILE_TURNS: Array[float] = [-2.0, 1.5]
const TILE_GAP := 14
const ABILITY_GAP := 12
const TILE_CHIP_REACH := Vector2(8, 8)
## The room between the banner, the lines and Return, and between two lines.
const RESULT_GAP := 10
const LINES_GAP := 8
const RETURN_SIZE := Vector2(300, 72)
## A replay's plate: its mark, how far up it stands from the safe area's bottom, and where its center
## lies from the result banner's top left corner.
const REPLAY_MARK := Vector2(30, 30)
const REPLAY_BOTTOM := 20.0
const REPLAY_ON_BANNER := Vector2(26, 8)
## What a replay that did not end as its battle did says on a strip under the stars, and the room between
## the result's lines when it has the strip: a little less than the usual (RESULT_GAP, LINES_GAP), so that
## its tallest card, two rows of tiles, still fits a phone's safe area.
const NOTE_GAP := 4
const DIFFERS_TEXT := "Replay doesn't match the original battle"
## What the same strip says of an attack on a player until the server has answered (settle, call_off).
const CONFIRMING_TEXT := "Confirming result..."
## The dim behind the End confirmation and the result, which takes every touch while it shows: the
## ink at 55 %, so the field does not compete with the question.
const BACKDROP := Color(Hud.INK, 0.55)
const KEEP_SIZE := Vector2(220, 72)
const CONFIRM_END_SIZE := Vector2(200, 72)
const SPEED_SIZE := Vector2(96, 64)
const END_SIZE := Vector2(140, 64)
## Between speed and End, so a miss on the toggle does not land on End.
const END_GAP := 24
## The time left from which each second ticks (timer_warning), and between two stars won at once.
const WARNING_SECONDS := 10
const STAR_GAP := 0.15
## The refused deploys' toasts. A card run out is let go on the next refresh, so a tap never meets
## `none_left`; a smear can, when a frame steps several ticks and the type runs out between two
## of them, before the refresh: that is the toast it keeps.
const CAST_TEXT := {
	BattleSim.ERR_BLOCKED: "Can't cast there",
	BattleSim.ERR_NONE_LEFT: "None of those left",
}
const DEPLOY_TEXT := {
	BattleSim.ERR_BLOCKED: "Can't deploy there",
	BattleSim.ERR_NONE_LEFT: "None of those left",
}

var _view: BattleView
var _catalog: Catalog
var _preview: ModelPreview
var _root: Control
var _fitted: Rect2 = Rect2()
var _timer: Label
var _destruction: Label
var _stars: Array[HudIcon] = []
var _loot: Dictionary[String, Label] = {}
var _speed_button: Button
var _end_button: Button
## The tray, its inset into the safe area, its strip and the strip's fade.
var _bar: PanelContainer
var _tray_inset: MarginContainer
var _scroll: ScrollContainer
var _fade: Hud.StripFade
var _cards: Dictionary[String, DeployCard] = {}
## Each type's picture key (ModelPreview.unit_key).
var _keys: Dictionary[String, String] = {}
## A replay's plate at the bottom center; null in any other battle.
var _replay_plate: Control
## The abilities' part of the tray: the divider and their cards.
var _ability_bar: HBoxContainer
var _ability_cards: Dictionary[String, DeployCard] = {}
## A spent card's picture or emblem: grayed (the locked build cards' shader).
var _locked: ShaderMaterial
var _confirm: PanelContainer
var _confirm_backdrop: ColorRect
var _keep_button: Button
var _confirm_end_button: Button
## The result: the dim over the screen, the safe area in it, the panel, its banner and title, what
## lies between the banner and Return, the tiles' counts by unit type or ability.
var _result_dim: ColorRect
var _result_area: Control
var _result: PanelContainer
var _banner: Banner
var _result_title: Label
var _result_lines: VBoxContainer
var _result_tiles: Dictionary[String, Label] = {}
var _return_button: Button
## What of the result is set again once the server has answered: the stars, the destruction, the loot's
## heading and amounts (null and none for "No loot"), the army's heading and its tiles, and the strip.
var _star_row: ResultStars
var _result_pct: Label
var _loot_heading: Label
var _result_loot: Dictionary[String, Label] = {}
var _army_heading: Label
var _army: Control
var _note: PanelContainer
var _note_words: Label
## Why the attack counts for nothing, "" while it does (call_off).
var _called_off: String = ""
var _toast: PanelContainer
var _toast_mark: HudIcon
var _toast_label: Label
var _toast_tween: Tween
## What the top bar shows now, so text changes only when it does.
var _shown_seconds: int = -1
var _shown_pct: int = -1
var _shown_stars: int = -1
var _shown_loot: Dictionary[String, int] = {}
var _shown_falls: int = -1


## A deploy card's parts, and what it shows now.
class DeployCard:
	var button: Button
	## The card's content, turned with the card, raised with it when selected.
	var face: Control
	var art: DeployArt
	## The unit's picture (a TextureRect) or the ability's emblem (a HudIcon).
	var picture: Control
	var title: Label
	var count: Label
	## How many are left of the units others gave, the first to be deployed; null for none, hidden once they are gone. `brought` and
	## `lent` are how many there were of the type, and of those.
	var lent_left: Label
	var brought: int = 0
	var lent: int = 0
	## Its header's color and which way it turns (0 or 1).
	var tint: Color
	var alternate: int = 0
	var left: int = -1
	var selected: bool = false


## What a deploy card draws over its picture, as one triangle array (HudIcon.Pen): the name's
## slanted strip (ink, cyan when selected, the dark strip when spent), the count's yellow chip and, while any is left
## of the units others gave, a paper one.
## Redrawn when its labels are laid out or its state changes, never per frame.
class DeployArt:
	extends Control

	var title: Label
	var count: Label
	var lent: Label
	var strip: Color = Hud.INK

	func _draw() -> void:
		var pen := HudIcon.Pen.new()
		var pad := BattleHud.NAME_PAD
		InkBox.slab(pen, _place_of(title), Rect2(Vector2.ZERO, title.size).grow_individual(pad[0], pad[1], pad[2],
			pad[3]), Hud.SLANT, strip, BattleHud.CHIP_BORDER if strip == Hud.ACCENT else 0.0, Vector2.ZERO)
		var chip := BattleHud.CHIP_PAD
		InkBox.slab(pen, _place_of(count), Rect2(Vector2.ZERO, count.size).grow_individual(chip.x, chip.y, chip.x,
			chip.y), Hud.SLANT, Hud.GOLD, BattleHud.CHIP_BORDER, BattleHud.CHIP_SHADOW)
		if lent != null and lent.visible:
			var room := BattleHud.LENT_PAD
			InkBox.slab(pen, _place_of(lent), Rect2(Vector2.ZERO, lent.size).grow_individual(room.x, room.y, room.x, room.y),
				Hud.SLANT, Hud.PAPER, BattleHud.CHIP_BORDER, BattleHud.CHIP_SHADOW)
		pen.draw(self)

	func _place_of(control: Control) -> Transform2D:
		return get_global_transform().affine_inverse() * control.get_global_transform()


## The result's banner: the slab behind it in its ink rim and its face (the theme's
## BattleBannerVictory or BattleBannerDefeat), drawn as one triangle array.
class Banner:
	extends Control

	var victory: bool = true

	func _draw() -> void:
		var variation := &"BattleBannerVictory" if victory else &"BattleBannerDefeat"
		var pen := HudIcon.Pen.new()
		var rect := Rect2(Vector2.ZERO, size)
		var slab := get_theme_stylebox(&"slab", variation) as InkBox
		var rim := slab.copy()
		rim.fill = Hud.INK
		rim.paint(pen, rect.grow(Hud.BORDER_BIG))
		slab.paint(pen, rect)
		(get_theme_stylebox(&"face", variation) as InkBox).paint(pen, rect)
		pen.draw(self)


## The result's three stars as one triangle array: stickers, each with its hard shadow, in the star's
## own yellow once won and the dim violet until, the middle one raised and larger.
class ResultStars:
	extends Control

	var won: int = 0

	func _draw() -> void:
		var pen := HudIcon.Pen.new()
		var side := BattleHud.RESULT_STAR
		var left := (size.x - 3.0 * side - 2.0 * BattleHud.STAR_GAP_PX) / 2.0
		for k: int in 3:
			var across := side * (BattleHud.STAR_SCALE if k == 1 else 1.0)
			var lift := BattleHud.STAR_RISE if k == 1 else 0.0
			var center := Vector2(left + side / 2.0 + k * (side + BattleHud.STAR_GAP_PX),
				size.y / 2.0 + BattleHud.STAR_RISE / 2.0 - lift)
			var rect := Rect2(center - Vector2.ONE * across / 2.0, Vector2.ONE * across)
			HudIcon.paint(pen, "star", rect, Color.TRANSPARENT if k < won else BattleHud.UNWON)
		pen.draw(self)


## The result's tiles' paper boxes, as one triangle array under their pictures: each turned with its
## tile, an ink border and a hard shadow. Redrawn when the tiles are laid out.
class TileArt:
	extends Control

	var tiles: Array[Control] = []

	func _draw() -> void:
		var pen := HudIcon.Pen.new()
		for tile: Control in tiles:
			var place := get_global_transform().affine_inverse() * tile.get_global_transform()
			InkBox.slab(pen, place, Rect2(Vector2.ZERO, tile.size), 0.0, Hud.PAPER, Hud.BORDER, Hud.SHADOW_SMALL)
		pen.draw(self)


## Call once, before adding to the tree: the HUD of `view`'s battle on `catalog`, in `theme` (the
## base HUD's), its pictures from `preview` (the base HUD's ModelPreview).
func setup(catalog: Catalog, theme: Theme, preview: ModelPreview, view: BattleView) -> void:
	_catalog = catalog
	_preview = preview
	_view = view
	_locked = ShaderMaterial.new()
	_locked.shader = Hud.LOCKED_SHADER
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = theme
	add_child(_root)
	_build_top()
	_find_pictures()
	_build_toast()
	if _is_replay():
		_build_replay_plate()
	else:
		_build_tray()
	_build_confirm()
	_build_result()
	view.stepped.connect(_refresh)
	view.ended.connect(_show_result)
	view.deploy_failed.connect(_on_deploy_failed)
	view.cast_failed.connect(_on_cast_failed)
	preview.rendered.connect(_on_rendered)
	var keys := PackedStringArray()
	for unit: String in _keys:
		keys.append(_keys[unit])
	preview.request(keys)
	preview.run(true)
	for unit: String in _cards:
		(_cards[unit].picture as TextureRect).texture = preview.texture_of(_keys[unit])
	if not _is_replay():
		var first := view.units_brought()
		_select(first[0] if not first.is_empty() else "")
	_refresh()


func _is_replay() -> bool:
	return _view.mode == BattleView.Mode.REPLAY


## An attack on another player, whose result the server has the last word on.
func _is_attack() -> bool:
	return _view.mode == BattleView.Mode.PLAYER


func _ready() -> void:
	get_viewport().size_changed.connect(_fit)
	_fit()


# --- Queries for the harness ------------------------------------------------------

func card(unit: String) -> Button:
	return _cards[unit].button


## An ability's card in the tray, and its count left.
func ability_card(ability: String) -> Button:
	return _ability_cards[ability].button


func ability_count(ability: String) -> String:
	return _ability_cards[ability].count.text


## A deploy card's count left, "×40".
func card_count(unit: String) -> String:
	return _cards[unit].count.text


## What a deploy card says is left of the units others gave, "3 ALLIED"; "" with none.
func card_lent(unit: String) -> String:
	var lent := _cards[unit].lent_left
	return lent.text if lent != null and lent.visible else ""


## A deploy card's picture, null until rendered (always, headless).
func card_picture(unit: String) -> Texture2D:
	return (_cards[unit].picture as TextureRect).texture


## Whether a unit type's or an ability's card shows selected (raised, cyan), and whether spent
## (gray, none left).
func is_card_selected(id: String) -> bool:
	return _card_of(id).selected


func is_card_spent(id: String) -> bool:
	return _card_of(id).left == 0


func timer_text() -> String:
	return _timer.text


## The destruction, as "41%".
func destruction_text() -> String:
	return _destruction.text


## Stars won in the top panel: those in their own colors, as a star not won is tinted.
func stars_lit() -> int:
	var lit := 0
	for star: HudIcon in _stars:
		lit += 1 if star.tint.a == 0.0 else 0
	return lit


func speed_button() -> Button:
	return _speed_button


func end_button() -> Button:
	return _end_button


func is_confirm_open() -> bool:
	return _confirm_backdrop.visible


## The confirmation's End battle and Keep fighting.
func confirm_end_button() -> Button:
	return _confirm_end_button


func keep_button() -> Button:
	return _keep_button


func is_result_open() -> bool:
	return _result_dim.visible


## The result's title, then every text under the banner in order (the destruction, the headings,
## the loot's amounts or "No loot", each tile's count).
func result_lines() -> PackedStringArray:
	var lines := PackedStringArray([_result_title.text])
	for label: Node in _result_lines.find_children("*", "Label", true, false):
		lines.append((label as Label).text)
	return lines


## The result's tiles: each unit type deployed and ability used, with its count's text ("×40").
func result_tiles() -> Dictionary[String, String]:
	var tiles: Dictionary[String, String] = {}
	for id: String in _result_tiles:
		tiles[id] = _result_tiles[id].text
	return tiles


## The strip under the result's stars, null without one, and its words, "" without.
func result_note() -> Control:
	return _note


func result_note_text() -> String:
	return _note_words.text if _note != null else ""


## The result's panel; the dim behind it; what lies between its banner and Return.
func result_panel() -> Control:
	return _result


func result_dim() -> Control:
	return _result_dim


func result_content() -> Control:
	return _result_lines


func return_button() -> Button:
	return _return_button


## A replay's plate at the bottom center, null in any other battle.
func replay_plate() -> Control:
	return _replay_plate


## The deploy tray, across the screen's bottom; null in a replay, which has none.
func deploy_bar() -> Control:
	return _bar


## The abilities' part of the tray: its divider and their cards (hidden when none is brought).
func ability_bar() -> Control:
	return _ability_bar


## The tray's strip, and whether its fade shows at the left edge (`left`) or at the right.
func tray_strip() -> ScrollContainer:
	return _scroll


func tray_fade(left: bool) -> bool:
	return _fade.shows(left)


## The toast's text while it shows; "" once it has faded.
func toast_text() -> String:
	return _toast_label.text if _toast.visible else ""


# --- Building -----------------------------------------------------------------------

## The time, destruction and stars in a caption box at the top left; the loot's chips at the top
## center; speed and End at the top right.
func _build_top() -> void:
	var left := PanelContainer.new()
	left.theme_type_variation = &"BattlePanel"
	left.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(left)
	left.set_anchors_preset(Control.PRESET_TOP_LEFT)
	# Clear of the safe area's edge by the slant's lean at the box's foot.
	left.offset_left = Hud.MARGIN + 10
	left.offset_top = Hud.MARGIN
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 0)
	left.add_child(column)
	_timer = _label(column, "", &"BattleFigure")
	var destruction := _row(column, 6)
	destruction.alignment = BoxContainer.ALIGNMENT_BEGIN
	_destruction = _label(destruction, "", &"BattleFigure")
	_label(destruction, "destruction", &"BattleDim").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var stars := _row(column, 4)
	stars.alignment = BoxContainer.ALIGNMENT_BEGIN
	for k: int in 3:
		var star := HudIcon.new()
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star.custom_minimum_size = STAR_SIZE
		star.tint = Hud.TROUGH
		star.show_icon("star")
		stars.add_child(star)
		_stars.append(star)

	var loot := HBoxContainer.new()
	loot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loot.add_theme_constant_override("separation", 14)
	_root.add_child(loot)
	loot.set_anchors_preset(Control.PRESET_CENTER_TOP)
	loot.grow_horizontal = Control.GROW_DIRECTION_BOTH
	loot.offset_top = Hud.MARGIN
	for res: String in _catalog.resources:
		_loot[res] = _loot_chip(loot, res, "0", LOOT_ICON, &"BattleAmount")
		_shown_loot[res] = 0
	loot.visible = not _view.war

	var buttons := HBoxContainer.new()
	buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buttons.add_theme_constant_override("separation", END_GAP)
	_root.add_child(buttons)
	buttons.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	buttons.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	buttons.offset_right = -Hud.MARGIN - Hud.SHADOW_BIG.x
	buttons.offset_left = buttons.offset_right
	buttons.offset_top = Hud.MARGIN
	_speed_button = _button("1x", SPEED_SIZE, &"BattleBarButton")
	_speed_button.pressed.connect(_on_speed)
	buttons.add_child(_speed_button)
	# A replay costs nothing to leave, so its Exit asks nothing.
	_end_button = _button("Exit" if _is_replay() else "End", END_SIZE, &"EndButton")
	_end_button.pressed.connect(_view.leave if _is_replay() else _on_end)
	buttons.add_child(_end_button)


## Each unit type brought's picture (_keys), at the attacker's level's tier: the tray's and the
## result's.
func _find_pictures() -> void:
	var levels: Dictionary = (_view.battle_setup.get("attacker", {}) as Dictionary).get("unit_levels", {})
	for unit: String in _view.units_brought():
		var level := clampi(BattleMath.whole(levels.get(unit, 1)), 1, _catalog.unit_max_level(unit))
		_keys[unit] = ModelPreview.unit_key(unit, UnitModels.tier_of(_catalog, unit, level))


## A replay's plate where the tray would be, so its absence is explained: it takes no touch.
func _build_replay_plate() -> void:
	_replay_plate = _plate(_root)
	_replay_plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_replay_plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_replay_plate.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_replay_plate.offset_top = -REPLAY_BOTTOM
	_replay_plate.offset_bottom = -REPLAY_BOTTOM


## A paper plate in `parent` reading REPLAY after the clock (ReplayPlate).
func _plate(parent: Control) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.theme_type_variation = &"ReplayPlate"
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(plate)
	var row := _row(plate, 8)
	var mark := HudIcon.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.custom_minimum_size = REPLAY_MARK
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mark.show_icon("clock")
	row.add_child(mark)
	_label(row, "Replay", &"ReplayText")
	return plate


## The deploy tray, docked across the screen's bottom edge: a card per unit type brought, in sorted
## order, then the abilities' divider and a card per ability brought (above 0), in the catalog's
## order, in one strip that scrolls and fades at a cut edge.
func _build_tray() -> void:
	_bar = PanelContainer.new()
	_bar.theme = _root.theme
	_bar.theme_type_variation = &"BattleBar"
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_bar)
	_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_bar.offset_left = 0.0
	_bar.offset_right = 0.0
	_bar.offset_top = 0.0
	_bar.offset_bottom = 0.0
	_tray_inset = MarginContainer.new()
	_tray_inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.add_child(_tray_inset)
	# The strip and its fade, one over the other.
	var strip := MarginContainer.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tray_inset.add_child(strip)
	_scroll = ScrollContainer.new()
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.custom_minimum_size = Vector2(0, TRAY_ROOM[1] + CARD_SIZE.y + TRAY_ROOM[3])
	strip.add_child(_scroll)
	var room := MarginContainer.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.add_theme_constant_override("margin_left", TRAY_ROOM[0])
	room.add_theme_constant_override("margin_top", TRAY_ROOM[1])
	room.add_theme_constant_override("margin_right", TRAY_ROOM[2])
	room.add_theme_constant_override("margin_bottom", TRAY_ROOM[3])
	_scroll.add_child(room)
	var row := _row(room, CARD_GAP)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	_fade = Hud.StripFade.new()
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade.scroll = _scroll
	_fade.panel = _bar
	strip.add_child(_fade)
	var bar := _scroll.get_h_scroll_bar()
	bar.value_changed.connect(func(_value: float) -> void: _fade.check())
	bar.changed.connect(_fade.check)
	var units := _view.units_brought()
	for i: int in units.size():
		var unit := units[i]
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_cards[unit] = _card(row, i % 2, MaterialKit.ARMY, picture, PICTURE_SIZE, _catalog.unit_name(unit),
			_on_card.bind(unit))
		_add_lent(_cards[unit], unit)
	_ability_bar = _row(row, CARD_GAP)
	_ability_bar.alignment = BoxContainer.ALIGNMENT_BEGIN
	var divider := ColorRect.new()
	divider.color = Hud.INK
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	divider.custom_minimum_size = Vector2(DIVIDER, 0)
	divider.visible = not units.is_empty()
	_ability_bar.add_child(divider)
	var abilities := _view.abilities_brought()
	for i: int in abilities.size():
		var ability := abilities[i]
		var glyph := HudIcon.new()
		Hud.show_ability_glyph(glyph, _catalog, ability)
		_ability_cards[ability] = _card(_ability_bar, (units.size() + i) % 2,
			Hud.ABILITY_COLORS.get(_catalog.ability_effect(ability), MaterialKit.ARMY), glyph, PICTURE_SIZE,
			_catalog.ability_name(ability), _on_ability_card.bind(ability))
	_ability_bar.visible = not abilities.is_empty()


## A deploy card in `row`, turned one way or, `alternate`, the other: a button CARD_SIZE calling
## `pressed`, `picture` `picture_size` big centered on its header block of `tint`, its name on a
## strip across the block's foot (in the widest of NAME_FITS that fits) and its count on a chip at
## the lower right; what it draws over the picture is one DeployArt. PASS, as the HUD's cards, so a
## drag on a card scrolls the strip; its content takes no touch and sinks with the card.
func _card(row: Control, alternate: int, tint: Color, picture: Control, picture_size: Vector2, title: String,
		pressed: Callable) -> DeployCard:
	var card := DeployCard.new()
	card.tint = tint
	card.alternate = alternate
	card.button = _button("", CARD_SIZE, Hud.deploy_variation(tint, READY, alternate))
	card.button.mouse_filter = Control.MOUSE_FILTER_PASS
	card.button.pressed.connect(pressed)
	row.add_child(card.button)
	var body := Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.button.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.button.draw.connect(Hud._sink.bind(card.button, body, Hud.SHADOW_CARD.x))
	card.face = Control.new()
	card.face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(card.face)
	card.face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.face.rotation_degrees = Hud.CARD_TURNS[alternate]
	card.face.pivot_offset_ratio = Vector2(0.5, 0.5)
	card.picture = picture
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = Vector2((CARD_SIZE.x - picture_size.x) / 2.0,
		Hud.BORDER + (CARD_HEADER - picture_size.y) / 2.0)
	picture.size = picture_size
	card.face.add_child(picture)
	card.art = DeployArt.new()
	card.art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.face.add_child(card.art)
	card.art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	card.title = Label.new()
	card.title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.title.text = title
	var width := NAME_ROOM
	for fit: StringName in NAME_FITS:
		card.title.theme_type_variation = fit
		width = _text_width(title, fit)
		if width <= NAME_ROOM:
			break
	# A name too wide even at 17 px (none shipped is) is cut with an ellipsis, never past its strip.
	if width > NAME_ROOM:
		width = NAME_ROOM
		card.title.clip_text = true
		card.title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	card.face.add_child(card.title)
	card.title.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.title.offset_left = -ceilf(width / 2.0)
	card.title.offset_right = ceilf(width / 2.0)
	card.title.offset_top = NAME_TOP
	card.title.rotation_degrees = NAME_TURN
	card.title.pivot_offset_ratio = Vector2(0.5, 0.5)
	card.title.resized.connect(card.art.queue_redraw)
	card.art.title = card.title

	card.count = Label.new()
	card.count.theme_type_variation = &"DeployCount"
	card.face.add_child(card.count)
	card.count.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	card.count.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	card.count.grow_vertical = Control.GROW_DIRECTION_BEGIN
	card.count.offset_left = COUNT_AT.x
	card.count.offset_right = COUNT_AT.x
	card.count.offset_top = COUNT_AT.y
	card.count.offset_bottom = COUNT_AT.y
	card.count.resized.connect(card.art.queue_redraw)
	card.art.count = card.count
	return card


## A deploy card's chip of the units others gave, when there are any of the type.
func _add_lent(card: DeployCard, unit: String) -> void:
	card.lent = _view.units_lent(unit)
	if card.lent == 0:
		return
	card.brought = _view.sim.left_to_deploy(unit)
	card.lent_left = Label.new()
	card.lent_left.theme_type_variation = &"DeployLent"
	card.lent_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.lent_left.position = LENT_AT
	card.face.add_child(card.lent_left)
	card.lent_left.resized.connect(card.art.queue_redraw)
	card.art.lent = card.lent_left


## The width of `text` in the label variation `variation`, measured with the theme's fonts.
func _text_width(text: String, variation: StringName) -> float:
	var theme := _root.theme
	return theme.get_font("font", variation).get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		theme.get_font_size("font_size", variation)).x


## End's question on the floating panel, centered: Keep fighting or End battle.
func _build_confirm() -> void:
	# Over the whole screen, not the safe area's root, so no touch beside the panel reaches the
	# field: a tap there would deploy, a drag smear or pan.
	_confirm_backdrop = ColorRect.new()
	_confirm_backdrop.color = BACKDROP
	_confirm_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_backdrop.theme = _root.theme
	_confirm_backdrop.visible = false
	add_child(_confirm_backdrop)
	_confirm_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_confirm = PanelContainer.new()
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_backdrop.add_child(_confirm)
	_confirm.set_anchors_preset(Control.PRESET_CENTER)
	_confirm.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_confirm.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 18)
	_confirm.add_child(column)
	_label(column, "End the battle?", &"BattleTitle").horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var buttons := _row(column, 24)
	_keep_button = _button("Keep fighting", KEEP_SIZE, &"ConfirmButton")
	_keep_button.pressed.connect(func() -> void: _confirm_backdrop.hide())
	buttons.add_child(_keep_button)
	_confirm_end_button = _button("End battle", CONFIRM_END_SIZE, &"EndButton")
	_confirm_end_button.pressed.connect(_on_confirm_end)
	buttons.add_child(_confirm_end_button)


## The result, shown when the battle ends (_show_result): the dim over the whole screen, which takes
## every touch, and on it, centered in the safe area, the floating panel: the banner, what
## _show_result fills, and Return at its foot.
func _build_result() -> void:
	_result_dim = ColorRect.new()
	_result_dim.color = BACKDROP
	_result_dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_dim.theme = _root.theme
	_result_dim.visible = false
	add_child(_result_dim)
	_result_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_result_area = Control.new()
	_result_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_dim.add_child(_result_area)
	_result = PanelContainer.new()
	_result.mouse_filter = Control.MOUSE_FILTER_STOP
	_result_area.add_child(_result)
	_result.set_anchors_preset(Control.PRESET_CENTER)
	_result.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", RESULT_GAP)
	_result.add_child(column)
	_banner = Banner.new()
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.custom_minimum_size = BANNER_SIZE
	_banner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(_banner)
	_result_title = _label(_banner, "", &"BattleBanner")
	_result_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_result_title.rotation_degrees = BANNER_TURN
	_result_title.pivot_offset_ratio = Vector2(0.5, 0.5)
	_result_lines = VBoxContainer.new()
	_result_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_lines.add_theme_constant_override("separation", LINES_GAP)
	column.add_child(_result_lines)
	if _is_replay():
		var plate := _plate(_banner)
		plate.grow_horizontal = Control.GROW_DIRECTION_BOTH
		plate.grow_vertical = Control.GROW_DIRECTION_BOTH
		plate.offset_left = REPLAY_ON_BANNER.x
		plate.offset_right = REPLAY_ON_BANNER.x
		plate.offset_top = REPLAY_ON_BANNER.y
		plate.offset_bottom = REPLAY_ON_BANNER.y
	_return_button = _button("Back" if _is_replay() else "Return to base", RETURN_SIZE, &"CommitButton")
	_return_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_return_button.pressed.connect(func() -> void: _view.leave())
	column.add_child(_return_button)


## Top center, under the top bar's parts: the base's toast, a yellow caption box with its kind's
## mark; it takes no touch and hides once faded.
func _build_toast() -> void:
	_toast = PanelContainer.new()
	_toast.theme_type_variation = &"ToastPanel"
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_toast.rotation_degrees = Hud.TOAST_TURN
	_toast.pivot_offset_ratio = Vector2(0.5, 0.5)
	_root.add_child(_toast)
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 96
	_toast.offset_bottom = 96
	var row := _row(_toast, 10)
	_toast_mark = HudIcon.new()
	_toast_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_mark.custom_minimum_size = Hud.TOAST_MARK
	_toast_mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_toast_mark)
	_toast_label = _label(row, "", &"ToastText")
	_toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


# --- Refresh ------------------------------------------------------------------------

## The top bar and the cards' counts, text set only where it changed.
func _refresh() -> void:
	var sim := _view.sim
	var seconds := sim.seconds_left()
	if seconds != _shown_seconds:
		if seconds > 0 and seconds <= WARNING_SECONDS and not sim.is_over():
			_view.audio.play(&"timer_warning", 0.0)
		_shown_seconds = seconds
		_timer.text = "%d:%02d" % [seconds / 60, seconds % 60]
		_fit()
	var pct := sim.destruction_pct()
	if pct != _shown_pct:
		_shown_pct = pct
		_destruction.text = "%d%%" % pct
	var stars := sim.stars()
	if stars != _shown_stars:
		for k: int in range(maxi(_shown_stars, 0), stars):
			_view.audio.schedule(&"star_earned", STAR_GAP * (k - maxi(_shown_stars, 0)), 0.0)
		_shown_stars = stars
		for k: int in _stars.size():
			var tint := Color.TRANSPARENT if k < stars else Hud.TROUGH
			if _stars[k].tint != tint:
				_stars[k].tint = tint
				_stars[k].queue_redraw()
	# The loot moves only when a building falls, and BattleSim.loot() builds a dictionary, so it
	# is read only then.
	if _view.falls() != _shown_falls:
		_shown_falls = _view.falls()
		var loot := sim.loot()
		for res: String in _catalog.resources:
			var amount: int = loot.get(res, 0)
			if amount != _shown_loot[res]:
				if amount > _shown_loot[res]:
					_view.audio.play(&"loot_tick", 0.04)
				_shown_loot[res] = amount
				_loot[res].text = Format.short(amount)
	for unit: String in _cards:
		var left := sim.left_to_deploy(unit)
		if left != _cards[unit].left:
			_set_left(_cards[unit], left)
			if left == 0 and _view.deploy_unit == unit:
				_select("")
	for ability: String in _ability_cards:
		var uses := sim.left_to_use(ability)
		if uses != _ability_cards[ability].left:
			_set_left(_ability_cards[ability], uses)
			if uses == 0 and _view.cast_ability == ability:
				_select_ability("")


## A card's count left: its chip's text, and the gray look once none is.
func _set_left(card: DeployCard, left: int) -> void:
	var spent := left == 0 or card.left == 0
	card.left = left
	card.count.text = "×%d" % left
	if card.lent_left != null and card.lent_left.visible:
		var lent := maxi(0, card.lent - (card.brought - left))
		card.lent_left.text = "%d ALLIED" % lent
		if lent == 0:
			card.lent_left.hide()
			card.art.queue_redraw()
	if spent:
		_show_card(card)


## A card's look for its state: its variation (ready, selected and raised, or spent and gray), its
## content raised with it, its picture grayed when spent, its name strip's color and its name's.
func _show_card(card: DeployCard) -> void:
	var spent := card.left == 0
	var state := SPENT if spent else (SELECTED if card.selected else READY)
	card.button.theme_type_variation = Hud.deploy_variation(card.tint, state, card.alternate)
	card.face.offset_top = Hud.CARD_DROP * card.alternate - (CARD_LIFT if state == SELECTED else 0.0)
	card.face.offset_bottom = card.face.offset_top
	card.picture.material = _locked if spent else null
	card.art.strip = Hud.DARK_STRIP if spent else (Hud.ACCENT if state == SELECTED else Hud.INK)
	card.title.add_theme_color_override("font_color", Hud.INK if state == SELECTED else Hud.TEXT)
	card.art.queue_redraw()


func _show_result(result: Dictionary) -> void:
	_refresh()
	_confirm_backdrop.hide()
	if _is_replay():
		_replay_plate.hide()
	else:
		_bar.hide()
	_end_button.disabled = true
	_speed_button.disabled = true
	var stars := int(result.get("stars", 0))
	_view.audio.sting(&"victory" if stars > 0 and _called_off == "" else &"defeat")
	_star_row = ResultStars.new()
	_star_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_star_row.custom_minimum_size = Vector2(3.0 * RESULT_STAR * STAR_SCALE + 2.0 * STAR_GAP_PX,
		RESULT_STAR * STAR_SCALE + STAR_RISE)
	_star_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_result_lines.add_child(_star_row)
	if not _view.ended_as_fought():
		_add_note(DIFFERS_TEXT)
	elif _is_attack():
		_add_note(CONFIRMING_TEXT, &"PendingNote")
	var destruction := _row(_result_lines, 8)
	_result_pct = _label(destruction, "", &"BattleResultFigure")
	_label(destruction, "destruction", &"BattleResultDim").size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# The loot: kept on a defeat, which beside its amounts would otherwise read as a mistake; with
	# none, only "No loot", no heading. An attack on a player keeps its chips, for what the server adds, but for a war's.
	var loot: Dictionary = result.get("loot", {})
	var total := 0
	for res: String in _catalog.resources:
		total += int(loot.get(res, 0))
	if total == 0 and (_view.war or not _is_attack()):
		_label(_row(_result_lines, 0), "No loot", &"BattleNote")
	else:
		_loot_heading = _heading("")
		var chips := _row(_result_lines, 18)
		for res: String in _catalog.resources:
			_result_loot[res] = _loot_chip(chips, res, "", RESULT_LOOT_ICON, &"BattleLoot")
	_fill_result(stars, int(result.get("destruction", 0)), loot)
	var deployed: Dictionary = result.get("deployed", {})
	var used: Dictionary = result.get("abilities_used", {})
	_army_heading = _heading("")
	_show_army(deployed, used)
	if _called_off != "":
		_show_called_off()
	_result_dim.show()
	_fit_result()


## The result's figures: the banner by the stars, the destruction and the loot, "kept" on a defeat; set
## in place, so a card that shows already does not move.
func _fill_result(stars: int, destruction: int, loot: Dictionary) -> void:
	_show_banner("VICTORY" if stars > 0 else "DEFEAT", stars > 0)
	_star_row.won = stars
	_star_row.queue_redraw()
	_result_pct.text = "%d%%" % destruction
	if _loot_heading != null:
		_loot_heading.text = "LOOT" if stars > 0 else "LOOT KEPT"
	for res: String in _result_loot:
		_result_loot[res].text = "+" + Format.short(int(loot.get(res, 0)))


func _show_banner(title: String, victory: bool) -> void:
	_result_title.text = title
	_result_title.theme_type_variation = &"BattleBanner" if victory else &"BattleBannerPaper"
	_banner.victory = victory
	_banner.queue_redraw()


## The strip under the stars that says something of the whole result, in `look` (_set_note): the card's
## lines closer together for it (NOTE_GAP).
func _add_note(text: String, look: StringName = &"ReplayNote") -> void:
	(_result_lines.get_parent() as Control).add_theme_constant_override("separation", NOTE_GAP)
	_result_lines.add_theme_constant_override("separation", NOTE_GAP)
	_note = PanelContainer.new()
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row(_result_lines, 0).add_child(_note)
	_note_words = _label(_note, "", &"InkCardCostSmall")
	_set_note(text, look)


## The strip's words and look: paper while waiting (PendingNote), yellow (ReplayNote), or red (AlertNote).
## One height in all three.
func _set_note(text: String, look: StringName) -> void:
	_note.theme_type_variation = look
	_note_words.text = text
	_note_words.add_theme_color_override("font_color", Hud.TEXT if look == &"AlertNote" else Hud.INK)


## What the server made of the attack whose result shows (AttackRules' outcome, OnlineClient's
## attack_settled): its figures in place of the battle's, the league's bonus in the loot, and the points on
## the strip, which says so when the server corrected the result; the army is then the one it charged the
## base for. An attack it closed unfought, submitted too late or refused, counts for nothing but its points. A war's attack
## moves no points: the strip has the stars it added to the alliance's.
func settle(outcome: Dictionary) -> void:
	var is_war := outcome.has("war")
	var points := OnlineText.stars_gained(int(outcome["war"]["gained"])) if is_war else "%+d league points" % int(outcome["points"])
	if outcome["state"] != AttackRules.SETTLED:
		call_off(("Attack timed out: " if outcome["refused"] == "" else "Attack rejected: ") + (OnlineText.NO_STARS if is_war else points))
		return
	_fill_result(outcome["stars"], outcome["destruction"], OnlineText.banked(_catalog, outcome))
	for res: String in outcome["bonus"]:
		if int(outcome["bonus"][res]) > 0:
			_loot_heading.text = "LOOT + WIN BONUS"
	if outcome["corrected"]:
		_show_army(outcome["deployed"], outcome["abilities_used"])
	_set_note("Result updated: " + points if outcome["corrected"] else "War attack: " + points if is_war else points, &"ReplayNote")


## The attack is over and counts for nothing, for `why`, a line: in mid-battle the battle ends with it;
## under a result that shows, the result is taken back.
func call_off(why: String) -> void:
	_called_off = why
	if is_result_open():
		_show_called_off()
	else:
		_view.surrender()


func _show_called_off() -> void:
	_fill_result(0, _view.sim.destruction_pct(), {})
	_show_banner("NO RESULT", false)
	if _loot_heading != null:
		_loot_heading.text = "NO LOOT"
	if not _result_tiles.is_empty():
		_army_heading.text = "ARMY RETURNED"
	_set_note(_called_off, &"AlertNote")


## A centered heading in the result.
func _heading(text: String) -> Label:
	return _label(_row(_result_lines, 0), text, &"BattleHeading")


## The army under its heading, in the place of the one shown before, whose height it keeps.
func _show_army(deployed: Dictionary, used: Dictionary) -> void:
	var tall := 0.0
	if _army != null:
		tall = _army.size.y
		_result_lines.remove_child(_army)
		_army.queue_free()
		_army = null
	_result_tiles.clear()
	var any := not deployed.is_empty() or not used.is_empty()
	_army_heading.text = "ARMY DEPLOYED" if any else "NO UNITS DEPLOYED"
	if any or tall > 0.0:
		_army = _army_tiles(deployed, used)
		_army.custom_minimum_size.y = tall


## The result's tiles: a paper tile per unit type deployed (its picture) and then, after a small
## gap, per ability used (its emblem), each turned alternately, its count on a yellow chip at its
## lower right; in rows that wrap when they do not fit across. Their boxes are one TileArt under
## them.
func _army_tiles(deployed: Dictionary, used: Dictionary) -> Control:
	var stack := MarginContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Room for the chips reaching past the last row's corners and the tiles' shadows.
	stack.add_theme_constant_override("margin_top", 4)
	stack.add_theme_constant_override("margin_bottom", int(TILE_CHIP_REACH.y))
	_result_lines.add_child(stack)
	var art := TileArt.new()
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(art)
	var flow := HFlowContainer.new()
	flow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", TILE_GAP)
	flow.add_theme_constant_override("v_separation", TILE_GAP + int(TILE_CHIP_REACH.y))
	stack.add_child(flow)
	flow.sort_children.connect(art.queue_redraw)
	var n := 0
	for unit: String in deployed:
		var picture := TextureRect.new()
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.texture = _preview.texture_of(_keys.get(unit, ""))
		art.tiles.append(_tile(flow, unit, picture, TILE_PICTURE, int(deployed[unit]), n % 2))
		n += 1
	if n > 0 and not used.is_empty():
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size = Vector2(ABILITY_GAP, TILE_SIZE.y)
		flow.add_child(gap)
	for ability: String in used:
		var glyph := HudIcon.new()
		Hud.show_ability_glyph(glyph, _catalog, ability)
		art.tiles.append(_tile(flow, ability, glyph, TILE_EMBLEM, int(used[ability]), n % 2))
		n += 1
	return stack


## A tile in `flow` for `id`: `picture` `picture_size` big at its center, turned TILE_TURNS[`turn`],
## and its count on a chip at its lower right corner; returns the turned tile, whose box TileArt
## draws.
func _tile(flow: Control, id: String, picture: Control, picture_size: Vector2, count: int, turn: int) -> Control:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = TILE_SIZE
	flow.add_child(holder)
	var tile := Control.new()
	tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(tile)
	tile.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tile.rotation_degrees = TILE_TURNS[turn]
	tile.pivot_offset_ratio = Vector2(0.5, 0.5)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.position = (TILE_SIZE - picture_size) / 2.0
	picture.size = picture_size
	tile.add_child(picture)
	var chip := PanelContainer.new()
	chip.theme_type_variation = &"BattleTileChip"
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(chip)
	chip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.grow_vertical = Control.GROW_DIRECTION_BEGIN
	chip.offset_left = TILE_CHIP_REACH.x
	chip.offset_right = TILE_CHIP_REACH.x
	chip.offset_top = TILE_CHIP_REACH.y
	chip.offset_bottom = TILE_CHIP_REACH.y
	_result_tiles[id] = _label(chip, "×%d" % count, &"BattleTileCount")
	return tile


# --- Presses --------------------------------------------------------------------------

func _on_card(unit: String) -> void:
	if _view.sim.is_over():
		return
	_select("" if _view.deploy_unit == unit else unit)


## Selects `unit` in the view and on its card, "" for none.
func _select(unit: String) -> void:
	if unit != "" and _view.sim.left_to_deploy(unit) == 0:
		unit = ""
	_view.select_unit(unit)
	_highlight()


## Selects `ability` to cast, "" for none: the unit type is let go (BattleView.select_ability).
func _select_ability(ability: String) -> void:
	if ability != "" and _view.sim.left_to_use(ability) == 0:
		ability = ""
	_view.select_ability(ability)
	_highlight()


func _on_ability_card(ability: String) -> void:
	if _view.sim.is_over():
		return
	_select_ability("" if _view.cast_ability == ability else ability)


## The selected card, unit or ability, raised with its cyan border and strip; the others as they
## are.
func _highlight() -> void:
	for unit: String in _cards:
		_mark(_cards[unit], unit == _view.deploy_unit)
	for ability: String in _ability_cards:
		_mark(_ability_cards[ability], ability == _view.cast_ability)


func _mark(card: DeployCard, on: bool) -> void:
	if card.selected != on:
		card.selected = on
		_show_card(card)


## A unit type's or an ability's card.
func _card_of(id: String) -> DeployCard:
	return _cards[id] if _cards.has(id) else _ability_cards[id]


func _on_speed() -> void:
	var at := BattleView.SPEEDS.find(_view.speed)
	_view.speed = BattleView.SPEEDS[(at + 1) % BattleView.SPEEDS.size()]
	_speed_button.text = "%dx" % _view.speed
	_view.audio.play(&"speed_toggle", 0.0)


func _on_end() -> void:
	if not _view.sim.is_over():
		_confirm_backdrop.show()
		_view.audio.play(&"confirm_open", 0.0)


func _on_confirm_end() -> void:
	_confirm_backdrop.hide()
	_view.surrender()


func _on_deploy_failed(error: String) -> void:
	if DEPLOY_TEXT.has(error):
		_show_toast(DEPLOY_TEXT[error], ToastKind.REFUSAL)


func _on_cast_failed(error: String) -> void:
	if CAST_TEXT.has(error):
		_show_toast(CAST_TEXT[error], ToastKind.REFUSAL)


func _show_toast(text: String, kind: ToastKind = ToastKind.INFO) -> void:
	if kind == ToastKind.REFUSAL:
		_view.audio.play(&"ui_denied", 0.0)
	_toast_mark.show_icon(Hud.TOAST_MARKS[kind])
	_toast_label.text = text
	_toast.modulate.a = 1.0
	_toast.show()
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5).set_delay(1.0)
	_toast_tween.tween_callback(_toast.hide)


func _on_rendered(key: String, texture: Texture2D) -> void:
	for unit: String in _cards:
		if _keys[unit] == key:
			(_cards[unit].picture as TextureRect).texture = texture


## Fits the HUD to the device's safe area when that changed, so an inset the harness applied stays.
func _fit() -> void:
	if not is_inside_tree():
		return
	var area := Hud.safe_area(get_viewport())
	if area == _fitted:
		return
	_fitted = area
	apply_safe_area(area)


## Lays the HUD inside `area`, a rect in the HUD's coordinates; the tray's strip and the result's panel
## are padded into it. The harness calls it to try a notch-like inset.
func apply_safe_area(area: Rect2) -> void:
	var full := get_viewport().get_visible_rect().size
	_root.offset_left = area.position.x
	_root.offset_top = area.position.y
	_root.offset_right = area.end.x - full.x
	_root.offset_bottom = area.end.y - full.y
	if not _is_replay():
		_tray_inset.add_theme_constant_override("margin_left", int(area.position.x))
		_tray_inset.add_theme_constant_override("margin_right", int(full.x - area.end.x))
		_tray_inset.add_theme_constant_override("margin_bottom", int(full.y - area.end.y))
	_result_area.position = area.position
	_result_area.size = area.size
	_fit_result()


## The result's panel RESULT_WIDTH wide, or the safe area's width less MARGIN either side when
## that is less.
func _fit_result() -> void:
	if not _result_dim.visible:
		return
	_result.custom_minimum_size.x = minf(RESULT_WIDTH, _result_area.size.x - 2.0 * Hud.MARGIN)


# --- Pieces -------------------------------------------------------------------------

func _label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.text = text
	label.theme_type_variation = variation
	parent.add_child(label)
	return label


func _button(text: String, min_size: Vector2, variation: StringName = &"") -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	return button


## A centered row of `separation` under `parent`.
func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


## A loot chip in `parent`: a slanted paper chip (BattleLootChip) holding `res`'s icon in full color,
## `icon_size` big, and `text` in `variation`; returns the label. It stops a touch, as the HUD's
## opaque parts do.
func _loot_chip(parent: Control, res: String, text: String, icon_size: Vector2, variation: StringName) -> Label:
	var chip := PanelContainer.new()
	chip.theme_type_variation = &"BattleLootChip"
	chip.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(chip)
	var row := _row(chip, 6)
	var icon := HudIcon.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = icon_size
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.show_icon(res)
	row.add_child(icon)
	var label := _label(row, text, variation)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return label
