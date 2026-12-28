extends OnlineScenario
## An alliance's chat with no screen (docs/reference/online.md, **The chat, as the client carries it**), headless,
## on the fake among its simulated players, or on the loopback server with the same (run_pair.sh chat --bots): the
## template base joins an open alliance, reads what was said there, talks, hears its simulated members as the time
## goes on, is refused a line too many and sends it again, loses the server and finds what it missed, starts the
## client anew and still knows what it has read, and leaves, after which nothing of the room is left to it.
##
## Then the talking again under heavy faults, every line said once whatever was lost. --backend-faults sets other
## faults for that part.

const HEAVY := "seed=11,latency=0-30,fail=150,lose=150"
const FROM := 2_000_000_000
const LATER := 1800
const TRIES := 40

var _main: MainScript
var _reasons: Array[String] = []


func run(main: MainScript) -> void:
	_main = main
	_listen(main)
	_hear_failures()
	# What --backend-faults asked for is for the second part.
	var faults: FaultPlan = main.faults if harness.faults_given else FaultPlan.parse(HEAVY)
	set_faults(main, FaultPlan.new())
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	await _joins()
	await _talks()
	await _misses()
	await _starts_anew()
	say("-- under heavy faults")
	set_faults(main, faults)
	await _talks_through()
	set_faults(main, FaultPlan.new())
	await _brought_back()
	_same("the same lines as the server's")
	_costs()
	await _leaves()


func _hear_failures() -> void:
	_main.online.chat.line_failed.connect(func(_key: String, reason: String) -> void: _reasons.append(reason))


func _chat() -> OnlineChat:
	return _main.online.chat


func _quiet() -> void:
	for i: int in FRAMES:
		await frames(1)
		if not _main.online._busy:
			return


func _brought_back() -> void:
	for i: int in TRIES:
		_main.online.wake()
		await _quiet()
		if _main.online.is_online() and _chat().is_open():
			return
	check(false, "in the room again")


## The held lines, as "sender id" for what a player said and the kind for the rest.
func _held() -> Array:
	return _chat().lines().map(func(line: Dictionary) -> String: return "%s %s" % [line["name"], line.get("text", line["kind"])])


## Whether the lines held are the room's as the server has it, each once.
func _same(what: String) -> void:
	var room := server_host(_main).channels.newest(_chat()._channel, OnlineApi.CHAT_KEPT).map(func(line: Dictionary) -> String:
		var content: Dictionary = line["content"]
		return "%s %s" % [line["username"] if line["sender_id"] != "" else content["name"], content.get("text", content["kind"])])
	room.reverse()
	check(room == _held(), "%s: %d lines" % [what, room.size()])


func _joins() -> void:
	say("-- into an alliance")
	_main.online.search_alliances("")
	await _quiet()
	for alliance: Dictionary in _main.online.alliances_found:
		if alliance["open"] and int(alliance["members"]) < int(alliance["max_members"]):
			_main.online.join_alliance(alliance["alliance_id"])
			break
	await _until(_main, func() -> bool: return _chat().is_open() and not _main.online._busy, "in its room")
	for line: String in _held():
		say(line)
	check(_held().size() > 1 and _held()[-1].ends_with(" joined"), "what was said before, and that the player joined")
	check(_chat().unread() == 0, "and none of it is news")
	_same("as the server has it")


func _talks() -> void:
	say("-- talking")
	var key := _chat().send("  hi all,   just joined ")
	check(_chat().lines()[-1]["state"] == OnlineChat.SENDING, "a line is there at once")
	await _until(_main, func() -> bool: return _chat().lines()[-1]["state"] == OnlineChat.SAID, "and said")
	check(_chat().lines()[-1]["key"] == key and _chat().lines()[-1]["text"] == "hi all, just joined", "as it was meant")
	var held := _held().size()
	advance(LATER)
	await _until(_main, func() -> bool:
		_main.online.wake()
		return _chat().lines().slice(held).any(func(line: Dictionary) -> bool: return line["kind"] == ChatRules.SAY),
		"simulated members say something by and by")
	await _quiet()
	# What they ask for and give is told by the server, and is nobody's word.
	check(_chat().unread() == _chat().lines().slice(held).filter(func(line: Dictionary) -> bool: return line["kind"] == ChatRules.SAY).size(),
		"%d unread" % _chat().unread())
	for line: String in _held().slice(held):
		say(line)
	_chat().mark_read()
	check(_chat().unread() == 0, "read")
	for i: int in 6:
		key = _chat().send("Line %d" % i)
	await _until(_main, func() -> bool: return _reasons == ([ChatRules.ERR_TOO_FAST] as Array[String]), "the sixth in a row is too fast")
	advance(int(_main.catalog.online["chat"]["seconds"]))
	_chat().send_again(key)
	await _until(_main, func() -> bool: return _chat().lines()[-1]["state"] == OnlineChat.SAID, "and goes a little later")
	_same("as the server has it")


func _misses() -> void:
	say("-- the server gone and back")
	set_server_down(_main, true)
	await _until(_main, func() -> bool: return not _main.online.is_online(), "gone")
	_reasons.clear()
	var key := _chat().send("Anybody?")
	await _until(_main, func() -> bool: return _reasons == ([BackendResult.OFFLINE] as Array[String]), "nothing can be said")
	advance(LATER)
	set_server_down(_main, false)
	await _brought_back()
	_chat().send_again(key)
	await _until(_main, func() -> bool: return _chat().lines()[-1]["state"] == OnlineChat.SAID, "now it can")
	_same("with all that was missed")


func _starts_anew() -> void:
	say("-- the client made anew")
	_chat().mark_read()
	await frames(2)
	await wait_seconds(_main, OnlineClient.JOURNAL_MSEC / 1000.0 + 0.1)
	var held := _held()
	_kill_client(_main)
	_start_client(_main)
	_hear_failures()
	await _brought_back()
	check(_held() == held and _chat().unread() == 0, "with the same %d lines, read" % held.size())


func _talks_through() -> void:
	var keys := {}
	for i: int in 30:
		advance(int(_main.catalog.online["chat"]["seconds"]))
		var text := "Through the storm %d" % i
		keys[text] = _chat().send(text)
		for k: int in TRIES:
			await _quiet()
			var line: Dictionary = _chat().lines().filter(func(each: Dictionary) -> bool: return each["key"] == keys[text])[0]
			if line["state"] == OnlineChat.SAID:
				break
			if not _main.online.is_online():
				_main.online.wake()
			elif line["state"] == OnlineChat.FAILED:
				_chat().send_again(keys[text])
			await frames(1)
	var said := server_host(_main).channels.newest(_chat()._channel if _chat().is_open() else HostChannels.id_of(
		ChatRules.room_of(_main.online.alliance["alliance_id"])), OnlineApi.CHAT_KEPT).map(
		func(line: Dictionary) -> String: return line["content"].get("text", ""))
	check(keys.keys().all(func(text: String) -> bool: return said.count(text) == 1), "thirty lines, each said once")


func _leaves() -> void:
	say("-- leaving")
	var channel := _chat()._channel
	_main.online.leave_alliance()
	await _until(_main, func() -> bool: return _main.online.alliance.is_empty(), "out of the alliance")
	check(_chat().lines().is_empty() and not _chat().is_open() and _chat().send("Hello?") == "", "and nothing of its room is left")
	var backend := _main.online.backend()
	for ask: Callable in [backend.join_channel.bind(channel.trim_prefix(HostChannels.id_of(""))), backend.list_messages.bind(channel),
			backend.send_message.bind(channel, {"kind": "say", "id": "a", "text": "hi"})]:
		var result: BackendResult = await ask.call()
		check(result.code == BackendResult.REJECTED and result.message == AllianceRules.ERR_NOT_MEMBER, "nor to be had: " + result.message)
	check(server_host(_main).channels.rooms().is_empty(), "the simulated players' room is let go of")


## What a line costs the server: its own work and the writing of its whole file, in a copy of the file with a full
## room.
func _costs() -> void:
	var host := server_host(_main)
	var user := _main.state.online_account
	var channel := _chat()._channel
	var line := {"kind": "say", "id": "a", "text": "anyone raiding tonight? im so bored"}
	var before := host.to_text().length()
	host.channels.forget(channel)
	var bare := host.to_text().length()
	for i: int in OnlineApi.CHAT_KEPT:
		host.channels.write(channel, user, "Colonist0001", line, now() + i)
	var full := host.to_text().length()
	for count: int in [OnlineChat.CATCH_UP, OnlineApi.CHAT_KEPT]:
		var page := JSON.stringify(OnlineHost.success({"messages": host.channels.newest(channel, count)}))
		var from := Time.get_ticks_usec()
		Backend.read_json(page, Backend.MAX_HOST_DEPTH)
		say("a page of %d lines of %d characters: %d bytes, read in %d us" % [count, line["text"].length(), page.length(),
			Time.get_ticks_usec() - from])
	host.handle(user, {"call": "open_socket", "args": {}}, now(), "costs")
	var rpcs := OnlineRpcs.new(host, _main.catalog)
	SimulatedWorld.new(_main.catalog).fill(rpcs)
	var path := _main.save_path.get_base_dir().path_join("costs.json")
	var spent := {"work": [], "write": [], "whole": []}
	for i: int in 20:
		var at := now() + 1000 * (i + 1)
		var text := {"kind": "say", "id": "c%d" % i, "text": line["text"]}
		if i == 0:
			host.handle(user, {"call": "channel_join", "args": {"target": channel.trim_prefix(HostChannels.id_of(""))}}, at, "costs")
			host.to_text()
		var from := Time.get_ticks_usec()
		var answer := host.handle(user, {"call": "channel_message_send", "args": {"channel_id": channel, "content": text}}, at, "costs")
		var worked := Time.get_ticks_usec()
		var written := HostWork.write_file(path, host)
		var done := Time.get_ticks_usec()
		if not answer["ok"] or not written:
			check(false, "a line for its cost: " + str(answer))
			return
		spent["work"].append(worked - from)
		spent["write"].append(done - worked)
		spent["whole"].append(done - from)
	DirAccess.remove_absolute(path)
	for part: String in spent:
		spent[part].sort()
	say("the server's file: %d bytes, %d without the room, %d with a full one" % [before, bare, full])
	say("a line on it, the middle of 20 and the most (us): work %d and %d, the file %d and %d, both %d and %d" % [spent["work"][10],
		spent["work"][19], spent["write"][10], spent["write"][19], spent["whole"][10], spent["whole"][19]])
