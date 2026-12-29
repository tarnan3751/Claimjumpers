extends OnlineScenario
## The first of two games whose alliances fight a war (run_pair.sh pair_war_a pair_war_b --bots). Each leads one that it
## fills to five with simulated players, whose places a war needs. A searches, B searches for the same size, and the two meet at
## once, before any simulated alliance answers. As the battle begins A attacks B's frozen base, though B is in the game and under a
## new player's shield; B, whose scenario is this one too, sees the score move without asking, plays the battle again and
## attacks A. The template base gives up no star, so each earns some from the weakest of the simulated members. The day over, both hear the same end from their own sides, and each is paid once.

const SIZE := 5

var _paid: Array = []


func run(main: MainScript) -> void:
	var is_first := harness.role == "a"
	_listen(main)
	main.online.base_events.connect(func(events: Array) -> void:
		_paid.append_array(events.filter(func(event: Dictionary) -> bool: return event["op"] == "war_reward")))
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	tell_other("ready", {"user_id": main.state.online_account})
	var other: String = (await hear_other("ready"))["user_id"]
	# One after the other, as both move the same clock.
	if not is_first:
		await hear_other("filled")
	await _fill_alliance(main, "The Night Foxes" if is_first else "Comet Chasers", SIZE, {"shape": 0 if is_first else 7, "color": 0 if is_first else 4})
	tell_other("filled")
	if is_first:
		await hear_other("filled")
		main.online.wars.start(SIZE)
		await _until(main, func() -> bool: return _phase(main) == WarRules.SEARCHING, "searching")
		tell_other("searching")
	else:
		await hear_other("searching")
		main.online.wars.start(SIZE)
	await _until(main, func() -> bool: return _phase(main) == WarRules.PREP, "met")
	check((_war(main)["theirs"]["roster"] as Array).any(func(base: Dictionary) -> bool: return base["user_id"] == other), "the other's alliance: %s" % _war(main)["theirs"]["name"])
	tell_other("met", {"war_id": _war(main)["war_id"]})
	check((await hear_other("met"))["war_id"] == _war(main)["war_id"], "the same war")
	if is_first:
		advance(int(_war(main)["battle_at"]) - now())
		tell_other("begun")
	else:
		await hear_other("begun")
	await _sync_until(main, func() -> bool: return _phase(main) == WarRules.BATTLE, "the battle begins")

	if is_first:
		await hear_other("up")
		if not await _attacks_other(main, other):
			return
		await _is_attacked(main)
	else:
		check(main.online.shield_until > now(), "a shield stands")
		tell_other("up")
		await _is_attacked(main)
		if not await _attacks_other(main, other):
			return

	tell_other("fought")
	await hear_other("fought")
	if is_first:
		advance(int(_war(main)["ends_at"]) - now())
		tell_other("over")
	else:
		await hear_other("over")
	await _sync_until(main, func() -> bool: return _phase(main) == WarRules.ENDED, "it ends")
	var war := _war(main)
	say("%s: %d stars against %d, reward %s" % [war["result"], war["mine"]["stars"], war["theirs"]["stars"], war["reward"]])
	tell_other("ended", {"result": war["result"], "mine": war["mine"]["stars"], "theirs": war["theirs"]["stars"]})
	var theirs := await hear_other("ended")
	check(theirs["result"] == {WarRules.WON: WarRules.LOST, WarRules.LOST: WarRules.WON, WarRules.DRAWN: WarRules.DRAWN}[war["result"]] and
		int(theirs["mine"]) == int(war["theirs"]["stars"]) and int(theirs["theirs"]) == int(war["mine"]["stars"]), "the same end from the other side: %s" % theirs["result"])
	await _sync_until(main, func() -> bool: return not _paid.is_empty(), "paid")
	await _sync_until(main, func() -> bool: return true, "and once more")
	check(_paid.size() == 1 and JSON.stringify(_paid[0]["reward"]) == JSON.stringify(war["reward"]), "paid once, as the war says")
	await _in_step(main, "in step at the end")
	tell_other("done")
	await hear_other("done")


func _phase(main: MainScript) -> String:
	return main.online.wars.state().get("phase", "")


func _war(main: MainScript) -> Dictionary:
	return main.online.wars.state().get("war", {})


## Attacks the other and one more; false, which ends the run, when an attack was refused.
func _attacks_other(main: MainScript, other: String) -> bool:
	say("-- attacking the other")
	if not await _attacks(main, other):
		return false
	tell_other("attacked", {"attack_id": _ticket["attack_id"], "stars": _outcome["stars"], "destruction": _outcome["destruction"], "gained": _outcome["war"]["gained"]})
	await hear_other("seen")
	var weakest: Array = (_war(main)["theirs"]["roster"] as Array).filter(func(base: Dictionary) -> bool: return base["user_id"] != other)
	if not await _attacks(main, weakest[-1]["user_id"]):
		return false
	check(int(_outcome["stars"]) > 0, "stars from %s" % weakest[-1]["name"])
	return true


func _attacks(main: MainScript, target: String) -> bool:
	for unit: String in main.state.army:
		main.state.army[unit] = ARMY.get(unit, 0)
		main.state.unit_levels[unit] = main.catalog.unit_max_level(unit)
	await _in_step(main, "the army is there")
	var shield := main.online.shield_until
	_ticket = {}
	_failed = ""
	main.online.begin_attack(target, "", _war(main)["war_id"])
	await _until(main, func() -> bool: return not _ticket.is_empty() or _failed != "", "an answer (%s)" % _failed)
	check(not _ticket.is_empty(), "the attack begins" if not _ticket.is_empty() else "the attack was refused: " + _failed)
	if _ticket.is_empty():
		return false
	await _fight_out(main)
	check(main.online.shield_until == shield, "the player's own shield stands as it did")
	return true


func _is_attacked(main: MainScript) -> void:
	say("-- attacked by the other")
	var held := main.state.resources.duplicate()
	var seq := main.state.online_seq
	var attack := await hear_other("attacked")
	await _until(main, func() -> bool: return not (_war(main)["defenses"] as Array).is_empty(), "heard of with nothing asked")
	var defense: Dictionary = _war(main)["defenses"][0]
	check(defense["attack_id"] == attack["attack_id"] and int(defense["stars"]) == int(attack["stars"]) and int(defense["destruction"]) == int(attack["destruction"]),
		"%s: %d stars, %d%%" % [defense["name"], defense["stars"], defense["destruction"]])
	check(int(_war(main)["theirs"]["stars"]) >= int(attack["gained"]), "the score moved to %d" % _war(main)["theirs"]["stars"])
	await _replayed(main, attack["attack_id"])
	check(main.state.online_seq == seq and held.keys().all(func(res: String) -> bool: return main.state.resources[res] >= int(held[res])), "and nothing was taken")
	tell_other("seen")
