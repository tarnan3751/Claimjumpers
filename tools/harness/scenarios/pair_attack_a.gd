extends OnlineScenario
## The raider of two games on one loopback server (run_pair.sh pair_attack_a pair_attack_b, with no
## bots, so the two are each other's only players). The shared clock moves only when one of them says,
## and each waits for the other's word before its next step, so the order is this:
##
## 1. Both take the template base, and three days pass (a new player's shield).
## 2. B has just been heard of, so A is offered nobody.
## 3. A falls silent, two minutes pass, and B is offered A, and scouts it.
## 4. B's game is closed, two minutes pass, and A is offered B. So is a third player, whom this scenario
##    plays by the interface alone.
## 5. A attacks. While its attack is open the third player cannot attack B.
## 6. A's attack settles, and B's game starts again and takes the loss.
## 7. Each fetches the battle, and the hashes are one.


func run(main: MainScript) -> void:
	var other := await _meet(main)
	await hear_other("heard of")
	check((await _offered(main)).is_empty(), "nobody is offered: the other is online")
	await _rest_client(main)
	tell_other("silent")

	await hear_other("closed")
	var third := await _third_player(main)
	_pass_unseen(main)
	_wake_client(main)
	await _in_step(main, "in step")
	check(await _ask_offers(main, third) == [other], "a third player is offered the other, and not this one, who is online")
	await _begin(main, true)
	check(main.online.targets.size() == 1 and _ticket.get("user_id") == other, "the other is offered, scouted and attacked")
	if _ticket.is_empty():
		return
	var refused := await third.call_rpc("attack_begin", {"request_id": "third-3", "battle_rules": main.battle_rules, "user_id": other})
	check(refused.code == BackendResult.REJECTED and refused.message == Matchmaking.ERR_LOCKED,
		"while the attack is open the third player cannot attack the other (%s)" % refused.message)

	var result := _fight(main)
	for command: Dictionary in result["commands"]:
		main.online.note_attack_command(command)
	advance(result["ticks"] / BattleSim.TICKS_PER_SECOND)
	var held := main.state.resources.duplicate()
	var army := main.state.army.duplicate()
	main.online.submit_attack(result)
	await _until(main, func() -> bool: return not _outcome.is_empty(), "the attack settles")
	if _outcome.is_empty():
		return
	say("%d stars, loot %s, bonus %s, %+d points" % [_outcome["stars"], _outcome["loot"], _outcome["bonus"], _outcome["points"]])
	check(not _outcome["corrected"] and _outcome["loot"] == result["loot"], "with what the battle showed")
	for res: String in main.catalog.resources:
		var due := mini(int(_outcome["loot"][res]) + int(_outcome["bonus"][res]), main.state.capacity(res) - int(held[res]))
		check(main.state.resources[res] - int(held[res]) == due, "%s: %+d" % [res, due])
	for unit: String in army:
		if army[unit] != main.state.army[unit] + int(result["deployed"].get(unit, 0)):
			check(false, "the %s deployed are spent" % unit)
	await _in_step(main, "and the server says the same")
	check(main.online.battle_log[0]["side"] == "attack" and main.online.battle_log[0]["attack_id"] == _ticket["attack_id"], "the log has the attack")
	var hash_value := await _replayed(main, _ticket["attack_id"])
	check(hash_value == int(result["hash"]), "the battle fetched is the one fought")
	tell_other("settled", {"attack_id": _ticket["attack_id"], "loot": _outcome["loot"], "points": _outcome["points"], "hash": hash_value})
	check((await hear_other("replayed"))["hash"] == hash_value, "the other's is the same battle, %d" % hash_value)
	await _in_step(main, "in step at the end")


## Another player of the server's with a base and an army, driven by the interface alone.
func _third_player(main: MainScript) -> LoopbackBackend:
	var third := LoopbackBackend.new()
	third.setup(harness.server.read("url"), FaultPlan.new())
	main.add_child(third)
	var session := OnlineSession.from_payload((await third.authenticate("a-third-device")).payload)
	third.token = session.token
	var state := BaseState.from_dict(main.catalog, TemplateBase.build(main.catalog, main.catalog.grid_size, now()))
	state.army["ranger"] = 10
	for i: int in 2:
		var save := state.to_dict()
		save.erase("raids")
		var synced := await third.call_rpc("base_sync", {"request_id": "third-%d" % i, "battle_rules": main.battle_rules,
			"device": "third", "account": state.online_account, "seq": state.online_seq, "rev": -1, "starting": i == 0,
			"take_over": false, "base": save})
		check(synced.ok, "the third player's base is sent %s%s" % [synced.payload.get("status", ""), synced.message])
		for event: Dictionary in synced.payload.get("events", []):
			state.apply(event, now())
	return third


func _ask_offers(main: MainScript, third: LoopbackBackend) -> Array:
	# Its token has run out with the time that passed.
	third.token = OnlineSession.from_payload((await third.authenticate("a-third-device")).payload).token
	var offers := await third.call_rpc("targets_find", {"request_id": "third-2", "refresh": false})
	check(offers.ok and main.online.is_online(), "the third player asks who can be attacked")
	return offers.payload.get("targets", []).map(func(card: Dictionary) -> String: return card["user_id"])
