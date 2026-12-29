extends OnlineScenario
## The one whose base is defended, of two games on one loopback server (run_pair.sh pair_garrison_a pair_garrison_b, no
## bots). A founds an alliance, B joins it and gives A units. A's game is closed; B attacks A, and what B gave comes out
## and fights. A's game starts again: the Beacon has lost the ones that fell and holds the rest, the log's row says
## which, and the battle A fetches is the one B fought.


func run(main: MainScript) -> void:
	await _meet(main)
	for unit: String in main.state.unit_levels:
		main.state.unit_levels[unit] = main.catalog.unit_max_level(unit)
	await _in_step(main, "with every unit at its top level")
	main.online.found_alliance("Two Of Us", "", true, {"shape": 0, "color": 0})
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.LEADER, "founded")
	tell_other("founded", {"alliance_id": main.online.alliance["alliance_id"]})
	await hear_other("in")
	main.online.donations.ask()
	await _until(main, func() -> bool: return main.online.donations.ask_at() > now(), "asked")
	await _until(main, func() -> bool: return main.state.reinforcements["ranger"] > 0, "the other gives, and it is here")
	await _in_step(main, "in step")
	await hear_other("given")
	var held := main.state.reinforcements.duplicate()
	await _rest_client(main)
	_kill_client(main)
	tell_other("closed")

	var raid := await hear_other("fought")
	_start_client(main)
	await _in_step(main, "the game starts again")
	var lost: Dictionary = raid["lost"]
	for unit: String in held:
		var left: int = held[unit] - int(lost.get(unit, 0))
		if held[unit] > 0 or left != main.state.reinforcements[unit]:
			check(main.state.reinforcements[unit] == left, "%d of %d %s are left" % [main.state.reinforcements[unit], held[unit], unit])
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	main.online.refresh_log()
	await _until(main, func() -> bool: return not main.online._busy, "the log is read")
	var row: Dictionary = main.online.battle_log[0]
	check(row["side"] == "defense" and row["attack_id"] == raid["attack_id"] and JSON.stringify(row.get("reinforcements")) == JSON.stringify(lost),
		"the log's row has them: %s" % row.get("reinforcements"))
	check(main.state.reinforcements["breacher"] == held["breacher"] and held["breacher"] > 0, "and the Breachers stayed in")
	var hash_value := await _replayed(main, raid["attack_id"])
	check(hash_value == int(raid["hash"]), "the battle fetched is the one the other fought, %d" % hash_value)
	tell_other("replayed", {"hash": hash_value})
