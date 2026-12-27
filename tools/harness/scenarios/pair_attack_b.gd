extends OnlineScenario
## The one raided of the pair whose other half, pair_attack_a, tells the story.


func run(main: MainScript) -> void:
	var other := await _meet(main)
	await _in_step(main, "heard of just now")
	tell_other("heard of")

	await hear_other("silent")
	_pass_unseen(main)
	check(await _offered(main) == [other], "the other is offered once it has been silent")
	main.online.scout(other)
	await _until(main, func() -> bool: return not main.online.scouted_base(other).is_empty(), "and scouted")
	await _rest_client(main)
	_kill_client(main)
	tell_other("closed")

	var raid := await hear_other("settled")
	_start_client(main)
	await _suffer(main, raid, "the game starts again")
	var hash_value := await _replayed(main, raid["attack_id"])
	check(hash_value == raid["hash"], "the battle fetched is the one the other fought")
	tell_other("replayed", {"hash": hash_value})
