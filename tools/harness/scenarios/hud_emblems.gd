extends HarnessScenario
## The top bar's emblems from the first frame (docs/reference/hud.md, **Icons**): the meters are on
## screen from the first frame drawn, so their pictures must be too, never a meter without its emblem
## or one that swaps in later. On the first frame the HUD draws, every meter shown (a fresh base's
## metal and crystal, and the drone meter; antimatter shows once something stores it) carries its
## emblem (HudIcon.EMBLEMS, its kind its resource's or "drones"); rendered, the picture is on the screen
## in that frame: its sticker's paper keyline, at least KEYLINE_PIXELS of it, inside what the icon covers
## (drawn_rect). Then Template base pressed: on the first frame after it, antimatter's meter shows with
## its emblem drawn too, all four at once.
##
## Then the abilities' pictures, the same emblems (their kinds the abilities' effects): the Nanite
## Foundry's making page opened through its Make, and on the first frame after, every ability's make card
## carries its effect's emblem; and the practice raid opened with every ability in stock, and on the
## first frame of the battle every ability's deploy card does too. Rendered, each picture is on the
## screen in that frame: hiding the cards' pictures for a frame changes at least PICTURE_TEXELS texels
## of what they cover. Last, one ability cast, its last in stock: its card turns spent (a shot of it).

## The fewest texels near the paper's colour a 52 px emblem's keyline shows.
const KEYLINE_PIXELS := 60
## How near the paper's colour a texel must be (the largest channel's difference).
const NEAR := 0.07
## The fewest texels an ability's picture changes when it is hidden, and by how much a texel must change
## (the largest channel's difference) to count.
const PICTURE_TEXELS := 300
const CHANGED := 0.12


func run(main: MainScript) -> void:
	var hud: Hud = main.hud
	# The first frame drawn since the HUD was built: the driver starts the scenario before it. A frame
	# can pass undrawn (the window hidden, its drawing forced on the frame after, and later still while
	# another rendered run shares the machine), so the check waits for a draw, not a frame.
	await _drawn(main)
	_check(main, "the first frame")
	hud.template_button().pressed.emit()
	await _drawn(main)
	check(hud.resource_panel("antimatter").visible, "Template base shows the antimatter meter")
	_check(main, "the first frame after Template base")
	await screenshot("template")

	var state: BaseState = main.state
	var catalog: Catalog = main.catalog
	var foundry: BuildingState = null
	for building: BuildingState in state.buildings.values():
		if building.type == catalog.foundry_type:
			foundry = building
	check(foundry != null, "the template base has a %s" % catalog.foundry_type)
	if foundry == null:
		return
	tap_cell(main, foundry.cell + Vector2i.ONE)
	await frames(2)
	hud.action_button().pressed.emit()
	await _drawn(main)
	var cards: Dictionary[String, Control] = {}
	for ability: String in catalog.ability_types():
		cards[ability] = hud.make_card(ability)
	await _check_abilities(main, cards, "the making page's first frame", false)
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	await _check_abilities(main, cards, "the making page open", true)
	await screenshot("making")

	var setup := main.practice_setup()
	var stock := {}
	for ability: String in catalog.ability_types():
		stock[ability] = 1
	setup["attacker"] = {"army": {"ranger": 4}, "unit_levels": {}, "abilities": stock, "ability_levels": {}}
	check(main.open_battle(setup, BattleView.Mode.PRACTICE) == "", "the practice raid opens with every ability in stock")
	await _drawn(main)
	cards.clear()
	for ability: String in catalog.ability_types():
		cards[ability] = main.battle_hud.ability_card(ability)
	await _check_abilities(main, cards, "the battle's first frame", true)
	await screenshot("tray")
	# One ability cast, its last in stock: its card turns spent and keeps its picture, greyed.
	var spent: String = catalog.ability_types()[0]
	var cast_error := main.battle.cast(spent, catalog.grid_size / 2)
	# The cast lands on the sim's next step; the tray reads it then.
	for n: int in 120:
		if main.battle_hud.is_card_spent(spent):
			break
		await frames(1)
	await frames(2)
	check(cast_error == "" and main.battle_hud.is_card_spent(spent),
		"%s cast ('%s'): its card is spent" % [spent, cast_error])
	await screenshot("tray-spent")


## Every meter shown carries its emblem, drawn in the frame on screen when rendered.
func _check(main: MainScript, when: String) -> void:
	var hud: Hud = main.hud
	var image: Image = null
	if DisplayServer.get_name() != "headless":
		image = main.get_viewport().get_texture().get_image()
	var meters: Dictionary[String, Control] = {"drones": hud.drones_panel()}
	for res: String in main.catalog.resources:
		meters[res] = hud.resource_panel(res)
	var shown := PackedStringArray()
	for kind: String in meters:
		var meter := meters[kind]
		if not meter.is_visible_in_tree():
			continue
		shown.append(kind)
		var icon: HudIcon = meter.find_children("*", "HudIcon", true, false)[0]
		check(icon.kind == kind and HudIcon.EMBLEMS.has(icon.kind) and icon.is_visible_in_tree(),
			"%s: the %s meter shows its emblem ('%s')" % [when, kind, icon.kind])
		if image == null:
			continue
		var covered := main.get_viewport().get_final_transform() * (meter.get_global_transform() * icon.drawn_rect())
		var area := Rect2i(covered).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
		var paper := 0
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				var texel := image.get_pixel(x, y)
				if maxf(absf(texel.r - Hud.PAPER.r), maxf(absf(texel.g - Hud.PAPER.g), absf(texel.b - Hud.PAPER.b))) < NEAR:
					paper += 1
		check(paper >= KEYLINE_PIXELS, "%s: the %s emblem is drawn, %d keyline texels in %s" % [when, kind, paper, area])
	say("%s: meters shown %s" % [when, ", ".join(shown)])


## Each ability's `cards[ability]` carries its effect's emblem; when `drawn` and rendered, the pictures
## are on the screen in this frame: hidden for a frame, each changes at least PICTURE_TEXELS of what it
## covers, and shown again.
func _check_abilities(main: MainScript, cards: Dictionary[String, Control], when: String, drawn: bool) -> void:
	var catalog: Catalog = main.catalog
	var glyphs: Dictionary[String, HudIcon] = {}
	for ability: String in cards:
		var effect := catalog.ability_effect(ability)
		var glyph: HudIcon = null
		for child: Node in cards[ability].find_children("*", "HudIcon", true, false):
			if (child as HudIcon).kind == effect:
				glyph = child
		check(glyph != null and HudIcon.EMBLEMS.has(effect) and glyph.is_visible_in_tree(),
			"%s: %s's card shows its picture ('%s')" % [when, ability, effect])
		if glyph != null:
			glyphs[ability] = glyph
	if not drawn or DisplayServer.get_name() == "headless" or glyphs.is_empty():
		return
	var shown := main.get_viewport().get_texture().get_image()
	for ability: String in glyphs:
		glyphs[ability].visible = false
	await _drawn(main)
	var hidden := main.get_viewport().get_texture().get_image()
	for ability: String in glyphs:
		glyphs[ability].visible = true
	for ability: String in glyphs:
		var glyph := glyphs[ability]
		var parent := glyph.get_parent() as CanvasItem
		var covered := main.get_viewport().get_final_transform() * (parent.get_global_transform_with_canvas()
			* glyph.drawn_rect())
		var area := Rect2i(covered).intersection(Rect2i(Vector2i.ZERO, shown.get_size()))
		var changed := 0
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				var a := shown.get_pixel(x, y)
				var b := hidden.get_pixel(x, y)
				if maxf(absf(a.r - b.r), maxf(absf(a.g - b.g), absf(a.b - b.b))) > CHANGED:
					changed += 1
		check(changed >= PICTURE_TEXELS, "%s: %s's picture is drawn, %d texels of %s" % [when, ability, changed, area])
	await frames(1)


## Waits for the next frame drawn (headless, the next frame processed).
func _drawn(main: MainScript) -> void:
	if DisplayServer.get_name() == "headless":
		await frames(1)
		return
	await RenderingServer.frame_post_draw
	await main.get_tree().process_frame
