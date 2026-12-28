extends OnlineScenario
## The leader of two games in one alliance's chat on one loopback server (run_pair.sh pair_chat_a pair_chat_b, no
## bots). Lines go both ways as they are said. The server is killed and started again, and what is said by whoever
## is back first is there for the other; then B's connection alone is gone while A talks, past what B asks for at
## first, and A speaks once more as B has joined and not received the lines yet. After each the two hold the server's own
## lines, each once. A line B sends twice under one id is one line. Then A puts B out, who hears no more.

const PACE := 4


func run(main: MainScript) -> void:
	await _meet(main)
	main.online.found_alliance("Two To Talk", "", true, {"shape": 0, "color": 0})
	await _until(main, func() -> bool: return main.online.chat.is_open(), "founded, and in its room")
	tell_other("founded", {"alliance_id": main.online.alliance["alliance_id"]})
	await _until(main, func() -> bool: return _texts(main) == ["joined"], "the other has come")
	await hear_other("in")
	await _say(main, "Hello there")
	await _until(main, func() -> bool: return _texts(main) == ["joined", "Hello there", "Hi! Ça va ?"], "and answers")
	check(main.online.chat.unread() == 1, "one line unread")
	await hear_other("answered")

	say("-- the server killed and started again")
	harness.server.kill(now())
	await _until(main, func() -> bool: return not main.online.is_online(), "gone")
	await hear_other("gone")
	await _back(main)
	await _say(main, "Back first")
	tell_other("said")
	await hear_other("back")
	await _until(main, func() -> bool: return _texts(main).back() == "Me too", "the other as well")
	_same(main)

	say("-- the other's connection gone")
	tell_other("cut")
	await hear_other("cut off")
	for i: int in 40:
		if i % PACE == 0:
			advance(int(main.catalog.online["chat"]["seconds"]))
		await _say(main, "While you were away %d" % i)
	tell_other("said much")
	await hear_other("joined")
	await _say(main, "As you come")
	await hear_other("caught up")
	_same(main)
	advance(int(main.catalog.online["chat"]["seconds"]))
	await _say(main, "Live again?")
	await hear_other("live")

	say("-- the other put out")
	main.online.kick_member((await hear_other("who"))["user_id"])
	await _until(main, func() -> bool: return _texts(main).back() == "kicked", "put out, and the room told")
	advance(int(main.catalog.online["chat"]["seconds"]))
	await _say(main, "Alone now")
	tell_other("alone")
	await hear_other("out")
	_same(main)
	await _in_step(main, "in step at the end")


func _texts(main: MainScript) -> Array:
	return main.online.chat.lines().map(func(line: Dictionary) -> String: return line.get("text", line["kind"]))


func _say(main: MainScript, text: String) -> void:
	var key := main.online.chat.send(text)
	await _until(main, func() -> bool: return main.online.chat.lines().any(func(line: Dictionary) -> bool:
		return line["key"] == key and line["state"] != OnlineChat.SENDING), "\"%s\"" % text)
	check(main.online.chat.lines().all(func(line: Dictionary) -> bool: return line["state"] == OnlineChat.SAID), "is said")


## In the room again, trying as often as it can.
func _back(main: MainScript) -> void:
	await _until(main, func() -> bool:
		if not main.online._busy and not main.online.is_online():
			main.online.wake()
			OS.delay_msec(5)
		return main.online.is_online() and main.online.chat.is_open() and not main.online._busy, "in the room again")


## The lines held are the server's, each once.
func _same(main: MainScript) -> void:
	var room := server_host(main).channels.newest(main.online.chat._channel, OnlineApi.CHAT_KEPT).map(func(line: Dictionary) -> String:
		return line["content"].get("text", line["content"]["kind"]))
	room.reverse()
	check(room == _texts(main), "the server's %d lines, each once" % room.size())
