extends OnlineScenario
## The one who asks, of two games whose players do it on their screens (run_pair.sh pair_donations_screen_a
## pair_donations_screen_b, no bots). Both have the alliance's panel open on Chat. A presses Request, B's list has the card and
## B gives through the sheet; A's card fills by itself with the gift in words under it, the Beacon holds the units, and A
## attacks B with them on the deploy cards.

const Page := AlliancePanel.Page
const LENT := {"hover_tank": 1, "ranger": 5}


func run(main: MainScript) -> void:
	var other := await _meet(main)
	main.online.found_alliance("Two Who Share", "", true, {"shape": 2, "colour": 3})
	await _until(main, func() -> bool: return main.online.chat.is_open(), "founded, and in its room")
	await _opens(main)
	tell_other("founded", {"alliance_id": main.online.alliance["alliance_id"]})
	await hear_other("open")
	main._refresh_hud()
	await _tap_on(main, _chat(main).ask_button())
	await _until(main, func() -> bool: return _chat(main).cards().size() == 1 and _chat(main).cards()[0].texts()["amount"] == "0 / 40", "the player's card stands there")
	await _until(main, func() -> bool: return _chat(main).cards()[0].texts()["amount"] == "13 / 40", "and fills by itself: %s" % _chat(main).cards()[0].texts()["amount"])
	var last: PackedStringArray = _chat(main).row_texts()[-1]
	check(last[0].ends_with(" donated 5 Rangers and a Hover Tank to you"), "with the gift in words: %s" % last[0])
	await _until(main, func() -> bool: return main.state.reinforcements["hover_tank"] == 1, "the units are here")
	await _tap_on(main, main.hud.alliance().close_button())
	for id: int in main.state.buildings:
		if main.hud.is_beacon(main.state.buildings[id].type):
			main.placement.select(id)
	await frames(4)
	check(main.hud.info_detail().contains("Reinforcements 13 / 40") and main.hud.held_units().size() == 2, "and in the Beacon's panel")
	main.placement.select(0)
	await _in_step(main, "in step")

	await hear_other("resting")
	_pass_unseen(main)
	await _begin(main)
	check(not _ticket.is_empty() and _ticket["user_id"] == other, "an attack on the other begins (%s)" % _failed)
	if _ticket.is_empty():
		return
	check(main.open_battle(_ticket["setup"], BattleView.Mode.PLAYER) == "", "the battle opens")
	await frames(3)
	check(main.battle_hud.card_lent("hover_tank") == "1 ALLIED" and main.battle_hud.card_lent("ranger") == "5 ALLIED", "with what was given on its cards")
	main.battle.surrender()
	main.battle.leave()
	await frames(3)
	# The map the battle went back to closed, the base is in view again.
	main.system_map.close()
	await _until(main, func() -> bool: return main.hud.alliance_button().is_visible_in_tree(), "home again")
	await _fight_out(main)
	check(not _outcome["corrected"] and main.state.reinforcements_used() == 0, "the server fought the same battle, and what was given is spent")
	await _in_step(main, "in step at the end")
	tell_other("fought")


func _chat(main: MainScript) -> ChatPage:
	return main.hud.alliance().chat()


func _opens(main: MainScript) -> void:
	main.hud.alliance_button().pressed.emit()
	await frames(4)
	main.hud.alliance().tab_button(Page.CHAT).pressed.emit()
	await frames(4)
	check(main.hud.alliance().page() == Page.CHAT, "the panel is open on the chat")


func _tap_on(main: MainScript, button: Button) -> void:
	await tap_screen(main, button.get_global_rect().get_center())
