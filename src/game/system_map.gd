class_name SystemMap
extends Control
## The system map (docs/reference/hud.md, **System map**): the raid selection screen, a planetary
## system round the player's home planet. It is a HUD screen (Hud.add_screen puts it under the HUD's
## root, on the safe area) over its own 3D scene, SystemView, which main.gd swaps into the main
## viewport in the base's place while it is open (world_swapped), as a battle is. It reads BaseState
## and reports presses as signals; it never changes game state: main.gd applies the scan and starts
## the battle, through PlacementController.
##
## What it shows:
##   the header, as the sector map's was: the title in ink on a paper slab, Scan with its mark and
##     countdown, the close button; the room between the title and the first button showing is the
##     HUD's toast's (toast_zone_changed); under it the yellow hint while the sector's snapshot is
##     of a lower Command Center than the base's;
##   a label a planet, following it on screen (one loop, _lay_out_labels, run in a frame the view
##     changed or a label is still moving, after the camera has moved), its screen size the same at
##     every zoom: far (the planet under NEAR_PX across) the band's color as a chip with its skulls
##     and the total loot in short (every target of a scan holds the same mix of resources, so a
##     single coin would say nothing); near three short lines, the colony's name, "Rival colony · CC
##     n" with the band's skulls, and the loot's coins with their amounts in short (Format.compact);
##     a cleared planet's the CLEARED stamp; the home planet's "HOME" and its Command Center level.
##     Each goes below its planet (clear of its rings and moons), or beside or above it where that
##     would cover another label, a planet, the header or the sheet, and is left out where every
##     place would; the selected planet's is hidden while the sheet shows the same, and the
##     selection marker (SelectionMarker) frames that planet instead. A label is placed on its
##     planet's projection every frame and only its offset from it eases: it keeps its side while
##     that side fits and glides round to another (GLIDE_SECONDS) only when it no longer does; it
##     fades in and out (FADE_IN, FADE_OUT) where it shows and hides, needing ROOM_MARGIN more room
##     to appear than to stay, and rests REST after any change before it changes again (held on its
##     side meanwhile, inside the room); during the camera's eases it does not turn; it turns near at
##     NEAR_PX and far again only under NEAR_BACK of it, cross-fading its two looks (LOOK_SECONDS);
##     the marker fades in and out, out at one planet and in at the next on a reselection. A cut
##     of the view (the way in, show_whole, a resize) places them afresh;
##   the TargetSheet, on a screen panel docked at the right (SHEET_SHARE of the width), the safe
##     area's full height, while a target is selected: waiting for its field (OutpostLayouts, a child
##     of the screen, laying it out off the main thread) and then with Attack, or cleared; its Back
##     closes it and deselects. While it shows, the header ends left of it and Scan hides. On a safe
##     area under SHEET_TALL its panel's margins tighten, so the sheet fits whole on the notched phone
##     (642 px tall) open or cleared; only under SHEET_FLOOR (about 600 px of safe area, 636 for a
##     cleared target) does it scroll in its panel, shown at its bottom so Back and Attack show.
##
## The players on offer (set_player_cards) are planets, labels and sheets among the outposts': a label
## in TargetSheet.PLAYER_COLOR with their name and league points for the skulls and the loot, and a
## sheet that asks the outside for the base (scout_requested) and waits for its answer (set_scouted,
## set_scout_failed). The map knows nothing of where they come from.
##
## Gestures come through the view's own WorldInput (one code path for desktop and phone): a drag
## pans (SystemCamera.pan, gliding on briefly when let go), a pinch or the wheel zooms about its
## point, a tap picks the planet whose screen disc, grown to TAP_MIN across, lies nearest the tap
## (pick): the home planet goes back to the base, a target is selected (the sheet shows and the
## camera eases to frame it centered in the room the sheet leaves, _select_framing), anything else
## deselects.
##
## In and out, the star map: the base stays where it is and the system switches on over it like a
## projected map (SWITCH_IN seconds): the base and its HUD dim under ink while a bright cyan line grows
## across the screen's middle and opens into the whole screen, the system inside it (its world, its
## labels and its header, clipped, not squashed) under a cyan tint and scanlines that fade, its edges
## glowing until it fills the screen. The system is swapped in from the first frame, at the whole
## system's framing, and the base shows as a still picture of the screen taken as the map opened (a
## SubViewport rendered once from the screen's last frame, freed with the way in). Leaving (the close
## button, the home planet, the device's back) plays it backward (SWITCH_OUT): the base is swapped
## back at once, live under the dim, and the system is the still picture; on the way in, it turns
## back where it is. Neither camera moves. The HUD's toast is held hidden on the way (toast_held), the
## picture carrying any that was up. A touch during either skips it (finish_transition) and is
## swallowed whole, pressing nothing under it; a resize cuts it short; `instant` (a harness hook)
## makes both complete at once. close() ends it at once and quietly, for Attack's battle. A quick open
## (the return from a battle) goes straight into the system under a fade from ink (QUICK_FADE); a
## leave within it waits for it. Open or closed, the overlay is hidden and no picture is kept.
##
## Touch: the screen's root, the labels and every layout container are IGNORE, so a touch on empty
## space reaches the view's WorldInput; the header's buttons, the title's slab, the hint and the
## sheet stop theirs.

signal closed
signal scan_pressed
## Attack on the selected target: its field index and its layout (OutpostGenerator.generate).
signal attack_pressed(index: int, field: Dictionary)
## Attack on the player selected ("p:<user id>"), their base scouted and shown.
signal player_attack_pressed(target_id: String)
## A player has been selected and their sheet waits for their base: answered, now or later, by
## set_scouted or set_scout_failed.
signal scout_requested(target_id: String)
## Where the HUD's toast shows while the map is open: the header's room between the title and Scan,
## in the HUD's coordinates; a rect with no area once the map has closed.
signal toast_zone_changed(zone: Rect2)
## The HUD's toast is to hide (true) while the way in or out shows a still picture of the screen,
## which carries any toast up as it was taken, or to show again (false).
signal toast_held(held: bool)
## The system's scene is to take the base's place in the world (true), or give it back (false):
## main.gd swaps the view in or out, with the light and the HUD's base parts.
signal world_swapped(system_shown: bool)

## Each band's color; a band not listed takes the HUD's accent.
const BAND_COLORS := {"easy": MaterialKit.ENERGY, "even": MaterialKit.ARMY, "hard": MaterialKit.DEFENSE}
const TITLE := "SYSTEM"
const HINT := "Scan to refresh: your Command Center has grown"
## The header, as the sector map's: its height, the room kept clear either side of the toast, the
## turns of the title's and the hint's boxes, Scan's size and its mark.
const HEADER_HEIGHT := 76.0
const TOAST_CLEAR := 18.0
const TITLE_TURN := -2.0
const HINT_TURN := -1.0
const SCAN_SIZE := Vector2(200, 56)
const STATUS_MARK := 26.0
const SCAN_MARK_LEFT := 30.0
const SCAN_MARK := 34.0
const SCAN_MARK_GAP := 8.0
## The sheet's share of the width, and the room between it and the header; its panel's room from the
## safe area's top and bottom and its content's room inside the panel (left, top, right, bottom; the
## sheet's hard shadows fall 8 px out at its right and bottom), roomier on a safe area SHEET_TALL tall
## or more, tighter under it; the least height the sheet holds without clipping at about 434 px
## across (the notched phone's: its narrow layout's minimap at its least, 64 px; measured from the
## system_map scenario's parts), and what a line over the buttons takes more, under which it scrolls.
const SHEET_SHARE := 0.4
const SHEET_GAP := 12.0
const SHEET_TALL := 700.0
const SHEET_EDGE := 8.0
const SHEET_PAD := Vector4(14, 8, 14, 12)
const SHEET_EDGE_SHORT := 0.0
const SHEET_PAD_SHORT := Vector4(12, 4, 12, 10)
const SHEET_FLOOR := 584.0
const SHEET_CLEARED := 36.0
## The framings: the room kept at the whole system's sides, and under every planet for its far
## label; the share of the screen's height the home planet fills at the closest zoom; a selected
## planet's share of the tighter side of the room the sheet leaves, and how long a selection's ease
## takes.
const SIDE_ROOM := 24.0
const FAR_LABEL_ROOM := 48.0
const CLOSEST_SHARE := 0.5
const SELECT_SHARE := 0.55
const SELECT_SECONDS := 0.45
## A planet's label: near once the planet is this many pixels across; its gap from the reach of the
## planet's rings and moons; the coins' and skulls' sizes; the boxes' borders and shadows. A planet's tap target is at least
## TAP_MIN pixels across.
const NEAR_PX := 90.0
const LABEL_GAP := 8.0
## How long (seconds) the sky's far features wait for the camera to rest on the whole framing before
## they are fitted wherever it rests (a player who pans or zooms at once).
const SKY_FIT_WAIT := 0.6
const COIN_SMALL := 22.0
const SKULL := 20.0
const LABEL_BORDER := 3.0
const LABEL_SHADOW := Vector2(3, 3)
## The most a player's name takes on their far and near labels, pixels; past it an ellipsis.
const FAR_NAME := 120.0
const NEAR_NAME := 220.0
const TAP_MIN := 72.0
## The selection marker's room outside the planet's reach, pixels.
const MARKER_GAP := 10.0
## The labels' moves, in seconds: a fade in and out, the cross-fade between the far and near looks,
## the glide round to another side, the least a label rests after a change (shown, hidden or on a
## side) before it changes again; the share of NEAR_PX under which a near label turns far again; the
## room, pixels, a hidden label needs past a place to appear in it, from other labels and planets,
## and more from the screen's edges, the header and the sheet (EDGE_ROOM, and how far its planet
## moves in REST at the speed it moves now); the scale a label grows from as it fades in, from its
## planet's side, and the marker's, which closes in on it.
const FADE_IN := 0.15
const FADE_OUT := 0.12
const LOOK_SECONDS := 0.18
const GLIDE_SECONDS := 0.2
const REST := 0.4
const NEAR_BACK := 0.88
const ROOM_MARGIN := 6.0
const EDGE_ROOM := 24.0
const APPEAR_SCALE := 0.85
## The speed, pixels a second, under which a planet counts as still.
const STILL := 1.0
const MARKER_SCALE := 1.2
## The star map's switching on and off, and the fade from ink of a quick opening (the return from a
## battle), in seconds.
const SWITCH_IN := 0.8
const SWITCH_OUT := 0.8
const QUICK_FADE := 0.2
## The star map's shape over its progress p (0 the base, 1 the system), as the reference mock-up
## drew it on a screen 720 px tall: the line's height, and the share of p it grows across in; when its
## opening starts and how long it takes; the dim's most and its share of p; the tint's fade, and the
## edges'.
const LINE := 6.0
const LINE_GROWS := 0.32
const OPENS_AT := 0.26
const OPENS := 0.6
const DIM := 0.7
const DIM_UNTIL := 0.35
const TINT_FROM := 0.45
const TINT_UNTIL := 0.95
const GLOW_FROM := 0.8
## The screen height the star map's sizes are given at.
const MOCK_HEIGHT := 720.0

enum Phase { CLOSED, IN, OPEN, OUT }

## Plays the screen's sounds (main.gd sets it): its buttons' taps, opening, a selection; handed on to
## the sheet, which plays its own buttons' taps.
var audio: Audio:
	set(value):
		audio = value
		if _sheet != null:
			_sheet.audio = value
## The base's camera, which warm() draws under (main.gd sets it).
var base_camera: IsoCamera
## A harness hook: the way in and out complete at once.
var instant: bool = false
var _catalog: Catalog
var _state: BaseState
var _view: SystemView
var _layouts: OutpostLayouts
var _phase: Phase = Phase.CLOSED
## The star map's progress, 0 the base to 1 the system.
var _switch: float = 0.0
## The window's size when the way began (a resize cuts it short: the still picture never stretches).
var _switch_window: Vector2i = Vector2i.ZERO
## A leave asked for during a quick open's fade, made once the fade is over.
var _leave_waiting: bool = false
## Whether the rest of the touch that skipped a way is still being swallowed.
var _swallowing: bool = false
## Whether the system has taken the base's place.
var _swapped: bool = false
## A quick open's fade from ink, while it runs.
var _fade: Tween
## Whether the game quit on the device's back before the map took it.
var _quit_on_back: bool = true
var _header: HBoxContainer
var _title: Control
## Why there are no players, after the title; hidden while it says nothing.
var _status: Control
var _status_words: Label
var _scan_button: Button
var _scan_mark: HudIcon
var _scan_fitted: bool = false
var _close_button: Button
var _hint: Control
var _sheet: TargetSheet
## The sheet's panel, docked at the right, and the scroll the sheet sits in when the safe area is too
## short for it.
var _sheet_panel: PanelContainer
var _sheet_scroll: ScrollContainer
## The sheet panel's two looks, roomy and short (_fit_sheet).
var _sheet_boxes: Array[InkBox] = []
## The header's column (the header and the hint).
var _column: Control
## The star map's overlay over the whole screen, shown only on the way in or out or in a quick open's
## fade, and the still picture of the screen it shows for one side (null but on the way).
var _overlay: ColorRect
var _overlay_material: ShaderMaterial
var _still: SubViewport
var _labels_holder: Control
## The planets' labels: the home planet's first, then a target's each, in the view's order.
var _labels: Array[PlanetLabel] = []
## The planets in the order their labels find room (_fill_labels), and each planet's place in it.
var _order: PackedInt32Array = PackedInt32Array()
var _ranks: PackedInt32Array = PackedInt32Array()
## The selected planet's marker, laid out with the labels.
var _marker: SelectionMarker
## Each band's skulls: its place in the catalog's order of bands, from 1.
var _band_skulls: Dictionary[String, int] = {}
## The boxes the labels are drawn in: the near labels' ink box (by band, or RaidTarget.PLAYER, its
## border that color), the far chips (likewise), the stamp, the home label's.
var _near_boxes: Dictionary[String, InkBox] = {}
var _far_boxes: Dictionary[String, InkBox] = {}
var _stamp_box: InkBox
var _home_box: InkBox
## The selected target's position in the view's targets, -1 for none, and its field laid out.
var _selected: int = -1
var _field: Dictionary = {}
## The players on offer (RaidTargets.whole_cards), and whether the selected one could not be scouted
## and why (any code, or none).
var _cards: Array[Dictionary] = []
## The last players given, which wait here on the way in or out (set_player_cards).
var _offered: Array[Dictionary] = []
## The target to select once the map is open (open), "" for none.
var _wanted: String = ""
var _scout_failed: bool = false
var _scout_reason: String = ""
## What the targets were made from (the sector's seed, epoch, Command Center, capacity and cleared
## fields), the players' cards and the base's Command Center level, so a refresh makes the targets and the planets again
## only when it changed.
var _targets_key: Array = []
## The whole system's framing (focus x, z and distance as x, z and w), and the view's revision and
## the screen's size at the labels' last layout.
var _whole: Vector4 = Vector4.ZERO
## Set when the view laid a new sky out (a new set's whole framing, or a new screen size): its far
## features are placed (_fit_sky) once the camera rests and the labels have settled.
var _sky_fit: bool = false
## Whether that fit waits for the camera only to rest (a new screen size, where the camera keeps its
## view), not to rest on the whole framing too (a new set, which the map frames whole).
var _sky_fit_anywhere: bool = false
## How long the fit has waited for the camera to rest on the whole framing (seconds), whether the labels
## have been laid out since the sky was, and how many and the header's foot then.
var _sky_fit_waited: float = 0.0
var _fit_labels_laid: bool = false
## Whether the far features were last fitted with the camera on the whole framing.
var _fitted_whole: bool = false
var _fit_count: int = 0
var _fit_top: float = 0.0
var _laid_revision: int = -1
var _laid_size: Vector2 = Vector2.ZERO
## Per planet (the home planet's first), at the last layout: its screen center and radius; and per
## label the rect it is heading for, shown or not (1 while it shows or fades in, 0 while it fades
## out or is hidden), and the rect it is drawn at.
var _centers: PackedVector2Array = PackedVector2Array()
var _radii: PackedFloat32Array = PackedFloat32Array()
## Per planet, how far its rings and moons reach on screen, which its own label keeps clear of; and
## how fast its center and its reach move on screen, pixels a second (0 after a cut).
var _reaches: PackedFloat32Array = PackedFloat32Array()
var _speeds: PackedFloat32Array = PackedFloat32Array()
## The room the labels keep inside at the last layout: the screen under the header (and the hint)
## and left of the sheet.
var _room_rect: Rect2 = Rect2()
var _rects: Array[Rect2] = []
var _shown: PackedByteArray = PackedByteArray()
var _drawn: Array[Rect2] = []
## Per label, its moves (_step_label): its side (-1 for none), its alpha, its look (0 far to 1 near,
## linear), its glide round to its side (0 to 1, 1 done) from its center's offset from its planet
## when the glide began, that offset as last drawn, and the seconds since its last change of any
## kind (it appeared, hid, turned to another side or, seen, changed look).
var _sides: PackedInt32Array = PackedInt32Array()
var _alphas: PackedFloat32Array = PackedFloat32Array()
var _looks: PackedFloat32Array = PackedFloat32Array()
var _glides: PackedFloat32Array = PackedFloat32Array()
var _glide_from: PackedVector2Array = PackedVector2Array()
var _offsets: PackedVector2Array = PackedVector2Array()
var _since: PackedFloat32Array = PackedFloat32Array()
## Per label, whether it is kept inside the labels' room as drawn (1 while it glides, and after, as it
## fades out, when it began fading on the way).
var _clamped: PackedByteArray = PackedByteArray()
## Per label, whether it is held on its side at the last layout (it changed a moment ago and has lost
## its place).
var _holding: PackedByteArray = PackedByteArray()
## The marker's moves: its planet (-1 for none) and its alpha.
var _marker_k: int = -1
var _marker_alpha: float = 0.0
## Whether a label or the marker is still moving (the next frame lays them out again), and whether
## the next layout is a cut (every label placed afresh, nothing glides).
var _moving: bool = false
var _fresh: bool = true
## The seconds the Scan button last showed, so a tick sets its text only when they changed.
var _scan_seconds: int = -1


## The selected planet's marker: four comic corner brackets round a square, each a paper keyline
## under a stroke of the band's color (so it reads on space and on a nebula plate), drawn in code (lines, so a redraw as the camera eases allocates
## nothing) and sized, placed and faded by the screen's layout loop (_lay_out_labels), just outside
## the planet's reach.
class SelectionMarker:
	extends Control

	## Each bracket's arm, a share of the side; the paper keyline's width and the color's inside it.
	const ARM := 0.26
	const INK := 9.0
	const LINE := 4.5

	var color: Color = Hud.ACCENT:
		set(value):
			color = value
			queue_redraw()

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		resized.connect(queue_redraw)

	func _draw() -> void:
		var arm := size.x * ARM
		for pass_index: int in 2:
			var width := INK if pass_index == 0 else LINE
			var tint := Hud.PAPER if pass_index == 0 else color
			for corner: int in 4:
				var at := Vector2(size.x if corner == 1 or corner == 2 else 0.0, size.y if corner >= 2 else 0.0)
				var across := Vector2(-1.0 if corner == 1 or corner == 2 else 1.0, 0.0)
				var down := Vector2(0.0, -1.0 if corner >= 2 else 1.0)
				# Each arm starts half a stroke past the corner, so the two meet square.
				draw_line(at - across * width * 0.5, at + across * arm, tint, width)
				draw_line(at - down * width * 0.5, at + down * arm, tint, width)


## A planet's label: its root (placed and sized by the layout loop, its alpha and scale its fade) and
## its two looks, each a column of its box over its own CLEARED stamp, cross-faded by the loop (the
## home planet's one look its near column, far_column null). The far name and the ranks (the chevron
## by a player's league points) show for a player only.
class PlanetLabel:
	var root: Control
	var far_column: VBoxContainer
	var near_column: VBoxContainer
	var far: PanelContainer
	var far_name: Label
	var far_rank: Control
	var far_total: Label
	var rank: Control
	var points: Label
	var far_skulls: Array[Control] = []
	var near: PanelContainer
	var name: Label
	var owner: Label
	var loot_rows: Dictionary[String, Control] = {}
	var loot: Dictionary[String, Label] = {}
	var skulls: Array[Control] = []
	var stamp: PanelContainer
	var far_stamp: PanelContainer
	## The look it is heading for.
	var is_near: bool = false


func setup(catalog: Catalog) -> void:
	_catalog = catalog
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	# After the camera's own processing (its glide and its eases), which comes later in the tree, so
	# the labels are laid out on the view the frame draws, not the one before it.
	process_priority = 1
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_band_skulls = TargetSheet.band_skulls(catalog)
	_make_boxes()
	_layouts = OutpostLayouts.new()
	add_child(_layouts)
	_layouts.setup(catalog)
	_layouts.field_ready.connect(_on_field_ready)
	_view = SystemView.new()
	_view.setup()
	_view.input.tapped.connect(_on_tapped)
	_view.input.drag_started.connect(func(_at: Vector2) -> void: _view.camera.hold())
	_view.input.dragged.connect(func(at: Vector2, delta: Vector2) -> void: _view.camera.pan(at, delta))
	_view.input.drag_ended.connect(func(_at: Vector2) -> void: _view.camera.release())
	_view.input.pinched.connect(func(factor: float, at: Vector2) -> void: _view.camera.zoom_at(factor, at))
	_view.input.panned.connect(func(at: Vector2, delta: Vector2) -> void: _view.camera.pan(at, delta))

	_labels_holder = Control.new()
	_labels_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_labels_holder)
	_labels_holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marker = SelectionMarker.new()
	_labels_holder.add_child(_marker)
	_labels.append(_build_home_label())
	for index: int in catalog.expedition_max_fields():
		_labels.append(_build_label())
	_size_label_moves()

	var column := VBoxContainer.new()
	_column = column
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 12)
	add_child(column)
	column.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	column.offset_left = Hud.MARGIN
	column.offset_top = Hud.MARGIN
	column.offset_right = -Hud.MARGIN
	_header = HBoxContainer.new()
	_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.custom_minimum_size = Vector2(0, HEADER_HEIGHT)
	_header.add_theme_constant_override("separation", 14)
	column.add_child(_header)
	var title := PanelContainer.new()
	title.theme_type_variation = &"SectorTitleBox"
	# A panel that shows, so it takes its touches (a tap on it never picks a planet behind it).
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header.add_child(title)
	_title = title
	var words := Label.new()
	words.theme_type_variation = &"SectorTitle"
	words.text = TITLE
	title.add_child(words)
	_status = PanelContainer.new()
	_status.theme_type_variation = &"SectorStatus"
	_status.mouse_filter = Control.MOUSE_FILTER_STOP
	_status.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_status.visible = false
	_header.add_child(_status)
	var said := _row(_status, 8)
	_icon(said, Hud.TOAST_MARKS[Hud.ToastKind.INFO], STATUS_MARK)
	_status_words = _label(said, "", &"SectorStatusText")
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(room)
	_scan_button = _button("SCAN", SCAN_SIZE, &"ScanButton")
	_scan_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_scan_button.pressed.connect(func() -> void: scan_pressed.emit())
	_header.add_child(_scan_button)
	_scan_mark = _scan_mark_on(_scan_button)
	_close_button = _button("", Hud.CLOSE_SIZE, &"CloseButton", &"map_close")
	_close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	Hud.add_cross(_close_button)
	_close_button.pressed.connect(leave)
	_header.add_child(_close_button)
	_header.sort_children.connect(_place_toast)
	_header.item_rect_changed.connect(_place_toast)
	var hint := PanelContainer.new()
	hint.theme_type_variation = &"SectorHint"
	hint.mouse_filter = Control.MOUSE_FILTER_STOP
	hint.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	column.add_child(hint)
	var hint_words := Label.new()
	hint_words.theme_type_variation = &"SectorHintText"
	hint_words.text = HINT
	hint.add_child(hint_words)
	_hint = hint

	# The sheet on a screen panel docked at the right, the full height of the safe area (it needs
	# more than the room under the header: the header's buttons move left of it while it shows),
	# in a scroll that takes over only where the safe area is shorter than the sheet needs.
	_sheet_panel = PanelContainer.new()
	_sheet_panel.theme_type_variation = &"ScreenPanel"
	_sheet_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet_panel.visible = false
	add_child(_sheet_panel)
	_sheet_panel.anchor_left = 1.0 - SHEET_SHARE
	_sheet_panel.anchor_right = 1.0
	_sheet_panel.anchor_top = 0.0
	_sheet_panel.anchor_bottom = 1.0
	_sheet_panel.offset_left = 0.0
	_sheet_panel.offset_right = -Hud.MARGIN
	_sheet_scroll = ScrollContainer.new()
	_sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_sheet_panel.add_child(_sheet_scroll)
	_sheet = TargetSheet.new()
	_sheet.setup(catalog)
	_sheet.audio = audio
	_sheet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sheet_scroll.add_child(_sheet)
	_sheet.back_pressed.connect(deselect)
	_sheet.attack_pressed.connect(func(index: int, field: Dictionary) -> void:
		if _sheet.target().kind == RaidTarget.PLAYER:
			player_attack_pressed.emit(_sheet.target().id)
		else:
			attack_pressed.emit(index, field))

	_overlay_material = ShaderMaterial.new()
	_overlay_material.shader = preload("res://src/game/starmap.gdshader")
	_overlay_material.set_shader_parameter(&"ink", Hud.INK)
	_overlay_material.set_shader_parameter(&"cyan", Hud.ACCENT)
	_overlay = ColorRect.new()
	_overlay.material = _overlay_material
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.visible = false
	add_child(_overlay)
	set_process(false)


## Opens the map: the star map switching on over the base, then the system (at once when `instant`);
## `quick` (the return from a battle) goes straight into the system under a short fade from ink.
## Nothing while it is open or on its way in or out. `wanted`: a target's id to select once it is open, "" for none.
func open(state: BaseState, quick: bool = false, wanted: String = "") -> void:
	if _phase != Phase.CLOSED:
		return
	_wanted = wanted
	audio.play(&"map_open")
	_quit_on_back = get_tree().quit_on_go_back
	get_tree().quit_on_go_back = false
	_fit_scan()
	visible = true
	_selected = -1
	_show_sheet(false)
	_reset_labels(0)
	# A selection's widened limits never outlive the screen (Attack's close() keeps the selection).
	_view.camera.drop_allowance()
	_cards = _offered
	refresh(state)
	# The base's last frame kept as the picture before the system takes its place.
	if not instant and not quick:
		_freeze(1)
	_swap(true)
	_show_whole(false)
	_header.get_parent().visible = true
	_labels_holder.visible = true
	_place_toast()
	set_process(true)
	if instant or quick:
		_set_phase(Phase.OPEN)
	else:
		_switch = 0.0
		_set_phase(Phase.IN)
		_draw_switch(_switch)
	if instant:
		_view.finish_build()
	elif quick:
		# The opening shut and the dim whole: the screen all ink, fading out.
		_overlay_material.set_shader_parameter(&"side", 0)
		_draw_switch(0.0)
		_overlay_material.set_shader_parameter(&"dim", 1.0)
		_fade = _overlay.create_tween()
		_fade.tween_method(_set_dim, 1.0, 0.0, QUICK_FADE)
		_fade.tween_callback(_end_fade)


## Leaves the map the way it came in: the star map switching off, the base live under it and the
## system a picture of the screen (at once when `instant`); on the way in, the way in turns back where
## it is. The close button, the home planet and the device's back call it. During a quick open's fade
## it waits for the fade to end and a clean frame of the system to be drawn, then leaves.
func leave() -> void:
	if _fade != null and _fade.is_valid():
		_leave_waiting = true
		return
	if _phase == Phase.IN:
		_set_phase(Phase.OUT)
	elif _phase == Phase.OPEN:
		deselect()
		_header.get_parent().visible = false
		_labels_holder.visible = false
		toast_zone_changed.emit(Rect2())
		_switch = 1.0
		_freeze(2)
		_swap(false)
		_set_phase(Phase.OUT)
		_draw_switch(_switch)
	else:
		return
	if instant:
		finish_transition()


## Hides the map at once, quietly, wherever it was (Attack's battle takes the world next): the base
## given back as it was, and closed emitted.
func close() -> void:
	if _phase == Phase.CLOSED:
		return
	_set_phase(Phase.CLOSED)


## Ends the way in or out under way at once: in, the system shown whole; out, the base back and the
## map closed.
func finish_transition() -> void:
	match _phase:
		Phase.IN:
			_set_phase(Phase.OPEN)
		Phase.OUT:
			_set_phase(Phase.CLOSED)


## The camera at the whole system's framing at once, framed again for the screen as it is now,
## and the labels laid out over it.
func show_whole() -> void:
	_frame_system()
	_show_whole(false)
	_fresh = true
	_lay_out_labels()


## Compiles the system screen's new shaders (SpaceBackdrop.warm, about 70 ms, and the star map's)
## where their hitch does not show: main.gd calls it once at boot. The quad goes under the base's
## camera at its focus's depth, inside its near and far planes, so it draws; the star map's overlay
## is drawn as a pixel beside the screen (the screen is hidden), clear at its uniforms' defaults.
func warm() -> void:
	var holder := Node3D.new()
	base_camera.add_child(holder)
	holder.position = Vector3(0.0, 0.0, 1.0 - IsoCamera.DISTANCE)
	SpaceBackdrop.warm(holder)
	get_tree().create_timer(0.3).timeout.connect(holder.queue_free)
	var pixel := ColorRect.new()
	pixel.material = _overlay_material
	pixel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pixel.size = Vector2.ONE
	get_parent().add_child(pixel)
	get_tree().create_timer(0.3).timeout.connect(pixel.queue_free)


## Whether the map is open, or on its way in or out.
func is_open() -> bool:
	return _phase != Phase.CLOSED


## Whether the way in or out is under way.
func is_moving() -> bool:
	return _phase == Phase.IN or _phase == Phase.OUT


## The phase's start. Open, the overlay goes (a quick open's fade apart, which follows); closed, the
## base is back and the screen hidden.
func _set_phase(phase: Phase) -> void:
	_phase = phase
	if _fade != null and _fade.is_valid():
		_fade.kill()
	_fade = null
	toast_held.emit(phase == Phase.IN or phase == Phase.OUT)
	match phase:
		Phase.OPEN:
			_switch = 1.0
			_overlay.visible = false
			_unfreeze()
			_take_offered()
			_select_wanted()
		Phase.CLOSED:
			_switch = 0.0
			_leave_waiting = false
			_swap(false)
			_overlay.visible = false
			_unfreeze()
			_header.get_parent().visible = false
			_labels_holder.visible = false
			visible = false
			_layouts.release()
			get_tree().quit_on_go_back = _quit_on_back
			set_process(false)
			toast_zone_changed.emit(Rect2())
			closed.emit()


## The system in the base's place (true), or the base back (false), once each way.
func _swap(system: bool) -> void:
	if system == _swapped:
		return
	_swapped = system
	if system:
		world_swapped.emit(true)
		_view.camera.make_current()
		_view.camera.place(Vector3.ZERO, _view.camera.min_distance)
		_laid_revision = -1
		_fresh = true
	else:
		_view.camera.stop()
		_view.camera.drop_allowance()
		world_swapped.emit(false)
		base_camera.make_current()


## The camera at the whole system's framing: eased there over `seconds`, at once for 0.
func _show_whole(animate: bool, seconds: float = 0.0) -> void:
	var at := Vector3(_whole.x, 0.0, _whole.z)
	if animate:
		_view.camera.ease_to(at, _whole.w, seconds)
	else:
		_view.camera.place(at, _whole.w)


func _process(delta: float) -> void:
	if is_moving():
		_advance_switch(delta)
	if _view.collect():
		_laid_revision = -1
	if _swapped and _phase != Phase.CLOSED:
		var view_size := get_viewport_rect().size
		if _view.camera.revision != _laid_revision or view_size != _laid_size or _moving:
			if view_size != _laid_size and _laid_size != Vector2.ZERO:
				_frame_system()
				_show_sheet(_sheet_panel.visible)
				_fresh = true
			_lay_out_labels(delta)
		_fit_sky(delta)


## The way in or out, a frame on: the star map's progress, and the phase's end once it is through.
func _advance_switch(delta: float) -> void:
	if get_window().size != _switch_window:
		finish_transition()
		return
	if _phase == Phase.IN:
		_switch = minf(_switch + delta / SWITCH_IN, 1.0)
	else:
		_switch = maxf(_switch - delta / SWITCH_OUT, 0.0)
	_draw_switch(_switch)
	if (_phase == Phase.IN and _switch >= 1.0) or (_phase == Phase.OUT and _switch <= 0.0):
		finish_transition()


## The overlay at the star map's progress `p`: over the whole screen, whatever the safe area, its opening,
## dim, tint and edges as the mock drew them, its sizes scaled by the screen's height.
func _draw_switch(p: float) -> void:
	var rect := get_viewport_rect()
	var scale := rect.size.y / MOCK_HEIGHT
	var wide := 1.0 - pow(1.0 - clampf(p / LINE_GROWS, 0.0, 1.0), 3.0)
	var t := clampf((p - OPENS_AT) / OPENS, 0.0, 1.0)
	var tall := 4.0 * t * t * t if t < 0.5 else 1.0 - pow(2.0 - 2.0 * t, 3.0) * 0.5
	_overlay.visible = true
	_overlay.global_position = rect.position
	_overlay.size = rect.size
	_overlay_material.set_shader_parameter(&"size", rect.size)
	_overlay_material.set_shader_parameter(&"scale", scale)
	_overlay_material.set_shader_parameter(&"opening", Vector2(wide * rect.size.x, lerpf(LINE * scale, rect.size.y, tall)))
	_overlay_material.set_shader_parameter(&"dim", DIM * smoothstep(0.0, DIM_UNTIL, p))
	_overlay_material.set_shader_parameter(&"tint", 1.0 - smoothstep(TINT_FROM, TINT_UNTIL, p))
	_overlay_material.set_shader_parameter(&"glow", 1.0 - smoothstep(GLOW_FROM, 1.0, p))


## A quick open's fade: the overlay's ink at `alpha`.
func _set_dim(alpha: float) -> void:
	_overlay_material.set_shader_parameter(&"dim", alpha)


## A quick open's fade over: the overlay hidden and, if a leave waits, the leave made at the next
## frame's start, once this frame has drawn the system clean for the picture.
func _end_fade() -> void:
	_overlay.visible = false
	_fade = null
	if _leave_waiting:
		_leave_waiting = false
		get_tree().process_frame.connect(leave, CONNECT_ONE_SHOT)


## The screen's last frame kept as the overlay's picture, for `side` (1 the base's, the way in; 2 the
## system's, the way out): a SubViewport the screen's size that draws the screen's texture once,
## before the screen draws its next frame, and keeps it, on the GPU (no read back).
func _freeze(side: int) -> void:
	_unfreeze()
	var screen := get_viewport().get_texture()
	_still = SubViewport.new()
	_still.size = Vector2i(screen.get_size())
	_still.disable_3d = true
	_still.render_target_update_mode = SubViewport.UPDATE_ONCE
	var copy := TextureRect.new()
	copy.texture = screen
	_still.add_child(copy)
	add_child(_still)
	_overlay_material.set_shader_parameter(&"picture", _still.get_texture())
	_overlay_material.set_shader_parameter(&"side", side)
	_switch_window = get_window().size


## The picture dropped, its viewport and its texture freed.
func _unfreeze() -> void:
	if _still == null:
		return
	_overlay_material.set_shader_parameter(&"picture", null)
	_still.queue_free()
	_still = null


## A touch while the way in or out runs skips it, and the whole of that touch (its press, drags and
## release, as a touch and as the mouse events emulated from it or it from them) is swallowed, so it
## presses nothing under it: the base's HUD, the system's header, the world.
func _input(event: InputEvent) -> void:
	var pointer := event is InputEventScreenTouch or event is InputEventMouseButton
	if is_moving() and pointer and event.is_pressed():
		finish_transition()
		_swallowing = true
	if not _swallowing:
		return
	if pointer or event is InputEventScreenDrag or event is InputEventMouseMotion:
		get_viewport().set_input_as_handled()
	if pointer and not event.is_pressed():
		# The touch's other events (emulated) come in the same flush; stop once it is through.
		_stop_swallowing.call_deferred()


func _stop_swallowing() -> void:
	_swallowing = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _phase != Phase.CLOSED:
		# On the way in, it turns back; on the way out, it ends.
		if _phase == Phase.OUT:
			finish_transition()
			return
		_tap(&"map_close")
		leave()
	elif what == NOTIFICATION_PREDELETE and _view != null and not _view.is_inside_tree():
		# The scene is out of the tree while the base shows, so nothing else frees it.
		_view.free()


## Fills the header, the hint and the planets from the state (a scan, a field cleared, the Command
## Center grown). The targets are made again only when what they come from changed; a new set (a
## scan) changes over, deselects and shows the whole system again. Other players among the same
## outposts change over alone (_change_players).
func refresh(state: BaseState) -> void:
	_state = state
	var home := "Command Center %d" % state.cc_level()
	if _labels[0].owner.text != home:
		_labels[0].owner.text = home
		_laid_revision = -1
	var hint := _hint.visible
	_show_hint()
	var sector := state.sector
	var key := [sector.sector_seed, sector.epoch, sector.cc, sector.capacity.duplicate(), sector.cleared.duplicate(),
		state.cc_level(), _cards]
	if hint != _hint.visible and key == _targets_key:
		_frame_system()
	if key != _targets_key:
		_targets_key = key
		var targets := RaidTargets.merge(_catalog, RaidTargets.of(_catalog, state), _cards)
		var old := _view.targets
		var players := _players_key(old) != _players_key(targets)
		var animate := _swapped and _phase == Phase.OPEN
		_view.show_planets(state.cc_level(), targets, animate)
		_fill_labels()
		var new_set := SystemView.outpost_ids(old) != SystemView.outpost_ids(targets)
		if new_set:
			# A new set's labels fade in at their own planets, none carried over from the old.
			_reset_labels(1)
		if _selected >= 0 and new_set:
			deselect()
		if players and not new_set:
			_change_players(old)
		else:
			if _selected >= 0 and _view.targets[_selected].cleared:
				_sheet.show_target(_view.targets[_selected], _field)
				_fit_sheet()
			_frame_system()
		if new_set and _phase == Phase.OPEN:
			_show_whole(true, SystemView.CHANGE_OUT + SystemView.CHANGE_IN)
	tick(state)


## The players on offer, a list of up to RaidTargets.MAX_PLAYERS cards (BaseSnapshot.card_of's shape),
## in place of any there were, at any time; what is not a whole card is skipped
## (RaidTargets.whole_cards), whatever a network sent. Open, they change over among the outposts,
## which stay as they are, and a selected player who is no longer there closes their sheet; on the way
## in they wait for its end, so nothing moves under it; closed, they show from the next opening.
func set_player_cards(cards: Variant) -> void:
	_offered = RaidTargets.whole_cards(_catalog, cards)
	if _phase == Phase.OPEN:
		_take_offered()


## Selects the target the map was opened for, once it is open; nothing when that is no longer there.
func _select_wanted() -> void:
	for i: int in _view.targets.size():
		if _wanted != "" and _view.targets[i].id == _wanted:
			select(i)
	_wanted = ""


func _take_offered() -> void:
	_cards = _offered
	refresh(_state)


## Says `text` on a chip after the title, why there are no other players on the map; "" for nothing to
## say. It gives way to the sheet, as Scan does: the header is narrower then.
func set_status(text: String) -> void:
	if _status_words.text != text:
		_status_words.text = text
		_status.visible = text != "" and not is_sheet_open()


## Player `target_id`'s base as scouted, the sim's defender with its hidden types left out
## (BaseSnapshot.scouted): the sheet shows it, its loot and Attack. One that is not whole
## (RaidTargets.whole_defender) is a failed scout. Nothing unless that player is selected and their
## base not in yet; one that comes after a failure is taken.
func set_scouted(target_id: Variant, defender: Variant) -> void:
	if not _is_unscouted(target_id):
		return
	var base := RaidTargets.whole_defender(_catalog, defender)
	if base.is_empty():
		set_scout_failed(target_id, "")
		return
	_scout_failed = false
	_field = {"defender": base}
	var target := _view.targets[_selected]
	target.loot = RaidTargets.loot_of(_catalog, base)
	_sheet.show_target(target, _field)
	_fit_sheet()


## Player `target_id` cannot be scouted, `reason` its code (OnlineText; "", or
## anything but a string, for none known): the sheet says why, with no Attack. Nothing unless that player is selected and their base
## not in.
func set_scout_failed(target_id: Variant, reason: Variant) -> void:
	if not _is_unscouted(target_id):
		return
	_scout_failed = true
	_scout_reason = reason if typeof(reason) == TYPE_STRING else ""
	_sheet.show_failed(_scout_reason)
	_fit_sheet()


## The attack on player `target_id` is being begun, "" for none anymore: their sheet's Attack says so and
## cannot be pressed (TargetSheet.set_setting_off). Whoever is selected meanwhile keeps their own.
func set_setting_off(target_id: String) -> void:
	_sheet.set_setting_off(target_id)


## What attacking a player does to one's own shield, "" for nothing (TargetSheet.set_shield_cost).
func set_shield_cost(text: String) -> void:
	var before := _sheet.shield_cost()
	_sheet.set_shield_cost(text)
	# Its line needs room, on a screen with little.
	if (_sheet.shield_cost() == "") != (before == "") and is_sheet_open():
		_fit_sheet()


## The target `target_id` is a base of a war's (TargetSheet.set_war).
func set_war(target_id: String, words: String, can_attack: bool) -> void:
	var before := _sheet.shield_cost()
	_sheet.set_war(target_id, words, can_attack)
	if (_sheet.shield_cost() == "") != (before == "") and is_sheet_open():
		_fit_sheet()


## Closes the sheet of `target_id`, if it is the one selected.
func close_sheet_of(target_id: String) -> void:
	if _selected >= 0 and _view.targets[_selected].id == target_id:
		deselect()


## Whether `target_id`, which may be anything, is the player selected, their base not in.
func _is_unscouted(target_id: Variant) -> bool:
	return typeof(target_id) == TYPE_STRING and _selected >= 0 and _view.targets[_selected].id == target_id \
		and _view.targets[_selected].kind == RaidTarget.PLAYER and _field.is_empty()


## What the map shows of the players of `targets`: another list of these is another set of players.
static func _players_key(targets: Array[RaidTarget]) -> Array:
	var key := []
	for target: RaidTarget in targets:
		if target.kind == RaidTarget.PLAYER:
			key.append([target.id, target.name, target.cc, target.points, target.tier])
	return key


## The players changed among the same outposts, from the targets `old`: a new player's label starts
## hidden, every other label going on as it was; the selection and the marker follow their target,
## or end with it; and the framing takes the new planets in without a jump: a view on the whole system
## eases to the new whole one, any other stays where it is, but for easing back inside its new limits.
## The sky's far features keep the places the scan's first fit gave them.
func _change_players(old: Array[RaidTarget]) -> void:
	var targets := _view.targets
	var now: Dictionary[String, int] = {}
	for i: int in targets.size():
		now[targets[i].id] = i
		if i >= old.size() or old[i].id != targets[i].id:
			_hide_label(i + 1)
			_since[i + 1] = REST
	_marker_k = now.get(old[_marker_k - 1].id, -1) + 1 if _marker_k > 0 else -1
	if _marker_k <= 0:
		_marker_k = -1
		_marker_alpha = 0.0
	# The planets' places on screen at the last layout, so that the next is no cut.
	if not _centers.is_empty():
		_centers.resize(targets.size() + 1)
		_radii.resize(targets.size() + 1)
		_reaches.resize(targets.size() + 1)
		_speeds.resize(targets.size() + 1)
	var was := old[_selected] if _selected >= 0 else null
	_selected = now.get(was.id, -1) if was != null else -1
	if not _swapped:
		_frame_system()
		return
	var camera := _view.camera
	var on_whole := _is_whole(camera.heading())
	var easing := camera.is_easing()
	var focus := camera.focus
	var distance := camera.distance
	_frame_system()
	camera.allow(Vector2(focus.x, focus.z), distance, distance)
	camera.place(focus, distance)
	if _selected >= 0:
		var target := targets[_selected]
		if target.kind == RaidTarget.PLAYER and not _field.is_empty():
			target.loot = RaidTargets.loot_of(_catalog, _field["defender"])
		_sheet.show_target(target, _field)
		if _scout_failed:
			_sheet.show_failed(_scout_reason)
		_fit_sheet()
		if easing or target.place != was.place or target.radius != was.radius:
			_ease_to_selected()
	elif was != null:
		deselect()
	elif on_whole:
		camera.settle(Vector3(_whole.x, 0.0, _whole.z), _whole.w, SystemView.CHANGE_OUT + SystemView.CHANGE_IN)
	else:
		camera.relax(SELECT_SECONDS)


## Whether `framing` (focus x, z and distance as x, z and w) is the whole system's.
func _is_whole(framing: Vector4) -> bool:
	return Vector2(framing.x - _whole.x, framing.z - _whole.z).length() < 0.01 and absf(framing.w - _whole.w) < 0.01


## The 1 s tick: Scan's countdown, its mark dimmed with its text while it cannot be pressed.
func tick(state: BaseState) -> void:
	var left := state.scan_seconds_left()
	if left == _scan_seconds:
		return
	_scan_seconds = left
	_scan_button.disabled = left > 0
	_scan_button.text = "SCAN" if left == 0 else "SCAN  %s" % Format.duration(left)
	_scan_mark.modulate.a = Hud.DISABLED_ALPHA if left > 0 else 1.0


func _show_hint() -> void:
	var shown := _state != null and _state.sector.cc < _state.cc_level()
	if _hint.visible != shown:
		_hint.visible = shown
		_place_toast()


## The zoom's range and the pan's bounds for the planets shown, and the whole system's framing:
## every planet and the home planet inside the room under the header, with room round them for the
## labels; the closest zoom the home planet filling CLOSEST_SHARE of the screen's height.
func _frame_system() -> void:
	var camera := _view.camera
	var centers := PackedVector3Array([Vector3.ZERO])
	var radii := PackedFloat32Array([PlanetModels.HOME_REACH])
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	for target: RaidTarget in _view.targets:
		centers.append(SystemView.place_of(target))
		radii.append(SystemView.reach_of(target))
		bounds = bounds.expand(target.place)
	camera.min_distance = camera.distance_filling(PlanetModels.HOME_RADIUS, CLOSEST_SHARE)
	var room := _room(false).grow_individual(-SIDE_ROOM, 0.0, -SIDE_ROOM, 0.0)
	_whole = camera.fit(centers, radii, room, get_viewport_rect().size, LABEL_GAP + FAR_LABEL_ROOM)
	bounds = bounds.expand(Vector2(_whole.x, _whole.z))
	camera.setup(bounds, camera.min_distance, maxf(_whole.w, camera.min_distance))
	var sky := _view.frame_sky(Vector3(_whole.x, 0.0, _whole.z), _whole.w, get_viewport_rect().size)
	_view.fade_at_once = instant
	if sky != SystemView.SKY_KEPT:
		_sky_fit = true
		_sky_fit_waited = 0.0
		_fit_labels_laid = false
		_sky_fit_anywhere = sky == SystemView.SKY_RESIZED


## The room the planets are framed in, in screen pixels: under the header (and the hint when it
## shows), and left of the sheet when `with_sheet`.
func _room(with_sheet: bool) -> Rect2:
	var area := get_global_rect()
	var top := area.position.y + Hud.MARGIN + HEADER_HEIGHT + SHEET_GAP
	if _hint.visible:
		top += _hint.get_combined_minimum_size().y + 12.0
	var right := area.end.x - Hud.MARGIN
	if with_sheet:
		right = area.position.x + area.size.x * (1.0 - SHEET_SHARE) - SHEET_GAP
	return Rect2(area.position.x + Hud.MARGIN, top, right - area.position.x - Hud.MARGIN,
		area.end.y - Hud.MARGIN - top)


## Selects target `i` (its position in the view's targets): the sheet shows it at once, waiting
## for its field until OutpostLayouts says it is laid out (_on_field_ready), a cleared target in its
## cleared state, a player until their scout, asked for here (scout_requested), is answered; and the
## camera eases to frame it in the room the sheet leaves (_select_framing).
## False, and nothing changes, for an index that is not a target.
func select(i: int) -> bool:
	if _state == null or i < 0 or i >= _view.targets.size():
		return false
	var target := _view.targets[i]
	var player := target.kind == RaidTarget.PLAYER
	if player and i == _selected and not _scout_failed:
		# Tapped again while scouted or being scouted: the scout asked for stands.
		_ease_to_selected()
		return true
	_selected = i
	_scout_failed = false
	_field = {} if player else _layouts.field(target.index)
	if player:
		target.loot = {}
	elif _field.is_empty():
		_layouts.request(_state, target.index)
		_field = _layouts.field(target.index)
	_sheet.show_target(target, _field)
	_show_sheet(true)
	_marker.color = TargetSheet.color_of(target)
	audio.play(&"field_open")
	_ease_to_selected()
	# Last, as it may be answered at once.
	if player:
		scout_requested.emit(target.id)
	return true


## The camera eased to the selected planet's framing.
func _ease_to_selected() -> void:
	var framing := _select_framing(_selected + 1)
	# A planet at the system's edge is framed left of the sheet, past the planets' own bounds, and a
	# small one nearer than the closest zoom: the camera allows the framing until the deselection
	# relaxes it back inside its own limits.
	_view.camera.allow(Vector2(framing.x, framing.z), framing.w)
	_view.camera.ease_to(Vector3(framing.x, 0.0, framing.z), framing.w, SELECT_SECONDS)


## The framing (focus x, z and distance as x, z and w) of planet `k` selected: SELECT_SHARE of the
## tighter side of the room the sheet leaves across, or less where its reach (its rings and moons)
## would not then lie inside the room, centered in it, nearer than the closest zoom where a small planet needs it (select() then
## allows it). Nothing steps back for the neighbors: what falls behind the sheet is hidden by it, and
## one poking into the room or partly behind the title or the close button is no matter. Centered,
## no other planet's center can lie nearer the room's middle than the selected one's, so the selected
## planet is always what the room is about.
func _select_framing(k: int) -> Vector4:
	var camera := _view.camera
	var target := _view.targets[k - 1]
	var fitted := camera.fit(PackedVector3Array([SystemView.place_of(target)]),
		PackedFloat32Array([maxf(target.radius / SELECT_SHARE, SystemView.reach_of(target))]), _room(true),
		get_viewport_rect().size, 0.0, SystemCamera.NEAR * 2.0)
	return Vector4(fitted.x, 0.0, fitted.z, minf(fitted.w, camera.max_distance))


## A field laid out: the sheet's, when it is the selected target's.
func _on_field_ready(index: int) -> void:
	if _selected >= 0 and _view.targets[_selected].index == index and _field.is_empty():
		_field = _layouts.field(index)
		_sheet.set_field(_field)


## No target selected: the sheet closes; the camera stays where it is, but for easing back inside
## its own limits where the selection's framing went past them (SystemCamera.relax).
func deselect() -> void:
	_selected = -1
	_field = {}
	_scout_failed = false
	_show_sheet(false)
	_view.camera.relax(SELECT_SECONDS)


## The sheet's panel shown or hidden, the header's close button moved left of it while it shows and
## Scan hidden (as on the sector map's detail, so the toast keeps its room in the narrower header),
## and the labels laid out again round it.
func _show_sheet(on: bool) -> void:
	_sheet_panel.visible = on
	if on:
		_fit_sheet()
	_scan_button.visible = not on
	_status.visible = not on and _status_words.text != ""
	_column.offset_right = -Hud.MARGIN - (size.x * SHEET_SHARE + SHEET_GAP if on else 0.0)
	_laid_revision = -1


## The sheet's panel in the screen panel's look, SHEET_EDGE from the safe area's top and bottom with
## the room SHEET_PAD inside it, or on a safe area under SHEET_TALL the short ones (both boxes made at
## the first showing, when the theme is there); the sheet at least SHEET_FLOOR tall, a cleared
## target's line (or a failed scout's, or what attacking costs the player's shield) more, so where the safe area is shorter still it scrolls,
## shown at its bottom, Back and Attack.
func _fit_sheet() -> void:
	if _sheet_boxes.is_empty():
		for pad: Vector4 in [SHEET_PAD, SHEET_PAD_SHORT]:
			var box := (_sheet_panel.get_theme_stylebox("panel") as InkBox).copy()
			box.content_margin_left = pad.x
			box.content_margin_top = pad.y
			box.content_margin_right = pad.z
			box.content_margin_bottom = pad.w
			_sheet_boxes.append(box)
	var short := size.y < SHEET_TALL
	_sheet_panel.add_theme_stylebox_override("panel", _sheet_boxes[1 if short else 0])
	var edge := SHEET_EDGE_SHORT if short else SHEET_EDGE
	_sheet_panel.offset_top = edge
	_sheet_panel.offset_bottom = -edge
	var lined := _selected >= 0 and (_view.targets[_selected].cleared or _scout_failed or _sheet.shield_cost() != "")
	_sheet.custom_minimum_size.y = SHEET_FLOOR + (SHEET_CLEARED if lined else 0.0)
	_sheet_scroll.set_deferred(&"scroll_vertical", 1 << 20)


## Whether the sheet shows.
func is_sheet_open() -> bool:
	return _sheet_panel.visible


## The planet a tap at `at` (screen pixels) picks: 0 for the home planet, i + 1 for target i, -1
## for none. A planet's disc counts grown to TAP_MIN across; a label shown (or fading in, where it is
## drawn; not one fading out) counts as its planet; of several, the nearest center wins.
func pick(at: Vector2) -> int:
	if _laid_revision != _view.camera.revision:
		_lay_out_labels()
	var best := -1
	var nearest := INF
	for k: int in _centers.size():
		var reach := maxf(_radii[k], TAP_MIN * 0.5)
		var away := at.distance_to(_centers[k])
		var hit := away <= reach or (_shown[k] == 1 and _drawn[k].has_point(at))
		if hit and away < nearest:
			nearest = away
			best = k
	return best


func _on_tapped(at: Vector2) -> void:
	if _phase != Phase.OPEN:
		return
	var k := pick(at)
	if k == 0:
		_tap(&"map_close")
		# Deferred: the way out takes the view, whose input is still handling this tap, out of the tree.
		leave.call_deferred()
	elif k < 0 or not select(k - 1):
		deselect()


## The labels over their planets, for the view as it is now, and their moves `delta` seconds on (0
## for a layout alone, as pick's): each planet's screen center and radius; each label's look, near
## from NEAR_PX across and far again under NEAR_BACK of it; its place (_place_label), the rect it
## heads for; then its moves stepped (_step_label) and it drawn on its planet's center this frame
## (_draw_label); then the selection marker's. Allocates nothing but a look's column shown again (its
## container sorting).
func _lay_out_labels(delta: float = 0.0) -> void:
	var camera := _view.camera
	_laid_revision = camera.revision
	_laid_size = get_viewport_rect().size
	var fresh := _fresh
	_fresh = false
	_moving = false
	var count := _view.targets.size() + 1
	if _centers.size() != count:
		_centers.resize(count)
		_radii.resize(count)
		_reaches.resize(count)
		_speeds.resize(count)
		fresh = true
	var view := get_viewport_rect().size
	var to_local := _labels_holder.get_global_transform().affine_inverse()
	for k: int in count:
		var center := Vector3.ZERO if k == 0 else SystemView.place_of(_view.targets[k - 1])
		var radius := PlanetModels.HOME_RADIUS if k == 0 else _view.targets[k - 1].radius
		var reach := PlanetModels.HOME_REACH if k == 0 else SystemView.reach_of(_view.targets[k - 1])
		var was := _centers[k]
		var was_reach := _reaches[k]
		_centers[k] = camera.project(center, camera.focus, camera.distance, view)
		_radii[k] = camera.screen_radius(center, radius, camera.focus, camera.distance, view)
		_reaches[k] = camera.screen_radius(center, reach, camera.focus, camera.distance, view)
		# Its center's speed and its reach's (a zoom carries a label out as the reach grows).
		if fresh:
			_speeds[k] = 0.0
		elif delta > 0.0:
			var moved := was.distance_to(_centers[k]) + absf(_reaches[k] - was_reach)
			_speeds[k] = lerpf(_speeds[k], moved / delta, 0.5)
	# The labels keep under the header (and the hint) and left of the sheet.
	var screen := Rect2(Vector2.ZERO, view)
	var top := (_hint if _hint.visible else _header).get_global_rect().end.y
	screen = screen.intersection(Rect2(0.0, top,
		_sheet_panel.get_global_rect().position.x if _sheet_panel.visible else view.x, view.y - top))
	_room_rect = screen
	for k: int in range(count, _labels.size()):
		_hide_label(k)
	for k: int in _order:
		var label := _labels[k]
		if k > 0:
			var across := _radii[k] * 2.0
			var near := across >= NEAR_PX \
				or (label.is_near and not fresh and across >= NEAR_PX * NEAR_BACK)
			# Seen, a change of look is a change like any other and waits out the label's rest.
			if near != label.is_near and (fresh or _alphas[k] <= 0.0):
				label.is_near = near
			elif near != label.is_near and _since[k] >= REST:
				label.is_near = near
				_since[k] = 0.0
		_place_label(k, _look_size(label, 1.0 if label.is_near else 0.0), screen, Rect2(Vector2.ZERO, view), fresh)
		_step_label(k, delta, fresh)
		_draw_label(k, to_local)
	_lay_out_marker(count, delta, to_local)
	_fit_count = count
	_fit_top = top
	_fit_labels_laid = true


## Once the camera rests after the view laid a new sky out (a new set's whole framing, or a resized or
## turned screen; or SKY_FIT_WAIT after the labels were first laid, wherever it rests), places the sky's
## far features (SystemView.fit_sky) as that camera sees them, clear of where the labels the last
## layout placed head and of the HUD: the band across the top down to the header's (and the hint's)
## foot. Fitted off the whole framing, they are fitted again when the camera comes back to rest on it,
## so they are right there too. Called every frame the map shows, so a camera at rest still gets them.
func _fit_sky(delta: float) -> void:
	# The camera at rest: no ease, no finger on it, no glide (SystemCamera.is_resting).
	if is_moving() or not _fit_labels_laid or not _view.camera.is_resting():
		_sky_fit_waited += delta if _sky_fit else 0.0
		return
	var camera := _view.camera
	var whole := _is_whole(camera.heading())
	# Fitted off the whole framing, they are fitted again for it when the camera comes back to rest on it.
	if not _sky_fit and not _fitted_whole and whole:
		_sky_fit = true
		_sky_fit_anywhere = false
	if not _sky_fit:
		return
	_sky_fit_waited += delta
	# A player who pans or zooms away at once still gets the far features, SKY_FIT_WAIT after the
	# labels began to settle, fitted where the camera rests then.
	if not whole and not _sky_fit_anywhere and _sky_fit_waited < SKY_FIT_WAIT:
		return
	_sky_fit = false
	_fitted_whole = whole
	_view.fade_at_once = instant
	var view := get_viewport_rect().size
	var blocked: Array[Rect2] = [Rect2(0.0, 0.0, view.x, _fit_top)]
	for k: int in _fit_count:
		if label_shown(k):
			blocked.append(_rects[k])
	_view.fit_sky(blocked, camera.global_position)


## Label `k`'s place for a box of `box` (the look it is heading for), the room it keeps inside
## `screen` (under the header and the hint, left of the sheet, on the screen `view`): kept on its side
## while that side still lies in `screen` and covers no planet and no label placed before it;
## otherwise the first of below, right, left and above that does, with ROOM_MARGIN to spare if one
## will, else without, but for while the camera eases (a selection's framing, a relax), when it does
## not turn. None (hidden) for the selected planet while the sheet shows it, or where no place will
## do. `screen` and the planets are hard limits: a label crossing one changes side or hides. So that
## nothing chatters, a label rests REST seconds after any change (it appeared, hid, turned or, seen,
## changed look) before it may change again: one that cannot keep its side within its rest is held
## on it, whatever is in its way (the selection's giving way too), drawn inside the room, at its edge
## if its planet has gone past it; one that hid stays hidden. A hidden label appears only on a side
## clear of the hard limits (the planets as well) by EDGE_ROOM and by how far its planet moves in REST
## at its speed now, its planet's center as far inside `view`, and not while the camera eases, so one
## drifting off does not fade in only to fade out; a player's, on a view that is still, needs no more
## than the hard limits. A `fresh` layout (a cut) places it as a hidden
## one, with no margins, and starts no rest.
func _place_label(k: int, box: Vector2, screen: Rect2, view: Rect2, fresh: bool) -> void:
	var showing := _shown[k] == 1 and _sides[k] >= 0 and not fresh
	var rest := REST if fresh else 0.0
	# The selected planet's label gives way to the sheet, which says the same.
	var selected := _sheet_panel.visible and k == _selected + 1
	var side := -1
	_holding[k] = 0
	if selected:
		pass
	elif showing:
		if _fits(_label_rect(k, box, _sides[k]), screen, k, 0.0, 0.0):
			side = _sides[k]
		elif _since[k] >= REST and not _view.camera.is_easing():
			# Another side where one fits (past a hard limit or with a label in its way); during the
			# camera's ease (a selection's framing, a relax) none: it fades out once instead.
			side = _first_fit(k, box, screen, ROOM_MARGIN)
		if side < 0 and _is_player(k) and _covers(k, box, _sides[k], screen) < INF:
			side = _sides[k]
	elif fresh:
		side = _first_fit(k, box, screen, 0.0, 0.0)
		if side < 0 and _is_player(k):
			side = _least_cover(k, box, screen)
	elif _since[k] >= REST and not _view.camera.is_easing():
		var edge := EDGE_ROOM + _speeds[k] * REST
		# At a speed that leaves no room inside that margin, it does not appear (and the rects are
		# never grown inside out).
		if 2.0 * edge < minf(screen.size.x, screen.size.y) and view.grow(-edge).has_point(_centers[k]):
			side = _first_fit(k, box, screen.grow(-edge), ROOM_MARGIN, ROOM_MARGIN, edge)
		if side < 0 and _is_player(k):
			# A player's needs none of that margin once the view is still, when nothing can carry it off.
			if _speeds[k] < STILL:
				side = _first_fit(k, box, screen, 0.0)
				if side < 0:
					side = _least_cover(k, box, screen)
			else:
				_moving = true
	if side < 0 and showing and _since[k] < REST:
		# Changed a moment ago (appeared, turned or changed look): held on its side until it has
		# rested REST, whatever is in its way (the selection's giving way included), drawn inside
		# the room (_draw_label).
		side = _sides[k]
		_holding[k] = 1
	if side < 0:
		if _shown[k] == 1:
			_since[k] = rest
		_shown[k] = 0
		return
	if _shown[k] == 0:
		_since[k] = rest
	if side == _sides[k] and _holding[k] == 0 and _clamped[k] == 1 and _glides[k] >= 1.0 \
			and _alphas[k] > 0.0:
		# Let go of the room's edge where it was held: it glides back onto its side from where it is.
		_glides[k] = 0.0
		_glide_from[k] = _offsets[k]
	if side != _sides[k]:
		# Seen, it glides round from where it is drawn; unseen, it is simply there.
		_glides[k] = 0.0 if _alphas[k] > 0.0 and _sides[k] >= 0 and not fresh else 1.0
		_glide_from[k] = _offsets[k]
		_since[k] = rest
		_sides[k] = side
	_rects[k] = _label_rect(k, box, side)
	_shown[k] = 1


## The first side for label `k`'s `box` that fits `screen` with `margin` to spare from planets
## (`planets` when given) and labels placed before it, or failing that with `least`, or -1; a player's
## tries the corners between the sides too.
func _first_fit(k: int, box: Vector2, screen: Rect2, margin: float, least: float = 0.0,
		planets: float = -1.0) -> int:
	var sides := 8 if _is_player(k) else 4
	for side: int in sides:
		if _fits(_label_rect(k, box, side), screen, k, margin if planets < 0.0 else planets, margin):
			return side
	if margin == least:
		return -1
	for side: int in sides:
		if _fits(_label_rect(k, box, side), screen, k, least, least):
			return side
	return -1


## A player's label where every side covers a planet: the side in `screen` clear of the labels placed
## before it that covers one least, so a player is not left without a name; -1 for none. Only on the
## whole system: nearer, a chip on another's planet would name it, and a pan makes room.
func _least_cover(k: int, box: Vector2, screen: Rect2) -> int:
	var best := -1
	var least := INF
	for side: int in 8:
		var cover := _covers(k, box, side, screen)
		if cover < least:
			least = cover
			best = side
	return best


## How far into a planet label `k`'s `box` on `side` reaches, pixels, at most over the planets (0 or less
## for none); INF off the whole system's framing, outside `screen` or over a label placed before it.
func _covers(k: int, box: Vector2, side: int, screen: Rect2) -> float:
	var rect := _label_rect(k, box, side)
	if not _is_whole(_view.camera.heading()) or not screen.encloses(rect) or not _clear(rect, k, true):
		return INF
	var most := 0.0
	for j: int in _centers.size():
		most = maxf(most, _room_of(j, k) - _centers[j].distance_to(_centers[j].clamp(rect.position, rect.end)))
	return most


## Whether `rect` lies in `screen` and, grown by `margin`, covers no planet and, grown by
## `label_margin`, no label placed before label `k` (none considered for a `label_margin` under 0).
func _fits(rect: Rect2, screen: Rect2, k: int, margin: float, label_margin: float) -> bool:
	return screen.encloses(rect) and _clear(rect.grow(margin), k, false) \
		and (label_margin < 0.0 or _clear(rect.grow(label_margin), k, true))


## Label `k`'s moves `delta` seconds on: its alpha to 1 while it shows and to 0 while it does not,
## its look to the one it heads for, its glide on; a label unseen (or a `fresh` layout) takes its
## look and its side at once, and one faded out forgets its side.
func _step_label(k: int, delta: float, fresh: bool) -> void:
	var near := 1.0 if _labels[k].is_near else 0.0
	if _alphas[k] <= 0.0 or fresh:
		_looks[k] = near
		_glides[k] = 1.0
	var wanted := float(_shown[k])
	if _alphas[k] < wanted:
		_alphas[k] = minf(_alphas[k] + delta / FADE_IN, wanted)
	else:
		_alphas[k] = maxf(_alphas[k] - delta / FADE_OUT, wanted)
	_looks[k] = move_toward(_looks[k], near, delta / LOOK_SECONDS)
	_glides[k] = minf(_glides[k] + delta / GLIDE_SECONDS, 1.0)
	# Resting at this layout: one more layout runs after the rest ends, held or not.
	var resting := _since[k] < REST
	_since[k] += delta
	if _alphas[k] <= 0.0 and _shown[k] == 0:
		_sides[k] = -1
	if _alphas[k] != wanted or _looks[k] != near or _glides[k] < 1.0 or resting or _holding[k] == 1:
		_moving = true


## Label `k` drawn: on its planet's center this frame plus its offset, the offset for its side and
## its box as the looks' cross-fade has it, or, gliding, part way round from where the glide began;
## kept inside the labels' room while it glides (and as it fades out, if it began to on the way); its
## two looks laid in its box against its planet's side, each at its share of the cross-fade; at its
## alpha, grown from APPEAR_SCALE about its planet's side as it fades in. Its drawn rect (scaled as
## drawn) is kept for picking, unseen as well.
func _draw_label(k: int, to_local: Transform2D) -> void:
	var label := _labels[k]
	if _sides[k] < 0:
		label.root.visible = false
		return
	var share := smoothstep(0.0, 1.0, _looks[k])
	var box := _look_size(label, share)
	var offset := _center_offset(k, box, _sides[k])
	if _glides[k] < 1.0:
		var t := 1.0 - (1.0 - _glides[k]) * (1.0 - _glides[k])
		offset = _arc(_glide_from[k], offset, t)
	var at := _centers[k] + offset - box * 0.5
	# Kept inside the labels' room while it glides round its planet or is held (_place_label); and so
	# on, should it start fading out, until it is gone (let go there, it would jump to where its
	# planet's move has put its side, out of the room). Let go while it shows only once its side is
	# in the room again and it has glided back onto it.
	if _glides[k] < 1.0 or _holding[k] == 1:
		_clamped[k] = 1
	elif (_shown[k] == 1 and _holding[k] == 0) or _alphas[k] <= 0.0:
		_clamped[k] = 0
	if _clamped[k] == 1:
		at = at.clamp(_room_rect.position, (_room_rect.end - box).max(_room_rect.position))
	# Its offset as drawn, where a glide starting now starts from.
	_offsets[k] = at + box * 0.5 - _centers[k]
	var anchor := _anchor(offset)
	var grown := 1.0 - (1.0 - _alphas[k]) * (1.0 - _alphas[k])
	var scale_now := lerpf(APPEAR_SCALE, 1.0, grown)
	# As drawn: scaled about its planet's side.
	_drawn[k] = Rect2(at + box * anchor * (1.0 - scale_now), box * scale_now)
	label.root.visible = _alphas[k] > 0.0
	if not label.root.visible:
		return
	label.root.position = to_local * at
	label.root.size = box
	label.root.pivot_offset = box * anchor
	label.root.modulate.a = _alphas[k]
	label.root.scale = Vector2.ONE * scale_now
	_lay_look(label.near_column, box, anchor, share)
	if label.far_column != null:
		_lay_look(label.far_column, box, anchor, 1.0 - share)


## A look's column in its label's `box`, against the side `anchor` says, at alpha `share` (hidden at
## none).
static func _lay_look(column: Control, box: Vector2, anchor: Vector2, share: float) -> void:
	column.visible = share > 0.0
	if not column.visible:
		return
	var size := column.get_combined_minimum_size()
	column.size = size
	column.position = (box - size) * anchor
	column.modulate.a = share


## Label `k` hidden at once, with no planet (fewer targets than labels).
func _hide_label(k: int) -> void:
	_shown[k] = 0
	_alphas[k] = 0.0
	_sides[k] = -1
	_labels[k].root.visible = false


## The selection marker, just outside its planet's reach, while the sheet shows a target: fading in
## and out (a deselected planet's fading where it was), closing in from MARKER_SCALE as it fades in.
## Another target selected while it shows, it fades out where it is and then in at the new planet
## (a glide between them would cross a screen the camera's ease is sweeping, the new planet often
## thousands of pixels off it as the ease begins).
func _lay_out_marker(count: int, delta: float, to_local: Transform2D) -> void:
	var on := marker_shown()
	if _marker_k >= count:
		_marker_k = -1
		_marker_alpha = 0.0
	if on and _marker_alpha <= 0.0:
		_marker_k = _selected + 1
	var wanted := 1.0 if on and _marker_k == _selected + 1 else 0.0
	if _marker_alpha < wanted:
		_marker_alpha = minf(_marker_alpha + delta / FADE_IN, wanted)
	else:
		_marker_alpha = maxf(_marker_alpha - delta / FADE_OUT, wanted)
	if _marker_alpha <= 0.0 and not on:
		_marker_k = -1
	_marker.visible = _marker_alpha > 0.0 and _marker_k >= 0
	if _marker_alpha != wanted or (on and _marker_k != _selected + 1):
		_moving = true
	if not _marker.visible:
		return
	var side := 2.0 * (_reaches[_marker_k] + MARKER_GAP)
	_marker.position = to_local * (_centers[_marker_k] - Vector2.ONE * side * 0.5)
	_marker.size = Vector2(side, side)
	_marker.pivot_offset = _marker.size * 0.5
	_marker.modulate.a = _marker_alpha
	var grown := 1.0 - (1.0 - _marker_alpha) * (1.0 - _marker_alpha)
	_marker.scale = Vector2.ONE * lerpf(MARKER_SCALE, 1.0, grown)


## Whether planet `k` is a player's.
func _is_player(k: int) -> bool:
	return k > 0 and _view.targets[k - 1].kind == RaidTarget.PLAYER


## Label `k`'s rect of `box` on `side` of its planet: 0 below, 1 right, 2 left, 3 above, and for a
## player's also the corners, 4 below right, 5 below left, 6 above right, 7 above left.
func _label_rect(k: int, box: Vector2, side: int) -> Rect2:
	return Rect2(_centers[k] + _center_offset(k, box, side) - box * 0.5, box)


## The center of label `k`'s `box` on `side` of its planet, from the planet's center: its reach and
## LABEL_GAP out.
func _center_offset(k: int, box: Vector2, side: int) -> Vector2:
	var reach := _reaches[k] + LABEL_GAP
	match side:
		0:
			return Vector2(0.0, reach + box.y * 0.5)
		1:
			return Vector2(reach + box.x * 0.5, 0.0)
		2:
			return Vector2(-reach - box.x * 0.5, 0.0)
		3:
			return Vector2(0.0, -reach - box.y * 0.5)
	# A corner: the box's own corner on the circle, halfway between two sides.
	return (box * 0.5 + Vector2.ONE * reach * sqrt(0.5)) * Vector2(1.0 if side % 2 == 0 else -1.0, 1.0 if side < 6 else -1.0)


## Part `t` of the way round the planet from offset `from` to offset `to`: the angle the shorter way
## and the distance between theirs.
static func _arc(from: Vector2, to: Vector2, t: float) -> Vector2:
	if from.length() < 0.5 or to.length() < 0.5:
		return from.lerp(to, t)
	var turn := wrapf(to.angle() - from.angle(), -PI, PI)
	return Vector2.from_angle(from.angle() + turn * t) * lerpf(from.length(), to.length(), t)


## Where a box whose center lies at `offset` from its planet holds against the planet's side, as a
## share of the box: (0.5, 0) below, its top's middle; (0, 0.5) right; between them round a corner.
static func _anchor(offset: Vector2) -> Vector2:
	var most := maxf(absf(offset.x), absf(offset.y))
	if most <= 0.0:
		return Vector2(0.5, 0.5)
	return Vector2(0.5, 0.5) - offset / most * 0.5


## Label `label`'s box at `share` of the way from its far look to its near (the home planet's one).
static func _look_size(label: PlanetLabel, share: float) -> Vector2:
	var near := label.near_column.get_combined_minimum_size()
	if label.far_column == null:
		return near
	return label.far_column.get_combined_minimum_size().lerp(near, share)


## How far out planet `j` keeps label `k` off it, pixels: its body, or a player's planet as far as its
## orbit for another planet's label, which lying across it would seem to name it.
func _room_of(j: int, k: int) -> float:
	return _radii[j] * PlanetModels.PLAYER_ORBIT if j != k and _is_player(j) else _radii[j]


## Whether `rect` covers no planet (_room_of; `labels` false) or no label placed before label `k` (true).
func _clear(rect: Rect2, k: int, labels: bool) -> bool:
	for j: int in _centers.size():
		if labels:
			if _ranks[j] < _ranks[k] and _shown[j] == 1 and _rects[j].intersects(rect):
				return false
			continue
		var nearest := Vector2(clampf(_centers[j].x, rect.position.x, rect.end.x),
			clampf(_centers[j].y, rect.position.y, rect.end.y))
		if nearest.distance_to(_centers[j]) < _room_of(j, k):
			return false
	return true


## The labels from `from` on hidden at once with nothing in motion (and, from the targets' first, the
## marker, which frames a target), and, with `cut`, the next layout a cut.
func _reset_labels(from: int, cut: bool = true) -> void:
	for k: int in range(from, _labels.size()):
		_hide_label(k)
		_glides[k] = 1.0
		_since[k] = REST
	if from <= 1:
		_marker_k = -1
		_marker_alpha = 0.0
		_marker.visible = false
	_fresh = _fresh or cut


## The labels' moves sized for the labels there are, the new ones hidden.
func _size_label_moves() -> void:
	var before := _sides.size()
	var count := _labels.size()
	_shown.resize(count)
	_rects.resize(count)
	_drawn.resize(count)
	_sides.resize(count)
	_alphas.resize(count)
	_looks.resize(count)
	_glides.resize(count)
	_glide_from.resize(count)
	_offsets.resize(count)
	_since.resize(count)
	_clamped.resize(count)
	_holding.resize(count)
	_reset_labels(before, before == 0)


## Every target's label filled from its target: the name, the owner and Command Center, the loot,
## the skulls, the far chip's band and coin, the stamps; a player's with their name, bounded, their
## Command Center and league, and their league points, no loot (only a scout tells it); a label made for a target the pool has none
## for (the pool is made for the catalog's fields).
func _fill_labels() -> void:
	if _labels.size() < _view.targets.size() + 1:
		while _labels.size() < _view.targets.size() + 1:
			_labels.append(_build_label())
		_size_label_moves()
	for k: int in range(1, _labels.size()):
		var label := _labels[k]
		if k - 1 >= _view.targets.size():
			continue
		var target := _view.targets[k - 1]
		label.name.text = target.name.to_upper()
		var player := target.kind == RaidTarget.PLAYER
		label.owner.text = "CC %d · %s" % [target.cc, LeagueRules.name_of(_catalog, target.tier)] if player else "%s · CC %d" % [target.owner, target.cc]
		label.far_name.visible = player
		label.far_rank.visible = player
		label.rank.visible = player
		_bound(label.name, NEAR_NAME if player else 0.0)
		if player:
			label.far_name.text = target.name.to_upper()
			_bound(label.far_name, FAR_NAME)
			label.points.text = "%s points" % Format.amount(target.points)
		var total := 0
		for res: String in _catalog.resources:
			var amount: int = target.loot.get(res, 0)
			label.loot_rows[res].visible = amount > 0
			label.loot[res].text = Format.compact(amount)
			total += amount
		label.far_total.text = Format.amount(target.points) if player else Format.compact(total)
		var skulls: int = _band_skulls.get(target.band, 0)
		for s: int in label.skulls.size():
			label.skulls[s].visible = s < skulls
			label.far_skulls[s].visible = s < skulls
		label.far.add_theme_stylebox_override("panel", _far_box(target.kind if player else target.band))
		label.near.add_theme_stylebox_override("panel", _near_box(target.kind if player else target.band))
		label.stamp.visible = target.cleared
		label.far_stamp.visible = target.cleared
	# The home planet's label first, then the players', so one of them is never left out for an
	# outpost's, then the outposts'.
	_order = PackedInt32Array([0])
	for player: bool in [true, false]:
		for i: int in _view.targets.size():
			if (_view.targets[i].kind == RaidTarget.PLAYER) == player:
				_order.append(i + 1)
	_ranks.resize(_order.size())
	for n: int in _order.size():
		_ranks[_order[n]] = n
	_laid_revision = -1


## `label` as wide as its words, or `most` pixels with an ellipsis where they are wider (0: no bound).
static func _bound(label: Label, most: float) -> void:
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if most > 0.0 else TextServer.OVERRUN_NO_TRIMMING
	var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x
	label.custom_minimum_size.x = minf(ceilf(width), most)


# --- Queries for the harness -----------------------------------------------------

func view() -> SystemView:
	return _view


## The phase of the way in or out (Phase), for the harness.
func phase() -> int:
	return _phase


func selected() -> int:
	return _selected


func selected_field() -> Dictionary:
	return _field


func sheet() -> TargetSheet:
	return _sheet


## The sheet's docked panel.
func sheet_panel() -> Control:
	return _sheet_panel


func scan_button() -> Button:
	return _scan_button


func close_button() -> Button:
	return _close_button


## The header's controls: the title's box, Scan and the close button.
func header_controls() -> Array[Control]:
	var controls: Array[Control] = [_title, _scan_button, _close_button]
	return controls


func hint_shown() -> bool:
	return _hint.visible


## The status chip's words while it shows, else ""; and the chip.
func status_text() -> String:
	return _status_words.text if _status.visible else ""


func status_chip() -> Control:
	return _status


func hint_strip() -> Control:
	return _hint


## Planet `k`'s (0 the home planet, i + 1 target i) screen center and radius at the last layout, and
## its label: its root; whether it shows (true while it shows or fades in, false while it fades out
## or is hidden); the rect it heads for (its side's, for the look it heads for) and the rect it is
## drawn at, the same once it has stopped moving; whether it is near (the look it heads for); its
## side (0 below, 1 right, 2 left, 3 above, -1 none) and its alpha.
func planet_center(k: int) -> Vector2:
	return _centers[k]


func planet_radius(k: int) -> float:
	return _radii[k]


## Planet `k`'s reach on screen (its rings and moons), at the last layout.
func planet_reach(k: int) -> float:
	return _reaches[k]


func planet_count() -> int:
	return _centers.size()


## The selection marker (drawn while a target is selected and while it fades out after), and whether
## it is to show (a target selected, the sheet showing).
func marker() -> Control:
	return _marker


func marker_shown() -> bool:
	return _sheet_panel.visible and _selected >= 0 and _selected < _view.targets.size()


## The star map's overlay of the way in and out, and whether it holds a still picture of the screen.
func overlay() -> Control:
	return _overlay


func has_still() -> bool:
	return _still != null


## The still picture of the screen the way in or out shows, or null.
func still_picture() -> Texture2D:
	return _still.get_texture() if _still != null else null


func label(k: int) -> Control:
	return _labels[k].root


func label_shown(k: int) -> bool:
	return _shown[k] == 1


func label_rect(k: int) -> Rect2:
	return _rects[k]


func label_drawn_rect(k: int) -> Rect2:
	return _drawn[k]


func label_near(k: int) -> bool:
	return _labels[k].is_near


func label_side(k: int) -> int:
	return _sides[k]


func label_alpha(k: int) -> float:
	return _alphas[k]


## Whether label `k` is held on its side, resting after a change though it has lost its place.
func label_held(k: int) -> bool:
	return _holding[k] == 1


## The room the labels keep inside at the last layout (under the header and the hint, left of the
## sheet, on screen).
func label_room() -> Rect2:
	return _room_rect


## Label `k`'s words as shown (the near look's and the far one's alike): the name, the owner's line
## ("Rival colony · CC 9"), its skulls ("2 skulls") and the far chip's total loot; the home
## planet's: "HOME" and its Command Center line.
func label_lines(k: int) -> PackedStringArray:
	var label := _labels[k]
	if k == 0:
		return PackedStringArray([label.name.text, label.owner.text])
	var skulls := 0
	for skull: Control in label.skulls:
		skulls += 1 if skull.visible else 0
	return PackedStringArray([label.name.text, label.owner.text, "%d skulls" % skulls, label.far_total.text])


func label_cleared(k: int) -> bool:
	return _labels[k].stamp.visible


## The whole system's framing: its focus and distance.
func whole_framing() -> Vector4:
	return _whole


## The room the planets are framed in, with the sheet docked or not.
func room(with_sheet: bool) -> Rect2:
	return _room(with_sheet)


# --- Construction ----------------------------------------------------------------

func _make_boxes() -> void:
	for band: String in BAND_COLORS.keys() + [RaidTarget.PLAYER, ""]:
		var color: Color = TargetSheet.PLAYER_COLOR if band == RaidTarget.PLAYER else BAND_COLORS.get(band, Hud.ACCENT)
		_far_boxes[band] = _box(color, LABEL_BORDER, Hud.INK, LABEL_SHADOW, Vector2(10, 4))
		_near_boxes[band] = _box(Hud.INK, LABEL_BORDER, color, LABEL_SHADOW, Vector2(14, 6))
	_stamp_box = _box(Hud.GOLD, LABEL_BORDER, Hud.INK, LABEL_SHADOW, Vector2(10, 2))
	_home_box = _box(Hud.INK, LABEL_BORDER, MaterialKit.TERRAIN_LIGHT, LABEL_SHADOW, Vector2(14, 6))


func _far_box(band: String) -> InkBox:
	return _far_boxes.get(band, _far_boxes[""])


func _near_box(band: String) -> InkBox:
	return _near_boxes.get(band, _near_boxes[""])


## An ink box of `fill` with a `border` px line of `line`, a hard `shadow`, slanted as the HUD's are,
## its content `pad` in (and the shadow's room).
static func _box(fill: Color, border: float, line: Color, shadow: Vector2, pad: Vector2) -> InkBox:
	var box := InkBox.new()
	box.fill = fill
	box.border = border
	box.border_color = line
	box.shadow = shadow
	box.slant = Hud.SLANT
	box.content_margin_left = pad.x + border
	box.content_margin_right = pad.x + border + shadow.x
	box.content_margin_top = pad.y + border
	box.content_margin_bottom = pad.y + border + shadow.y
	return box


## A target's label, hidden until laid out: its far look (the chip, the band's skulls and the total
## loot on the band's color; a player's name and league points) and its near (the name, the owner and Command Center with the skulls,
## the loot's rows), each a column over its own stamp.
func _build_label() -> PlanetLabel:
	var label := PlanetLabel.new()
	label.root = _label_root()
	label.far_column = _look_column(label.root)
	label.far = _panel(label.far_column, _far_box(""))
	label.far.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var far_row := _row(label.far, 2)
	for s: int in _band_skulls.size():
		label.far_skulls.append(_icon(far_row, "skull", SKULL))
	label.far_name = _label(far_row, "", &"SectorChip")
	label.far_rank = _rank_mark(far_row, SKULL)
	label.far_total = _label(far_row, "", &"BadgeText")
	label.far_stamp = _stamp(label.far_column)
	label.near_column = _look_column(label.root)
	label.near = _panel(label.near_column, _near_box(""))
	label.near.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	label.near.add_child(lines)
	label.name = _label(lines, "", &"InkCardName")
	var second := _row(lines, 6)
	label.owner = _label(second, "", &"BattleDim")
	var skulls := _row(second, 0)
	for s: int in _band_skulls.size():
		label.skulls.append(_icon(skulls, "skull", SKULL))
	var row := _row(lines, 8)
	for res: String in _catalog.resources:
		var item := _row(row, 2)
		_icon(item, res, COIN_SMALL)
		label.loot_rows[res] = item
		label.loot[res] = _label(item, "", &"InfoDetail")
	label.rank = _row(row, 2)
	_rank_mark(label.rank, COIN_SMALL)
	label.points = _label(label.rank, "", &"InfoDetail")
	label.stamp = _stamp(label.near_column)
	return label


## The home planet's label: "HOME" over its Command Center level, in the base's purple's box, its
## one look.
func _build_home_label() -> PlanetLabel:
	var label := PlanetLabel.new()
	label.root = _label_root()
	label.near_column = _look_column(label.root)
	label.near = _panel(label.near_column, _home_box)
	label.far = label.near
	label.is_near = true
	var lines := VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override("separation", 0)
	label.near.add_child(lines)
	label.name = _label(lines, "HOME", &"InkCardName")
	label.owner = _label(lines, "", &"BattleDim")
	label.stamp = PanelContainer.new()
	label.stamp.visible = false
	label.far_stamp = label.stamp
	return label


## A label's root, hidden until laid out: a plain control the layout places and sizes.
func _label_root() -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.visible = false
	_labels_holder.add_child(root)
	return root


## A look's column in a label's root: its box over its stamp, centered.
func _look_column(root: Control) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 4)
	root.add_child(column)
	return column


## The CLEARED stamp (the star and "CLEARED" in ink on a gold strip) at the foot of `column`, hidden.
func _stamp(column: Control) -> PanelContainer:
	var stamp := _panel(column, _stamp_box)
	stamp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var stamp_row := _row(stamp, 4)
	_icon(stamp_row, "star", COIN_SMALL)
	_label(stamp_row, "CLEARED", &"BadgeText")
	stamp.visible = false
	return stamp


func _panel(parent: Control, box: InkBox) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", box)
	parent.add_child(panel)
	return panel


func _icon(parent: Control, kind: String, side: float) -> HudIcon:
	var icon := HudIcon.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.kind = kind
	parent.add_child(icon)
	return icon


## The mark before a player's points: a gold chevron turned to point up as a rank's does, the same for every
## league, in a room of its own in `parent`, whose container would undo the turn.
func _rank_mark(parent: Control, side: float) -> Control:
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.custom_minimum_size = Vector2.ONE * side
	room.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	parent.add_child(room)
	var icon := _icon(room, "chevron", side)
	icon.size = Vector2.ONE * side
	icon.pivot_offset = icon.size * 0.5
	icon.rotation = -PI * 0.5
	return room


func _label(parent: Control, text: String, variation: StringName) -> Label:
	var label := Label.new()
	label.theme_type_variation = variation
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text = text
	parent.add_child(label)
	return label


func _row(parent: Control, separation: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", separation)
	parent.add_child(row)
	return row


## Scan's mark, as the sector map's: the `scan` sticker SCAN_MARK_LEFT in from the button's left,
## sinking with it while it is pressed.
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


## Scan's width, fixed at the first open for its widest countdown (as the sector map's), so the
## header never re-sorts as it counts down.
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


## Tells the HUD where its toast shows while the map is open: the header's room between the title and the
## first button showing (Scan, or with the sheet open the close button), TOAST_CLEAR in from each; or, while
## the status chip has that room, a row as tall under the header, right of the hint when it shows, so a
## toast's words are never squeezed beside the chip.
func _place_toast() -> void:
	if not visible or not _header.is_visible_in_tree():
		return
	var header := _header.get_global_rect()
	if _status.visible:
		var under := Rect2(header.position + Vector2(0.0, header.size.y), header.size)
		if _hint.visible:
			under = under.grow_side(SIDE_LEFT, -_hint.get_combined_minimum_size().x - TOAST_CLEAR)
		toast_zone_changed.emit(under)
		return
	var left := _title.get_global_rect().end.x + TOAST_CLEAR
	var first := _scan_button if _scan_button.visible else _close_button
	var right := first.get_global_rect().position.x - TOAST_CLEAR
	toast_zone_changed.emit(Rect2(left, header.position.y, maxf(right - left, 0.0), header.size.y))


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
