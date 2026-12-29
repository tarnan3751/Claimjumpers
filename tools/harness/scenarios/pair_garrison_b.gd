extends OnlineScenario
## The one who gives and then attacks, of the pair whose other half, pair_garrison_a, tells the story.

## The Breachers stay in the Beacon, whatever comes.
const GIVEN := {"breacher": 2, "hover_tank": 1, "ranger": 10}


func run(main: MainScript) -> void:
	var other := await _meet(main)
	var founded := await hear_other("founded")
	main.online.join_alliance(founded["alliance_id"])
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.PLAIN and main.online.chat.is_open(), "joined")
	for unit: String in main.state.army:
		main.state.army[unit] = ARMY.get(unit, 0)
	# Two Breachers in two Brawlers' room.
	main.state.army["breacher"] = 2
	main.state.army["brawler"] -= 2
	main.online.mark_changed()
	await _in_step(main, "with an army")
	tell_other("in")
	await _until(main, func() -> bool: return not main.online.donations.requests().is_empty(), "the other's request is seen")
	main.online.donations.give(other, main.online.donations.requests()[0]["asked_at"], GIVEN)
	await _until(main, func() -> bool: return main.online.committed()["units"].is_empty(), "given (%s)" % _refused)
	await _in_step(main, "in step")
	tell_other("given")

	await hear_other("closed")
	_pass_unseen(main)
	await _begin(main, true)
	if _ticket.get("user_id") != other:
		check(false, "the other is attacked (%s)" % _failed)
		return
	check(not (_scouted["defender"] as Dictionary).has("garrison"), "the scout sees no garrison")
	var garrison: Dictionary = _ticket["setup"]["defender"].get("garrison", {})
	check(JSON.stringify(garrison.get("units")) == JSON.stringify(GIVEN), "but what was given defends: %s" % garrison)
	var result := _fight(main)
	await _fight_out(main)
	check(not _outcome["corrected"], "the server fought the same battle")
	check(not (result["garrison_lost"] as Dictionary).is_empty(), "some of it fell: %s" % result["garrison_lost"])
	tell_other("fought", {"attack_id": _ticket["attack_id"], "lost": result["garrison_lost"], "hash": result["hash"]})
	check(int((await hear_other("replayed"))["hash"]) == int(result["hash"]), "the other's is the same battle")
	await _in_step(main, "in step at the end")
