extends OnlineScenario
## The leader of two games on one loopback server (run_pair.sh pair_alliance_a pair_alliance_b, no bots). A
## founds a closed alliance; B finds it by its name and asks to join; A is told, accepts, makes B an officer
## and puts B out. Each learns what the other did from the server's push, neither asking nor starting again, and
## the two bases stay the server's copies. Both have the alliance's panel open all the while, and it shows each step without
## being opened again.
##
## In between a third player, a bare connection of B's with a base of its own, asks to join, takes it back, asks again,
## is let in and made an officer by B, and leaves. A does nothing, and its open panel follows each of them with no sync
## of its own.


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
	await _follow_the_third(main, id)
	main.online.kick_member(other)
	await _until(main, func() -> bool: return int(main.online.alliance["members"]) == 1, "put out")
	await _until(main, func() -> bool: return panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 1, "and gone from them")
	await hear_other("out")
	await _in_step(main, "in step at the end")


func _follow_the_third(main: MainScript, id: String) -> void:
	say("-- a third player, on the screen")
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	var looks := [0]
	var look := func(_id: String) -> void: looks[0] += 1
	main.online.alliance_shown.connect(look)
	var panel := main.hud.alliance()
	var asking := func() -> int: return main.online.alliance_seen(id)["asking"].size()
	var roles := func() -> Array: return main.online.alliance_seen(id)["roster"].map(func(entry: Dictionary) -> int: return entry["role"])
	tell_other("shown")
	await _until(main, func() -> bool: return asking.call() == 1, "somebody asks")
	# The news of somebody asking brings a sync. Nothing else here does.
	var is_done := func() -> bool: return not main.online._busy and main.online._next_at > 0
	await _until(main, is_done, "the client is done")
	var changes := main.online._requests
	var still := func(done: Callable) -> bool:
		main.online._next_at = 1 << 50
		return done.call()
	tell_other("seen asking")
	await _until(main, still.bind(func() -> bool: return asking.call() == 0), "and no more")
	check(main.online._requests == changes, "seen with no sync")
	main.online._next_at = 0
	tell_other("seen taken back")
	await _until(main, func() -> bool: return asking.call() == 1, "somebody asks again")
	await _until(main, is_done, "the client is done")
	changes = main.online._requests
	tell_other("seen asking again")
	await _until(main, still.bind(func() -> bool: return roles.call() == [0, 1, 2] and asking.call() == 0), "let in by the other")
	check(panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 3 and panel.waiting() == 0, "and on the panel, with nobody waiting")
	tell_other("seen in")
	await _until(main, still.bind(func() -> bool: return roles.call() == [0, 1, 1]), "made an officer by the other")
	tell_other("seen officer")
	await _until(main, still.bind(func() -> bool: return roles.call() == [0, 1]), "and gone")
	check(panel.list(AlliancePanel.Page.MEMBERS).rows().size() == 2, "from the panel too")
	check(main.online._requests == changes, "seen with no sync")
	say("%d looks" % looks[0])
	main.online.alliance_shown.disconnect(look)
	main.online._next_at = 0
	tell_other("seen gone")
