extends OnlineScenario
## The one attacked of the pair whose other half, pair_revenge_a, tells the story, and who takes revenge.


func run(main: MainScript) -> void:
	var other := await _meet(main)
	await _in_step(main, "in step before it")
	await _rest_client(main)
	tell_other("silent")
	var raid := await hear_other("raided")
	_wake_client(main)
	await _suffer(main, raid, "the attack is heard of")
	var defense: String = raid["attack_id"]
	check(RevengeRules.check(main.catalog, main.online.battle_log[0], other, now()) == "", "it can be avenged")
	await _begin_revenge(main, other, defense)
	check(_failed == Matchmaking.ERR_SEEN, "but not while the raider is about: " + _failed)
	check(not stored(main, "battle_log", defense, main.state.online_account).has("revenged"), "which leaves it")
	tell_other("refused")

	await hear_other("silent")
	_pass_unseen(main)
	await _in_step(main, "in step two minutes on")
	var shield := main.online.shield_until
	main.online.scout(other, defense)
	await _until(main, func() -> bool: return not main.online.scouted_base(other).is_empty(), "scouted, never having been offered")
	await _begin_revenge(main, other, defense)
	check(not _ticket.is_empty(), "the revenge begins")
	if _ticket.is_empty():
		return
	await _fight_out(main)
	await _in_step(main, "in step after it")
	check(main.online.shield_until == ShieldRules.after_attacking(main.catalog, shield, int(stored(main, "attacks", _ticket["attack_id"], "")["begun_at"])),
		"it cost the player's own shield what any attack does")
	check(stored(main, "battle_log", defense, main.state.online_account)["revenged"] == _ticket["attack_id"], "and is used up")
	check(stored(main, "offers", main.state.online_account, main.state.online_account).get("fought", false) == false, "with no set of targets earned")
	await _on_the_board(main, other)
	tell_other("avenged", {"attack_id": _ticket["attack_id"], "loot": _outcome["loot"], "points": _outcome["points"]})
	tell_other("done")
	await hear_other("done")


func _begin_revenge(main: MainScript, other: String, defense: String) -> void:
	for unit: String in main.state.army:
		main.state.army[unit] = ARMY.get(unit, 0)
		main.state.unit_levels[unit] = main.catalog.unit_max_level(unit)
	main.online.mark_changed()
	_ticket = {}
	_failed = ""
	main.online.begin_attack(other, defense)
	await _until(main, func() -> bool: return not _ticket.is_empty() or _failed != "", "an answer (%s)" % _failed)
