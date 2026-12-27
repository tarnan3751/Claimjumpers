extends OnlineScenario
## The one who is given to, of two games on one loopback server (run_pair.sh pair_donations_a pair_donations_b, no
## bots). A founds an open alliance and B joins it. A asks for units, B sees it in the room and gives, and A has them
## at once, no beat waited for. B's game is then closed while A asks again, B finds the request as it comes back and
## gives, with A's game closed by then, which finds the units as it starts. A attacks B with what it was lent, and
## the server fights the same battle.

const LENT := {"hover_tank": 1, "ranger": 5}


func run(main: MainScript) -> void:
	var other := await _meet(main)
	main.online.found_alliance("Two Of Us", "", true, {"shape": 0, "colour": 0})
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.LEADER, "founded")
	tell_other("founded", {"alliance_id": main.online.alliance["alliance_id"]})
	await hear_other("in")
	main.online.donations.ask()
	await _until(main, func() -> bool: return main.online.donations.ask_at() > now(), "asked")
	await _until(main, func() -> bool: return main.state.reinforcements["hover_tank"] == 1, "the other gives, and it is here")
	check(main.state.reinforcements["ranger"] == 5, "all of it: %s" % main.state.to_dict()["reinforcements"])
	var line: Dictionary = main.online.chat.lines()[-1]
	check(line["kind"] == ChatRules.GAVE and line["by"] == other and JSON.stringify(line["units"]) == JSON.stringify(LENT), "and the room said so")
	await _in_step(main, "in step")
	await hear_other("given")

	await hear_other("closed")
	advance(int(main.catalog.online["donations"]["wait_seconds"]))
	main.online.donations.ask()
	await _until(main, func() -> bool: return main.online.donations.ask_at() > now(), "asked again")
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	_kill_client(main)
	tell_other("asked and gone")
	await hear_other("given again")
	_start_client(main)
	await _until(main, func() -> bool: return main.state.reinforcements["hover_tank"] == 2, "back, and what was given meanwhile is here")
	await _in_step(main, "and in step")

	await hear_other("resting")
	_pass_unseen(main)
	await _begin(main)
	if _ticket.is_empty():
		check(false, "an attack begins (%s)" % _failed)
		return
	check(_ticket["user_id"] == other and int(_ticket["setup"]["attacker"]["reinforcements"]["ranger"]) == 10, "on the other, with what they lent")
	await _fight_out(main)
	check(not _outcome["corrected"] and main.state.reinforcements_used() == 0, "the server fought the same battle, and what was lent is spent")
	await _in_step(main, "in step after it")
	await _replayed(main, _ticket["attack_id"])
	tell_other("fought")
