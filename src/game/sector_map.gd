class_name SectorMap
extends PanelContainer
## The sector map (docs/reference/hud.md, **Sector map**): the expeditions' screen, a full panel
## over the base opened by the HUD's Expedition button, built in code and styled by the HUD's
## theme (Hud.add_screen puts it under the HUD's root, on the safe area). It reads BaseState and
## the outpost generator and reports presses as signals; it never changes game state: main.gd
## applies the scan and starts the battle, through PlacementController.
##
## One header (the title on its ink caption box, Scan with its mark and countdown, the close
## button) over one of two pages:
##   the fields: a paper card per field, from its raid target (RaidTargets.of), three to a row in
##     two rows that fill the panel (two to a row, scrolling, when a safe-area inset narrows the map), each its
##     band's header block with the band on a strip and the outpost's Command Center on a chip,
##     its outpost's scan plate on a turned trough tile, the outpost's name on an ink strip, its
##     loot targets and a chevron; a cleared field is grey under a CLEARED stamp and cannot be
##     pressed;
##   a field's detail, opened from its card: the field's target sheet (TargetSheet: the minimap
##     of the outpost and its legend; the outpost's name with its Command Center, its loot, what it
##     holds; Back and Attack at the panel's bottom right).
## The fields are laid out off the main thread by an OutpostLayouts under the map, wanted while it
## is open: each card's thumbnail is drawn as its field arrives (field_ready), and the detail takes
## the field kept (waiting for its task, or laying it out then if none is running).
## Under the header, "Scan to refresh: your Command Center has grown" on a yellow caption strip
## while the sector's snapshot is of a lower Command Center than the base's.
## The header keeps the room between the title and Scan for the HUD's toast (toast_zone_changed,
## Hud.place_toast), so a toast never covers the header's controls or a card.
##
## Touch: the panel is MOUSE_FILTER_STOP over the whole safe area, so no touch on it reaches the
## world (main.gd also takes the world's input out of the tree while it is open); its layout
## containers are IGNORE.

signal closed
signal scan_pressed
## Attack on the field the detail shows: its index and its layout (OutpostGenerator.generate).
signal attack_pressed(index: int, field: Dictionary)
## Where the HUD's toast shows while the map is open: the header's room between the title and the
## first button, in the HUD's coordinates; a rect with no area once the map has closed.
signal toast_zone_changed(zone: Rect2)

## Each band's colour (the target sheet's); a band not listed takes the HUD's accent.
const BAND_COLORS := TargetSheet.BAND_COLORS
const HINT := "Scan to refresh: your Command Center has grown"
## The header: its height, room for a toast of two lines between the title and Scan, and the room
## kept clear either side of the toast; the turns of the title's box and of the hint's strip (their
## InkBoxes', since a container undoes a control's own turn); Scan's size and its mark.
const HEADER_HEIGHT := 76.0
const TOAST_CLEAR := 18.0
const TITLE_TURN := -2.0
const HINT_TURN := -1.0
const SCAN_SIZE := Vector2(200, 56)
const SCAN_MARK_LEFT := 30.0
const SCAN_MARK := 34.0
const SCAN_MARK_GAP := 8.0
## The fields' columns: three on a panel at least WIDE_PANEL across, else two (only a safe-area
## inset narrows the map), GAP apart each way; the room left round them for the cards' shadows,
## which fall outside them. Two rows fill the area the cards are laid out in.
const WIDE_PANEL := 1180.0
const GAP := 18
const SHADOW_ROOM := 8
const CARD_MIN := Vector2(300, 196)
## In two columns, how much of the third row shows under the two above it, saying the fields
## scroll (unless that would make the cards shorter than CARD_MIN).
const PEEK := 48.0
## A card: its header block (the band's colour, under the band's strip and the Command Center's
## chip), the room round its content, the share of the width its plate's tile may take, the room
## between a strip and its words, the skulls' size, the loot's icons (as a build card's costs), the
## chevron, the stamp's star, turn and room kept inside the tile's edge.
const CARD_HEADER := 52.0
const CARD_PAD := 16.0
const TILE_SHARE := 0.5
const STRIP_PAD := Vector2(12, 2)
const SKULL := 22.0
const CHEVRON := 30.0
const STAMP_STAR := 48.0
const STAMP_TURN := -8.0
const STAMP_INSET := 6.0
## Plays the map's sounds (main.gd sets it, and the map hands it to its detail's sheet): each
## button's tap by its kind (_button), the map opening and its close button, a field's detail
## opening.
var audio: Audio:
	set(value):
		audio = value
		if _sheet != null:
			_sheet.audio = value
var _catalog: Catalog
## The state of the last refresh.
var _state: BaseState
var _header: HBoxContainer
var _title: Control
var _scan_button: Button
var _scan_mark: HudIcon
## Whether Scan's width has been fixed for its widest text (_fit_scan).
var _scan_fitted: bool = false
var _close_button: Button
var _hint: Control
## The fields' page: the cards' grid, in a scroll for the third row two columns need.
var _fields: ScrollContainer
var _grid: GridContainer
var _cards: Array[FieldCard] = []
## A cleared card's plate and drawn parts, half grey (the locked build cards' shader).
var _greyed: ShaderMaterial
## The detail: the target sheet of the field it shows.
var _sheet: TargetSheet
## The field the detail shows, its index and epoch (-1 while the fields show), and its layout.
var _detail_index: int = -1
var _detail_epoch: int = -1
var _field: Dictionary = {}
## The seconds the Scan button last showed, so a tick sets its text only when they changed.
var _scan_seconds: int = -1
## Each band's skulls (TargetSheet.band_skulls).
var _band_skulls: Dictionary[String, int] = {}
## The raid targets (RaidTargets.of), kept for the sector's snapshot they were made from and its
## cleared fields (_targets_key: its seed, epoch, Command Center, capacity and cleared fields).
var _targets: Array[RaidTarget] = []
var _targets_key: Array = []
## The fields laid out off the main thread.
var _layouts: OutpostLayouts


## A field's card: the button, its drawn parts, its band's strip, the outpost's name and Command
## Center, its plate, its loot and the stamp.
class FieldCard:
	var button: Button
	var art: TargetSheet.Art
	var band: Label
	var cc: Label
	var colony: Label
	var thumbnail: TargetSheet.Minimap
	var column: Control
	## Per resource, its loot's row (shown while the target is above 0) and amount.
	var loot_rows: Dictionary[String, Control] = {}
	var loot: Dictionary[String, Label] = {}
	var no_loot: Label
	var stamp: Control
	## The room the stamp is centred in: the plate's tile.
	var stamp_room: Control


func setup(catalog: Catalog) -> void:
	_catalog = catalog
	theme_type_variation = &"ScreenPanel"
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_left = Hud.MARGIN
	offset_top = Hud.MARGIN
	offset_right = -Hud.MARGIN
	offset_bottom = -Hud.MARGIN
	_greyed = ShaderMaterial.new()
	_greyed.shader = Hud.LOCKED_SHADER
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	add_child(column)

	_header = HBoxContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.custom_minimum_size = Vector2(0, HEADER_HEIGHT)
	_header.add_theme_constant_override("separation", 14)
	column.add_child(_header)
	var title := PanelContainer.new()
	title.theme_type_variation = &"SectorTitleBox"
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.add_child(title)
	_title = title
	var words := Label.new()
	words.theme_type_variation = &"SectorTitle"
	words.text = "SECTOR"
	title.add_child(words)
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(room)
	_scan_button = _button("SCAN", SCAN_SIZE, &"ScanButton")
	_scan_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scan_button.pressed.connect(func() -> void: scan_pressed.emit())
	_header.add_child(_scan_button)
	_scan_mark = _scan_mark_on(_scan_button)
	# Its tap is the map closing; close() itself is quiet, since Attack closes the map for its battle.
	_close_button = _button("", Hud.CLOSE_SIZE, &"CloseButton", &"map_close")
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Hud.add_cross(_close_button)
	_close_button.pressed.connect(close)
	_header.add_child(_close_button)
	_header.sort_children.connect(_place_toast)
	_header.item_rect_changed.connect(_place_toast)
	var hint := PanelContainer.new()
	hint.theme_type_variation = &"SectorHint"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(hint)
	var hint_words := Label.new()
	hint_words.theme_type_variation = &"SectorHintText"
	hint_words.text = HINT
	hint.add_child(hint_words)
	_hint = hint

	# A scroll takes the touches it scrolls by; the panel stops them anyway.
	_fields = ScrollContainer.new()
	_fields.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_fields.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_fields.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_fields.resized.connect(_fit_cards)
	column.add_child(_fields)
	var shadows := MarginContainer.new()
	shadows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shadows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shadows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shadows.add_theme_constant_override("margin_right", SHADOW_ROOM)
	shadows.add_theme_constant_override("margin_bottom", SHADOW_ROOM)
	_fields.add_child(shadows)
	_grid = GridContainer.new()
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", GAP)
	_grid.add_theme_constant_override("v_separation", GAP)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shadows.add_child(_grid)
	_band_skulls = TargetSheet.band_skulls(catalog)
	for index: int in catalog.expedition_field_count():
		var band := str(catalog.expedition_band(index).get("id", ""))
		var card := _build_card(index, band)
		card.button.pressed.connect(func() -> void: show_field(index))
		_grid.add_child(card.button)
		_cards.append(card)
	_layouts = OutpostLayouts.new()
	_layouts.setup(catalog)
	_layouts.field_ready.connect(func(index: int) -> void:
		_cards[index].thumbnail.show_field(_catalog, _layouts.field(index)))
	add_child(_layouts)
	_build_detail(column)


## Shows the map on the fields' page.
func open(state: BaseState) -> void:
	audio.play(&"map_open")
	_fit_scan()
	_show_fields()
	_fit()
	visible = true
	refresh(state)
	_place_toast()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_fit()


## Three columns of cards on a panel WIDE_PANEL across or more, else two. The panel's own width
## can be held wider by three columns' minimum, so it is read from the area it is laid out in.
func _fit() -> void:
	if _grid != null:
		_grid.columns = 3 if get_parent_area_size().x - 2 * Hud.MARGIN >= WIDE_PANEL else 2
		_fit_cards()


## The cards' height: two rows fill the area they scroll in, GAP apart, with room for the shadows,
## whatever the hint above takes; in two columns the third row scrolls, and the two rows above it
## leave room for its header to show (PEEK).
func _fit_cards() -> void:
	var peek := GAP + PEEK if _grid.columns < 3 else 0.0
	var height := maxf(floorf((_fields.size.y - SHADOW_ROOM - GAP - peek) / 2.0), CARD_MIN.y)
	for card: FieldCard in _cards:
		if card.button.custom_minimum_size.y != height:
			card.button.custom_minimum_size = Vector2(CARD_MIN.x, height)


## Scan's width, fixed at the first open (the theme is the HUD's by then) for its widest text: the
## countdown's longest forms within the scan's interval, each digit made every digit in turn. So the
## header never re-sorts as Scan counts down, and the toast's room in it stays put.
func _fit_scan() -> void:
	if _scan_fitted:
		return
	_scan_fitted = true
	var font := _scan_button.get_theme_font("font")
	var font_size := _scan_button.get_theme_font_size("font_size")
	var widest := 0.0
	for seconds: int in [_catalog.scan_seconds, 3599, 59]:
		var text := "SCAN  %s" % Format.duration(mini(seconds, _catalog.scan_seconds))
		for digit: int in 10:
			var shown := ""
			for character: String in text:
				shown += str(digit) if character >= "0" and character <= "9" else character
			widest = maxf(widest, font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x)
	var width := ceilf(widest + _scan_button.get_theme_stylebox("normal").get_minimum_size().x)
	_scan_button.custom_minimum_size.x = maxf(SCAN_SIZE.x, width)


## Hides the map and says so (main.gd gives the world its input back); the toast goes back to its
## own place.
func close() -> void:
	if not visible:
		return
	visible = false
	_layouts.release()
	_show_fields()
	toast_zone_changed.emit(Rect2())
	closed.emit()


## Tells the HUD where its toast shows while the map is open: the header's room between the title
## and the first button showing (Scan, or on the detail the close button), TOAST_CLEAR in from each.
func _place_toast() -> void:
	if not visible:
		return
	var buttons := _scan_button if _scan_button.visible else _close_button
	var left := _title.get_global_rect().end.x + TOAST_CLEAR
	var right := buttons.get_global_rect().position.x - TOAST_CLEAR
	var header := _header.get_global_rect()
	toast_zone_changed.emit(Rect2(left, header.position.y, maxf(right - left, 0.0), header.size.y))


## Fills every card from the state's raid targets (a scan, a cleared field), and the header. A detail whose field
## is no longer open (cleared, or the epoch moved on) goes back to the fields.
func refresh(state: BaseState) -> void:
	_state = state
	for target: RaidTarget in _targets_of(state):
		if target.kind != RaidTarget.OUTPOST or target.index < 0 or target.index >= _cards.size():
			continue
		var field_card := _cards[target.index]
		_fill(field_card, target)
		field_card.button.disabled = target.cleared
		field_card.art.material = _greyed if target.cleared else null
		field_card.thumbnail.material = _greyed if target.cleared else null
		if target.cleared and not field_card.stamp.visible:
			field_card.stamp.visible = true
			_lay_out_card(field_card)
		field_card.stamp.visible = target.cleared
	if _detail_index >= 0 and (state.sector.epoch != _detail_epoch or state.sector.is_cleared(_detail_index)):
		_show_fields()
	_show_hint()
	# The tasks start in the next frame, not in the one the map opens and is laid out in.
	if _layouts.request(state):
		for field_card: FieldCard in _cards:
			field_card.thumbnail.show_field(_catalog, {})
	tick(state)


## The hint, on the fields' page only (Scan hides with the detail), while the sector's snapshot is
## of a lower Command Center than the base's.
func _show_hint() -> void:
	_hint.visible = _state != null and _detail_index < 0 and _state.sector.cc < _state.cc_level()


## The raid targets of `state`: made again only when the sector's snapshot or its cleared fields
## have changed (a scan, another base, a raid), not on every open and refresh.
func _targets_of(state: BaseState) -> Array[RaidTarget]:
	var sector := state.sector
	var key := [sector.sector_seed, sector.epoch, sector.cc, sector.capacity.duplicate(), sector.cleared.duplicate()]
	if key != _targets_key:
		_targets_key = key
		_targets = RaidTargets.of(_catalog, state)
	return _targets


## The outpost of field `index` among the raid targets, null for none.
func _outpost(index: int) -> RaidTarget:
	for target: RaidTarget in _targets_of(_state):
		if target.kind == RaidTarget.OUTPOST and target.index == index:
			return target
	return null


## The 1 s tick: Scan's countdown, its mark dimmed with its text while it cannot be pressed.
func tick(state: BaseState) -> void:
	var left := state.scan_seconds_left()
	if left == _scan_seconds:
		return
	_scan_seconds = left
	_scan_button.disabled = left > 0
	_scan_button.text = "SCAN" if left == 0 else "SCAN  %s" % Format.duration(left)
	_scan_mark.modulate.a = Hud.DISABLED_ALPHA if left > 0 else 1.0


## Opens field `index`'s detail, laying the field out once: false, and nothing changes, for a
## field that is not open (cleared, or not a field).
func show_field(index: int) -> bool:
	if _state == null or index < 0 or index >= _cards.size():
		return false
	var target := _outpost(index)
	if target == null or target.cleared:
		return false
	_field = _layouts.field_now(index)
	if _field.is_empty():
		return false
	_detail_index = index
	_detail_epoch = _state.sector.epoch
	_sheet.show_target(target, _field)
	_fields.visible = false
	_scan_button.visible = false
	_show_hint()
	_sheet.visible = true
	audio.play(&"field_open")
	return true


# --- Queries for the harness -----------------------------------------------------

func is_open() -> bool:
	return visible


## Whether a field's detail shows.
func is_detail_open() -> bool:
	return _detail_index >= 0


## The field the detail shows, -1 for none, and its layout.
func detail_index() -> int:
	return _detail_index


func detail_field() -> Dictionary:
	return _field


## How many cards (fields) the map has, and field `index`'s card.
func card_count() -> int:
	return _cards.size()


func card(index: int) -> Button:
	return _cards[index].button


## Whether field `index`'s card shows the cleared stamp.
func card_cleared(index: int) -> bool:
	return _cards[index].stamp.visible


## A card's lines: its band (on its header's strip), its outpost ("Rival colony · CC N", its name
## and its chip) and its loot, as shown.
func card_lines(index: int) -> PackedStringArray:
	var card_shown := _cards[index]
	var lines := PackedStringArray([card_shown.band.text, "%s · %s" % [card_shown.colony.text, card_shown.cc.text]])
	for res: String in card_shown.loot:
		if card_shown.loot_rows[res].visible:
			lines.append("%s %s" % [res, card_shown.loot[res].text])
	return lines


func scan_button() -> Button:
	return _scan_button


func close_button() -> Button:
	return _close_button


func attack_button() -> Button:
	return _sheet.attack_button()


func back_button() -> Button:
	return _sheet.back_button()


## The header's controls: the title's box, Scan and the close button.
func header_controls() -> Array[Control]:
	var controls: Array[Control] = [_title, _scan_button, _close_button]
	return controls


## The area the fields' cards are laid out in (their scroll), and the detail's page.
func fields_area() -> Control:
	return _fields


func detail_page() -> Control:
	return _sheet


## Whether the hint to scan shows, and its strip.
func hint_shown() -> bool:
	return _hint.visible


func hint_strip() -> Control:
	return _hint


## Field `index`'s stamp (shown while it is cleared), and the words it must not cover: the outpost's
## name and each loot amount shown.
func card_stamp(index: int) -> Control:
	return _cards[index].stamp


func card_words(index: int) -> Array[Control]:
	var card_shown := _cards[index]
	var words: Array[Control] = [card_shown.colony]
	for res: String in card_shown.loot:
		if card_shown.loot_rows[res].visible:
			words.append(card_shown.loot[res])
	return words


func minimap() -> TargetSheet.Minimap:
	return _sheet.minimap()


## Field `index`'s card thumbnail, and whether every field is laid out.
func card_thumbnail(index: int) -> TargetSheet.Minimap:
	return _cards[index].thumbnail


func layouts_done() -> bool:
	return _layouts.is_done()


# --- Construction ----------------------------------------------------------------

func _show_fields() -> void:
	_detail_index = -1
	_detail_epoch = -1
	_field = {}
	_sheet.visible = false
	_fields.visible = true
	_scan_button.visible = true
	_show_hint()


## Scan's mark, the `scan` sticker SCAN_MARK_LEFT in from the button's left, in the room its
## variation (ScanButton) leaves there, sinking with it while it is pressed.
func _scan_mark_on(button: Button) -> HudIcon:
	var body := Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.draw.connect(Hud._sink.bind(button, body, Hud.SHADOW_BIG.x))
	var mark := HudIcon.new()
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mark.kind = "scan"
	body.add_child(mark)
	mark.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	mark.offset_left = SCAN_MARK_LEFT
	mark.offset_right = SCAN_MARK_LEFT + SCAN_MARK
	mark.offset_top = -SCAN_MARK / 2.0
	mark.offset_bottom = SCAN_MARK / 2.0
	return mark


## A field card, in its band's variation (its header block): the band on an ink strip with its
## skulls and the Command Center on a paper chip across the block; under it the outpost's plate on a
## trough tile at the left, turned, and the outpost's name on an ink strip over its loot at the
## right (laid out to the card's size, _lay_out_card); a chevron at the bottom right; the stamp in
## the middle, over the greyed card. The content sinks with the card while it is pressed, as a build
## card's does (Hud._sink).
func _build_card(index: int, band: String) -> FieldCard:
	var field_card := FieldCard.new()
	var color: Color = BAND_COLORS.get(band, Hud.ACCENT)
	field_card.button = _button("", CARD_MIN, card_variation(band), &"card_press")
	# PASS, so a drag that starts on a card scrolls the fields where they do not fit (two columns,
	# when a safe-area inset narrows the map); the panel still stops the touch from reaching the
	# world.
	field_card.button.mouse_filter = Control.MOUSE_FILTER_PASS
	field_card.button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field_card.button.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body := Control.new()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_card.button.add_child(body)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	field_card.button.draw.connect(Hud._sink.bind(field_card.button, body, Hud.SHADOW_CARD.x))
	field_card.art = TargetSheet.Art.new()
	body.add_child(field_card.art)
	field_card.art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var header := Control.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(header)
	header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header.offset_top = Hud.BORDER
	header.offset_bottom = Hud.BORDER + CARD_HEADER
	var strip := TargetSheet._row(header, 4)
	strip.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	strip.grow_vertical = Control.GROW_DIRECTION_BOTH
	strip.offset_left = CARD_PAD + STRIP_PAD.x
	field_card.band = TargetSheet._label(strip, band.to_upper(), &"InkCardName")
	field_card.art.add_slab(strip, Hud.INK, 0.0, Vector2.ZERO, STRIP_PAD)
	for k: int in int(_band_skulls.get(band, 0)):
		field_card.art.add_icon(Hud._spacer(strip, Vector2.ONE * SKULL), "skull")
	var chip := TargetSheet._chip(header, 10.0)
	chip.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	chip.grow_vertical = Control.GROW_DIRECTION_BOTH
	chip.offset_right = -CARD_PAD
	field_card.cc = TargetSheet._label(chip, "", &"SectorChip")
	field_card.art.add_slab(chip, Hud.PAPER, 3.0, Vector2(3, 3), Vector2.ZERO)

	field_card.thumbnail = TargetSheet.Minimap.new()
	field_card.thumbnail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	field_card.thumbnail.rotation_degrees = Hud.CARD_TURNS[index % 2]
	field_card.thumbnail.pivot_offset_ratio = Vector2(0.5, 0.5)
	# The plate's frame in the band's colour; its word shows on the header, not on the plate.
	field_card.thumbnail.show_band("", color, 0)
	body.add_child(field_card.thumbnail)
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 2)
	body.add_child(lines)
	field_card.column = lines
	field_card.colony = TargetSheet._label(lines, "Rival colony", &"InkCardName")
	field_card.colony.uppercase = true
	field_card.colony.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	field_card.art.add_slab(field_card.colony, Hud.INK, 0.0, Vector2.ZERO, Vector2(Hud.NAME_PAD[0], Hud.NAME_PAD[1]))
	Hud._spacer(lines, Vector2(0, 4))
	for res: String in _catalog.resources:
		var row := TargetSheet._row(lines, 8)
		field_card.art.add_icon(Hud._spacer(row, Hud.COST_ICON), res)
		field_card.loot_rows[res] = row
		field_card.loot[res] = TargetSheet._label(row, "", &"InkCardCost")
	field_card.no_loot = TargetSheet._label(lines, "No loot", &"InkCardCost")
	var chevron := Control.new()
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(chevron)
	chevron.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	chevron.offset_left = -CARD_PAD - CHEVRON
	chevron.offset_top = -CARD_PAD - CHEVRON
	chevron.offset_right = -CARD_PAD
	chevron.offset_bottom = -CARD_PAD
	field_card.art.add_icon(chevron, "chevron")
	field_card.stamp = _stamp(body)
	field_card.stamp_room = field_card.stamp.get_parent()
	field_card.button.resized.connect(_lay_out_card.bind(field_card))
	field_card.stamp.minimum_size_changed.connect(_lay_out_card.bind(field_card))
	return field_card


## A card's plate and its column to the card's size: the tile square, as large as the body leaves
## (TILE_SHARE of the width at most), CARD_PAD in and centred down the body; the column beside it,
## its name strip's left end CARD_PAD from the tile, half CARD_PAD under the header.
func _lay_out_card(field_card: FieldCard) -> void:
	var size := field_card.button.size
	var top := Hud.BORDER + CARD_HEADER + InkBox.HEADER_LINE
	var side := floorf(minf(size.y - top - 2.0 * CARD_PAD, (size.x - 3.0 * CARD_PAD) * TILE_SHARE))
	field_card.thumbnail.position = Vector2(CARD_PAD, top + (size.y - top - side) / 2.0)
	field_card.thumbnail.size = Vector2(side, side)
	var left := CARD_PAD * 2.0 + side + Hud.NAME_PAD[0]
	field_card.column.position = Vector2(left, top + CARD_PAD / 2.0)
	field_card.column.size = Vector2(size.x - left - CARD_PAD, size.y - top - CARD_PAD)
	# The stamp over the tile, scaled down until its turned box fits inside it.
	field_card.stamp_room.position = field_card.thumbnail.position
	field_card.stamp_room.size = field_card.thumbnail.size
	var stamp := field_card.stamp.get_combined_minimum_size()
	var turn := absf(deg_to_rad(STAMP_TURN))
	var across := stamp.x * cos(turn) + stamp.y * sin(turn)
	field_card.stamp.size = stamp
	field_card.stamp.position = (Vector2(side, side) - stamp) / 2.0
	field_card.stamp.scale = Vector2.ONE * minf(1.0, (side - 2.0 * STAMP_INSET) / across)


## The cleared stamp, hidden until the field is cleared: "CLEARED" in ink on a yellow strip led by
## a gold star, turned STAMP_TURN degrees, centred in a room of the card's `body` that _lay_out_card
## puts over the plate's tile, scaled down to fit inside it.
func _stamp(body: Control) -> Control:
	# A plain room, not a container, which would undo the stamp's turn and scale.
	var centre := Control.new()
	centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(centre)
	var stamp := MarginContainer.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.rotation_degrees = STAMP_TURN
	stamp.pivot_offset_ratio = Vector2(0.5, 0.5)
	stamp.visible = false
	# Room inside its rect for the strip's ends past the row (slanted) and its shadow, so the rect
	# is what it draws.
	stamp.add_theme_constant_override("margin_left", 20)
	stamp.add_theme_constant_override("margin_right", 20 + int(Hud.SHADOW_SMALL.x))
	stamp.add_theme_constant_override("margin_bottom", int(Hud.SHADOW_SMALL.y))
	centre.add_child(stamp)
	var art := TargetSheet.Art.new()
	stamp.add_child(art)
	var row := TargetSheet._row(stamp, 6)
	art.add_slab(row, Hud.GOLD, Hud.BORDER, Hud.SHADOW_SMALL, Vector2(16, -2))
	art.add_icon(Hud._spacer(row, Vector2.ONE * STAMP_STAR), "star")
	TargetSheet._label(row, "CLEARED", &"SectorStamp")
	Hud._spacer(row, Vector2(4, 0))
	return stamp


## The detail page: the target sheet, hidden until a field's card opens it; its Back goes back to
## the fields and its Attack is the map's.
func _build_detail(parent: Control) -> void:
	_sheet = TargetSheet.new()
	_sheet.setup(_catalog)
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sheet.visible = false
	_sheet.audio = audio
	_sheet.back_pressed.connect(_show_fields)
	_sheet.attack_pressed.connect(func(index: int, field: Dictionary) -> void:
		if _detail_index >= 0:
			attack_pressed.emit(index, field))
	parent.add_child(_sheet)


## A card's outpost, Command Center and loot from its raid target; its band never changes, as the
## field's place in the sector sets it.
func _fill(field_card: FieldCard, target: RaidTarget) -> void:
	field_card.colony.text = target.name
	field_card.cc.text = "CC %d" % target.cc
	var any := false
	for res: String in field_card.loot:
		var amount: int = target.loot.get(res, 0)
		field_card.loot_rows[res].visible = amount > 0
		field_card.loot[res].text = Format.amount(amount)
		any = any or amount > 0
	field_card.no_loot.visible = not any


## The variation of a field card in `band` (SectorCard_<band>, made by Hud._make_theme): its header
## block in the band's colour.
static func card_variation(band: String) -> StringName:
	return StringName("SectorCard_%s" % band)


## A button of `variation` that plays `tap` when pressed, as the HUD's do (Hud._button).
func _button(text: String, min_size: Vector2, variation: StringName = &"", tap: StringName = &"ui_tap") -> Button:
	var button := Button.new()
	button.text = text
	button.theme_type_variation = variation
	button.custom_minimum_size = min_size
	button.focus_mode = Control.FOCUS_NONE
	if tap != &"":
		button.pressed.connect(_tap.bind(tap))
	return button


func _tap(key: StringName) -> void:
	audio.play(key, Audio.TAP_JITTER)
