extends HarnessScenario
## The top bar's emblems from the first frame (docs/reference/hud.md, **Icons**): the meters are on
## screen from the first frame drawn, so their pictures must be too, never a meter without its emblem
## or one that swaps in later. On the first frame the HUD draws, every meter shown (a fresh base's
## metal and crystal, and the drone meter; antimatter shows once something stores it) carries its
## emblem (HudIcon.EMBLEMS, its kind its resource's or "drones"); rendered, the picture is on the screen
## in that frame: its sticker's paper keyline, at least KEYLINE_PIXELS of it, inside what the icon covers
## (drawn_rect). Then Template base pressed: on the first frame after it, antimatter's meter shows with
## its emblem drawn too, all four at once.

## The fewest texels near the paper's colour a 52 px emblem's keyline shows.
const KEYLINE_PIXELS := 60
## How near the paper's colour a texel must be (the largest channel's difference).
const NEAR := 0.07


func run(main: MainScript) -> void:
	var hud: Hud = main.hud
	# The first frame drawn since the HUD was built: the driver starts the scenario before it.
	await frames(1)
	_check(main, "the first frame")
	hud.template_button().pressed.emit()
	await frames(1)
	check(hud.resource_panel("antimatter").visible, "Template base shows the antimatter meter")
	_check(main, "the first frame after Template base")
	await screenshot("template")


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
