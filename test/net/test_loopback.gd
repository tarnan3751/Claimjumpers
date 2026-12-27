extends TestCase
## The loopback server behind a real socket and its client (docs/reference/online.md, **The loopback
## server**): every call across, the limits, a stranger's bytes, broken connections, and the order and
## the durability of answers. The engine's own errors are counted (ErrorCount), since nothing a
## connection sends may write one.

const Loopback := preload("res://test/support/loopback.gd")
## The longest another client waits behind the largest frame that is refused (ms).
const BUSY_MSEC := 100

## A value of every JSON type, to stand where another belongs.
const WRONG := [null, true, 7, 1.5, "a text", [], [1], {}, {"a": 1}]

var net: Loopback
var backend: LoopbackBackend
var errors: ErrorCount


## Counts the errors the engine logs, its own and the scripts', and its warnings apart.
class ErrorCount extends Logger:
	var seen: PackedStringArray = PackedStringArray()
	var warnings: int = 0
	var _lock: Mutex = Mutex.new()

	func _log_error(_function: String, _file: String, _line: int, code: String, rationale: String, _editor_notify: bool,
			error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			_note(code + " " + rationale)
		else:
			_lock.lock()
			warnings += 1
			_lock.unlock()

	func _log_message(message: String, is_error: bool) -> void:
		if is_error:
			_note(message)

	func _note(what: String) -> void:
		_lock.lock()
		seen.append(what)
		_lock.unlock()


func _open(path: String = "", bots: bool = false) -> void:
	errors = ErrorCount.new()
	OS.add_logger(errors)
	net = Loopback.new(path, bots)
	backend = net.client()


func _close(errors_expected: int = 0) -> void:
	net.stop()
	OS.remove_logger(errors)
	assert_eq(errors.seen.size(), errors_expected, "errors logged: %s" % str(errors.seen.slice(0, 3)))


func _file(name: String) -> String:
	var path := OS.get_cache_dir().path_join("space-game-test-loopback-%s-%d.json" % [name, OS.get_process_id()])
	DirAccess.remove_absolute(path)
	return path


func _filler(bytes: int) -> Dictionary:
	return {"text": "x".repeat(bytes)}


func _notice(subject: String) -> Dictionary:
	return {"id": "n", "subject": subject, "content": {}, "code": 1, "sender_id": "", "create_time": 5}


func _line() -> Dictionary:
	return {"channel_id": "2...a", "message_id": "m", "sender_id": "", "username": "", "content": {}, "create_usec": 5}


func _is_served() -> bool:
	return net.run(backend.call_rpc.bind("ping")).ok


## A function that waits for `go`, and says how often it ran.
func _add_slow(go: Semaphore) -> Array[int]:
	var runs: Array[int] = [0]
	net.server.add_rpc("slow", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		go.wait()
		runs[0] += 1
		return OnlineHost.success({"n": runs[0]}))
	return runs


# --- What crosses ----------------------------------------------------------------

func test_every_call_crosses() -> void:
	_open()
	assert_eq(net.run(backend.call_rpc.bind("ping")).code, BackendResult.UNAUTHENTICATED)
	var session := net.run(backend.authenticate.bind("device-number-one", true, "Ann")).payload
	assert_eq([session["username"], session["expires_at"]], ["Ann", net.at + OnlineHost.TOKEN_SECONDS])
	backend.token = session["token"]
	var user: String = session["user_id"]
	var again := net.run(backend.refresh_session.bind(session["refresh_token"]))
	assert_true(again.ok and again.payload["user_id"] == user and again.payload["token"] != session["token"])
	var wrote := net.run(backend.write_objects.bind([{"collection": "c", "key": "k", "value": {"n": 4294967295, "é": [1, null]}}]))
	assert_eq(wrote.payload["objects"][0]["user_id"], user)
	var read := net.run(backend.read_objects.bind([{"collection": "c", "key": "k", "user_id": user}]))
	assert_eq(read.payload["objects"][0]["value"], {"n": 4294967295, "é": [1, null]})
	assert_eq(net.run(backend.list_objects.bind("c", user)).payload["objects"].size(), 1)
	assert_eq(net.run(backend.list_objects.bind("c", user, 101)).code, BackendResult.INVALID)
	net.server._host.notify(user, {"subject": "s", "code": 1, "content": {}, "sender_id": ""}, net.at)
	var notices: Array = net.run(backend.list_notifications).payload["notifications"]
	assert_eq([notices.size(), Backend.is_notice(notices[0])], [1, true])
	assert_true(net.run(backend.delete_notifications.bind([notices[0]["id"]])).ok)
	assert_eq(net.run(backend.list_notifications.bind(5)).payload, {"notifications": [], "cursor": ""})
	var ping := net.run(backend.call_rpc.bind("ping"))
	assert_eq([ping.ok, ping.server_time], [true, net.at])
	assert_eq(net.run(backend.call_rpc.bind("no such")).code, BackendResult.NOT_FOUND)
	assert_true(net.run(backend.open_socket).ok)
	net.at += OnlineHost.TOKEN_SECONDS
	assert_eq(net.run(backend.call_rpc.bind("ping")).code, BackendResult.UNAUTHENTICATED, "the server's clock ends a token")
	_close()


func test_no_answer_comes_in_the_frame_of_its_call() -> void:
	_open()
	var frame := Engine.get_process_frames()
	var opened := [false]
	backend.socket_opened.connect(func() -> void: opened[0] = true)
	net.sign_in(backend)
	for how: String in ["answered", "failed", "too large", "no server"]:
		if how == "failed":
			backend.faults.next = [FaultPlan.Outcome.FAIL]
		elif how == "no server":
			net.server.stop()
			net.server = null
		var box: Array[BackendResult] = []
		var call := backend.open_socket if how != "too large" else backend.call_rpc.bind("echo", _filler(LoopbackWire.REQUEST_BYTES))
		Loopback.begin(call, box)
		for i: int in 3000:
			net.pump(frame)
			if backend._calls.is_empty():
				break
			OS.delay_msec(1)
		assert_eq([backend._calls.size(), box.size(), opened[0]], [0, 0, how != "answered" and opened[0]], how + ": known, and not told")
		net.pump(frame + 1)
		assert_eq(box.size(), 1, how + ": told in the next")
	assert_true(opened[0])
	_close()


func test_answers_come_in_order() -> void:
	_open()
	net.sign_in(backend)
	var box: Array[BackendResult] = []
	for i: int in 20:
		Loopback.begin(backend.call_rpc.bind("echo", {"n": i}), box)
	assert_true(net.settle(func() -> bool: return box.size() == 20))
	assert_eq(box.map(func(result: BackendResult) -> int: return result.payload["n"]), range(20))
	_close()


func test_pushes_reach_their_user_after_the_answer() -> void:
	_open()
	var other := net.client()
	var user := net.sign_in(backend)
	net.sign_in(other, "device-number-two")
	net.server.add_rpc("notify", func(_caller: String, body: Dictionary, _at: int) -> Dictionary:
		net.server._host.push(user, _notice(body["subject"]))
		return OnlineHost.success())
	var heard: Array[String] = []
	for each: LoopbackBackend in [backend, other]:
		each.notification_received.connect(func(notice: Dictionary) -> void:
			heard.append("%s %s" % ["one" if each == backend else "two", notice["subject"]]))
	net.run(backend.call_rpc.bind("notify", {"subject": "early"}))
	net.run(backend.open_socket)
	net.run(other.open_socket)
	net.run(other.call_rpc.bind("notify", {"subject": "from the other"}))
	assert_true(net.settle(func() -> bool: return not heard.is_empty()))
	var box: Array[BackendResult] = []
	backend.notification_received.connect(func(_notice: Dictionary) -> void: assert_eq(box.size(), 1, "the answer first"))
	Loopback.begin(backend.call_rpc.bind("notify", {"subject": "its own"}), box)
	assert_true(net.settle(func() -> bool: return heard.size() == 2))
	assert_eq(heard, ["one from the other", "one its own"] as Array[String])
	_close()


## What the host keeps for a player it also pushes: the live half of a notice, through the socket.
func test_a_notice_is_pushed_as_it_is_kept() -> void:
	_open()
	var other := net.client()
	var user := net.sign_in(backend)
	net.sign_in(other, "device-number-two")
	net.server.add_rpc("tell", func(_caller: String, _body: Dictionary, at: int) -> Dictionary:
		net.server._host.notify(user, {"subject": "kicked", "code": 12, "content": {"alliance_id": "a", "name": "b"}, "sender_id": ""}, at)
		return OnlineHost.success())
	net.run(backend.open_socket)
	var heard: Array[Dictionary] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: heard.append(notice))
	net.run(other.call_rpc.bind("tell"))
	assert_true(net.settle(func() -> bool: return not heard.is_empty()), "nobody asked for it")
	assert_eq(heard, net.run(backend.list_notifications).payload["notifications"], "and it is the one that is kept")
	_close()


## Through the socket, as any client may send it: a request named like nothing the game would, and the same again
## once its answer is no longer kept.
func test_a_founding_through_the_socket_only_ever_creates() -> void:
	errors = ErrorCount.new()
	OS.add_logger(errors)
	net = Loopback.new("", true)
	backend = net.client()
	var user := net.sign_in(backend)
	var catalog := Loopback.World.online_catalog()
	var state := Loopback.World.base(catalog, net.at - 100_000)
	for i: int in 2:
		var save := state.to_dict()
		save.erase("raids")
		var synced := net.run(backend.call_rpc.bind("base_sync", {"request_id": "sync-%d" % i, "battle_rules": BattleSim.rules_stamp(catalog),
			"device": "d", "account": state.online_account, "seq": state.online_seq, "rev": -1, "starting": true, "take_over": false, "base": save}))
		for event: Dictionary in synced.payload.get("events", []):
			state.apply(event, net.at)
	var search := backend.call_rpc.bind("alliance_search", {"name": "", "cursor": ""})
	var before: Array = net.run(search).payload["alliances"]
	assert_eq(before.size(), 4)
	var wanted := {"request_id": "1", "name": "Mine", "description": "", "open": true, "emblem": {"shape": 0, "colour": 0}, "seq": 0}
	assert_true(net.run(backend.call_rpc.bind("alliance_found", wanted)).ok)
	assert_true(net.run(backend.call_rpc.bind("alliance_leave", {"request_id": "leave"})).ok)
	for i: int in OnlineHost.ANSWERS_KEPT:
		net.run(backend.call_rpc.bind("targets_find", {"request_id": "other-%d" % i, "refresh": false}))
	assert_eq(net.run(backend.call_rpc.bind("alliance_found", wanted)).message, AllianceRules.ERR_MOVED_ON)
	assert_eq(net.run(search).payload["alliances"], before, "those that were there are as they were")
	assert_true(user != "")
	_close()


## The host is told of a connection's end however it ends, the raw drop of a killed game too, and no two
## connections have one name.
func test_a_connection_that_ends_is_over_for_the_host() -> void:
	_open()
	var host := net.server._host
	net.sign_in(backend)
	assert_true(net.run(backend.open_socket).ok)
	assert_eq(host._sockets.size(), 1)
	var first: String = host._sockets.keys()[0]
	backend._link.close(-1)
	backend._link = null
	assert_true(net.settle(func() -> bool: return host._sockets.is_empty()), "dropped with no close")
	assert_true(net.run(backend.open_socket).ok)
	assert_true(host._sockets.keys() != [first], "another connection has another name")
	backend.close()
	assert_true(net.settle(func() -> bool: return host._sockets.is_empty()), "closed")
	_close()


## A channel's calls and its lines across the wire: to every connection that joined and no other, whichever of its
## user's it is, and never to one that has gone.
func test_a_channels_lines_reach_who_joined() -> void:
	_open()
	var heard: Array[String] = []
	var clients: Array[LoopbackBackend] = [backend, net.client(), net.client()]
	for i: int in 3:
		# The first two are one user's.
		net.sign_in(clients[i], "device-number-%d" % maxi(i, 1))
		clients[i].message_received.connect(func(line: Dictionary) -> void: heard.append("%d %s" % [i, line["content"]["n"]]))
	# The channels themselves, which anybody may join: the alliances' guards are test_chat.gd's.
	net.server._host._before.clear()
	net.server._host._after.clear()
	assert_eq(net.run(backend.join_channel.bind("r")).code, BackendResult.OFFLINE, "with no socket open")
	for each: LoopbackBackend in clients:
		assert_true(net.run(each.open_socket).ok)
	assert_eq(net.run(backend.join_channel.bind("r")).payload, {"channel_id": "2...r"})
	assert_true(net.run(clients[2].join_channel.bind("r")).ok)
	assert_eq(net.run(clients[1].send_message.bind("2...r", {"n": 0})).code, BackendResult.INVALID, "that connection has not joined")
	var sent := net.run(clients[2].send_message.bind("2...r", {"n": 1})).payload
	assert_true(net.settle(func() -> bool: return heard.size() == 2))
	# Which of two sockets is heard first is nobody's to say.
	heard.sort()
	assert_eq(heard, ["0 1", "2 1"] as Array[String])
	var listed: Array = net.run(clients[1].list_messages.bind("2...r", 5)).payload["messages"]
	assert_eq([listed.size(), listed[0]["message_id"], Backend.is_message(listed[0])], [1, sent["message_id"], true])
	# One is gone without a word: the line after it goes to whoever is left, and the new connection hears nothing
	# until it joins.
	heard.clear()
	backend._link.close(-1)
	backend._link = null
	backend._socket_open = false
	assert_true(net.settle(func() -> bool: return net.server._host.channels.present("2...r").size() == 1), "no presence outlives it")
	assert_true(net.run(backend.open_socket).ok)
	assert_true(net.run(clients[2].send_message.bind("2...r", {"n": 2})).ok)
	assert_true(net.settle(func() -> bool: return heard.size() == 1))
	assert_true(net.run(backend.join_channel.bind("r")).ok)
	assert_true(net.run(clients[2].send_message.bind("2...r", {"n": 3})).ok)
	assert_true(net.settle(func() -> bool: return heard.size() == 3))
	heard.sort()
	assert_eq(heard, ["0 3", "2 2", "2 3"] as Array[String])
	assert_eq(net.run(backend.send_message.bind("2...r", {"n": "x".repeat(4096)})).code, BackendResult.TOO_LARGE)
	_close()


# --- Limits -----------------------------------------------------------------------

func test_the_size_limits() -> void:
	_open()
	net.sign_in(backend)
	var room := backend.token.length() + 200
	var most := net.run(backend.call_rpc.bind("echo", _filler(Backend.MAX_HTTP_BYTES - room)))
	assert_eq([most.ok, (most.payload.get("text", "") as String).length()], [true, Backend.MAX_HTTP_BYTES - room])
	assert_eq(net.run(backend.call_rpc.bind("echo", _filler(Backend.MAX_HTTP_BYTES))).code, BackendResult.TOO_LARGE, "told by the host")
	assert_eq(net.run(backend.call_rpc.bind("echo", _filler(LoopbackWire.REQUEST_BYTES - room))).code, BackendResult.TOO_LARGE)
	assert_eq(net.run(backend.call_rpc.bind("echo", _filler(LoopbackWire.REQUEST_BYTES))).code, BackendResult.TOO_LARGE, "never sent")
	for over: int in [0, 1]:
		var small := backend._send.bind(Backend.Kind.SOCKET, "open_socket", _filler(Backend.MAX_SOCKET_BYTES - room + over * room))
		assert_eq(net.run(small).code, "" if over == 0 else BackendResult.TOO_LARGE)
	assert_true(_is_served(), "on the same connection")
	_close()


func test_a_frame_at_the_limit_is_read_and_one_past_it_ends_the_connection() -> void:
	_open()
	net.sign_in(backend)
	var body := PackedByteArray()
	body.resize(LoopbackWire.REQUEST_BYTES)
	body.fill(0x78)
	var fits := net.stranger()
	net.send(fits, Loopback.frame(1, body))
	assert_true(net.hear(fits).contains(BackendResult.TOO_LARGE))
	body.append(0x78)
	var over := net.stranger()
	net.send(over, Loopback.frame(1, body))
	assert_true(net.is_ended(over))
	assert_true(_is_served() and fits.get_status() == StreamPeerTCP.STATUS_CONNECTED, "and no other")
	_close()


func test_the_longest_answer_crosses_and_a_longer_one_says_so() -> void:
	_open()
	net.sign_in(backend)
	# The answer's own text: {"ok":true,"payload":{"server_time":1000000,"text":"..."}}.
	var length := [Backend.MAX_ANSWER_BYTES - 55]
	net.server.add_rpc("much", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		return OnlineHost.success({"text": "x".repeat(length[0])}))
	assert_eq((net.run(backend.call_rpc.bind("much")).payload.get("text", "") as String).length(), length[0])
	length[0] += 1
	assert_eq(net.run(backend.call_rpc.bind("much")).code, BackendResult.INTERNAL)
	assert_true(_is_served())
	_close()


func test_deep_requests_and_large_numbers_are_refused() -> void:
	_open()
	net.sign_in(backend)
	var deep: Variant = 1
	for i: int in Backend.MAX_DEPTH - 3:
		deep = [deep]
	assert_true(net.run(backend.call_rpc.bind("echo", {"deep": deep})).ok)
	assert_eq(net.run(backend.call_rpc.bind("echo", {"deep": [deep]})).code, BackendResult.INVALID)
	assert_eq(net.run(backend.call_rpc.bind("echo", {"n": 1 << 53})).code, BackendResult.INVALID)
	assert_eq(net.run(backend.call_rpc.bind("echo", {"text": "a\u000bb"})).code, BackendResult.INVALID)
	assert_true(_is_served())
	_close()


# --- Strangers --------------------------------------------------------------------

func test_text_is_told_from_bytes() -> void:
	for good: String in ["", "plain", "twelve bytes", "é", "日本語 and more of it", "\u07ff\u0800\uffff", "🚀 past eight bytes 🚀", "\t\n"]:
		assert_true(LoopbackWire.is_text(good.to_utf8_buffer()), good)
	for bad: Array in [[0], [0x61, 0], [0xFF], [0x80], [0xC3], [0xC0, 0x80], [0xC1, 0xBF], [0xE0, 0x9F, 0xBF], [0xED, 0xA0, 0x80],
			[0xF0, 0x8F, 0xBF, 0xBF], [0xF4, 0x90, 0x80, 0x80], [0xF5, 0x80, 0x80, 0x80], [0xE2, 0x82], [0xE2, 0x28, 0xA1], [0xC3, 0x28]]:
		for before: int in [0, 5, 8, 13]:
			var bytes := "x".repeat(before).to_ascii_buffer()
			bytes.append_array(PackedByteArray(bad))
			assert_false(LoopbackWire.is_text(bytes), str(bad))
			bytes.append_array("and eight more".to_ascii_buffer())
			assert_false(LoopbackWire.is_text(bytes), str(bad))


func test_what_a_stranger_sends_harms_nobody() -> void:
	_open()
	net.sign_in(backend)
	var ones := PackedByteArray()
	ones.resize(1000)
	ones.fill(0xFF)
	# What is no request is answered so, and what is no text frame ends the connection.
	for text: String in ["", "not json", "[]", "3", "{}", '{"id":"x"}', '{"id":1e999}', "[".repeat(1500), '{"a":"\\u0000"}']:
		var stream := net.stranger()
		net.send(stream, Loopback.frame(1, text.to_utf8_buffer()))
		assert_true(net.hear(stream).contains(BackendResult.INVALID), text.left(20))
		assert_true(_is_served(), text.left(20))
	# Every part of a request of every type but its own, and missing, with a session and without.
	for token: String in ["", backend.token]:
		for part: String in ["id", "call", "args", "token", "admin"]:
			for wrong: Variant in WRONG:
				var request := {"id": 1, "call": "open_socket", "args": {}, "token": token, "admin": "x"}
				request[part] = wrong
				var stream := net.stranger()
				net.send(stream, Loopback.frame(1, JSON.stringify(request).to_utf8_buffer()))
				assert_true(net.hear(stream).contains('"ok":'), "%s as %s is answered" % [part, str(wrong)])
				stream.disconnect_from_host()
	assert_true(_is_served())
	var nul := net.stranger()
	net.send(nul, Loopback.frame(1, PackedByteArray([0x7B, 0, 0x7D])))
	assert_true(net.hear(nul).contains(BackendResult.INVALID), "a NUL")
	var ending: Dictionary[String, PackedByteArray] = {
		"no UTF-8": Loopback.frame(1, ones), "bytes": Loopback.frame(2, '{"id":1}'.to_ascii_buffer()),
		"bytes of ones": Loopback.frame(2, ones), "no mask": PackedByteArray([0x81, 1, 0x61]), "noise": ones,
	}
	for what: String in ending:
		var stream := net.stranger()
		net.send(stream, ending[what])
		assert_true(net.is_ended(stream), "%s ends it" % what)
		assert_true(_is_served(), what)
	_close()


func test_no_opening_fills_the_log() -> void:
	_open()
	net.sign_in(backend)
	for opening: String in ["hello\r\n\r\n", "GET / HTTP/1.1\r\n\r\n", "POST / HTTP/1.1\r\na: b\r\nc: d\r\ne: f\r\n\r\n", "x".repeat(9000), "\u00ff\u00ff\r\n\r\n",
			"GET / HTTP/1.1\r\na\r\nb\r\nc\r\n\r\n"]:
		var stream := net.stranger(false)
		net.send(stream, opening.to_utf8_buffer())
		for i: int in 20:
			net.pump()
		net.later += LoopbackServer.SHAKE_MSEC + 1
		assert_true(net.is_ended(stream), opening.left(20))
	var silent := net.stranger(false)
	net.pump()
	net.later += LoopbackServer.SHAKE_MSEC + 1
	assert_true(net.is_ended(silent), "nor is one that never opens kept")
	assert_true(_is_served())
	_close()


func test_half_a_frame_and_a_drop() -> void:
	_open()
	net.sign_in(backend)
	var stream := net.stranger()
	var whole := Loopback.frame(1, JSON.stringify({"id": 1, "call": "ping", "args": {}}).to_ascii_buffer())
	net.send(stream, whole.slice(0, whole.size() / 2))
	for i: int in 20:
		net.pump()
	assert_true(_is_served(), "others are served meanwhile")
	stream.disconnect_from_host()
	assert_true(net.settle(func() -> bool: return net.server._links.size() == 1), "and it is let go")
	assert_true(_is_served())
	_close()


## One that sends and never reads is not served past what the system's buffers hold, holds nobody up,
## and is let go.
func test_one_that_never_reads() -> void:
	_open()
	net.sign_in(backend)
	var stream := net.stranger()
	var ask := Loopback.frame(1, JSON.stringify({"id": 1, "token": backend.token, "call": "rpc",
		"args": {"id": "echo", "payload": _filler(200_000)}}).to_ascii_buffer())
	var link: LoopbackServer.Link = net.server._links[1]
	for i: int in 40:
		stream.put_partial_data(ask)
		for k: int in 20:
			net.pump()
			OS.delay_usec(200)
		if link.socket.get_current_outbound_buffered_amount() > 0:
			break
	assert_true(link.socket.get_current_outbound_buffered_amount() > 0, "it is behind")
	var held := link.socket.get_current_outbound_buffered_amount()
	assert_true(_is_served(), "others are served")
	assert_true(link.socket.get_current_outbound_buffered_amount() <= held, "and it is not")
	net.later += LoopbackServer.UNREAD_MSEC + 1
	assert_true(net.settle(func() -> bool: return net.server._links.size() == 1), "let go")
	assert_true(_is_served())
	_close()


func test_pings_nobody_reads_the_answers_to() -> void:
	_open()
	net.sign_in(backend)
	var stream := net.stranger()
	var pings := PackedByteArray()
	var body := PackedByteArray()
	body.resize(125)
	for i: int in 2000:
		pings.append_array(Loopback.frame(9, body))
	var most := 0
	for i: int in 200:
		stream.poll()
		if stream.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			break
		stream.put_partial_data(pings)
		net.pump()
		for link: LoopbackServer.Link in net.server._links:
			most = maxi(most, link.socket.get_current_outbound_buffered_amount())
	assert_true(most <= LoopbackServer.UNREAD_BYTES + 2 * pings.size(), "%d bytes held" % most)
	assert_true(_is_served())
	_close()


func test_as_many_connections_as_there_may_be() -> void:
	_open()
	net.sign_in(backend)
	var streams: Array[StreamPeerTCP] = []
	for i: int in LoopbackServer.MAX_LINKS - 1:
		streams.append(net.stranger())
	assert_eq(net.server._links.size(), LoopbackServer.MAX_LINKS)
	var over := net.stranger(false)
	assert_true(net.is_ended(over), "one more is turned away")
	for stream: StreamPeerTCP in streams:
		net.send(stream, Loopback.frame(1, JSON.stringify({"id": 7, "token": backend.token, "call": "rpc",
			"args": {"id": "ping", "payload": {}}}).to_ascii_buffer()))
	assert_true(net.settle(func() -> bool: return streams.all(func(stream: StreamPeerTCP) -> bool:
		return stream.poll() == OK and stream.get_available_bytes() > 0)), "every one is answered")
	assert_true(_is_served())
	for stream: StreamPeerTCP in streams:
		stream.disconnect_from_host()
	assert_true(net.settle(func() -> bool: return net.server._links.size() == 1))
	_close()


func test_admin_calls_need_their_secret() -> void:
	_open()
	var asked: Array[String] = []
	net.server.admin = func(call: String, _args: Dictionary) -> Dictionary:
		asked.append(call)
		return OnlineHost.success({"done": call})
	for given: Array in [["", ""], ["", "right"], ["right", "wrong"], ["right", ""], ["right", "right"]]:
		net.server.secret = given[0]
		var stream := net.stranger()
		net.send(stream, Loopback.frame(1, JSON.stringify({"id": 3, "admin": given[1], "call": "stop", "args": {}}).to_ascii_buffer()))
		var taken: bool = given[0] != "" and given[0] == given[1]
		assert_eq(net.hear(stream).contains('"done"'), taken, str(given))
	assert_eq(asked, ["stop"] as Array[String])
	_close()


## A quarter of a megabyte of numbers the engine's parser would log six lines each for is refused before
## it, and costs another client little more than any request of its size.
func test_numbers_out_of_all_proportion_are_refused_unread() -> void:
	_open()
	net.sign_in(backend)
	for number: String in ["1e999", "1e-999", "-1E+999", "9".repeat(5000), "0." + "0".repeat(400) + "1"]:
		var many := '{"id":1,"a":[%s1]}' % (number + ",").repeat(258_000 / (number.length() + 1))
		var stream := net.stranger()
		net.send(stream, Loopback.frame(1, many.to_ascii_buffer()))
		var started := Time.get_ticks_msec()
		assert_true(_is_served())
		var waited := Time.get_ticks_msec() - started
		assert_true(waited < BUSY_MSEC, "%s: another waited %d ms" % [number.left(8), waited])
		assert_true(net.hear(stream).contains(BackendResult.INVALID), number.left(8))
	assert_eq(errors.warnings, 0, "nothing is logged")
	_close()


# --- One at work --------------------------------------------------------------------

func test_a_long_request_holds_up_no_connection() -> void:
	_open()
	var other := net.client()
	net.sign_in(backend)
	net.sign_in(other, "device-number-two")
	var go := Semaphore.new()
	_add_slow(go)
	var slow: Array[BackendResult] = []
	var quick: Array[BackendResult] = []
	Loopback.begin(backend.call_rpc.bind("slow"), slow)
	assert_true(net.settle(func() -> bool: return net.server._running != null))
	var late := net.stranger()
	assert_true(late.get_status() == StreamPeerTCP.STATUS_CONNECTED, "another connection opens")
	Loopback.begin(other.call_rpc.bind("ping"), quick)
	Loopback.begin(backend.call_rpc.bind("ping"), slow)
	for i: int in 50:
		net.pump()
	assert_true(net.server._running != null and slow.is_empty() and quick.is_empty(), "the host does one thing at a time")
	go.post()
	assert_true(net.settle(func() -> bool: return slow.size() == 2 and quick.size() == 1))
	assert_eq(slow[0].payload.get("n"), 1, "its answers in order")
	_close()


func test_a_dropped_connections_request_is_answered_once() -> void:
	var path := _file("dropped")
	_open(path)
	net.sign_in(backend)
	net.run(backend.open_socket)
	var closed: Array[String] = []
	backend.socket_closed.connect(func(reason: String) -> void: closed.append(reason))
	var go := Semaphore.new()
	var runs := _add_slow(go)
	var box: Array[BackendResult] = []
	var slow := backend.call_rpc.bind("slow", {"request_id": "once"})
	Loopback.begin(slow, box)
	backend.faults.latency_min = 60_000
	backend.faults.latency_max = 60_000
	Loopback.begin(backend.call_rpc.bind("ping"), box)
	backend.faults.latency_min = 0
	backend.faults.latency_max = 0
	assert_true(net.settle(func() -> bool: return net.server._running != null))
	net.server._links[0].socket.close(-1)
	assert_true(net.settle(func() -> bool: return box.size() == 2))
	assert_eq(box.map(func(result: BackendResult) -> String: return result.code), [BackendResult.TIMEOUT, BackendResult.OFFLINE],
		"one sent, one not")
	assert_eq(closed.size(), 1)
	go.post()
	go.post()
	assert_eq(net.run(slow).payload.get("n"), 1, "the next call makes a connection, and has the first answer")
	assert_eq(runs[0], 1)
	_close()
	DirAccess.remove_absolute(path)


## The server gone and back, on its file: nobody answered is ahead of it.
func test_a_server_killed_and_started_again() -> void:
	var path := _file("killed")
	_open(path)
	var user := net.sign_in(backend)
	assert_true(net.run(backend.write_objects.bind([{"collection": "c", "key": "k", "value": {"n": 1}}])).ok)
	# Killed with a request done and its answer not sent.
	var box: Array[BackendResult] = []
	var write := backend.write_objects.bind([{"collection": "c", "key": "k", "value": {"n": 2}}])
	Loopback.begin(write, box)
	assert_true(net.settle(func() -> bool: return net.server._running != null))
	WorkerThreadPool.wait_for_task_completion(net.server._task)
	net.server._listener.stop()
	net.server._links.clear()
	net.server = null
	assert_true(net.settle(func() -> bool: return not box.is_empty()))
	assert_eq(box[0].code, BackendResult.TIMEOUT)
	assert_eq(net.run(backend.call_rpc.bind("ping")).code, BackendResult.OFFLINE, "nobody there")
	net.start()
	assert_eq(net.run(backend.call_rpc.bind("ping")).code, BackendResult.UNAUTHENTICATED, "its tokens went with it")
	assert_eq(net.sign_in(backend), user)
	assert_eq(net.run(backend.list_objects.bind("c", user)).payload["objects"][0]["value"], {"n": 2})
	_close()
	DirAccess.remove_absolute(path)


func test_what_cannot_be_written_is_not_answered() -> void:
	var path := _file("full")
	_open(path)
	net.sign_in(backend)
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	var write := backend.write_objects.bind([{"collection": "c", "key": "k", "value": {"n": 1}}])
	assert_eq(net.run(write).code, BackendResult.TIMEOUT)
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(net.run(write).ok)
	_close()
	DirAccess.remove_absolute(path)


## A line the file has not is heard by nobody, its sender's next try and the lines after it bring it, in order.
func test_a_line_that_cannot_be_written_is_heard_once_it_is() -> void:
	var path := _file("full line")
	_open(path)
	net.server._host._before.clear()
	net.server._host._after.clear()
	var other := net.client()
	for each: LoopbackBackend in [backend, other]:
		net.sign_in(each, "device-number-%d" % net.clients.find(each) + "-of-two")
		net.run(each.open_socket)
		net.run(each.join_channel.bind("r"))
	var heard: Array = []
	backend.message_received.connect(func(line: Dictionary) -> void: heard.append(line["content"]["n"]))
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	assert_eq(net.run(other.send_message.bind("2...r", {"n": 1})).code, BackendResult.TIMEOUT)
	for i: int in 50:
		net.pump()
		OS.delay_msec(1)
	assert_eq(heard, [])
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(net.run(backend.send_message.bind("2...r", {"n": 2})).ok)
	assert_true(net.settle(func() -> bool: return heard.size() == 2))
	assert_eq(heard, [1, 2])
	_close()
	DirAccess.remove_absolute(path)


## Nor is anybody else told, until a write has it; then they are, once.
func test_what_cannot_be_written_is_pushed_to_nobody() -> void:
	var path := _file("full push")
	_open(path)
	var other := net.client()
	var user := net.sign_in(backend)
	net.sign_in(other, "device-number-two")
	net.server.add_rpc("tell", func(_caller: String, _body: Dictionary, at: int) -> Dictionary:
		net.server._host.notify(user, {"subject": "kicked", "code": 12, "content": {"alliance_id": "a", "name": "b"}, "sender_id": ""}, at)
		return OnlineHost.success())
	net.run(backend.open_socket)
	var heard: Array[Dictionary] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: heard.append(notice))
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	assert_eq(net.run(other.call_rpc.bind("tell")).code, BackendResult.TIMEOUT)
	for i: int in 50:
		net.pump()
		OS.delay_msec(1)
	assert_eq(heard, [] as Array[Dictionary])
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(net.run(other.call_rpc.bind("ping")).ok)
	assert_true(net.settle(func() -> bool: return not heard.is_empty()))
	assert_eq(heard, net.run(backend.list_notifications).payload["notifications"])
	assert_eq(heard.size(), 1)
	_close()
	DirAccess.remove_absolute(path)


## Members of an alliance hear over the socket that it changed, once its change is in the file and not before.
func test_a_nudge_waits_for_the_write() -> void:
	var path := _file("nudge")
	_open(path)
	var other := net.client()
	var users: Array[String] = []
	var catalog := Loopback.World.online_catalog()
	for each: LoopbackBackend in [backend, other]:
		users.append(net.sign_in(each, "device-number-%d-of-two" % users.size()))
		var state := Loopback.World.base(catalog, net.at - 100_000)
		for i: int in 2:
			var save := state.to_dict()
			save.erase("raids")
			var synced := net.run(each.call_rpc.bind("base_sync", {"request_id": "sync-%d" % i, "battle_rules": BattleSim.rules_stamp(catalog),
				"device": "d", "account": state.online_account, "seq": state.online_seq, "rev": -1, "starting": true, "take_over": false, "base": save}))
			for event: Dictionary in synced.payload.get("events", []):
				state.apply(event, net.at)
		assert_true(net.run(each.open_socket).ok)
	var made := net.run(backend.call_rpc.bind("alliance_found", {"request_id": "f", "name": "Foxes", "description": "", "open": true,
		"emblem": {"shape": 0, "colour": 0}, "seq": 0}))
	var id: String = made.payload["alliance"]["alliance_id"]
	var heard: Array[Dictionary] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: heard.append(notice))
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	var join := other.call_rpc.bind("alliance_join", {"request_id": "j", "alliance_id": id})
	assert_eq(net.run(join).code, BackendResult.TIMEOUT)
	for i: int in 50:
		net.pump()
		OS.delay_msec(1)
	assert_eq(heard, [] as Array[Dictionary])
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(net.run(join).ok, "asked again")
	assert_true(net.settle(func() -> bool: return not heard.is_empty()))
	assert_eq([heard.size(), heard[0]["code"], heard[0]["content"]], [1, OnlineApi.NOTICE_ALLIANCE, {"alliance_id": id}])
	assert_eq(net.run(backend.list_notifications).payload["notifications"], [], "and it is not kept")
	_close()
	DirAccess.remove_absolute(path)


## What waits is bounded, and the oldest goes: a notice that is kept is in its player's list all the same.
func test_only_so_much_waits_for_a_write() -> void:
	var path := _file("many wait")
	_open(path)
	var other := net.client()
	var user := net.sign_in(backend)
	net.sign_in(other, "device-number-two")
	net.run(backend.open_socket)
	var heard: Array[int] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: heard.append(int(notice["content"]["n"])))
	var most := OnlineApi.PUSHES_WAITING
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	for i: int in most + 30:
		net.server._host.notify(user, {"subject": "s", "code": 1, "content": {"n": i}, "sender_id": ""}, net.at)
	net.server._host.changed = true
	assert_eq(net.run(other.call_rpc.bind("ping")).code, BackendResult.TIMEOUT)
	assert_eq(net.server._host._pushes.size(), most)
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(net.run(other.call_rpc.bind("ping")).ok)
	assert_true(net.settle(func() -> bool: return heard.size() == most))
	assert_eq([heard[0], heard[-1]], [30, most + 29])
	assert_eq(net.run(backend.list_notifications).payload["notifications"].size(), most + 30)
	_close()
	DirAccess.remove_absolute(path)


func test_a_file_that_is_not_a_servers_is_left_alone() -> void:
	var path := _file("foreign")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("somebody's notes")
	file.close()
	assert_true(LoopbackServer.new().open(path, func() -> int: return 1, Loopback.World.online_catalog(), false) != "")
	assert_eq(FileAccess.get_file_as_string(path), "somebody's notes")
	DirAccess.remove_absolute(path)


## Every part of an answer and of a push of every type but its own: the connection is ended, the call is a
## `timeout`, and the next one finds its way.
func test_a_server_that_is_none_is_not_believed() -> void:
	_open()
	net.server.stop()
	net.server = null
	var server := TCPServer.new()
	assert_eq(server.listen(0, LoopbackWire.HOST), OK)
	backend.free()
	net.clients.clear()
	backend = LoopbackBackend.new()
	backend.setup("%s%d" % [LoopbackWire.URL_START, server.get_local_port()], FaultPlan.new())
	var answers: Array[String] = []
	var good := {"id": 0, "ok": true, "payload": {"server_time": 9}, "server_time": 9}
	var refusal := {"id": 0, "ok": false, "code": "invalid", "message": "m", "server_time": 9}
	for whole: Dictionary in [good, refusal, {"notice": _notice("s")}, {"message": _line()}]:
		for part: String in whole:
			for wrong: Variant in WRONG:
				# Its own type, whatever it says, or, for a refusal's id, none.
				if typeof(wrong) == typeof(whole[part]) and part != "id" or whole == refusal and part == "id" and wrong == null:
					continue
				var bent := whole.duplicate(true)
				bent[part] = wrong
				answers.append(JSON.stringify(bent))
	for part: String in _notice("s"):
		var notice := _notice("s")
		notice[part] = {}
		if part != "content":
			answers.append(JSON.stringify({"notice": notice}))
	for part: String in _line():
		var line := _line()
		line[part] = [] if part == "content" else {}
		answers.append(JSON.stringify({"message": line}))
		line.erase(part)
		answers.append(JSON.stringify({"message": line}))
	# A frame longer than the client takes, well formed and not.
	var envelope := '{"id":0,"ok":true,"server_time":9,"payload":{"server_time":9,"text":"%s"}}'
	answers.append(envelope % "x".repeat(LoopbackWire.ANSWER_BYTES))
	answers.append("x".repeat(2 * LoopbackWire.ANSWER_BYTES))
	answers.append_array(["", "not json", "[]", "{}", '{"id":1e999}', "{"])
	var pushed := [0]
	backend.notification_received.connect(func(_given: Dictionary) -> void: pushed[0] += 1)
	backend.message_received.connect(func(_given: Dictionary) -> void: pushed[0] += 1)
	for text: String in answers:
		var box: Array[BackendResult] = []
		Loopback.begin(backend.call_rpc.bind("ping"), box)
		var socket: WebSocketPeer = null
		var told := false
		for i: int in Loopback.TRIES:
			backend.pump(Time.get_ticks_msec(), Loopback.NEXT_FRAME)
			if server.is_connection_available():
				socket = WebSocketPeer.new()
				socket.outbound_buffer_size = 4 * LoopbackWire.ANSWER_BYTES
				socket.accept_stream(server.take_connection())
			if socket != null:
				socket.poll()
				if socket.get_available_packet_count() > 0 and not told:
					var asked: int = Backend.read_json(socket.get_packet().get_string_from_utf8())["id"]
					socket.send_text(text.replace('"id":0', '"id":%d' % asked))
					told = true
			if not box.is_empty():
				break
			OS.delay_usec(200)
		assert_eq(box[0].code if not box.is_empty() else "nothing", BackendResult.TIMEOUT, text.left(90))
	assert_eq(pushed[0], 0)
	server.stop()
	backend.free()
	_close()


func test_only_a_loopback_address_is_one() -> void:
	for port: String in ["1", "80", "65535"]:
		assert_true(LoopbackWire.is_url(LoopbackWire.URL_START + port), port)
	for rest: String in ["", "0", "65536", "99999", "123456", "abc", "-5", "+5", "080", " 80", "80 ", "80\n", "80/", "80/path", "80?a", "80#a",
			"x@192.168.1.250:80", "1@localhost:80", "80@example.com", "8.0", "0x50", "٨٠"]:
		assert_false(LoopbackWire.is_url(LoopbackWire.URL_START + rest), rest)
	for url: String in ["", "ws://localhost:80", "ws://127.0.0.2:80", "wss://127.0.0.1:80", "WS://127.0.0.1:80", " ws://127.0.0.1:80", "http://127.0.0.1:80"]:
		assert_false(LoopbackWire.is_url(url), url)


# --- The client ----------------------------------------------------------------------

func test_faults_break_the_connection() -> void:
	_open()
	net.sign_in(backend)
	net.run(backend.open_socket)
	var closed: Array[String] = []
	backend.socket_closed.connect(func(reason: String) -> void: closed.append(reason))
	var runs := [0]
	net.server.add_rpc("count", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		runs[0] += 1
		return OnlineHost.success({"n": runs[0]}))
	var count := backend.call_rpc.bind("count", {"request_id": "once"})
	backend.faults.next = [FaultPlan.Outcome.FAIL, FaultPlan.Outcome.LOSE]
	assert_eq([net.run(count).code, runs[0], closed.size()], [BackendResult.OFFLINE, 0, 1])
	assert_eq([net.run(count).code, runs[0]], [BackendResult.TIMEOUT, 1], "it took effect")
	assert_eq([net.run(count).payload.get("n"), runs[0]], [1, 1])
	backend.faults.down = true
	assert_eq(net.run(count).code, BackendResult.OFFLINE)
	_close()


## Whoever asks again at once has to know first that there is no socket: its end is told before the call's.
func test_the_end_is_told_before_the_calls_it_takes() -> void:
	_open()
	net.sign_in(backend)
	for outcome: FaultPlan.Outcome in [FaultPlan.Outcome.FAIL, FaultPlan.Outcome.LOSE]:
		assert_true(net.run(backend.open_socket).ok)
		var told: Array[String] = []
		var tell := func(_reason: String) -> void: told.append("closed")
		backend.socket_closed.connect(tell)
		backend.faults.next = [outcome]
		assert_false(net.run(func() -> BackendResult:
			var result := await backend.call_rpc("ping")
			told.append(result.code)
			return result).ok)
		backend.socket_closed.disconnect(tell)
		assert_eq(told, ["closed", BackendResult.OFFLINE if outcome == FaultPlan.Outcome.FAIL else BackendResult.TIMEOUT] as Array[String])
	_close()


func test_a_server_that_never_answers_is_given_up() -> void:
	_open()
	net.sign_in(backend)
	var box: Array[BackendResult] = []
	Loopback.begin(backend.call_rpc.bind("ping"), box)
	var server := net.server
	net.server = null
	net.settle(func() -> bool: return backend._calls[0].sent_at >= 0)
	backend.pump(Time.get_ticks_msec() + LoopbackBackend.ANSWER_MSEC + 1, Loopback.NEXT_FRAME)
	assert_eq(box[0].code, BackendResult.TIMEOUT)
	net.server = server
	assert_true(_is_served())
	_close()


func test_closing_answers_what_waits() -> void:
	for how: String in ["close", "free"]:
		_open()
		net.sign_in(backend)
		var box: Array[BackendResult] = []
		Loopback.begin(backend.call_rpc.bind("ping"), box)
		backend.pump(Time.get_ticks_msec(), 0)
		backend.faults.latency_min = 60_000
		backend.faults.latency_max = 60_000
		Loopback.begin(backend.call_rpc.bind("ping"), box)
		if how == "close":
			backend.close()
			Loopback.begin(backend.call_rpc.bind("ping"), box)
			assert_eq(box.size(), 3, "a closed backend answers at once")
		net.clients.clear()
		backend.free()
		assert_eq([box[0].code, box[1].code], [BackendResult.TIMEOUT, BackendResult.OFFLINE], how)
		_close()


func test_an_idle_client_keeps_its_connection_and_one_without_stops() -> void:
	_open()
	backend.set_process(true)
	net.pump()
	assert_false(backend.is_processing(), "nothing to wait for")
	net.sign_in(backend)
	net.pump()
	assert_true(backend.is_processing(), "pushes may come")
	_close()


## Raids of a time away, fought between requests among simulated players: the client is told of the end by a
## push, and what it says is in the file.
func test_raids_while_a_player_is_away() -> void:
	var path := _file("raids")
	_open(path, true)
	var user := net.sign_in(backend)
	var catalog: Catalog = Loopback.World.online_catalog()
	var state: BaseState = Loopback.World.base(catalog, net.at - 100_000)
	var asked := [0]
	var sync := func() -> Dictionary:
		asked[0] += 1
		if backend.token == "" or asked[0] == 3:
			net.sign_in(backend)
		var answer := net.run(backend.call_rpc.bind("base_sync", {"request_id": "s%d" % asked[0],
			"battle_rules": BattleSim.rules_stamp(catalog), "device": "a device", "account": state.online_account,
			"seq": state.online_seq, "rev": -1, "starting": true, "take_over": false, "base": state.to_dict()})).payload
		assert_true(OnlineShapes.is_answer("base_sync", answer))
		for event: Dictionary in answer.get("events", []):
			if event["op"] == "link" or event["seq"] > state.online_seq:
				state.apply(event, net.at)
		return answer
	sync.call()
	assert_eq(sync.call()["status"], OnlineApi.OK)
	# Past the new player's shield, and three raids on.
	net.at += 6000
	assert_true(sync.call()["more"])
	assert_true(net.run(backend.open_socket).ok)
	var told: Array[Dictionary] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: told.append(notice))
	assert_true(net.settle(func() -> bool: return not told.is_empty()), "a push as one ends")
	var kept := HostWork.read_file(path).storage
	assert_false(kept.find("battle_log", told[0]["content"]["attack_id"], user).is_empty(), "which the file has")
	var status := ""
	for i: int in 12:
		status = sync.call()["status"]
		if status == OnlineApi.OK:
			break
	assert_eq([status, state.online_seq], [OnlineApi.OK, 3])
	_close()
	DirAccess.remove_absolute(path)


## Connections that ask without rest do not keep a raid that is due from being fought.
func test_a_raid_gets_its_turn() -> void:
	_open("", true)
	var asked: Array[String] = []
	net.server.add_rpc("busy", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		asked.append("")
		OS.delay_msec(5)
		return OnlineHost.success())
	var clients: Array[LoopbackBackend] = [backend, net.client(), net.client()]
	for i: int in clients.size():
		net.sign_in(clients[i], "device-number-%d" % (i + 10))
	var box: Array[BackendResult] = []
	for k: int in 20:
		for client: LoopbackBackend in clients:
			Loopback.begin(client.call_rpc.bind("busy"), box)
	net.settle(func() -> bool: return asked.size() > 3)
	net.server._rpcs._raided.append("somebody else")
	var before := asked.size()
	assert_true(net.settle(func() -> bool: return not net.server._rpcs.has_raids()))
	assert_true(asked.size() - before <= 10, "after %d requests" % (asked.size() - before))
	_close()


## A connection that lost a line to the bound is ended, so that whoever it was comes in again and lists the room.
func test_a_connection_with_too_much_waiting_is_ended() -> void:
	var path := _file("too much")
	_open(path)
	var host := net.server._host
	host._before.clear()
	host._after.clear()
	var other := net.client()
	net.sign_in(backend)
	net.sign_in(other, "device-number-two")
	net.run(backend.open_socket)
	net.run(backend.join_channel.bind("r"))
	var closed := [0]
	backend.socket_closed.connect(func(_reason: String) -> void: closed[0] += 1)
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	for i: int in OnlineApi.PUSHES_WAITING + 1:
		host.channels.write("2...r", "", "", {"n": i}, net.at)
	host.changed = true
	assert_eq(net.run(other.call_rpc.bind("ping")).code, BackendResult.TIMEOUT)
	assert_true(net.settle(func() -> bool: return closed[0] == 1 and host.channels._pushes.is_empty()), "and nothing waits for it")
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(_is_served())
	_close()
	DirAccess.remove_absolute(path)


## What waits for a write is for the user and the connection it was made for: none of it reaches whoever opens the
## socket next, on that connection or on another, nor one who has been taken out of the room meanwhile.
func test_what_waits_reaches_nobody_else() -> void:
	for how: String in ["the same connection", "another connection", "out of the room"]:
		var path := _file("waits " + how)
		_open(path)
		var host := net.server._host
		host._before.clear()
		host._after.clear()
		var other := net.client()
		var ann := net.sign_in(backend)
		net.sign_in(other, "device-number-two")
		net.server.add_rpc("tell", func(_caller: String, _body: Dictionary, at: int) -> Dictionary:
			host.notify(ann, {"subject": "s", "code": 1, "content": {}, "sender_id": ""}, at)
			return OnlineHost.success())
		net.run(backend.open_socket)
		net.run(backend.join_channel.bind("r"))
		var heard: Array[String] = []
		backend.message_received.connect(func(_line: Dictionary) -> void: heard.append("line"))
		backend.notification_received.connect(func(_notice: Dictionary) -> void: heard.append("notice"))
		DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
		net.run(other.call_rpc.bind("tell"))
		host.channels.write("2...r", "", "", {"n": 1}, net.at)
		assert_eq([host._pushes.size(), host.channels._pushes.size()], [1, 1], how + ": they wait")
		if how == "another connection":
			backend._link.close(-1)
			net.settle(func() -> bool: return backend._link == null)
		elif how == "out of the room":
			host.channels.leave(host._sockets.keys()[0], "2...r")
		if how != "out of the room":
			backend.token = other.token
		DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
		assert_true(net.run(backend.open_socket).ok)
		assert_true(net.run(backend.call_rpc.bind("ping")).ok)
		for i: int in 50:
			net.pump()
			OS.delay_msec(1)
		assert_eq(heard, ["notice"] as Array[String] if how == "out of the room" else [] as Array[String], how)
		_close()
		DirAccess.remove_absolute(path)
