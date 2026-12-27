extends OnlineScenario
## The leader of two games on one loopback server (run_pair.sh pair_alliance_a pair_alliance_b, no bots). A
## founds a closed alliance; B finds it by its name and asks to join; A is told, accepts, makes B an officer
## and puts B out. Each learns what the other did from the server's push, neither asking nor starting again, and
## the two bases stay the server's copies. Both have the alliance's panel open all the while, and it shows each step without
## being opened again.


func run(main: MainScript) -> void:
	var other := await _meet(main)
	main.online.found_alliance("Two Of Us", "", false, {"shape": 0, "colour": 0})
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.LEADER, "founded")
	await _in_step(main, "and paid for")
	var id: String = main.online.alliance["alliance_id"]
	var panel := main.hud.alliance()
	main.hud.alliance_button().pressed.emit()
	await _until(main, func() -> bool: return panel.page() == AlliancePanel.Page.MEMBERS and panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 1,
		"the panel is open on it")
	tell_other("founded", {"alliance_id": id})
	await _until(main, func() -> bool: return _news == ["asked"], "the other asks to join, and A is told")
	main.online.show_alliance(id)
	await _until(main, func() -> bool: return not main.online.alliance_seen(id)["asking"].is_empty(), "looked at")
	check(main.online.alliance_seen(id)["asking"].map(func(entry: Dictionary) -> String: return entry["user_id"]) == [other], "by name")
	await _until(main, func() -> bool: return panel.tab_button(AlliancePanel.Page.REQUESTS).text == "Requests 1" and main.hud.alliance_badge() == "1",
		"the open panel and the badge say that one asks")
	main.online.accept_member(other)
	await _until(main, func() -> bool: return int(main.online.alliance["members"]) == 2, "accepted")
	await _until(main, func() -> bool: return panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 2 and main.hud.alliance_badge() == "", "and is among the members")
	await hear_other("in")
	main.online.set_member_role(other, AllianceRules.OFFICER)
	await hear_other("promoted")
	main.online.kick_member(other)
	await _until(main, func() -> bool: return int(main.online.alliance["members"]) == 1, "put out")
	await _until(main, func() -> bool: return panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 1, "and gone from them")
	await hear_other("out")
	await _in_step(main, "in step at the end")
