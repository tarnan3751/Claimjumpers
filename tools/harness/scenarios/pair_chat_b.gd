extends "res://tools/harness/scenarios/pair_chat_a.gd"
## The other of the pair whose leader, pair_chat_a, tells the story.


## How long each request takes, in ms, as B comes back among the other's lines.
const SLOW := 400


func run(main: MainScript) -> void:
	await _meet(main)
	main.online.join_alliance((await hear_other("founded"))["alliance_id"])
	await _until(main, func() -> bool: return main.online.chat.is_open() and _texts(main) == ["joined"], "in the alliance and its room")
	tell_other("in")
	await _until(main, func() -> bool: return _texts(main).back() == "Hello there", "a line comes by itself")
	await _say(main, "Hi! Ça va ?")
	tell_other("answered")

	await _until(main, func() -> bool: return not main.online.is_online(), "the server is gone")
	tell_other("gone")
	await hear_other("said")
	await _back(main)
	check(_texts(main) == ["joined", "Hello there", "Hi! Ça va ?", "Back first"], "what was said meanwhile is there, once")
	await _say(main, "Me too")
	_same(main)
	tell_other("back")

	await hear_other("cut")
	set_server_down(main, true)
	await _until(main, func() -> bool: return not main.online.is_online(), "cut off")
	var held := _texts(main)
	tell_other("cut off")
	await hear_other("said much")
	check(_texts(main) == held, "nothing comes meanwhile")
	# Slow enough for the other to speak between the join and the lines.
	set_faults(main, FaultPlan.parse("latency=%d-%d" % [SLOW, SLOW]))
	set_server_down(main, false)
	var chat := main.online.chat
	await _until(main, func() -> bool:
		if not main.online._busy and not main.online.is_online():
			main.online.wake()
			OS.delay_msec(5)
		return chat._channel != "", "joined")
	check(not chat.is_open(), "and has not the lines")
	var early := [0]
	main.online.backend().message_received.connect(func(_line: Dictionary) -> void: early[0] += 0 if chat.is_open() else 1)
	tell_other("joined")
	await _back(main)
	set_faults(main, FaultPlan.new())
	check(early[0] == 1, "a line came live before them")
	check(_texts(main).size() == held.size() + 41, "all forty lines missed, and that one")
	_same(main)
	var twice := {"kind": "say", "id": "twice", "text": "Once"}
	for answer: String in ["", ChatRules.ERR_SENT]:
		var result: BackendResult = await main.online.backend().send_message(chat._channel, twice)
		check(result.message == answer, "sent %s" % ("" if answer == "" else "again: " + answer))
	await _until(main, func() -> bool: return _texts(main).count("Once") == 1, "and is one line")
	tell_other("caught up")
	await _until(main, func() -> bool: return _texts(main).back() == "Live again?", "and what comes then")
	_same(main)
	tell_other("live")

	tell_other("who", {"user_id": main.state.online_account})
	await _until(main, func() -> bool: return main.online.alliance.is_empty() and _news == ["kicked"], "put out, by a notice")
	check(main.online.chat.lines().is_empty() and not main.online.chat.is_open(), "nothing of the room is left")
	var heard := [0]
	main.online.backend().message_received.connect(func(_line: Dictionary) -> void: heard[0] += 1)
	await hear_other("alone")
	await frames(30)
	check(heard[0] == 0 and main.online.chat.lines().is_empty(), "and nothing more comes")
	var id: String = (await hear_other("founded"))["alliance_id"]
	var backend := main.online.backend()
	var channel := HostChannels.id_of(ChatRules.room_of(id))
	for ask: Callable in [backend.join_channel.bind(ChatRules.room_of(id)), backend.list_messages.bind(channel),
			backend.send_message.bind(channel, {"kind": "say", "id": "a", "text": "hi"})]:
		var result: BackendResult = await ask.call()
		check(result.message == AllianceRules.ERR_NOT_MEMBER, "nor can it be had: " + result.message)
	tell_other("out")
	await _in_step(main, "in step at the end")
