class_name TargetSheet
extends Control
## A raid target's sheet (docs/reference/hud.md, **System map**, **Target sheet**): what the raid
## screen shows of the target chosen, built in code and styled by the HUD's theme. It reads the
## target (RaidTarget) and its laid-out field, and reports its two buttons as signals; it changes
## nothing. The system map docks it beside the planets.
##
## Two columns: on the left the minimap of the target's field on a trough tile, with its band on a
## strip over its corner, and the legend under it, a row of swatch chips; on the right the colony's
## name in yellow with its Command Center's chip, its loot on paper chips, what its field holds on
## four paper tiles, and Back and Attack at the bottom right. The chips, the swatches and the tiles
## are one drawing (Art) under their words. Narrower than WIDE_MIN (docked in a column beside the
## planets) the columns stack (_arrange): the minimap with the legend beside it on top, as large
## as the rest leaves, then the rest as one column, its name cut short with an ellipsis when too
## long, Attack taking the row's width beside Back.
##
## A target is shown with its field (show_target), or before the field has been laid out, waiting:
## the minimap's ground alone, the tiles' figures WAITING and Attack disabled, until set_field
## brings it. A cleared target shows cleared: its minimap grayed under the CLEARED stamp, Attack
## disabled and CLEARED_LINE over the buttons.
##
## A player shows the same way, their base as scouted ({"defender": ...}) in the field's place: their
## name, their league's name where an outpost's band stands, in PLAYER_COLOR, and their league points on
## the fourth tile, where an outpost counts its unprotected storages (a player's are inside or
## outside their walls as they stand). Until the scout answers it waits (SCOUTING in the loot's place,
## Attack disabled); a scout that fails (show_failed) shows why over Back, the minimap grayed and
## Attack gone.
##
## Touch: the sheet is MOUSE_FILTER_STOP over its own rect, so no touch on it reaches what lies
## under it (the world, the planets); its layout containers are IGNORE. It plays its own buttons'
## taps (audio), whichever screen holds it.

## Attack on the target shown: its index (the field's, -1 for a target that is not an outpost) and
## its field (OutpostGenerator.generate's shape, or a player's scouted base).
signal attack_pressed(index: int, field: Dictionary)
signal back_pressed

## Each band's color; a band not listed takes the HUD's accent.
const BAND_COLORS := {"easy": MaterialKit.ENERGY, "even": MaterialKit.ARMY, "hard": MaterialKit.DEFENSE}
## A player's color, on their sheet, their label and their marker: a green no band wears.
const PLAYER_COLOR := MaterialKit.NANITE_GREEN
## The room between the columns, the minimap's side (at least BOLD's, so it keeps its chunky
## drawing; at most MINIMAP_MAX), the loot chips' icons, the legend's swatches, Back and Attack.
const DETAIL_GAP := 28
const MINIMAP_MIN := 300.0
const MINIMAP_MAX := 540.0
const CHIP_ICON := Vector2(30, 30)
const LEGEND_GAP := 12
const SWATCH := 14.0
const ATTACK_SIZE := Vector2(300, 72)
const BACK_SIZE := Vector2(170, 72)
## Narrower than WIDE_MIN (the minimap's least side, the gap and the right column's least width,
## Back's and Attack's) the sheet stacks its columns; there the room between the minimap's block
## and the rest, and the minimap's least side (its scan plate's look below BOLD's).
const WIDE_MIN := 820.0
const NARROW_GAP := 12
const NARROW_MINIMAP_MIN := 64.0
## Stacked, a minimap under this side leaves its band's strip off (it would cover most of the plan):
## the band and its skulls show on a tag in the name's row instead; the same for a player's league, whose
## longest name would run past a smaller minimap's edge; the tag's skulls' size.
const RIBBON_MIN := 130.0
const PLAYER_RIBBON_MIN := 150.0
const TAG_SKULL := 20.0
## What the minimap draws, by the role of the building: its color and its legend's word.
const WALL_COLOR := MaterialKit.HULL_MID
const DEFENSE_COLOR := MaterialKit.DEFENSE
const STORAGE_COLOR := Hud.GOLD
const HQ_COLOR := MaterialKit.ANTIMATTER
const OTHER_COLOR := MaterialKit.HULL_LIGHT
const GROUND_COLOR := MaterialKit.FIELD_DARK
const LEGEND := [["Command Center", HQ_COLOR], ["Defenses", DEFENSE_COLOR], ["Storages", STORAGE_COLOR],
	["Walls", WALL_COLOR], ["Other", OTHER_COLOR]]
## What each tile's figure says while the field is not laid out yet.
const WAITING := "?"
## Attack's word, and while the attack on the target shown is being begun.
const ATTACK := "ATTACK"
const SETTING_OFF := "STARTING..."
## Over the buttons while the target is cleared.
const CLEARED_LINE := "CLEARED. A SCAN BRINGS NEW TARGETS"
## In the loot's place while a player's base is being scouted, and once a scout has failed; and why it
## failed, over Back, for a code with no words of its own (OnlineText, whose words show there in capitals).
const SCOUTING := "SCOUTING..."
const NOT_SCOUTED := "Unknown"
const SCOUT_FAILED := "CAN'T SCOUT THIS BASE"
const SHIELD_MARK := Vector2(24, 24)
## The cleared stamp (_stamp): its star, its turn, and the room kept
## between its turned box and the edge of the plate it lies on.
const STAMP_STAR := 48.0
const STAMP_TURN := -8.0
const STAMP_INSET := 6.0

## Plays Back's and Attack's taps (the screen that shows the sheet sets it; none without it).
var audio: Audio
var _catalog: Catalog
## Each band's skulls (band_skulls).
var _band_skulls: Dictionary[String, int] = {}
## The target shown (null before the first) and its field ({} while waiting).
var _target: RaidTarget
var _field: Dictionary = {}
## Whether the player shown could not be scouted.
var _failed: bool = false
## The target an attack on is being begun, "" for none.
var _setting_off: String = ""
var _minimap: Minimap
var _name: Label
var _cc: Label
## The band's tag in the name's row (shown while the minimap is too small for its strip), its word,
## its skulls, and a box a band (_band_box).
var _band_tag: PanelContainer
var _band_word: Label
var _band_skull_icons: Array[HudIcon] = []
var _band_boxes: Dictionary[String, InkBox] = {}
## Per resource, the loot chip (shown while its target is above 0) and its amount.
var _chips: Dictionary[String, Control] = {}
var _loot: Dictionary[String, Label] = {}
var _no_loot: Label
## What the field holds (_holds), a tile each: its figure and its word.
var _figures: Array[Label] = []
var _words: Array[Label] = []
var _legend: Control
## The cleared state: the stamp over the minimap, the minimap's gray and the line over the buttons.
var _stamp_shown: Control
var _grayed: ShaderMaterial
var _cleared_line: Label
## What attacking does to the player's own shield, over the buttons: its row, its mark in the drawing, its label and its words.
var _shield_row: Control
var _shield_mark: int
var _shield_line: Label
var _shield_words: String = ""
## The target that is a war's base, its id, "" for none: what its line says instead, and whether it can be attacked.
var _war_target: String = ""
var _war_words: String = ""
var _war_open: bool = false
var _art: Art
var _back_button: Button
var _attack_button: Button
## The containers _arrange turns, and whether the columns are stacked.
var _page: BoxContainer
var _left: BoxContainer
var _side: VBoxContainer
var _narrow: bool = false


## Builds the sheet; the screen that holds it places, shows and hides it.
func setup(catalog: Catalog) -> void:
	_catalog = catalog
	_band_skulls = band_skulls(catalog)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var art := Art.new()
	_art = art
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page = BoxContainer.new()
	_page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_page.add_theme_constant_override("separation", DETAIL_GAP)
	add_child(_page)
	_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_left = BoxContainer.new()
	_left.vertical = true
	_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_left.add_theme_constant_override("separation", LEGEND_GAP)
	_page.add_child(_left)
	_minimap = Minimap.new()
	_minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap.cast = Hud.SHADOW_CARD
	_minimap.custom_minimum_size = Vector2.ONE * MINIMAP_MIN
	_minimap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_minimap.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_left.add_child(_minimap)
	_grayed = ShaderMaterial.new()
	_grayed.shader = Hud.LOCKED_SHADER
	_stamp_shown = _stamp(_minimap)
	_minimap.resized.connect(_place_stamp)
	_stamp_shown.minimum_size_changed.connect(_place_stamp)
	# One row, wrapping only where the minimap is too small for it (a narrow safe area).
	_legend = HFlowContainer.new()
	_legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend.add_theme_constant_override("h_separation", 6)
	_legend.add_theme_constant_override("v_separation", 8)
	_left.add_child(_legend)
	for entry: Array in LEGEND:
		var chip := _chip(_legend, 6.0)
		var row := _row(chip, 4)
		var swatch := Hud.spacer(row, Vector2.ONE * SWATCH)
		_label(row, str(entry[0]), &"SectorLegend")
		art.add_slab(chip, Hud.TROUGH, Hud.CHIP_RING, Vector2(3, 3), Vector2.ZERO)
		art.add_slab(swatch, entry[1], Hud.CHIP_RING, Vector2.ZERO, Vector2.ZERO, 0.0)

	var side := VBoxContainer.new()
	side.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_theme_constant_override("separation", 12)
	_page.add_child(side)
	_side = side
	var title := _row(side, 18)
	_name = _label(title, "", &"SectorName")
	_name.uppercase = true
	var chip_room := CenterContainer.new()
	chip_room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(chip_room)
	var chip := _chip(chip_room, 12.0)
	_cc = _label(chip, "", &"SectorChip")
	art.add_slab(chip, Hud.PAPER, 3.0, Vector2(4, 4), Vector2.ZERO)
	_band_tag = PanelContainer.new()
	_band_tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_band_tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_band_tag.visible = false
	title.add_child(_band_tag)
	var tag_row := _row(_band_tag, 2)
	_band_word = _label(tag_row, "", &"SectorChip")
	for k: int in _band_skulls.size():
		var skull := HudIcon.new()
		skull.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skull.custom_minimum_size = Vector2.ONE * TAG_SKULL
		skull.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		skull.kind = "skull"
		tag_row.add_child(skull)
		_band_skull_icons.append(skull)
	_label(side, "LOOT", &"SectorHeading")
	var loot := HFlowContainer.new()
	loot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loot.add_theme_constant_override("h_separation", 16)
	loot.add_theme_constant_override("v_separation", 12)
	side.add_child(loot)
	# The battle result's loot chips (BattleLootChip, the amount in BattleLoot).
	for res: String in _catalog.resources:
		var loot_chip := PanelContainer.new()
		loot_chip.theme_type_variation = &"BattleLootChip"
		loot_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		loot.add_child(loot_chip)
		var row := _row(loot_chip, 6)
		var icon := HudIcon.new()
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size = CHIP_ICON
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.kind = res
		row.add_child(icon)
		_chips[res] = loot_chip
		_loot[res] = _label(row, "", &"BattleLoot")
		_loot[res].size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_no_loot = _label(loot, "No loot", &"SectorHeading")
	Hud.spacer(side, Vector2(0, 6))
	var tiles := GridContainer.new()
	tiles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tiles.columns = 2
	tiles.add_theme_constant_override("h_separation", 18)
	tiles.add_theme_constant_override("v_separation", 18)
	side.add_child(tiles)
	for i: int in 4:
		var tile := _chip(tiles, 18.0)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		art.add_slab(tile, Hud.PAPER, Hud.BORDER, Hud.SHADOW_SMALL, Vector2.ZERO, 0.0)
		var lines := VBoxContainer.new()
		lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lines.add_theme_constant_override("separation", -6)
		tile.add_child(lines)
		_figures.append(_label(lines, "", &"SectorFigure"))
		var word := _label(lines, "", &"SectorTileText")
		word.uppercase = true
		_words.append(word)
	var gap := Control.new()
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side.add_child(gap)
	_cleared_line = _label(side, CLEARED_LINE, &"SectorHeading")
	_cleared_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cleared_line.visible = false
	_shield_row = _row(side, 8)
	_shield_row.visible = false
	_shield_mark = art.add_icon(Hud.spacer(_shield_row, SHIELD_MARK), "shield")
	_shield_line = _label(_shield_row, "", &"SectorHeading")
	var buttons := _row(side, 22)
	buttons.alignment = BoxContainer.ALIGNMENT_END
	_back_button = _button("BACK", BACK_SIZE, &"BarButton", &"ui_tap_soft")
	_back_button.pressed.connect(func() -> void: back_pressed.emit())
	buttons.add_child(_back_button)
	_attack_button = _button(ATTACK, ATTACK_SIZE, &"CommitButton")
	_attack_button.pressed.connect(func() -> void:
		if _target != null and not _target.cleared and not _field.is_empty():
			attack_pressed.emit(_target.index, _field))
	buttons.add_child(_attack_button)
	# Fitted once every part it reads is built.
	_legend.resized.connect(_fit)
	_side.minimum_size_changed.connect(_fit)
	resized.connect(_fit)


## Shows `target`: its band, name, Command Center and loot, and its field (set_field), waiting
## while `field` is {}.
func show_target(target: RaidTarget, field: Dictionary = {}) -> void:
	_target = target
	_show_band()
	_name.text = target.name
	_cc.text = "CC %d" % target.cc
	_show_loot(field.is_empty())
	_cleared_line.text = CLEARED_LINE
	_stamp_shown.visible = target.cleared
	_minimap.material = _grayed if target.cleared else null
	_cleared_line.visible = target.cleared
	_failed = false
	_attack_button.visible = true
	_show_shield_cost()
	_cut_name()
	set_field(field)


## The player shown could not be scouted: why, by its `reason`'s code, and no Attack.
func show_failed(reason: String) -> void:
	_failed = true
	_no_loot.text = NOT_SCOUTED
	_minimap.material = _grayed
	_cleared_line.text = OnlineText.reason(reason, SCOUT_FAILED).to_upper()
	_cleared_line.visible = true
	_attack_button.visible = false
	_show_shield_cost()


## The target's field, laid out (OutpostGenerator.generate's shape): the minimap and the tiles
## drawn from it and Attack enabled; {} shows the waiting state. A player's base comes with its
## loot, set on the target before this.
func set_field(field: Dictionary) -> void:
	_field = field
	_show_loot(field.is_empty())
	_minimap.show_field(_catalog, field)
	var holds := _holds(field)
	for i: int in _figures.size():
		_figures[i].text = holds[2 * i]
		_words[i].text = holds[2 * i + 1]
	_show_attack()


## The attack on the target `target_id` is being begun, "" for none: while it is the one shown, Attack says
## so and cannot be pressed.
func set_setting_off(target_id: String) -> void:
	_setting_off = target_id
	_show_attack()


## What attacking a player does to one's own shield, "" for nothing: said over the buttons while a player
## who can be attacked shows.
func set_shield_cost(text: String) -> void:
	if _shield_words != text:
		_shield_words = text
		_show_shield_cost()


## The target `target_id` is a base of a war's, "" for none: `words`, how the player stands to attack it, take the place of what an
## attack does to their shield, which a war's leaves alone, and without `can_attack` Attack cannot be pressed.
func set_war(target_id: String, words: String, can_attack: bool) -> void:
	if target_id == _war_target and words == _war_words and can_attack == _war_open:
		return
	_war_target = target_id
	_war_words = words
	_war_open = can_attack
	_show_shield_cost()
	_show_attack()


func _is_of_war() -> bool:
	return _war_target != "" and _target != null and _target.id == _war_target


func _show_shield_cost() -> void:
	_shield_line.text = _war_words if _is_of_war() else _shield_words
	_art.set_icon(_shield_mark, "army" if _is_of_war() else "shield")
	_shield_row.visible = _shield_line.text != "" and _is_player() and not _failed


## The line over the buttons, "" while it does not show.
func shield_cost() -> String:
	return _shield_line.text if _shield_row.visible else ""


func _show_attack() -> void:
	var begun := _target != null and _target.id == _setting_off
	_attack_button.text = SETTING_OFF if begun else ATTACK
	_attack_button.disabled = begun or _field.is_empty() or _target == null or _target.cleared or _is_of_war() and not _war_open


## The loot's chips, or the words in their place: SCOUTING while a player's base is not in.
func _show_loot(waiting: bool) -> void:
	if _target == null:
		return
	var any := false
	for res: String in _loot:
		var amount: int = _target.loot.get(res, 0)
		_chips[res].visible = amount > 0
		_loot[res].text = Format.amount(amount)
		any = any or amount > 0
	_no_loot.visible = not any
	_no_loot.text = SCOUTING if waiting and _is_player() else "No loot"


func _is_player() -> bool:
	return _target != null and _target.kind == RaidTarget.PLAYER


## The color `target` is shown in: its band's, a player's PLAYER_COLOR.
static func color_of(target: RaidTarget) -> Color:
	return PLAYER_COLOR if target.kind == RaidTarget.PLAYER else BAND_COLORS.get(target.band, Hud.ACCENT)


## The target shown (null before the first), and its field ({} while waiting).
func target() -> RaidTarget:
	return _target


func field() -> Dictionary:
	return _field


## Whether a target shows without its field yet.
func is_waiting() -> bool:
	return _target != null and _field.is_empty() and not _failed


## Whether the player shown could not be scouted (show_failed).
func has_failed() -> bool:
	return _failed


## The colony's or the player's name, and the words in the loot's place while no chip shows.
func name_label() -> Label:
	return _name


func loot_line() -> Label:
	return _no_loot


## The tiles' figures and words, as shown: figure, word, figure, word...
func tile_texts() -> PackedStringArray:
	var texts := PackedStringArray()
	for i: int in _figures.size():
		texts.append_array([_figures[i].text, _words[i].text])
	return texts


## The band's tag in the name's row (shown, stacked, while the minimap is under RIBBON_MIN or PLAYER_RIBBON_MIN).
func band_tag() -> Control:
	return _band_tag


func minimap() -> Minimap:
	return _minimap


## The cleared stamp over the minimap (shown while the target is cleared), and the line over the
## buttons.
func stamp() -> Control:
	return _stamp_shown


func cleared_line() -> Label:
	return _cleared_line


func attack_button() -> Button:
	return _attack_button


func back_button() -> Button:
	return _back_button


## Each band's skulls, its place in the catalog's order of bands from 1, for the band's strip.
static func band_skulls(catalog: Catalog) -> Dictionary[String, int]:
	var skulls: Dictionary[String, int] = {}
	for band: Dictionary in catalog.expedition_bands():
		skulls[str(band["id"])] = skulls.size() + 1
	return skulls


## The columns side by side from WIDE_MIN across, else stacked (_arrange); then the minimap's side.
## Side by side: as tall as the sheet leaves above the legend and as wide as the right column
## leaves, between MINIMAP_MIN and MINIMAP_MAX. Stacked: as large as the legend's widest chip
## beside it and the column under it leave, between NARROW_MINIMAP_MIN and MINIMAP_MAX.
func _fit() -> void:
	if (size.x < WIDE_MIN) != _narrow:
		_arrange(size.x < WIDE_MIN)
	var room := minf(size.y - _legend.size.y - LEGEND_GAP - _minimap.cast.y,
		size.x - DETAIL_GAP - _side.get_combined_minimum_size().x)
	var least := MINIMAP_MIN
	if _narrow:
		var across := size.x - _legend.get_combined_minimum_size().x - LEGEND_GAP - _minimap.cast.x
		var down := size.y - _side.get_combined_minimum_size().y - NARROW_GAP - _minimap.cast.y
		room = minf(across, down)
		least = NARROW_MINIMAP_MIN
	var side := clampf(floorf(room), least, MINIMAP_MAX)
	if _minimap.custom_minimum_size.x != side:
		_minimap.custom_minimum_size = Vector2(side, side)
		_show_band()


## The target's band, or a player's league: on the minimap's strip, or, stacked with the minimap under RIBBON_MIN
## (PLAYER_RIBBON_MIN), on the tag in the name's row (the minimap keeping the band's color for its frame alone).
func _show_band() -> void:
	if _target == null:
		return
	var color := color_of(_target)
	var word := LeagueRules.name_of(_catalog, _target.tier).to_upper() if _is_player() else _target.band.to_upper()
	var skulls := int(_band_skulls.get(_target.band, 0))
	var tagged := _narrow and _minimap.custom_minimum_size.x < (PLAYER_RIBBON_MIN if _is_player() else RIBBON_MIN)
	_minimap.show_band("" if tagged else word, color, skulls)
	_band_tag.visible = tagged
	if tagged:
		_band_word.text = word
		for k: int in _band_skull_icons.size():
			_band_skull_icons[k].visible = k < skulls
		if not _band_boxes.has(_target.band):
			var box := InkBox.new()
			box.fill = color
			box.border = 3.0
			box.shadow = Vector2(3, 3)
			box.slant = Hud.SLANT
			box.content_margin_left = 10.0
			box.content_margin_right = 13.0
			box.content_margin_top = 2.0
			box.content_margin_bottom = 5.0
			_band_boxes[_target.band] = box
		_band_tag.add_theme_stylebox_override("panel", _band_boxes[_target.band])


## The columns stacked (`narrow`) or side by side: the page and the minimap's block turned, the
## legend taking the width beside the minimap, the name cut short rather than widening the sheet,
## Attack taking the width Back leaves.
func _arrange(narrow: bool) -> void:
	_narrow = narrow
	_page.vertical = narrow
	_page.add_theme_constant_override("separation", NARROW_GAP if narrow else DETAIL_GAP)
	_left.vertical = not narrow
	_legend.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	_cut_name()
	_attack_button.custom_minimum_size = Vector2(0, ATTACK_SIZE.y) if narrow else ATTACK_SIZE
	_attack_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if narrow else Control.SIZE_FILL
	_show_band()


## The name cut short with an ellipsis where it would widen the sheet: stacked, and a player's, which
## may be of any length, always.
func _cut_name() -> void:
	var cut := _narrow or _is_player()
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if cut else TextServer.OVERRUN_NO_TRIMMING
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL if cut else Control.SIZE_FILL


## What a field holds, for the tiles (a building under its first construction, level 0, left out, as
## the battle leaves it out), a figure and its word each: its defenses, walls, storages
## and how many of the storages are unprotected (deposits, outside the walls; traps hidden); the
## figures WAITING for no field. A player's last is their league points, known from their card.
func _holds(field: Dictionary) -> PackedStringArray:
	var last := PackedStringArray([Format.amount(_target.points), "League points"]) if _is_player() \
		else PackedStringArray([WAITING, "Unprotected Storages"])
	if field.is_empty():
		return PackedStringArray([WAITING, "Defenses", WAITING, "Walls", WAITING, "Storages"]) + last
	var defenses := 0
	var storages := 0
	var walls := 0
	for entry: Variant in (field["defender"] as Dictionary)["buildings"]:
		var building: Dictionary = entry
		if int(building["level"]) < 1:
			continue
		var type := str(building["type"])
		match _catalog.battle_class(type):
			Catalog.CLASS_DEFENSE:
				defenses += 1
			Catalog.CLASS_WALL:
				walls += 1
			Catalog.CLASS_RESOURCE:
				var storage: Dictionary = _catalog.level_stats(type, int(building["level"])).get("storage", {})
				if not storage.is_empty():
					storages += 1
	if not _is_player():
		var deposits := (field.get("deposits", []) as Array).size()
		last = PackedStringArray([str(deposits), "Unprotected Storage" if deposits == 1 else "Unprotected Storages"])
	return PackedStringArray([str(defenses), "Defense" if defenses == 1 else "Defenses",
		str(walls), "Wall" if walls == 1 else "Walls",
		str(storages), "Storage" if storages == 1 else "Storages"]) + last


## The cleared stamp, hidden until the field is cleared: "CLEARED" in ink on a yellow strip led by
## a gold star, turned STAMP_TURN degrees, centered in a room of `body` that its owner puts over the
## plate (_place_stamp), scaled down to fit inside it.
static func _stamp(body: Control) -> Control:
	# A plain room, not a container, which would undo the stamp's turn and scale.
	var center := Control.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.add_child(center)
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
	center.add_child(stamp)
	var art := Art.new()
	stamp.add_child(art)
	var row := _row(stamp, 6)
	art.add_slab(row, Hud.GOLD, Hud.BORDER, Hud.SHADOW_SMALL, Vector2(16, -2))
	art.add_icon(Hud.spacer(row, Vector2.ONE * STAMP_STAR), "star")
	_label(row, "CLEARED", &"SectorStamp")
	Hud.spacer(row, Vector2(4, 0))
	return stamp


## The stamp centered over the minimap, scaled down until its turned box lies STAMP_INSET inside it.
func _place_stamp() -> void:
	var room := _stamp_shown.get_parent() as Control
	room.position = Vector2.ZERO
	room.size = _minimap.size
	var stamp_size := _stamp_shown.get_combined_minimum_size()
	var turn := absf(deg_to_rad(STAMP_TURN))
	var across := stamp_size.x * cos(turn) + stamp_size.y * sin(turn)
	_stamp_shown.size = stamp_size
	_stamp_shown.position = (_minimap.size - stamp_size) / 2.0
	_stamp_shown.scale = Vector2.ONE * minf(1.0, (minf(_minimap.size.x, _minimap.size.y) - 2.0 * STAMP_INSET) / across)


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


## Silent while no host has set `audio`.
func _tap(key: StringName) -> void:
	if audio != null:
		audio.play(key, Audio.TAP_JITTER)


## A label of `variation` saying `text`, in `parent`.
static func _label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	parent.add_child(label)
	return label


## A row in `parent`, its parts `separation` apart and centered down it.
static func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


## A chip's room in `parent`: its content `across` px in from either side and a quarter of that
## down, for a slab of the drawing (Art) to fill.
static func _chip(parent: Control, across: float) -> MarginContainer:
	var chip := MarginContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for side: String in ["margin_left", "margin_right"]:
		chip.add_theme_constant_override(side, int(across))
	for side: String in ["margin_top", "margin_bottom"]:
		chip.add_theme_constant_override(side, int(across / 4.0))
	parent.add_child(chip)
	return chip


## What a card, the stamp or the detail lays under its words, as one triangle array: the HUD's
## MarkArt (its icons, each in its room) with slanted boxes under them (InkBox.slab: strips, chips,
## tiles, swatches), each at the place of the control it was given (its room, laid out by the
## containers, a turn included), the boxes in the order they were added and the icons over them,
## only while that control shows. The drawing is kept while every room stays where it was and shows
## as it did, so showing the map draws it again as it is; a room that moves, resizes, shows or hides
## builds it again.
class Art:
	extends Hud.MarkArt

	## Per box: its room, color, border, shadow, padding round the room and slant.
	var _rooms: Array[Control] = []
	var _fills: PackedColorArray = PackedColorArray()
	var _borders: PackedFloat32Array = PackedFloat32Array()
	var _casts: PackedVector2Array = PackedVector2Array()
	var _pads: PackedVector2Array = PackedVector2Array()
	var _slants: PackedFloat32Array = PackedFloat32Array()
	var _pen: HudIcon.Pen
	## Where every room was, and whether it showed, when the drawing was built.
	var _key: PackedFloat32Array = PackedFloat32Array()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	## A box `color` round `room`, grown by `pad`, slanted `slant` degrees, with a `border` px ink
	## border (none at 0) and a hard `cast` shadow (none at zero).
	func add_slab(room: Control, color: Color, border: float, cast: Vector2, pad: Vector2,
			slant: float = Hud.SLANT) -> void:
		_rooms.append(room)
		_fills.append(color)
		_borders.append(border)
		_casts.append(cast)
		_pads.append(pad)
		_slants.append(slant)
		_watch(room)

	## HudIcon's `kind`, in its own colors or all in `tint`, filling `room`, over the boxes.
	func add_icon(room: Control, kind: String, tint: Color = Color.TRANSPARENT) -> int:
		_watch(room)
		return super.add_icon(room, kind, tint)

	## An icon's kind is not in the kept drawing's key, so a change drops the drawing.
	func set_icon(index: int, kind: String) -> void:
		if kinds[index] != kind:
			_pen = null
		super.set_icon(index, kind)

	## Redraws when `room`, or a container that moves it, moves, resizes, shows or hides.
	func _watch(room: Control) -> void:
		room.item_rect_changed.connect(queue_redraw)
		room.visibility_changed.connect(queue_redraw)
		var at := room.get_parent()
		while at != null and at is Container:
			if not at.item_rect_changed.is_connected(queue_redraw):
				at.item_rect_changed.connect(queue_redraw)
			at = at.get_parent()

	func _draw() -> void:
		var key := PackedFloat32Array()
		var to_here := get_global_transform().affine_inverse()
		for room: Control in _rooms + icons:
			var place := to_here * room.get_global_transform()
			key.append_array(PackedFloat32Array([1.0 if room.is_visible_in_tree() else 0.0, place.x.x, place.x.y,
				place.y.x, place.y.y, place.origin.x, place.origin.y, room.size.x, room.size.y]))
		if _pen == null or key != _key:
			_key = key
			_pen = HudIcon.Pen.new()
			_paint(_pen)
		_pen.draw(self)

	func _paint(pen: HudIcon.Pen) -> void:
		var to_here := get_global_transform().affine_inverse()
		for i: int in _rooms.size():
			if _rooms[i].is_visible_in_tree():
				InkBox.slab(pen, to_here * _rooms[i].get_global_transform(), Rect2(Vector2.ZERO, _rooms[i].size).grow_individual(
					_pads[i].x, _pads[i].y, _pads[i].x, _pads[i].y), _slants[i], _fills[i], _borders[i], _casts[i])
		super._paint(pen)


## The outpost of a field seen from above, on a trough tile with an ink border and a hard shadow,
## drawn as the HUD's icons are (HudIcon.Pen), in one of two looks by its size, and built once per
## field (show_field) and drawn only then, on a resize and when its band changes: one triangle
## array. At a card's size (under BOLD_CELL pixels a cell) a scan plate: the field's ground in a
## frame of its band's color, a faint ink grid over it and a vignette darkening it toward the rim;
## the walled compound as one polygon, the hull of the wall cells, in the walls' gray with an ink
## line; the Command Center a violet diamond in an ink ring, each defense a red disc, each storage
## (a deposit is one) a gold square, nothing else. Larger (the detail's), the chunky drawing: the
## ground a rounded square with an ink outline and a flat shadow, each building a flat fill in its
## role's color with an ink outline and a shadow, walls a plain fill, traps not at all (they are
## hidden). Over the detail's, once the band is shown (show_band), the band's word on a slanted strip
## of its color across the top-left corner with a skull per step of difficulty on it (a card shows
## its band on its header instead). An empty field ({}) draws the ground alone.
class Minimap:
	extends Control

	## The cells of margin round the field, and how far a building's and a wall's fill stand in from
	## their footprint's edge, in cells.
	const PAD := 1.0
	const INSET := 0.14
	const WALL_INSET := 0.06
	const BOLD_CELL := 6.0
	## The tile: how far in from its edge the field is drawn.
	const TILE_INSET := 10.0
	## The plate, in pixels: its ink edge and the band's frame inside it; the grid's lines each way
	## and their ink; the vignette's steps, each a disc of the half side's share and how much darker
	## than the ground it is, the outermost first, over the corners darker still (PLATE_RIM).
	const EDGE := 2.0
	const FRAME := 4.0
	const GRID_LINES := 6
	const GRID_INK := Color(Hud.INK, 0.1)
	const PLATE_RIM := 0.32
	const VIGNETTE := [[1.0, 0.2], [0.8, 0.1], [0.6, 0.0]]
	## The compound's fill and line, and the marks' sizes.
	const HULL_FILL := Color(WALL_COLOR, 0.4)
	const HULL_LINE := 2.0
	const HQ_MARK := 16.0
	const HQ_RING := 2.0
	const DEFENSE_MARK := 6.0
	const STORAGE_MARK := 7.0
	## The band's strip: where its word sits (reaching past the tile's left edge), the room round
	## the word, its border and shadow; its skulls' size and step.
	const STRIP_AT := Vector2(4, 18)
	const STRIP_PAD := Vector2(12, 3)
	const STRIP_BORDER := 3.0
	const STRIP_CAST := Vector2(4, 4)
	const SKULL := 24.0
	const SKULL_STEP := 24.0

	enum Role { HQ, DEFENSE, STORAGE, OTHER }

	## The tile's hard shadow.
	var cast: Vector2 = Hud.SHADOW_SMALL
	## Per building drawn: its footprint in cells (x, y, size) and its role; walls apart, drawn
	## first, without outlines, and the hull of their cells.
	var _rects: Array[Rect2] = []
	var _roles: PackedInt32Array = PackedInt32Array()
	var _walls: Array[Rect2] = []
	var _hull: PackedVector2Array = PackedVector2Array()
	var _grid: Vector2i = Vector2i(48, 48)
	## The field shown, so showing it again (its detail opened again) changes nothing.
	var _shown: Dictionary = {}
	## The band: its color, its skulls and its word on the strip.
	var _band_color: Color = Hud.ACCENT
	var _skulls: int = 0
	var _ribbon: Label
	## The drawing, kept: drawn again as it is when the map opens, built again only once the field,
	## the band or the size has changed (_rebuild).
	var _pen: HudIcon.Pen
	var _pen_size: Vector2 = Vector2.ZERO

	func _init() -> void:
		_ribbon = Label.new()
		_ribbon.theme_type_variation = &"SectorRibbon"
		_ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ribbon.position = STRIP_AT
		_ribbon.visible = false
		_ribbon.resized.connect(_rebuild)
		add_child(_ribbon)

	## Lays out `field` (OutpostGenerator.generate) for drawing, what is under its first construction
	## (level 0, not in the battle) left out; nothing for the field already shown.
	func show_field(catalog: Catalog, field: Dictionary) -> void:
		if is_same(field, _shown):
			return
		_shown = field
		_grid = catalog.grid_size
		_rects.clear()
		_roles.clear()
		_walls.clear()
		var corners := PackedVector2Array()
		var defender: Dictionary = field.get("defender", {})
		for entry: Variant in defender.get("buildings", []):
			var building: Dictionary = entry
			if int(building["level"]) < 1:
				continue
			var type := str(building["type"])
			var cell: Array = building["cell"]
			var size := catalog.size_of(type)
			var rect := Rect2(float(cell[0]), float(cell[1]), size, size)
			match catalog.battle_class(type):
				Catalog.CLASS_TRAP:
					continue
				Catalog.CLASS_WALL:
					_walls.append(rect)
					corners.append_array(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y),
						rect.end, Vector2(rect.position.x, rect.end.y)]))
					continue
				Catalog.CLASS_HQ:
					_roles.append(Role.HQ)
				Catalog.CLASS_DEFENSE:
					_roles.append(Role.DEFENSE)
				Catalog.CLASS_RESOURCE:
					# A storage, as the generator's role has it; a deposit is one. A collector is
					# the rest.
					var storage: Dictionary = catalog.level_stats(type, int(building["level"])).get("storage", {})
					_roles.append(Role.STORAGE if not storage.is_empty() else Role.OTHER)
				_:
					_roles.append(Role.OTHER)
			_rects.append(rect)
		_hull = Geometry2D.convex_hull(corners) if corners.size() >= 3 else PackedVector2Array()
		# The hull comes back closed, its first point again at its end.
		if _hull.size() > 1 and _hull[0] == _hull[_hull.size() - 1]:
			_hull.remove_at(_hull.size() - 1)
		_rebuild()

	## Shows the band on the strip: `word` in `color`, `skulls` skulls on it.
	func show_band(word: String, color: Color, skulls: int) -> void:
		_ribbon.text = word
		_ribbon.visible = word != ""
		if color != _band_color or skulls != _skulls:
			_band_color = color
			_skulls = skulls
			_rebuild()

	## The band's word on the strip.
	func band_text() -> String:
		return _ribbon.text

	## The buildings laid out for drawing (walls and traps not counted; the plate shows the
	## Command Center, the defenses and the storages of them), and the walls.
	func drawn() -> int:
		return _rects.size()

	func walls_drawn() -> int:
		return _walls.size()

	func _draw() -> void:
		if _pen == null or _pen_size != size:
			_pen = HudIcon.Pen.new()
			_pen_size = size
			InkBox.slab(_pen, Transform2D.IDENTITY, Rect2(Vector2.ZERO, size), 0.0, Hud.TROUGH, Hud.BORDER, cast)
			var inner := Rect2(Vector2.ZERO, size).grow(-TILE_INSET)
			if inner.size.x / (maxf(_grid.x, _grid.y) + 2.0 * PAD) < BOLD_CELL:
				_draw_plate(_pen, inner)
			else:
				_draw_chunky(_pen, inner)
			_draw_band(_pen)
		_pen.draw(self)

	## Drops the drawing kept, so the next draw builds it again.
	func _rebuild() -> void:
		_pen = null
		queue_redraw()

	## The scan plate in `plate`, in pixels.
	func _draw_plate(pen: HudIcon.Pen, plate: Rect2) -> void:
		pen.add_fill(InkBox.corners(plate), _band_color, false)
		var inner := plate.grow(-EDGE - FRAME)
		pen.add_fill(InkBox.corners(inner), GROUND_COLOR.darkened(PLATE_RIM), false)
		var center := inner.get_center()
		var half := minf(inner.size.x, inner.size.y) / 2.0
		for step: Array in VIGNETTE:
			var share: float = step[0]
			var dark: float = step[1]
			pen.add_fill(Hud._circle(center, half * share, 48), GROUND_COLOR.darkened(dark), true)
		for i: int in range(1, GRID_LINES):
			var x := inner.position.x + inner.size.x * i / GRID_LINES
			var y := inner.position.y + inner.size.y * i / GRID_LINES
			pen.add_stroke(PackedVector2Array([Vector2(x, inner.position.y), Vector2(x, inner.end.y)]), 1.0, GRID_INK, false)
			pen.add_stroke(PackedVector2Array([Vector2(inner.position.x, y), Vector2(inner.end.x, y)]), 1.0, GRID_INK, false)
		var cell := inner.size / Vector2(_grid)
		if _hull.size() >= 3:
			var hull := PackedVector2Array()
			for point: Vector2 in _hull:
				hull.append(inner.position + point * cell)
			pen.add_fill(hull, HULL_FILL, false)
			pen.add_stroke(hull, HULL_LINE, Hud.INK, true)
		# The defenses under the storages, the Command Center over both.
		for role: int in [Role.DEFENSE, Role.STORAGE, Role.HQ]:
			for i: int in _rects.size():
				if _roles[i] != role:
					continue
				var at := inner.position + _rects[i].get_center() * cell
				match role:
					Role.DEFENSE:
						pen.add_fill(Hud._circle(at, DEFENSE_MARK / 2.0, 10), DEFENSE_COLOR, true)
					Role.STORAGE:
						var side := STORAGE_MARK / 2.0
						pen.add_fill(PackedVector2Array([at + Vector2(-side, -side), at + Vector2(side, -side),
							at + Vector2(side, side), at + Vector2(-side, side)]), STORAGE_COLOR, true)
					Role.HQ:
						var reach := HQ_MARK / 2.0
						var diamond := PackedVector2Array([at + Vector2(0, -reach), at + Vector2(reach, 0),
							at + Vector2(0, reach), at + Vector2(-reach, 0)])
						pen.add_fill(diamond, HQ_COLOR, false)
						pen.add_stroke(diamond, HQ_RING, Hud.INK, true)
		pen.add_stroke(InkBox.corners(inner), 1.5, Hud.INK, true)
		pen.add_stroke(InkBox.corners(plate.grow(-EDGE / 2.0)), EDGE, Hud.INK, true)

	## The chunky drawing, in the 40-unit box fitted to `inner`.
	func _draw_chunky(pen: HudIcon.Pen, inner: Rect2) -> void:
		pen.fit(inner)
		var unit := HudIcon.BOX / (maxf(_grid.x, _grid.y) + 2.0 * PAD)
		var ground := _corners(Rect2(Vector2.ZERO, Vector2.ONE * HudIcon.BOX), 1.2)
		for shadow: bool in [true, false]:
			pen.shadow = shadow
			pen.shape(ground, GROUND_COLOR)
			pen.outline(ground)
		pen.shadow = false
		for rect: Rect2 in _walls:
			pen.facet(_square(rect, WALL_INSET, unit), WALL_COLOR)
		for shadow: bool in [true, false]:
			pen.shadow = shadow
			for i: int in _rects.size():
				var points := _square(_rects[i], INSET, unit)
				pen.shape(points, _role_color(_roles[i]))
				pen.outline(points)
		pen.shadow = false

	## The band's strip with its skulls, in pixels, over the drawing: a slanted box of the band's
	## color with an ink border and a hard shadow round the word and the skulls after it.
	func _draw_band(pen: HudIcon.Pen) -> void:
		if not _ribbon.visible:
			return
		var word := Rect2(_ribbon.position, _ribbon.size)
		var strip := Rect2(word.position, word.size + Vector2(_skulls * SKULL_STEP + 4.0, 0.0)).grow_individual(
			STRIP_PAD.x, STRIP_PAD.y, STRIP_PAD.x, STRIP_PAD.y)
		InkBox.slab(pen, Transform2D.IDENTITY, strip, Hud.SLANT, _band_color, STRIP_BORDER, STRIP_CAST)
		var middle := word.get_center().y
		for k: int in _skulls:
			var x := word.end.x + 4.0 + k * SKULL_STEP
			HudIcon.paint(pen, "skull", Rect2(Vector2(x, middle - SKULL / 2.0), Vector2.ONE * SKULL))

	static func _role_color(role: int) -> Color:
		match role:
			Role.HQ:
				return HQ_COLOR
			Role.DEFENSE:
				return DEFENSE_COLOR
			Role.STORAGE:
				return STORAGE_COLOR
		return OTHER_COLOR

	## A footprint in box units, `inset` cells in from each side.
	static func _square(rect: Rect2, inset: float, unit: float) -> PackedVector2Array:
		var from := (rect.position + Vector2.ONE * (PAD + inset)) * unit
		var to := (rect.end + Vector2.ONE * (PAD - inset)) * unit
		return PackedVector2Array([from, Vector2(to.x, from.y), to, Vector2(from.x, to.y)])

	## A rect with its corners cut at `cut` box units: the ground's rounded look at this scale.
	static func _corners(rect: Rect2, cut: float) -> PackedVector2Array:
		var a := rect.position
		var b := rect.end
		return PackedVector2Array([Vector2(a.x + cut, a.y), Vector2(b.x - cut, a.y), Vector2(b.x, a.y + cut),
			Vector2(b.x, b.y - cut), Vector2(b.x - cut, b.y), Vector2(a.x + cut, b.y), Vector2(a.x, b.y - cut),
			Vector2(a.x, a.y + cut)])
