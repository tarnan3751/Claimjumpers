extends OnlineScenario
## The other of the pair whose leader, pair_alliance_a, tells the story.


func run(main: MainScript) -> void:
	await _meet(main)
	# Open all along, and never touched: it follows what the other does.
	var panel := main.hud.alliance()
	main.hud.alliance_button().pressed.emit()
	check(panel.visible and panel.page() == AlliancePanel.Page.FIND, "the panel is open on those there are")
	var id: String = (await hear_other("founded"))["alliance_id"]
	main.online.search_alliances("two of")
	await _until(main, func() -> bool: return main.online.alliances_found.size() == 1, "found by a part of its name")
	check(main.online.alliances_found[0]["alliance_id"] == id, "the one the other founded")
	main.online.join_alliance(id)
	await _until(main, func() -> bool: return main.online.alliance_requests == [id], "asked to join")
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.PLAIN and _news == ["accepted"], "accepted, and told so")
	await _until(main, func() -> bool: return panel.page() == AlliancePanel.Page.MEMBERS and panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 2,
		"the open panel turns to its two members")
	check(not panel.tab_button(AlliancePanel.Page.REQUESTS).visible, "as a member has it")
	tell_other("in")
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.OFFICER and _news[-1] == "promoted", "made an officer")
	await _until(main, func() -> bool: return panel.tab_button(AlliancePanel.Page.REQUESTS).visible and _first_words(panel, 1) == "Officer",
		"the open panel has an officer's tabs, and the row says so")
	tell_other("promoted")
	await _until(main, func() -> bool: return main.online.alliance.is_empty() and _news[-1] == "kicked", "put out")
	await _until(main, func() -> bool: return panel.page() == AlliancePanel.Page.FIND, "the open panel is back at those there are")
	await _until(main, func() -> bool: return main.hud.toast_text() == OnlineText.news("kicked", "Two Of Us"), "and says why: %s" % main.hud.toast_text())
	check(_news == ["accepted", "promoted", "kicked"], "each told once, in order: %s" % str(_news))
	main.online.kick_member(main.online.session.user_id)
	await _until(main, func() -> bool: return _refused == "kick: not_in_alliance", "and nothing is left of it")
	tell_other("out")
	await _in_step(main, "in step at the end")


## The first word of the member's row at `index`.
func _first_words(panel: AlliancePanel, index: int) -> String:
	var rows := panel.list(AlliancePanel.Page.MEMBERS).rows()
	return AlliancePanel.texts(rows[index])[0] if index < rows.size() else ""
