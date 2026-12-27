extends OnlineScenario
## The other of the pair whose leader, pair_alliance_a, tells the story.


func run(main: MainScript) -> void:
	await _meet(main)
	var id: String = (await hear_other("founded"))["alliance_id"]
	main.online.search_alliances("two of")
	await _until(main, func() -> bool: return main.online.alliances_found.size() == 1, "found by a part of its name")
	check(main.online.alliances_found[0]["alliance_id"] == id, "the one the other founded")
	main.online.join_alliance(id)
	await _until(main, func() -> bool: return main.online.alliance_requests == [id], "asked to join")
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.PLAIN and _news == ["accepted"], "accepted, and told so")
	tell_other("in")
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.OFFICER and _news[-1] == "promoted", "made an officer")
	tell_other("promoted")
	await _until(main, func() -> bool: return main.online.alliance.is_empty() and _news[-1] == "kicked", "put out")
	check(_news == ["accepted", "promoted", "kicked"], "each told once, in order: %s" % str(_news))
	main.online.kick_member(main.online.session.user_id)
	await _until(main, func() -> bool: return _refused == "kick: not_in_alliance", "and nothing is left of it")
	tell_other("out")
	await _in_step(main, "in step at the end")
