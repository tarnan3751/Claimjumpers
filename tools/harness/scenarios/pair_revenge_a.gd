extends OnlineScenario
## The raider of two games on one loopback server (run_pair.sh pair_revenge_a pair_revenge_b, with no bots), who is
## avenged. A attacks B, who may avenge it: not while A is still about, which leaves the revenge, but once A has
## fallen silent. A then takes the loss and may not avenge the revenge. After each attack both find themselves on the
## league's board where the server has them, the two of them alone on it.


func run(main: MainScript) -> void:
	var other := await _meet(main)
	await hear_other("silent")
	await _rest_client(main)
	_pass_unseen(main)
	_wake_client(main)
	await _in_step(main, "in step")
	await _begin(main)
	check(_ticket.get("user_id") == other, "the other is offered and attacked")
	if _ticket.is_empty():
		return
	await _fight_out(main)
	await _in_step(main, "in step after it")
	await _on_the_board(main, other)
	tell_other("raided", {"attack_id": _ticket["attack_id"], "loot": _outcome["loot"], "points": _outcome["points"]})
	await hear_other("refused")
	await _rest_client(main)
	tell_other("silent")
	var revenge := await hear_other("avenged")
	_wake_client(main)
	await _suffer(main, revenge, "the revenge is heard of")
	check(main.online.battle_log[0].get("revenge") == true, "and the log says that it was one")
	await _on_the_board(main, other)
	_failed = ""
	main.online.begin_attack(other, revenge["attack_id"])
	await _until(main, func() -> bool: return _failed != "" or main.online.is_attacking(), "a revenge on the revenge")
	check(_failed == RevengeRules.ERR_ANSWERED, "is refused: " + _failed)
	tell_other("done")
	await hear_other("done")
