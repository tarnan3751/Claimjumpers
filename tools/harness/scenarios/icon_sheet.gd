extends HarnessScenario
## The HUD icons' sheet (docs/reference/hud.md, **Icons**): every HudIcon kind in the set,
## then the marks the HUD prints in one color for their role, then the count's starburst; each row its
## name in InfoTitle, then the kind large at 64, 48 and 36 px, small at 32, 24 and 20, then grayed as
## a locked card grays it (locked.gdshader) at 48 and 24; ROWS_PER_COLUMN rows a column, two columns a
## page, on a page per background, the panel's and the paper's (a build card's). Then a block of every
## kind at BLOCK_SIZE, the large drawing to set beside its tools/harness/out/ui-icons/svg/A-<name>.svg.
##
## Then the emblems' page: each emblem (HudIcon.EMBLEMS, the pictures of models) but the league's badges
## at EMBLEM_SHOWCASE on the panel, on a meter as the top bar shows it (Hud.meter_trough,
## Hud.meter_icon), and at the sizes the HUD draws it at on a paper card, the trough's dark and the
## panel (EMBLEM_SIZES), the smallest last; then the three resources side by side at TOGETHER_SIZES on
## paper and on the trough's dark; then the league's badges side by side at BADGE_SIZES, the panel's,
## the button's and the rows', on the panel and on paper.
##
## In both modes it paints every kind into a Pen of its own and checks that it adds triangles, that no
## kind but the fallback draws the fallback's gem, and that the large drawing adds its keyline and
## shadow to the small one (an emblem is a picture, two triangles at any size, from the tier its size
## picks), and that every tier of the shipped league has a badge of its own. Rendered, it shoots the
## pages, the block and the emblems' pages and checks that a row of every icon costs at most a draw call
## each (the Pen's one triangle array, **One draw call each**).

## The kinds: each with its one color for its role (transparent: its own colors) and its name on the
## sheet, in the sheet's order.
const KINDS := [
	["metal", "", "metal"], ["crystal", "", "crystal"], ["antimatter", "", "antimatter"], ["drones", "", "drones"],
	["army", "", "army"], ["clock", "", "clock"], ["lock", "", "lock"], ["star", "", "star"], ["skull", "", "skull"],
	["gear", "", "gear"], ["cross", "", "cross"], ["chevron", "", "chevron"], ["alert", "", "alert"],
	["info", "", "info"], ["hull", "", "hull"], ["damage", "", "damage"], ["range", "", "range"],
	["rate", "", "rate"], ["targets", "", "targets"], ["hidden", "", "hidden"], ["swarm", "", "swarm"],
	["emp", "", "emp"], ["strike", "", "strike"], ["human", "", "human"], ["piloted", "", "piloted"],
	["autonomous", "", "autonomous"], ["speaker", "", "speaker"], ["muted", "", "muted"], ["scan", "", "scan"],
	["shield", "", "shield"], ["league_1", "", "league 1"], ["league_2", "", "league 2"], ["league_3", "", "league 3"],
	["league_4", "", "league 4"], ["league_5", "", "league 5"], ["league_6", "", "league 6"],
	["star", "1a124f", "star off"], ["star", "3b3480", "star unwon"], ["cross", "fffdf3", "cross paper"],
	["gear", "0d0a1a", "gear ink"], ["speaker", "0d0a1a", "speaker ink"], ["muted", "fffdf3", "muted paper"],
	["lock", "fffdf3", "lock paper"], ["starburst", "", "starburst"],
]
const LARGE := [64, 48, 36]
const SMALL := [32, 24, 20]
const GRAYED := [48, 24]
const ROWS_PER_COLUMN := 9
const PER_PAGE := 18
const ROW_HEIGHT := 76
const NAME_WIDTH := 150
const GAP := 10
const BLOCK_SIZE := 112
const BLOCK_STEP := Vector2(156, 168)
const BLOCK_PER_ROW := 8
const BLOCK_ROWS := 4
## The emblems' page: the showcase's side, and the sizes the HUD draws an emblem at (the result's loot,
## the battle's loot chips, a card's cost row, its compact cost row).
const EMBLEM_SHOWCASE := 128
const EMBLEM_SIZES := [34, 28, 24, 20]
const EMBLEM_ROW := 160
## The canvas scales the tier check runs at (the 1280-wide screen, a 2532x1170 phone, a 1536-tall
## tablet), the sizes it checks (the cost rows', the loot chips', the result's, the meters', a showcase's)
## and the most a picture may be shrunk.
const TIER_SCALES: Array[float] = [1.0, 1.625, 2.133]
const TIER_SIDES: Array[int] = [20, 24, 28, 34, 52, 128]
const TIER_SHRINK := 1.6
## The sizes the resources are shown side by side at (the result's loot, a cost row's, its compact one's).
const TOGETHER_SIZES := [34, 24, 20]
## The sizes the badges are shown side by side at: a showcase, the league panel's header
## (LeaguePanel.MARK), a little over the button's and a row's, and theirs (Hud.LEAGUE_MARK,
## LeaguePanel.ROW_MARK), the last two the small build.
const BADGE_SIZES := [84, 60, 32, 28]


func run(main: MainScript) -> void:
	await frames(2)
	_check_emblem_sheet()
	var tiers := (main.catalog.online["league"]["tiers"] as Array).size()
	check(tiers <= HudIcon.LEAGUE_BADGES, "the shipped league's %d tiers have a badge each, of %d" % [tiers, HudIcon.LEAGUE_BADGES])
	for tier: int in range(1, tiers + 1):
		check(HudIcon.EMBLEMS.has(HudIcon.league_badge(tier)), "tier %d draws %s" % [tier, HudIcon.league_badge(tier)])
	# The fallback gem, drawn once, which no named kind should match.
	var gem := _triangles("", "", 48)
	for entry: Array in KINDS:
		var kind: String = entry[0]
		var large := _triangles(kind, entry[1], 48)
		var small := _triangles(kind, entry[1], 24)
		if HudIcon.EMBLEMS.has(kind):
			check(large == 2 and small == 2, "%s paints its picture, %d triangles large, %d small" % [entry[2], large, small])
			continue
		check(large > 0 and large != gem and (kind == "starburst" or large > small),
			"%s paints %d triangles large, %d small (the fallback gem %d)" % [entry[2], large, small, gem])

	var layer := CanvasLayer.new()
	layer.layer = 100
	main.add_child(layer)
	var locked := ShaderMaterial.new()
	locked.shader = Hud.LOCKED_SHADER
	var backgrounds := {"panel": Hud.PANEL, "paper": Hud.PAPER}
	for name: String in backgrounds:
		for first: int in range(0, KINDS.size(), PER_PAGE):
			var page := _page(main, layer, backgrounds[name])
			_sheet(page, name == "paper", first, locked)
			await frames(4)
			await screenshot("sheet-%s" % name if first == 0 else "sheet-%s-%d" % [name, first / PER_PAGE + 1])
			page.queue_free()
	for first: int in range(0, KINDS.size(), BLOCK_PER_ROW * BLOCK_ROWS):
		var block := _page(main, layer, Hud.PANEL)
		for k: int in range(first, mini(first + BLOCK_PER_ROW * BLOCK_ROWS, KINDS.size())):
			var entry: Array = KINDS[k]
			var at := Vector2(40 + ((k - first) % BLOCK_PER_ROW) * BLOCK_STEP.x, 24 + ((k - first) / BLOCK_PER_ROW) * BLOCK_STEP.y)
			_icon(block, entry[0], entry[1], BLOCK_SIZE).position = at
			var label := Label.new()
			label.theme_type_variation = &"InfoDetail"
			label.text = entry[2]
			label.position = at + Vector2(0, BLOCK_SIZE + 10)
			block.add_child(label)
		await frames(4)
		await screenshot("block" if first == 0 else "block-2")
		block.queue_free()

	var emblems := _page(main, layer, Hud.PANEL)
	_emblems(emblems)
	await frames(4)
	await screenshot("emblems")
	emblems.queue_free()
	var together := _page(main, layer, Hud.PANEL)
	_resources_together(together, main.catalog.resources)
	await frames(4)
	await screenshot("resources-together")
	together.queue_free()
	var badges := _page(main, layer, Hud.PANEL)
	_badges_together(badges)
	await frames(4)
	await screenshot("badges")
	badges.queue_free()

	if DisplayServer.get_name() == "headless":
		return
	var row := _page(main, layer, Hud.PANEL)
	var icons: Array[HudIcon] = []
	for k: int in KINDS.size():
		var entry: Array = KINDS[k]
		var icon := _icon(row, entry[0], entry[1], 48)
		icon.position = Vector2(40 + (k % PER_PAGE) * 64, 300 + (k / PER_PAGE) * 70)
		icons.append(icon)
	await frames(6)
	var with_icons := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	for icon: HudIcon in icons:
		icon.visible = false
	await frames(6)
	var without := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	check(with_icons - without <= icons.size(), "%d icons cost %d draw calls (%d with, %d without)"
		% [icons.size(), with_icons - without, with_icons, without])
	row.queue_free()


## The emblems' sheet as HudIcon lays it out: the texture the size the layout was baked at, every tier's
## cells inside it and clear of each other and of the white block; and the tier each size the HUD draws
## an emblem at, a league's badge as a resource's, picks on a 1280-wide screen, a phone (canvas scale
## 1.625) and a tablet (2.13): a picture at least as large as the pixels it covers unless it is its
## build's largest, and shrunk by at most TIER_SHRINK.
func _check_emblem_sheet() -> void:
	var size := HudIcon.EMBLEM_TEXTURE.get_size()
	check(Vector2i(size) == HudIcon.EMBLEM_SHEET_SIZE, "the emblems' sheet is %s, the layout's %s" % [size, HudIcon.EMBLEM_SHEET_SIZE])
	var sheet := Rect2i(Vector2i.ZERO, HudIcon.EMBLEM_SHEET_SIZE)
	var cells: Array[Rect2i] = [HudIcon.EMBLEM_WHITE]
	for tier: int in HudIcon.EMBLEM_TIERS.size():
		var entry: Array = HudIcon.EMBLEM_TIERS[tier]
		for k: int in range(int(entry[5]), int(entry[6])):
			var picture := HudIcon.emblem_rect(k, tier)
			var gutter := (int(entry[1]) - int(entry[0])) / 2
			cells.append(picture.grow(gutter))
	var inside := true
	var apart := true
	for i: int in cells.size():
		inside = inside and sheet.encloses(cells[i])
		for j: int in range(i + 1, cells.size()):
			apart = apart and not cells[i].intersects(cells[j])
	check(inside and apart, "every tier's cells lie inside the sheet (%s) and apart (%s)" % [inside, apart])
	for scale: float in TIER_SCALES:
		var picked := PackedStringArray()
		var fits := true
		for side: int in TIER_SIDES:
			var tier := HudIcon.emblem_tier(side, scale, 0)
			var badge: Array = HudIcon.EMBLEM_TIERS[HudIcon.emblem_tier(side, scale, HudIcon.EMBLEMS.find("league_1"))]
			var entry: Array = HudIcon.EMBLEM_TIERS[tier]
			var pixels := _quad(side) * scale
			var picture: int = entry[0]
			var largest := HudIcon.emblem_tier_for(bool(entry[4]), INF, 0) == tier
			fits = fits and bool(entry[4]) == (side <= HudIcon.SMALL_SIZE) and (picture >= pixels or largest) \
				and picture / pixels <= TIER_SHRINK \
				and badge[0] == entry[0] and badge[4] == entry[4]
			picked.append("%d->%d (%.0f px)" % [side, picture, pixels])
		check(fits, "at canvas scale %.3f each size picks its build and a picture within 1x to %.2fx: %s"
			% [scale, TIER_SHRINK, ", ".join(picked)])


## The side of the picture an emblem `side` canvas units across draws, in canvas units.
func _quad(side: int) -> float:
	return side * (1.0 + 2.0 * (HudIcon.EMBLEM_GROW_SMALL if side <= HudIcon.SMALL_SIZE else HudIcon.EMBLEM_GROW))


## The triangles `kind` paints at `side` px, in its own colors or all in `tint` (hex, "" for none).
func _triangles(kind: String, tint: String, side: int) -> int:
	var pen := HudIcon.Pen.new()
	HudIcon.paint(pen, kind, Rect2(0, 0, side, side), _tint(tint))
	return pen.triangle_count()


func _tint(hex: String) -> Color:
	return Color.TRANSPARENT if hex == "" else Color(hex)


## A full-screen page in the HUD's theme, filled with `color`, over everything.
func _page(main: MainScript, layer: CanvasLayer, color: Color) -> Control:
	var page := ColorRect.new()
	page.color = Color(color, 1.0)
	page.theme = main.hud.ui_theme()
	layer.add_child(page)
	page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return page


## The kinds from `first`, PER_PAGE at most, in two columns, each row its name, the large sizes, the
## small ones, then the grayed ones (`locked`); the names in ink on paper (`bright`).
func _sheet(page: Control, bright: bool, first: int, locked: ShaderMaterial) -> void:
	for k: int in range(first, mini(first + PER_PAGE, KINDS.size())):
		var entry: Array = KINDS[k]
		var at := Vector2(20 + ((k - first) / ROWS_PER_COLUMN) * 630, 14 + ((k - first) % ROWS_PER_COLUMN) * ROW_HEIGHT)
		var label := Label.new()
		label.theme_type_variation = &"InfoTitle"
		label.text = entry[2]
		if bright:
			label.add_theme_color_override("font_color", Hud.INK)
		label.position = at + Vector2(0, 16)
		page.add_child(label)
		var x := at.x + NAME_WIDTH
		for sizes: Array in [LARGE, SMALL, GRAYED]:
			for side: int in sizes:
				var icon := _icon(page, entry[0], entry[1], side)
				icon.position = Vector2(x, at.y + (64 - side) * 0.5)
				if sizes == GRAYED:
					icon.material = locked
				x += side + GAP
			x += GAP * 2


## Each emblem but the league's badges in a row: its name, the showcase, a meter with it, then
## EMBLEM_SIZES on a paper card's face, on the trough's dark and on the panel.
func _emblems(page: Control) -> void:
	for k: int in HudIcon.EMBLEMS.find("league_1"):
		var kind := HudIcon.EMBLEMS[k]
		var y := 12.0 + k * (EMBLEM_ROW + 14.0)
		var label := Label.new()
		label.theme_type_variation = &"InfoTitle"
		label.text = kind
		label.position = Vector2(20, y + 50)
		page.add_child(label)
		_icon(page, kind, "", EMBLEM_SHOWCASE).position = Vector2(170, y + 6)
		var meter := Control.new()
		meter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		meter.position = Vector2(340, y + 50)
		meter.size = Hud.METER_SIZE
		page.add_child(meter)
		Hud.meter_trough(meter)
		Hud.meter_icon(meter, kind)
		var x := 620.0
		for background: Color in [Hud.PAPER, Hud.TROUGH, Hud.PANEL]:
			var card := ColorRect.new()
			card.color = background
			card.position = Vector2(x, y + 40)
			card.size = Vector2(190, 70)
			page.add_child(card)
			var at := x + 12.0
			for side: int in EMBLEM_SIZES:
				_icon(page, kind, "", side).position = Vector2(at, y + 75 - side * 0.5)
				at += side + 12.0
			x += 210.0


## The resources side by side, as a cost row or a loot row shows them, at each of TOGETHER_SIZES, on
## paper and on the trough's dark: told apart at a glance by hue and silhouette.
func _resources_together(page: Control, resources: Array) -> void:
	for row: int in TOGETHER_SIZES.size():
		var side: int = TOGETHER_SIZES[row]
		for column: int in 2:
			var card := ColorRect.new()
			card.color = Hud.PAPER if column == 0 else Hud.TROUGH
			card.position = Vector2(40 + column * 620, 40 + row * 220)
			card.size = Vector2(580, 190)
			page.add_child(card)
			var x := card.position.x + 30.0
			for res: Variant in resources:
				_icon(page, str(res), "", side).position = Vector2(x, card.position.y + 95 - side * 0.5)
				var label := Label.new()
				label.theme_type_variation = &"InfoDetail"
				label.text = "%s %d" % [res, side]
				label.position = Vector2(x, card.position.y + 140)
				if column == 0:
					label.add_theme_color_override("font_color", Hud.INK)
				page.add_child(label)
				x += 180.0


## The league's badges side by side at each of BADGE_SIZES, on the panel and on paper: told apart by
## silhouette at the smallest.
func _badges_together(page: Control) -> void:
	for column: int in 2:
		var card := ColorRect.new()
		card.color = Hud.PANEL if column == 0 else Hud.PAPER
		card.position = Vector2(column * 640, 0)
		card.size = Vector2(640, 720)
		page.add_child(card)
		var y := 90.0
		for side: int in BADGE_SIZES:
			for tier: int in range(1, HudIcon.LEAGUE_BADGES + 1):
				_icon(page, HudIcon.league_badge(tier), "", side).position = \
					card.position + Vector2(64 + (tier - 1) * 102 - side * 0.5, y - side * 0.5)
			y += 150.0


func _icon(parent: Control, kind: String, tint: String, side: int) -> HudIcon:
	var icon := HudIcon.new()
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.kind = kind
	icon.tint = _tint(tint)
	icon.size = Vector2(side, side)
	parent.add_child(icon)
	return icon
