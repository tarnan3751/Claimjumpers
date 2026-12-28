extends "res://tools/harness/scenarios/pair_donations_screen_a.gd"
## The one who gives, of the pair whose other half, pair_donations_screen_a, tells the story.


func run(main: MainScript) -> void:
	await _meet(main)
	main.online.join_alliance((await hear_other("founded"))["alliance_id"])
	await _until(main, func() -> bool: return main.online.chat.is_open(), "in the alliance and its room")
	for unit: String in main.state.army:
		main.state.army[unit] = ARMY.get(unit, 0)
	await _in_step(main, "with an army")
	main._refresh_hud()
	await _opens(main)
	tell_other("open")
	await _until(main, func() -> bool: return _chat(main).cards().size() == 1 and _chat(main).cards()[0].give_button().visible, "the other's request comes, to be given for")
	await frames(4)
	await _tap_on(main, _chat(main).cards()[0].give_button())
	var sheet := main.hud.alliance().gift()
	await frames(4)
	check(sheet.visible, "Donate opens the sheet")
	var tanks := main.state.army["hover_tank"]
	for unit: String in LENT:
		for i: int in LENT[unit]:
			await _tap_on(main, sheet.cell(unit)["more"] as Button)
	check(sheet.units() == LENT, "chosen: %s" % str(sheet.texts()))
	await _tap_on(main, sheet.give_button())
	await _until(main, func() -> bool: return not sheet.visible, "given")
	check(main.state.army["hover_tank"] == tanks - 1 and _chat(main).cards()[0].texts()["word"] == "Donated" and _chat(main).cards()[0].texts()["amount"] == "13 / 40",
		"the units are gone from the army, and the card says so")
	await _in_step(main, "in step")
	await _rest_client(main)
	tell_other("resting")
	await hear_other("fought")
	_wake_client(main)
	await _in_step(main, "in step at the end")
