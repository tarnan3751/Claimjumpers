extends OnlineScenario
## The one raided of the pair whose other half, pair_outage_a, tells the story.


func run(main: MainScript) -> void:
	await _meet(main)
	await _in_step(main, "in step")
	await _rest_client(main)
	tell_other("resting")

	await hear_other("attacked")
	_wake_client(main)
	await _in_step(main, "at play while the attack is open")
	check(stored(main, "guard", main.state.online_account, main.state.online_account)["lock"] != {}, "it is")
	tell_other("playing")
	await hear_other("killed")
	var raid := await hear_other("settled")
	await _until(main, func() -> bool:
		if not main.online._busy and not main.online.is_online():
			main.online.wake()
			OS.delay_msec(5)
		return main.online.is_online() and not main.online._busy, "the server is found again")
	await _check_loss(main, raid)
	await _rest_client(main)
	tell_other("resting again")

	raid = await hear_other("settled again")
	_wake_client(main)
	await _suffer(main, raid, "at play again")
	tell_other("done")


## The loss may have come by itself, with the first sync after the outage or a push: the base ends where the
## server's copy is either way.
func _check_loss(main: MainScript, raid: Dictionary) -> void:
	await _in_step(main, "in step with what the raid took")
	check(main.state.online_seq == 1, "the loss came once")
	main.online.refresh_log()
	await _until(main, func() -> bool: return not main.online._busy, "the log is read")
	check(main.online.battle_log.size() == 1 and main.online.battle_log[0]["attack_id"] == raid["attack_id"], "the log has it")
