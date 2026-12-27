extends TestCase
## The host's channels with nothing in front of them (docs/reference/online.md, **Channels**), and the hooks a
## guard is made of. Who a room is for is test_chat.gd's.

const WRONG := [null, true, 7, 1.5, "", "a text", [], [1], {}, {"a": 1}]
const ROOM := "a room"
const CHANNEL := "2...a room"

var host: OnlineHost
var ann: String
var bob: String


func before_each() -> void:
	host = OnlineHost.new("the test's secret")
	ann = _sign_in("device-number-one")
	bob = _sign_in("device-number-two")
	for each: Array in [[ann, "a"], [ann, "a2"], [bob, "b"]]:
		_ask(each[1], "open_socket", {}, 100, each[0])


func _sign_in(device: String) -> String:
	return host.handle("", {"call": "authenticate", "args": {"device_id": device, "create": true}}, 100)["payload"]["user_id"]


func _ask(session: String, call_name: String, args: Dictionary, at: int = 100, user: String = "") -> Dictionary:
	return host.handle(user if user != "" else host.socket_user(session), {"call": call_name, "args": args}, at, session)


func _join(session: String, more: Dictionary = {}) -> Dictionary:
	return _ask(session, "channel_join", {"target": ROOM}.merged(more, true))


func _send(session: String, content: Dictionary, at: int = 100) -> Dictionary:
	return _ask(session, "channel_message_send", {"channel_id": CHANNEL, "content": content}, at)


func _listed(limit: int = 100) -> Array:
	return _ask("b", "channel_messages_list", {"channel_id": CHANNEL, "limit": limit})["payload"]["messages"].map(
		func(line: Dictionary) -> Variant: return line["content"].get("n"))


## What each connection was sent, as "connection n".
func _pushed() -> Array:
	return host.take_pushes().map(func(push: Dictionary) -> String: return "%s %s" % [push["session"], push["message"]["content"]["n"]])


func test_a_line_reaches_every_connection_that_joined() -> void:
	assert_eq(_join("a"), OnlineHost.success({"channel_id": CHANNEL}))
	assert_eq(_send("a", {"n": 1})["ok"], true)
	assert_eq(_pushed(), ["a 1"], "its sender's too, and not their other connection")
	_join("a2")
	_join("b")
	_join("b")
	var sent := _send("b", {"n": 2}, 105)["payload"] as Dictionary
	var pushes := host.take_pushes()
	assert_eq(pushes.map(func(push: Dictionary) -> String: return push["session"]), ["a", "a2", "b"], "once each")
	assert_eq(pushes[0]["message"], {"channel_id": CHANNEL, "message_id": sent["message_id"], "sender_id": bob,
		"username": "Colonist0002", "content": {"n": 2}, "create_usec": 105_000_000})
	assert_eq(_listed(), [2, 1])
	assert_eq(_listed(1), [2])


## Whoever a room is for, nothing here asks.
func test_nothing_here_is_guarded() -> void:
	_join("a")
	_send("a", {"n": 1})
	assert_eq(_listed(), [1], "listed by one who never joined")
	host.take_pushes()
	_join("b", {"hidden": true, "persistence": false, "type": 0})
	_send("b", {"n": 2})
	assert_eq(_pushed(), ["a 2", "b 2"], "listening unseen")
	assert_eq(_listed(), [1], "and a line that is not kept")


func test_only_a_socket_that_joined_sends() -> void:
	assert_eq(_send("b", {"n": 1})["code"], BackendResult.INVALID, "not joined")
	assert_eq(_ask("nobody's", "channel_join", {"target": ROOM}, 100, ann)["code"], BackendResult.OFFLINE, "no socket, whatever the token")
	assert_eq(_ask("", "channel_message_send", {"channel_id": CHANNEL, "content": {}}, 100, ann)["code"], BackendResult.OFFLINE)
	assert_eq(host.handle("", {"call": "channel_messages_list", "args": {"channel_id": CHANNEL, "limit": 1}}, 100)["code"],
		BackendResult.UNAUTHENTICATED)
	assert_true(host.channels._present.is_empty())


func test_a_presence_does_not_outlive_its_connection() -> void:
	for session: String in ["a", "a2", "b"]:
		_join(session)
	host.end_session("a")
	_send("b", {"n": 1})
	assert_eq(_pushed(), ["a2 1", "b 1"])
	# Opened again under the same name by somebody else: nothing of the last one is theirs.
	_ask("a2", "open_socket", {}, 100, bob)
	_send("b", {"n": 2})
	assert_eq(_pushed(), ["b 2"])
	assert_eq(_send("a2", {"n": 3})["code"], BackendResult.INVALID)
	host.channels.leave("b", CHANNEL)
	assert_true(host.channels._present.is_empty(), "a room left by all is no room")


## What waits for a connection goes with it, and with its place in the room.
func test_what_waits_goes_with_the_presence() -> void:
	for session: String in ["a", "a2", "b"]:
		_join(session)
	_send("b", {"n": 1})
	host.channels.leave("a", CHANNEL)
	host.end_session("a2")
	assert_eq(_pushed(), ["b 1"])


func test_only_so_many_lines_wait() -> void:
	_join("a")
	var most := OnlineApi.PUSHES_WAITING
	for i: int in most:
		_send("a", {"n": i})
	_join("b")
	assert_eq(host.hold_pushes(), [] as Array[String])
	_send("a", {"n": most})
	assert_eq(host.hold_pushes(), ["a"] as Array[String], "who has lost one")
	var pushed := _pushed()
	assert_eq([pushed.size(), pushed[0], pushed[-1]], [most, "a 2", "b %d" % most])


func test_what_is_no_channel_is_refused() -> void:
	_join("a")
	var tried := 0
	for wrong: Variant in WRONG + ["2...", "2.x..a", "3...a", "4.a.b.", "2..a", "2...two\nlines", "2..." + "x".repeat(65), "2..." + "é".repeat(33)]:
		for each: Array in [["channel_message_send", {"content": {}}], ["channel_messages_list", {"limit": 5}]]:
			assert_eq(_ask("a", each[0], each[1].merged({"channel_id": wrong}))["code"], BackendResult.INVALID, "%s of %s" % [each[0], str(wrong)])
			tried += 1
		if typeof(wrong) != TYPE_STRING or wrong == "":
			assert_eq(_join("a", {"target": wrong})["code"], BackendResult.INVALID)
		if typeof(wrong) != TYPE_DICTIONARY:
			assert_eq(_ask("a", "channel_message_send", {"channel_id": CHANNEL, "content": wrong})["code"], BackendResult.INVALID)
		for part: String in ["type", "persistence", "hidden"]:
			if part == "type" or typeof(wrong) != TYPE_BOOL:
				assert_eq(_join("a", {part: wrong})["code"], BackendResult.INVALID, "%s as %s" % [part, str(wrong)])
	for limit: Variant in WRONG.filter(func(wrong: Variant) -> bool: return typeof(wrong) != TYPE_INT) + [0, -1, 101]:
		assert_eq(_ask("a", "channel_messages_list", {"channel_id": CHANNEL, "limit": limit})["code"], BackendResult.INVALID)
	assert_eq(_join("a", {"target": "x".repeat(65)})["code"], BackendResult.INVALID)
	assert_true(tried > 30)
	assert_eq(_listed(), [])


func test_lines_are_in_order_whatever_the_clock_does() -> void:
	_join("a")
	for at: int in [100, 100, 100, 90, 101]:
		_send("a", {"n": at}, at)
	var lines := host.channels.newest(CHANNEL, 100)
	assert_eq(lines.map(func(line: Dictionary) -> int: return line["create_usec"]), [101_000_000, 100_000_003, 100_000_002, 100_000_001, 100_000_000])
	var ids := {}
	for line: Dictionary in lines:
		ids[line["message_id"]] = true
	assert_eq(ids.size(), 5)


func test_a_room_keeps_its_newest_lines() -> void:
	_join("a")
	for i: int in OnlineApi.CHAT_KEPT + 5:
		_send("a", {"n": i})
	assert_eq(_listed().size(), OnlineApi.CHAT_KEPT)
	assert_eq([_listed()[0], _listed()[-1]], [OnlineApi.CHAT_KEPT + 4, 5])


func _reloaded(change: Callable = Callable()) -> OnlineHost:
	var data := Backend.read_json(host.to_text(), Backend.MAX_HOST_DEPTH)
	if change.is_valid():
		change.call(data)
	return OnlineHost.from_dict(data)


func test_the_file_keeps_the_lines_and_nobodys_presence() -> void:
	host.changed = false
	_join("a")
	assert_false(host.changed, "joining changes no file")
	_send("a", {"n": 1})
	assert_true(host.changed)
	_send("a", {"n": "tab\t \" \\ é 😀"})
	var again := _reloaded()
	assert_eq(again.to_text(), host.to_text())
	assert_eq(again.channels.newest(CHANNEL, 9), host.channels.newest(CHANNEL, 9))
	assert_true(again.channels._present.is_empty())
	assert_eq(again.channels.write(CHANNEL, "", "", {"n": 3}, 50)["payload"]["create_usec"], 100_000_002, "after the last")
	assert_true(_reloaded(func(data: Dictionary) -> void: data.erase("channels")) != null, "a file from before there were channels")
	host.channels.forget(CHANNEL)
	assert_eq(_listed(), [])
	assert_eq(Backend.read_json(host.to_text(), Backend.MAX_HOST_DEPTH)["channels"], {})


func test_channels_no_host_wrote_are_no_file() -> void:
	_join("a")
	_send("a", {"n": 1})
	_send("a", {"n": 2})
	for wrong: Variant in WRONG:
		if typeof(wrong) != TYPE_DICTIONARY or wrong != {}:
			assert_eq(_reloaded(func(data: Dictionary) -> void: data["channels"] = wrong), null, str(wrong))
		if typeof(wrong) != TYPE_ARRAY or wrong != []:
			assert_eq(_reloaded(func(data: Dictionary) -> void: data["channels"][CHANNEL] = wrong), null, str(wrong))
		for part: String in ["channel_id", "message_id", "sender_id", "username", "content", "create_usec"]:
			if typeof(wrong) == TYPE_STRING and (wrong != "" or part in ["sender_id", "username"]) and not part in ["channel_id", "create_usec", "content"] \
					or typeof(wrong) == TYPE_DICTIONARY and part == "content" or typeof(wrong) == TYPE_INT and part == "create_usec":
				continue
			assert_eq(_reloaded(func(data: Dictionary) -> void: data["channels"][CHANNEL][1][part] = wrong), null, "%s as %s" % [part, str(wrong)])
	assert_eq(_reloaded(func(data: Dictionary) -> void: (data["channels"][CHANNEL] as Array).reverse()), null, "out of order")


# --- Hooks ----------------------------------------------------------------------------

func test_a_before_hook_decides_what_is_asked_and_whether() -> void:
	var asked := []
	# A copy: a hook that named the member would hold this test, which holds the host.
	var refused := bob
	host.add_before("channel_join", func(user: String, args: Dictionary, at: int) -> Dictionary:
		asked.append([user, args, at])
		if user == refused:
			return OnlineHost.failure(BackendResult.REJECTED, "not_you")
		return OnlineHost.success({"target": ROOM}))
	assert_eq(_join("a", {"target": 5, "hidden": "yes"}), OnlineHost.success({"channel_id": CHANNEL}))
	assert_eq(asked, [[ann, {"target": 5, "hidden": "yes"}, 100]], "as the client sent it")
	assert_eq(_join("b"), OnlineHost.failure(BackendResult.REJECTED, "not_you"))
	assert_eq(host.channels.present(CHANNEL), {"a": ann}, "a refused join leaves nobody there")


func test_an_after_hook_hears_only_of_what_was_done() -> void:
	var heard := []
	host.add_after("channel_join", func(user: String, session: String, args: Dictionary, at: int) -> void:
		heard.append([user, session, args["target"], at]))
	_join("a", {"target": 5})
	assert_eq(heard, [])
	assert_true(_join("a")["ok"])
	assert_eq(heard, [[ann, "a", ROOM, 100]])
