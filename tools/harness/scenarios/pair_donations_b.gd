extends OnlineScenario
## The one who gives, of the pair whose other half, pair_donations_a, tells the story.


func run(main: MainScript) -> void:
	var other := await _meet(main)
	var founded := await hear_other("founded")
	main.online.join_alliance(founded["alliance_id"])
	await _until(main, func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.PLAIN and main.online.chat.is_open(), "joined")
	_fill(main)
	await _in_step(main, "with an army")
	tell_other("in")
	await _gives(main, other)
	tell_other("given")

	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	_kill_client(main)
	tell_other("closed")
	await hear_other("asked and gone")
	_start_client(main)
	await _gives(main, other)
	tell_other("given again")
	await _rest_client(main)
	tell_other("resting")
	await hear_other("fought")
	_wake_client(main)
	await _in_step(main, "in step at the end")


func _fill(main: MainScript) -> void:
	for unit: String in main.state.army:
		main.state.army[unit] = ARMY.get(unit, 0)
	main.online.mark_changed()


## Waits for the other's request and gives for it.
func _gives(main: MainScript, other: String) -> void:
	await _until(main, func() -> bool: return not main.online.donations.requests().is_empty(), "the other's request is seen")
	var request: Dictionary = main.online.donations.requests()[0]
	check(request["user_id"] == other, "%s asks for %d housing" % [request["name"], request["room"]])
	var tanks := main.state.army["hover_tank"]
	var rangers := main.state.army["ranger"]
	main.online.donations.give(other, request["asked_at"], {"hover_tank": 1, "ranger": 5})
	check(main.online.committed()["units"] == {"hover_tank": 1, "ranger": 5}, "on their way, and out for any battle here")
	await _until(main, func() -> bool: return main.online.committed()["units"].is_empty(), "given")
	check(main.state.army["hover_tank"] == tanks - 1 and main.state.army["ranger"] == rangers - 5, "and gone from the army")
	await _in_step(main, "in step")
