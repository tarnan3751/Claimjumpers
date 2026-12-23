extends HarnessScenario
## The Train button and the Train panel (docs/reference/hud.md, **Train panel**). On a fresh base: Train
## at the bottom right with Build beside it to its left, both inside the safe area and clear of each
## other and of Expedition, hidden while placing and while the build panel is open; Train opening the
## Train panel on its first tab, locked ("Build a Cadet Academy"), the Drydock's tab locked for the
## Command Center ("Needs Command Center 5"), its cards locked and a touch on one queuing nothing; a
## Cadet Academy placed and still being built, its tab's chip reading "Building…" and its cards locked,
## then "Idle" once it is finished. On the Template base: the tab last used kept; the Cadet Academy's
## tab on the academy that would finish soonest, selected in the world, its chooser listing every
## academy; a Ranger trained from the Train panel, then seen in that academy's own panel; a Breacher
## trained there, then seen in the Train panel (opened by a touch on Train beside the academy's info
## panel, on its tab and that academy); the Breacher cancelled from the Train panel, gone from the
## building's panel; another academy chosen, then the close selecting the first again; the head
## trained while the Train panel shows it; the Foundry's tab the same for an ability, both ways; the
## chooser's default moving to an idle academy and a chip choosing another, selected in the world. Then
## the info panel centred, clear of Expedition and of Build and Train beside it (compact at 16:9, full at
## 19.5:9; under a notch-like inset they hide under it), the Train panel's header inside the inset each
## time; a new base (Template base) closing a locked tab; and the cost of opening the Train panel
## against the build panel's (draw calls, the press's own time, and no objects made while it rests).
## Checks go through BaseState; the screenshots show the look.

const ZOOM := 16.0
const FOCUS := Vector2(0.5, 0.3)
const ABILITY := "repair_swarm"
## A phone's safe area at 1280x720 (hud_layout's): its top, bottom and sides.
const NOTCH_TOP := 44
const NOTCH_BOTTOM := 34
const NOTCH_SIDE := 48

var _world_taps: int = 0


func run(main: MainScript) -> void:
	main.world_input.tapped.connect(func(_at: Vector2) -> void: _world_taps += 1)
	await frames(2)
	_check_bar(main, main.get_viewport().get_visible_rect(), "the phone's size")
	await screenshot("bar")
	await _fresh(main)
	# A new base under an open locked tab closes the panel (the tab acts on no building, so no
	# deselection does).
	main.hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	main.hud.train_tab_button("drydock").pressed.emit()
	await frames(2)
	check(main.hud.is_train_panel_open() and main.hud.army_building() == 0, "the Drydock's locked tab is open")
	main.hud.template_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(not main.hud.is_train_panel_open() and not main.hud.army_panel().visible and main.hud.train_button().visible,
		"Template base closed the Train panel; Train is back")
	main.placement.select(0)
	await frames(2)
	await _two_doors(main)
	await _foundry(main)
	await _chooser(main)
	await _layouts(main)
	await _cost(main)


## On the fresh base: the locked tabs, then an academy under construction and finished.
func _fresh(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var catalog: Catalog = state.catalog
	var academy_type := "cadet_academy"
	main.placement.begin_place("metal_extractor")
	await frames(2)
	check(not hud.train_button().visible and not hud.build_button().visible, "placing hides Build and Train")
	main.placement.cancel_place()
	await frames(2)
	check(hud.train_button().visible and hud.build_button().visible, "placing cancelled, Build and Train are back")
	await open_build_menu(main)
	check(not hud.train_button().visible, "the build panel open hides Train")
	hud.close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(hud.train_button().visible, "the build panel closed, Train is back")

	var heard := heard_counts(main)
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check_heard(main, heard, &"ui_tap", 1, "Train pressed")
	check_heard(main, heard, &"ui_open", 1, "Train pressed")
	check(hud.is_train_panel_open() and hud.is_training_open() and hud.train_tab() == academy_type,
		"Train opened the Train panel on the %s tab" % hud.train_tab())
	check(not hud.build_button().visible and not hud.train_button().visible and not hud.expedition_button().visible,
		"Build, Train and Expedition are hidden while it is open")
	var tabs := PackedStringArray()
	for type: String in catalog.menu_order:
		if not catalog.units_of_producer(type).is_empty():
			tabs.append(type)
	tabs.append(catalog.foundry_type)
	var locked := PackedStringArray()
	for type: String in tabs:
		if hud.train_tab_locked(type):
			locked.append(type)
	check(locked == tabs, "every tab is locked on a fresh base (%s)" % ", ".join(locked))
	check(hud.train_notice() == "Build a Cadet Academy" and hud.army_building() == 0 and main.placement.selected_id == 0,
		"the academy's tab says %s, on no building" % hud.train_notice())
	check(hud.train_card("ranger").is_visible_in_tree() and hud.train_card("ranger").disabled
		and hud.train_card_info("ranger") == "Needs Cadet Academy 1", "its Ranger card is locked: %s" % hud.train_card_info("ranger"))
	check(hud.train_choices().is_empty() and hud.queue_shown().is_empty(), "no chooser and no queue on a locked tab")
	heard = heard_counts(main)
	hud.train_tab_button("drydock").pressed.emit()
	await frames(2)
	check_heard(main, heard, &"ui_tab", 1, "the Drydock's tab pressed")
	var cc := int(catalog.level_stats("drydock", 1)["requires_cc"])
	check(hud.train_tab() == "drydock" and hud.train_notice() == "Needs Command Center %d" % cc,
		"the Drydock's tab says %s" % hud.train_notice())
	check(hud.train_card("gunship").is_visible_in_tree() and hud.train_card("gunship").disabled
		and not hud.train_card("ranger").is_visible_in_tree(), "it shows the Drydock's cards, locked")
	_world_taps = 0
	heard = heard_counts(main)
	await tap_screen(main, hud.train_card("gunship").get_global_rect().get_center())
	check_heard(main, heard, &"ui_denied", 1, "a locked card touched")
	check(_world_taps == 0 and state.housing_queued() == 0, "the touch queued nothing and reached nothing behind it")
	await screenshot("locked")
	heard = heard_counts(main)
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check_heard(main, heard, &"ui_close", 1, "the Train panel closed")
	check(not hud.is_train_panel_open() and not hud.army_panel().visible and hud.train_button().visible
		and hud.build_button().visible and hud.expedition_button().visible, "its close button closed it; the buttons are back")

	# An academy being built: its tab is on it, and says so.
	main.placement.begin_place(academy_type)
	main.placement.confirm_place()
	var academy: BuildingState = state.buildings.get(main.placement.selected_id)
	check(academy != null and academy.type == academy_type and academy.level == 0, "a Cadet Academy is being built")
	if academy == null:
		return
	await frames(2)
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(hud.train_tab() == academy_type and hud.army_building() == academy.id and not hud.train_tab_locked(academy_type)
		and hud.train_notice() == "", "Train opened on the academy's tab, on the academy (%d)" % hud.army_building())
	check(hud.train_choices() == [academy.id] and (hud.train_choice_text(0).ends_with("Building…")
		or hud.train_choice_text(0).ends_with("Building...")), "its chip: %s" % hud.train_choice_text(0))
	check(hud.train_card("ranger").disabled, "its cards are locked while it is built")
	await screenshot("building")
	advance(state.seconds_left(academy.id))
	await frames(2)
	check(hud.train_choice_text(0) == "Lv 1, Idle" and not hud.train_card("ranger").disabled,
		"finished, its chip reads %s and the Ranger card opens" % hud.train_choice_text(0))
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)

	# Upgrading with a Ranger queued: its chip says both. The Command Center first (the academy's
	# level 2 needs it), then a Hangar to house the Ranger; the stock set to pay for them all, as
	# construction_drone's does.
	for res: String in catalog.resources:
		state.resources[res] = 1_000_000
	var centre: BuildingState = state.buildings[_ids(state, "command_center")[0]]
	main.placement.select(centre.id)
	main.placement.upgrade_selected()
	advance(state.seconds_left(centre.id))
	main.placement.begin_place(catalog.housing_type)
	main.placement.confirm_place()
	var hangar := main.placement.selected_id
	advance(state.seconds_left(hangar))
	main.placement.select(academy.id)
	await frames(2)
	await tap_screen(main, hud.train_button().get_global_rect().get_center())
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	hud.train_card("ranger").pressed.emit()
	await frames(2)
	main.placement.upgrade_selected()
	await frames(2)
	check(academy.is_busy() and state.queue_of(academy.id).size() == 1 and hud.is_train_panel_open()
		and hud.train_choice_text(0) == "Lv 1, Upgrading · 1 queued" and hud.queue_head_status() == "Paused",
		"upgrading with a Ranger queued, its chip reads %s, the head %s" % [hud.train_choice_text(0), hud.queue_head_status()])
	var status: Label = hud.train_choice(0).find_children("*", "Label", true, false)[1]
	var font := status.get_theme_font(&"font")
	var widest := font.get_string_size("Upgrading · 99 queued", HORIZONTAL_ALIGNMENT_LEFT, -1,
		status.get_theme_font_size(&"font_size")).x
	check(status.theme_type_variation == &"ChoiceStatus" and status.get_theme_color(&"font_color") == Hud.INK
		and widest <= hud.train_choice(0).size.x - 2.0 * Hud.BUTTON_MARGIN, "the chosen chip's state is in ink, and %.0f px of it fits the chip's %.0f"
		% [widest, hud.train_choice(0).size.x])
	await screenshot("upgrading")
	advance(state.seconds_left(academy.id))
	await frames(2)
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)


## A Ranger, a Breacher and a cancel, through both doors.
func _two_doors(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var academies := _ids(state, "cadet_academy")
	say("the template has %d academies: %s" % [academies.size(), academies])
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(hud.train_tab() == "drydock", "Train opened on the tab last used: %s" % hud.train_tab())
	hud.train_tab_button("cadet_academy").pressed.emit()
	await frames(2)
	var chosen := _soonest(state, academies)
	check(hud.army_building() == chosen and main.placement.selected_id == chosen and main.base_view.selected_id == chosen,
		"on the academy that would finish soonest (%d), selected in the world (%d)" % [hud.army_building(),
		main.placement.selected_id])
	check(hud.train_choices() == academies, "its chooser lists every academy: %s" % [hud.train_choices()])
	check(hud.housing_bar().is_visible_in_tree() and hud.housing_text() == "%s / %s" % [Format.amount(state.housing_used()),
		Format.amount(state.housing_capacity())], "the housing meter reads %s" % hud.housing_text())
	_world_taps = 0
	var heard := heard_counts(main)
	await tap_screen(main, hud.train_card("ranger").get_global_rect().get_center())
	check_heard(main, heard, &"card_press", 1, "the Ranger card touched")
	await frames(2)
	check(state.queue_of(chosen) == PackedStringArray(["ranger"]) and hud.queue_shown() == PackedStringArray(["ranger"]),
		"a Ranger queued at %d from the Train panel: %s" % [chosen, ", ".join(state.queue_of(chosen))])
	check(_world_taps == 0, "the touch reached nothing behind the panel")
	check(hud.train_choice_text(academies.find(chosen)).ends_with("1 queued"), "its chip: %s"
		% hud.train_choice_text(academies.find(chosen)))
	await screenshot("train-academy")
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(main.placement.selected_id == 0 and hud.train_badge() == "1", "closed, nothing is selected; Train's badge reads %s"
		% hud.train_badge())
	await screenshot("badge")

	# The academy's own panel shows it; a Breacher trained there.
	main.placement.select(chosen)
	await frames(2)
	hud.action_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(hud.is_training_open() and not hud.is_train_panel_open() and hud.queue_shown() == PackedStringArray(["ranger"]),
		"the academy's own panel shows the Ranger: %s" % ", ".join(hud.queue_shown()))
	hud.train_card("breacher").pressed.emit()
	await frames(2)
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(main.placement.selected_id == chosen and hud.info_panel().visible, "its close went back to its info panel")
	check(hud.train_button().is_visible_in_tree() and hud.build_button().is_visible_in_tree()
		and not hud.info_panel().get_global_rect().intersects(hud.build_button().get_global_rect()),
		"Build and Train show beside the info panel (compact: %s)" % hud.bar_compact())
	await tap_screen(main, hud.train_button().get_global_rect().get_center())
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	var both := PackedStringArray(["ranger", "breacher"])
	check(hud.is_train_panel_open() and hud.army_building() == chosen and hud.queue_shown() == both,
		"Train with the academy selected opened on it, showing %s" % ", ".join(hud.queue_shown()))
	var crystal: int = state.resources["crystal"]
	hud.queue_entry(1).pressed.emit()
	await frames(2)
	check(state.queue_of(chosen) == PackedStringArray(["ranger"]) and hud.queue_shown() == PackedStringArray(["ranger"])
		and hud.toast_text() == "Refunded" and state.resources["crystal"] >= crystal,
		"the Breacher cancelled from the Train panel: %s" % ", ".join(state.queue_of(chosen)))
	# Another academy chosen, then closed: back to the academy selected when Train opened.
	var other := academies[(academies.find(chosen) + 1) % academies.size()]
	hud.train_choice(academies.find(other)).pressed.emit()
	await frames(2)
	check(main.placement.selected_id == other, "a chip chose academy %d" % other)
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(main.placement.selected_id == chosen and hud.info_panel().visible and not hud.army_panel().visible,
		"closed, the academy selected when Train opened (%d) is selected again, its info panel back (%d)"
		% [chosen, main.placement.selected_id])
	main.placement.select(chosen)
	await frames(2)
	hud.action_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(hud.queue_shown() == PackedStringArray(["ranger"]), "and gone from the academy's own panel: %s"
		% ", ".join(hud.queue_shown()))
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)

	# The head trains while the Train panel shows it.
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	var housed := state.army_count("ranger")
	advance(state.training_seconds_left(chosen))
	await frames(2)
	check(hud.queue_shown().is_empty() and hud.train_card_chip("ranger") == "Housed %d" % (housed + 1)
		and hud.train_choice_text(academies.find(chosen)).ends_with("Idle"),
		"the Ranger trained while the Train panel showed it: %s" % hud.train_card_chip("ranger"))


## The Foundry's tab, both ways, the Train panel open.
func _foundry(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var foundry := _ids(state, state.catalog.foundry_type)[0]
	hud.train_tab_button(state.catalog.foundry_type).pressed.emit()
	await frames(2)
	check(hud.is_making_open() and hud.army_building() == foundry and main.placement.selected_id == foundry
		and hud.train_choices() == [foundry], "the Foundry's tab shows its making, on the Foundry, selected")
	check(not hud.housing_bar().is_visible_in_tree(), "no housing meter on the Foundry's tab")
	hud.make_card(ABILITY).pressed.emit()
	await frames(2)
	check(state.making_queue_of(foundry) == PackedStringArray([ABILITY]) and hud.queue_shown() == PackedStringArray([ABILITY]),
		"%s queued from the Train panel" % ABILITY)
	await screenshot("train-foundry")
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	main.placement.select(foundry)
	await frames(2)
	hud.action_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(hud.is_making_open() and hud.queue_shown() == PackedStringArray([ABILITY]),
		"the Foundry's own panel shows it: %s" % ", ".join(hud.queue_shown()))
	hud.queue_entry(0).pressed.emit()
	await frames(2)
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	check(hud.train_tab() == state.catalog.foundry_type and state.making_queue_of(foundry).is_empty()
		and hud.queue_shown().is_empty(), "cancelled in its own panel, it is gone from the Train panel's")
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)


## The chooser: its default moves to an idle academy; a chip chooses another, selected in the world.
func _chooser(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var academies := _ids(state, "cadet_academy")
	if academies.size() < 2:
		check(false, "the template has several academies")
		return
	main.placement.select(0)
	await frames(2)
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	hud.train_tab_button("cadet_academy").pressed.emit()
	await frames(2)
	var first := hud.army_building()
	hud.train_card("ranger").pressed.emit()
	hud.train_card("ranger").pressed.emit()
	await frames(2)
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	check(main.placement.selected_id == 0, "opened with nothing selected, the close selects nothing")
	hud.train_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
	var expected := _soonest(state, academies)
	check(expected != first and hud.army_building() == expected and main.placement.selected_id == expected,
		"with two Rangers at %d the Train panel opens on %d (expected %d)" % [first, hud.army_building(), expected])
	var index := academies.find(first)
	var heard := heard_counts(main)
	hud.train_choice(index).pressed.emit()
	await frames(2)
	check_heard(main, heard, &"ui_tab", 1, "a chip pressed")
	check(hud.army_building() == first and main.placement.selected_id == first and main.base_view.selected_id == first
		and hud.queue_shown() == PackedStringArray(["ranger", "ranger"]) and hud.is_train_panel_open(),
		"its chip chose %d again, selected in the world, its queue shown" % hud.army_building())
	check(hud.train_choice_text(index).ends_with("2 queued"), "its chip: %s" % hud.train_choice_text(index))
	var academy: BuildingState = state.buildings[first]
	zoom_to(main, ZOOM, main.base_view.cell_to_world(academy.cell, state.catalog.size_of(academy.type)), FOCUS)
	await frames(6)
	await screenshot("chooser")
	hud.army_close_button().pressed.emit()
	await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)


## The info panel and the Train panel's header at the phone's size (16:9) and under a notch-like inset
## (the info panel narrower), Build and Train compact beside the info panel, and on a 19.5:9 phone (the
## window widened), the full pair beside it. The info panel is centred each time, all three buttons
## shown with it.
func _layouts(main: MainScript) -> void:
	var hud: Hud = main.hud
	var state: BaseState = main.state
	var window := main.get_window().size
	var full := main.get_viewport().get_visible_rect()
	var inset := full.grow_individual(-NOTCH_SIDE, -NOTCH_TOP, -NOTCH_SIDE, -NOTCH_BOTTOM)
	for where: String in ["16:9", "notch", "19.5:9"]:
		var area := full if where == "16:9" else inset
		if where == "19.5:9":
			main.get_window().size = Vector2i(roundi(window.y * 19.5 / 9.0), window.y)
			await wait_seconds(main, 0.2)
			area = main.get_viewport().get_visible_rect()
		hud.apply_safe_area(area)
		await frames(2)
		_check_bar(main, area, where)
		var width := minf(Hud.INFO_WIDTH, area.size.x - 2.0 * Hud.INFO_CLEAR)
		var room := (area.size.x - width) / 2.0
		check(hud.bar_compact() == (where != "19.5:9"), "at %s (%.0f px beside the info panel) Build and Train are %s"
			% [where, room, "compact" if hud.bar_compact() else "full"])
		for type: String in ["command_center", "cadet_academy", "laser_turret"]:
			main.placement.select(_ids(state, type)[0])
			await frames(3)
			var info := hud.info_panel().get_global_rect()
			var clear := not info.intersects(hud.expedition_button().get_global_rect()) and hud.expedition_button().visible
			clear = clear and absf(info.get_center().x - area.get_center().x) < 1.0
			for button: Control in [hud.build_button(), hud.train_button()]:
				clear = clear and button.visible and not info.intersects(button.get_global_rect())
			# Clear of the panel's hard shadow too.
			clear = clear and info.end.x + Hud.SHADOW_PANEL.x < hud.build_button().get_global_rect().position.x
			clear = clear and is_equal_approx(info.size.x, width)
			check(clear, "at %s the %s's info panel (%.0f..%.0f, %.0f wide, centred) is clear of Expedition, Build and Train"
				% [where, type, info.position.x, info.end.x, info.size.x])
			if type == "cadet_academy":
				await screenshot("info-%s" % where.replace(":", "x"))
		main.placement.select(0)
		await frames(2)
		check(hud.build_button().visible and hud.train_button().visible, "at %s, deselected, Build and Train are back" % where)
		hud.train_button().pressed.emit()
		await wait_seconds(main, Hud.MENU_OPEN_SECONDS)
		var inner := area.grow(-Hud.MARGIN + 0.5)
		var outside := PackedStringArray()
		for type: String in ["cadet_academy", state.catalog.foundry_type]:
			if not inner.encloses(hud.train_tab_button(type).get_global_rect()):
				outside.append(type)
		if not inner.encloses(hud.army_close_button().get_global_rect()):
			outside.append("close")
		for i: int in hud.train_choices().size():
			var size := hud.train_choice(i).size
			if size.x < 56 or size.y < 56:
				outside.append("chip %d %s" % [i, size])
		check(outside.is_empty(), "at %s the Train panel's tabs, close and chips keep inside the inset, at the touch floor (not: %s)"
			% [where, ", ".join(outside)])
		await screenshot("train-%s" % where.replace(":", "x"))
		hud.army_close_button().pressed.emit()
		await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	main.get_window().size = window
	await wait_seconds(main, 0.2)
	hud.apply_safe_area(main.get_viewport().get_visible_rect())
	await frames(2)


## Build and Train inside `area` (MARGIN in), Build left of Train and clear of it, both clear of
## Expedition, at their sizes or more; Train's burst inside the area.
func _check_bar(main: MainScript, area: Rect2, where: String) -> void:
	var hud: Hud = main.hud
	var inner := area.grow(-Hud.MARGIN + 0.5)
	var build := hud.build_button().get_global_rect()
	var train := hud.train_button().get_global_rect()
	var expedition := hud.expedition_button().get_global_rect()
	check(inner.encloses(build) and inner.encloses(train), "at %s Build (%s) and Train (%s) keep inside the inset" % [where,
		build, train])
	var gap := Hud.COMPACT_GAP if hud.bar_compact() else Hud.BAR_GAP
	check(build.end.x + gap <= train.position.x + 0.5 and not build.intersects(expedition)
		and not train.intersects(expedition), "at %s Build sits left of Train, %.0f apart, both clear of Expedition"
		% [where, train.position.x - build.end.x])
	var least := Hud.COMPACT_TRAIN.x if hud.bar_compact() else Hud.TRAIN_SIZE.x
	check(train.size.x >= least and train.size.y >= 72 and build.size.y >= 72 and build.size.x >= 72,
		"Train is %s, Build %s (compact: %s): at the floor" % [train.size, build.size, hud.bar_compact()])
	var burst: Control = hud.train_button().find_children("*", "HudIcon", false, false).filter(
		func(icon: HudIcon) -> bool: return icon.kind == "starburst")[0]
	check(area.encloses(burst.get_global_rect()), "at %s Train's burst (%s) keeps inside the safe area" % [where,
		burst.get_global_rect()])


## Opening the Train panel against the build panel: draw calls once open (rendered), the press's own
## time, and no object made while it rests through a tick.
func _cost(main: MainScript) -> void:
	var hud: Hud = main.hud
	var waited := 0
	while not hud.previews_done() and waited < 1200:
		await frames(1)
		waited += 1
	var costs: Dictionary = {}
	for door: String in ["build", "train"]:
		var button := hud.build_button() if door == "build" else hud.train_button()
		var start := Time.get_ticks_usec()
		button.pressed.emit()
		var usec := Time.get_ticks_usec() - start
		await wait_seconds(main, Hud.MENU_OPEN_SECONDS + 0.3)
		var draws := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		costs[door] = Vector2i(usec, draws)
		say("%s panel: the press took %d us; open, %d draw calls" % [door, usec, draws])
		if door == "train":
			var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
			advance(1)
			await wait_seconds(main, 1.0)
			await frames(30)
			var made := Performance.get_monitor(Performance.OBJECT_COUNT) - objects
			check(made <= 0, "the Train panel made %d objects over a tick and 30 frames at rest" % made)
			hud.army_close_button().pressed.emit()
		else:
			hud.close_button().pressed.emit()
		await wait_seconds(main, Hud.MENU_CLOSE_SECONDS)
	var build: Vector2i = costs["build"]
	var train: Vector2i = costs["train"]
	if DisplayServer.get_name() != "headless":
		check(train.y <= build.y * 3 / 2, "the Train panel draws %d calls to the build panel's %d" % [train.y, build.y])


func _ids(state: BaseState, type: String) -> Array[int]:
	var ids: Array[int] = []
	for id: int in state.buildings:
		if state.buildings[id].type == type:
			ids.append(id)
	ids.sort()
	return ids


## The academy (of `ids`) with the least training time queued, ties by id.
func _soonest(state: BaseState, ids: Array[int]) -> int:
	var best := 0
	var best_seconds := 0
	for id: int in ids:
		var seconds := 0
		var units := state.queue_of(id)
		if not units.is_empty():
			seconds = state.training_seconds_left(id)
		for i: int in range(1, units.size()):
			seconds += state.catalog.unit_train_seconds(units[i])
		if best == 0 or seconds < best_seconds:
			best = id
			best_seconds = seconds
	return best
