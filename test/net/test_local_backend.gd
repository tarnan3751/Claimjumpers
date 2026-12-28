extends TestCase
## The in-process fake behind the interface: what crosses it, its limits, its faults and its end.

const Net := preload("res://test/support/net.gd")

var net: Net
var backend: LocalBackend


func before_each() -> void:
	net = Net.new()


func _make(path: String = "", faults: FaultPlan = FaultPlan.new()) -> void:
	backend = net.backend(path, faults)
	backend.add_rpc("echo", func(_user: String, body: Dictionary, _at: int) -> Dictionary: return OnlineHost.success(body))


## An object whose request, with its envelope, is well over `bytes`.
func _filler(bytes: int) -> Dictionary:
	return {"text": "x".repeat(bytes)}


func test_nothing_works_without_a_session() -> void:
	_make()
	assert_eq(Net.run(backend, backend.call_rpc.bind("ping")).code, BackendResult.UNAUTHENTICATED)
	Net.sign_in(backend)
	var result := Net.run(backend, backend.call_rpc.bind("ping"))
	assert_true(result.ok)
	assert_eq(result.server_time, net.at)
	net.at += OnlineHost.TOKEN_SECONDS
	assert_eq(Net.run(backend, backend.call_rpc.bind("ping")).code, BackendResult.UNAUTHENTICATED, "the token expired")
	backend.free()


func test_whole_numbers_cross_as_ints() -> void:
	_make()
	Net.sign_in(backend)
	var body := {"seed": 4294967295, "cell": [3, 4], "deep": {"n": -7}, "name": "12", "none": null}
	var back := Net.run(backend, backend.call_rpc.bind("echo", body)).payload
	assert_eq(back.erase("server_time"), true)
	assert_eq(JSON.stringify(back), JSON.stringify(body))
	assert_eq(back["seed"], 4294967295)
	assert_eq(back["cell"][1], 4)
	assert_eq(back["name"], "12")
	backend.free()


func test_what_is_sent_is_a_copy() -> void:
	_make()
	Net.sign_in(backend)
	var value := {"n": 1}
	var box: Array[BackendResult] = []
	Net.start(backend.write_objects.bind([{"collection": "c", "key": "k", "value": value}]), box)
	value["n"] = 2
	Net.settle(backend, func() -> bool: return not box.is_empty())
	var ids := [{"collection": "c", "key": "k", "user_id": str(box[0].payload["objects"][0]["user_id"])}]
	assert_eq(Net.run(backend, backend.read_objects.bind(ids)).payload["objects"][0]["value"], {"n": 1})
	backend.free()


func test_no_answer_comes_in_the_frame_of_its_call() -> void:
	var frame := Engine.get_process_frames()
	for how: String in ["done", "failed", "too large"]:
		_make()
		if how == "failed":
			backend.faults.next = [FaultPlan.Outcome.FAIL]
		var call := backend.authenticate.bind("device-number-one", true, "" if how != "too large" else "x".repeat(Backend.MAX_HTTP_BYTES))
		var box: Array[BackendResult] = []
		Net.start(call, box)
		# Whatever the time, and with the server's work over.
		backend.pump(Time.get_ticks_msec() + Net.LATER, frame)
		Net.settle(backend, func() -> bool: return backend._running == null, Net.LATER, frame)
		if box.size() > 0:
			assert_true(false, "%s: answered in its own frame" % how)
			backend.free()
			continue
		assert_true(backend._jobs[0].finished or backend._jobs[0].refused != null, "%s: known already" % how)
		backend.pump(Time.get_ticks_msec() + Net.LATER, frame + 1)
		assert_eq(box.size(), 1, "%s: in the next" % how)
		backend.free()


func test_the_size_limits() -> void:
	_make()
	Net.sign_in(backend)
	assert_true(Net.run(backend, backend.call_rpc.bind("echo", _filler(Backend.MAX_HTTP_BYTES - 1000))).ok)
	assert_eq(Net.run(backend, backend.call_rpc.bind("echo", _filler(Backend.MAX_HTTP_BYTES))).code, BackendResult.TOO_LARGE)
	# No call of the socket's carries a body yet, so the limit is asked for at the call beneath them.
	var fits := backend._send.bind(Backend.Kind.SOCKET, "open_socket", _filler(Backend.MAX_SOCKET_BYTES - 1000))
	assert_true(Net.run(backend, fits).ok)
	var over := backend._send.bind(Backend.Kind.SOCKET, "open_socket", _filler(Backend.MAX_SOCKET_BYTES))
	assert_eq(Net.run(backend, over).code, BackendResult.TOO_LARGE)
	# Bytes, not characters.
	var wide := {"text": "é".repeat(Backend.MAX_SOCKET_BYTES * 2 / 3)}
	assert_eq(Net.run(backend, backend._send.bind(Backend.Kind.SOCKET, "open_socket", wide)).code, BackendResult.TOO_LARGE)
	backend.free()


func test_deep_requests_are_refused_on_the_worker() -> void:
	_make()
	Net.sign_in(backend)
	for depth: int in [Backend.MAX_DEPTH, 350, 600, 1000, 1500]:
		for text: String in ["[".repeat(depth) + "]".repeat(depth), "{\"a\":".repeat(depth) + "1" + "}".repeat(depth)]:
			var raw := JSON.new()
			raw.parse(text)
			assert_eq(_raw(text), BackendResult.INVALID, "depth %d" % depth)
			if raw.data != null:
				assert_eq(Net.run(backend, backend.call_rpc.bind("echo", {"deep": raw.data})).code, BackendResult.INVALID,
					"depth %d through the interface" % depth)
	assert_true(Net.run(backend, backend.call_rpc.bind("ping")).ok, "and the server is still there")
	backend.free()


## The code of an RPC whose payload is {"deep": `text`}, sent as text, whatever the text is.
func _raw(text: String) -> String:
	var job := LocalBackend.Job.new()
	job.host = backend._host
	job.at = net.at
	job.text = '{"token":"%s","call":"rpc","args":{"id":"echo","payload":{"deep":%s}}}' % [backend.token, text]
	WorkerThreadPool.wait_for_task_completion(WorkerThreadPool.add_task(job.run))
	return BackendResult.parse(job.answer).code


func test_the_deepest_request_is_answered_and_kept() -> void:
	var path := OS.get_cache_dir().path_join("space-game-test-deep-%d.json" % OS.get_process_id())
	_make(path)
	var user := Net.sign_in(backend)
	# Under the request, its args and its payload.
	var deep: Variant = 1
	for i: int in Backend.MAX_DEPTH - 3:
		deep = [deep]
	var body := {"request_id": "r", "deep": deep}
	var first := Net.run(backend, backend.call_rpc.bind("echo", body))
	assert_true(first.ok, "%s %s" % [first.code, first.message])
	assert_eq(JSON.stringify(first.payload["deep"]), JSON.stringify(deep))
	assert_eq(Net.run(backend, backend.call_rpc.bind("echo", {"deep": [deep]})).code, BackendResult.INVALID, "one deeper")
	backend.free()
	_make(path)
	assert_eq(Net.sign_in(backend), user, "its file, which wraps the answer kept, still reads")
	backend.free()
	DirAccess.remove_absolute(path)


func test_numbers_no_payload_may_hold_are_refused() -> void:
	_make()
	Net.sign_in(backend)
	for text: String in ["1e999", "-1e999", "9007199254740993", "-9007199254740993", "9007199254740992", "1e300", "[{\"n\":1e17}]"]:
		assert_eq(_raw(text), BackendResult.INVALID, text)
	for text: String in ["9007199254740991", "-9007199254740991", "0.5", "-0", "4294967295"]:
		assert_eq(_raw(text), "", text)
	backend.free()


func test_latency_holds_an_answer_back() -> void:
	var faults := FaultPlan.new()
	faults.latency_min = 5000
	faults.latency_max = 6000
	_make("", faults)
	var box: Array[BackendResult] = []
	Net.start(backend.authenticate.bind("device-number-one"), box)
	var sent := Time.get_ticks_msec()
	for i: int in 20:
		backend.pump(sent + 4000, Net.NEXT_FRAME)
		OS.delay_msec(1)
	assert_true(box.is_empty(), "not before its time")
	Net.settle(backend, func() -> bool: return not box.is_empty())
	assert_true(box[0].ok)
	backend.free()


func test_a_failed_request_does_nothing_and_a_lost_answer_does() -> void:
	_make()
	Net.sign_in(backend)
	var runs := [0]
	backend.add_rpc("count", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		runs[0] += 1
		return OnlineHost.success({"n": runs[0]}))
	backend.faults.next = [FaultPlan.Outcome.FAIL, FaultPlan.Outcome.LOSE]
	var count := backend.call_rpc.bind("count", {"request_id": "once"})
	assert_eq(Net.run(backend, count).code, BackendResult.OFFLINE)
	assert_eq(runs[0], 0)
	assert_eq(Net.run(backend, count).code, BackendResult.TIMEOUT)
	assert_eq(runs[0], 1, "it took effect")
	var again := Net.run(backend, count)
	assert_true(again.ok)
	assert_eq(again.payload["n"], 1)
	assert_eq(runs[0], 1, "repeated by its request_id, it does not run twice")
	backend.free()


func test_a_seed_gives_the_same_faults() -> void:
	var text := "seed=7,latency=80-250,fail=300,lose=200"
	var a := FaultPlan.parse(text)
	var b := FaultPlan.parse(text)
	var tally: Dictionary[FaultPlan.Outcome, int] = {}
	for i: int in 1000:
		var wait := a.latency()
		var outcome := a.outcome()
		assert_eq(b.latency(), wait)
		assert_eq(b.outcome(), outcome)
		assert_true(wait >= 80 and wait <= 250, "latency %d" % wait)
		tally[outcome] = tally.get(outcome, 0) + 1
	assert_true(absi(tally[FaultPlan.Outcome.FAIL] - 300) < 60 and absi(tally[FaultPlan.Outcome.LOSE] - 200) < 60, str(tally))


func test_a_seed_gives_the_same_faults_however_calls_overlap() -> void:
	var seen: Array[PackedStringArray] = []
	for together: int in [1, 2, 12]:
		_make("", FaultPlan.parse("seed=7,latency=80-250,fail=300,lose=300"))
		var codes := PackedStringArray()
		var box: Array[BackendResult] = []
		for sent: int in range(0, 12, together):
			for i: int in together:
				Net.start(backend.authenticate.bind("device-number-one"), box)
			Net.settle(backend, func() -> bool: return box.size() == sent + together)
		for result: BackendResult in box:
			codes.append(result.code)
		seen.append(codes)
		backend.free()
	assert_eq(seen[1], seen[0], "in pairs")
	assert_eq(seen[2], seen[0], "all at once")
	assert_true(seen[0].has(BackendResult.OFFLINE) and seen[0].has(BackendResult.TIMEOUT) and seen[0].has(""), str(seen[0]))


func test_the_socket_does_not_open_on_a_server_gone_meanwhile() -> void:
	for finished: bool in [false, true]:
		_make()
		Net.sign_in(backend)
		var opened := [0]
		backend.socket_opened.connect(func() -> void: opened[0] += 1)
		var box: Array[BackendResult] = []
		Net.start(backend.open_socket, box)
		backend.pump(Time.get_ticks_msec() + Net.LATER, 0)
		assert_true(backend._running != null, "at work on it")
		if finished:
			Net.settle(backend, func() -> bool: return backend._running == null, Net.LATER, 0)
		backend.set_down(true)
		backend.set_down(false)
		Net.settle(backend, func() -> bool: return not box.is_empty())
		assert_eq(box[0].code, BackendResult.TIMEOUT, "over: %s" % finished)
		assert_eq(opened[0], 0)
		assert_eq(backend._socket_user, "")
		backend.free()


func test_the_socket_takes_pushes_until_it_closes() -> void:
	_make()
	var user := Net.sign_in(backend)
	backend.add_rpc("notify", func(caller: String, body: Dictionary, _at: int) -> Dictionary:
		backend._host.push(caller, body)
		backend._host.push("somebody else", body)
		return OnlineHost.success())
	var heard: Array[Dictionary] = []
	var closed: Array[String] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: heard.append(notice))
	backend.socket_closed.connect(func(reason: String) -> void: closed.append(reason))
	Net.run(backend, backend.call_rpc.bind("notify", {"subject": "early"}))
	assert_eq(heard.size(), 0, "no socket, no push")
	assert_true(Net.run(backend, backend.open_socket).ok and user != "")
	Net.run(backend, backend.call_rpc.bind("notify", {"subject": "now"}))
	assert_eq(heard, [{"subject": "now"}] as Array[Dictionary], "its own and no other's")
	backend.set_down(true)
	assert_eq(closed.size(), 1)
	assert_eq(Net.run(backend, backend.call_rpc.bind("ping")).code, BackendResult.OFFLINE)
	backend.set_down(false)
	assert_true(Net.run(backend, backend.call_rpc.bind("ping")).ok)
	backend.free()


func test_a_channels_lines_come_while_its_socket_is_open() -> void:
	_make()
	var heard: Array[Dictionary] = []
	backend.message_received.connect(func(line: Dictionary) -> void: heard.append(line))
	Net.sign_in(backend)
	assert_eq(Net.run(backend, backend.join_channel.bind("r")).code, BackendResult.OFFLINE)
	Net.run(backend, backend.open_socket)
	assert_eq(Net.run(backend, backend.join_channel.bind("r")).payload, {"channel_id": "2...r"})
	assert_true(Net.run(backend, backend.send_message.bind("2...r", {"n": 1})).ok)
	assert_eq(heard.map(func(line: Dictionary) -> int: return line["content"]["n"]), [1])
	heard[0]["content"]["n"] = 7
	assert_eq(Net.run(backend, backend.list_messages.bind("2...r")).payload["messages"][0]["content"], {"n": 1}, "the host's own is another")
	backend.set_down(true)
	backend.set_down(false)
	Net.run(backend, backend.open_socket)
	assert_eq(Net.run(backend, backend.send_message.bind("2...r", {"n": 2})).code, BackendResult.INVALID, "a new socket has joined nothing")
	assert_eq(heard.size(), 1)
	backend.free()


func test_closing_answers_what_waits() -> void:
	for how: String in ["close", "free"]:
		_make()
		var box: Array[BackendResult] = []
		for i: int in 3:
			Net.start(backend.authenticate.bind("device-number-one"), box)
		# The first one is running as it goes.
		backend.pump(Time.get_ticks_msec() + Net.LATER, Net.NEXT_FRAME)
		if how == "close":
			backend.close()
			Net.start(backend.call_rpc.bind("ping"), box)
			assert_eq(box.size(), 4, "a closed backend answers at once")
		backend.free()
		assert_true(box.size() >= 3, "%s: %d answers" % [how, box.size()])
		assert_eq(box[0].code, BackendResult.TIMEOUT, "%s: the one that ran may have changed something" % how)
		for result: BackendResult in box.slice(1):
			assert_eq(result.code, BackendResult.OFFLINE, how)


# --- The file --------------------------------------------------------------------

func _file(name: String) -> String:
	var path := OS.get_cache_dir().path_join("space-game-test-%s-%d.json" % [name, OS.get_process_id()])
	DirAccess.remove_absolute(path)
	return path


func _read(path: String) -> OnlineHost:
	return OnlineHost.from_dict(Backend.read_json(FileAccess.get_file_as_string(path), Backend.MAX_HOST_DEPTH))


## An answer that has been given is one a new server on the file knows of.
func test_no_answer_is_ahead_of_the_file() -> void:
	var path := _file("ahead")
	_make(path)
	var user := Net.sign_in(backend)
	assert_true(_read(path)._users.has(user), "the account before its session")
	for n: int in 5:
		assert_true(Net.run(backend, backend.write_objects.bind([{"collection": "c", "key": "k", "value": {"n": n}}])).ok)
		assert_eq(_read(path).storage.find("c", "k", user)["value"], {"n": n})
	backend.free()
	_make(path)
	assert_eq(Net.sign_in(backend), user, "the same device, the same user")
	var ids := [{"collection": "c", "key": "k", "user_id": user}]
	assert_eq(Net.run(backend, backend.read_objects.bind(ids)).payload["objects"][0]["value"], {"n": 4})
	backend.free()
	DirAccess.remove_absolute(path)


func test_only_a_change_is_written() -> void:
	var path := _file("idle")
	_make(path)
	Net.sign_in(backend)
	DirAccess.remove_absolute(path)
	Net.run(backend, backend.call_rpc.bind("ping"))
	assert_false(FileAccess.file_exists(path))
	backend.free()
	assert_false(FileAccess.file_exists(path), "nor at the end")


## A disk that is full: what could not be written is not answered, and is written once it can be.
func test_a_write_that_fails_gives_no_answer() -> void:
	var path := _file("full")
	_make(path)
	var user := Net.sign_in(backend)
	# A directory where the temporary file goes: no write can work.
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	var write := backend.write_objects.bind([{"collection": "c", "key": "k", "value": {"n": 1}}])
	assert_eq(Net.run(backend, write).code, BackendResult.TIMEOUT)
	assert_eq(Net.run(backend, backend.call_rpc.bind("ping")).code, BackendResult.TIMEOUT, "nor anything while the file is behind")
	backend.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_true(_read(path).storage.find("c", "k", user).is_empty())
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	backend.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_false(_read(path).storage.find("c", "k", user).is_empty(), "a pause tries again")
	assert_true(Net.run(backend, backend.call_rpc.bind("ping")).ok)
	backend.free()
	DirAccess.remove_absolute(path)


func test_a_write_that_fails_pushes_nothing() -> void:
	var path := _file("full push")
	_make(path)
	Net.sign_in(backend)
	backend.add_rpc("tell", func(caller: String, _body: Dictionary, at: int) -> Dictionary:
		backend._host.notify(caller, {"subject": "s", "code": 1, "content": {}, "sender_id": ""}, at)
		return OnlineHost.success())
	Net.run(backend, backend.open_socket)
	var heard: Array[Dictionary] = []
	backend.notification_received.connect(func(notice: Dictionary) -> void: heard.append(notice))
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	assert_eq(Net.run(backend, backend.call_rpc.bind("tell")).code, BackendResult.TIMEOUT)
	assert_eq(heard, [] as Array[Dictionary])
	for i: int in OnlineApi.PUSHES_WAITING + 9:
		backend._host.push("somebody", {"n": i})
	Net.run(backend, backend.call_rpc.bind("tell"))
	assert_eq(backend._host._pushes.size(), OnlineApi.PUSHES_WAITING, "only so many wait")
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(Net.run(backend, backend.call_rpc.bind("ping")).ok)
	assert_eq(heard.size(), 1, "told once the file has it, the newest")
	backend.free()
	DirAccess.remove_absolute(path)


## A pause does not wait for a request at work. The request writes what it did as it ends, and when the
## app is gone before its answer, asking again gives the one answer.
func test_a_pause_does_not_wait_for_a_request() -> void:
	var path := _file("busy")
	_make(path)
	var go := Semaphore.new()
	var runs := [0]
	backend.add_rpc("slow", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		go.wait()
		runs[0] += 1
		return OnlineHost.success({"n": runs[0]}))
	Net.sign_in(backend)
	var before := FileAccess.get_file_as_string(path)
	var slow := {"request_id": "once"}
	var box: Array[BackendResult] = []
	Net.start(backend.call_rpc.bind("slow", slow), box)
	backend.pump(Time.get_ticks_msec() + Net.LATER, 0)
	assert_true(backend._running != null)
	backend.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_true(backend._running != null, "still at work: a pause that waited would never have come back")
	assert_eq(FileAccess.get_file_as_string(path), before)
	go.post()
	Net.settle(backend, func() -> bool: return backend._running == null, Net.LATER, 0)
	assert_true(box.is_empty(), "not answered yet")
	var copy := _file("killed-then")
	DirAccess.copy_absolute(path, copy)
	backend.free()
	_make(copy)
	backend.add_rpc("slow", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		runs[0] += 1
		return OnlineHost.success({"n": runs[0]}))
	Net.sign_in(backend)
	assert_eq(Net.run(backend, backend.call_rpc.bind("slow", slow)).payload["n"], 1)
	assert_eq(runs[0], 1)
	backend.free()
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(copy)


func test_a_file_no_host_wrote_is_written_over() -> void:
	var path := _file("wrong")
	for text: String in ["", "not json", "[]", "3", "{}", '{"devices":[]}', '{"objects":[1]}', '{"version":2}',
			'{"version":99,"secret":"s","devices":{},"users":{},"answers":{},"objects":[]}']:
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		_make(path)
		var box: Array[BackendResult] = []
		Net.start(backend.authenticate.bind("device-number-one"), box)
		backend.free()
		assert_eq(box.size(), 1, "what waits is answered: %s" % text)
		assert_true(_read(path) != null, "healed: %s" % text)
		_make(path)
		assert_true(Net.sign_in(backend) != "", "and the server works: %s" % text)
		backend.free()
	DirAccess.remove_absolute(path)


## The file is read by a task: a request made at once waits for it, and nothing else does.
func test_a_start_does_not_wait_for_the_file() -> void:
	var path := _file("start")
	_make(path)
	var user := Net.sign_in(backend)
	backend.free()
	_make(path)
	assert_true(backend._running != null and backend._running.text == "", "being read")
	assert_eq(Net.sign_in(backend), user, "and waited for")
	assert_true(Net.run(backend, backend.call_rpc.bind("echo", {})).ok, "with the functions added before")
	backend.free()
	DirAccess.remove_absolute(path)


## What a request changes is made into text and proven once, so a write only puts the texts together.
func test_a_write_finds_the_texts_made() -> void:
	var path := _file("texts")
	_make(path)
	var user := Net.sign_in(backend)
	for key: String in ["a", "b", "a"]:
		assert_true(Net.run(backend, backend.write_objects.bind([{"collection": "c", "key": key, "value": {"k": key}}])).ok)
	Net.run(backend, backend.call_rpc.bind("echo", {"request_id": "kept"}))
	var storage := backend._host.storage
	assert_eq([storage._objects.size(), storage._texts.size()], [2, 2])
	assert_false((backend._host._answer_texts[user] as Array).has(""))
	var read := _read(path)
	assert_eq(read.storage.find("c", "a", user)["value"], {"k": "a"})
	assert_eq(read.to_text(), backend._host.to_text())
	backend.free()
	DirAccess.remove_absolute(path)


func test_a_file_that_would_not_read_back_is_not_written() -> void:
	var path := _file("proof")
	_make(path)
	var user := Net.sign_in(backend)
	var good := FileAccess.get_file_as_string(path)
	# Past every check, as a later fault in the host might put it there.
	backend._host._users[user]["username"] = "a\u000bb"
	backend._host.changed = true
	assert_false(HostWork.write_file(path, backend._host))
	assert_eq(FileAccess.get_file_as_string(path), good)
	backend.free()
	DirAccess.remove_absolute(path)


func test_a_killed_writes_leftover_changes_nothing() -> void:
	var path := _file("killed")
	_make(path)
	var user := Net.sign_in(backend)
	backend.free()
	var cut := FileAccess.open(path + AtomicFile.TEMPORARY, FileAccess.WRITE)
	cut.store_string('{"version":2,"secr')
	cut.close()
	_make(path)
	assert_eq(Net.sign_in(backend), user)
	Net.run(backend, backend.write_objects.bind([{"collection": "c", "key": "k", "value": {}}]))
	backend.free()
	assert_false(FileAccess.file_exists(path + AtomicFile.TEMPORARY))
	DirAccess.remove_absolute(path)


func test_the_secret_is_random_and_kept() -> void:
	var path := _file("secret")
	_make(path)
	Net.sign_in(backend)
	var secret := backend._host._secret
	assert_eq(secret.length(), 64)
	backend.free()
	_make(path)
	Net.settle(backend, func() -> bool: return backend._running == null)
	assert_eq(backend._host._secret, secret, "kept in the file")
	backend.free()
	DirAccess.remove_absolute(path)
	_make(path)
	assert_true(backend._host._secret != secret, "another server, another secret")
	backend.free()


## The host is told of the sockets that are over before the next request runs, one whose opening was lost
## included.
func test_a_socket_that_is_over_is_over_for_the_host() -> void:
	_make()
	Net.sign_in(backend)
	assert_true(Net.run(backend, backend.open_socket).ok)
	assert_eq(backend._host._sockets.keys(), [backend._session])
	var first := backend._session
	backend.set_down(true)
	backend.set_down(false)
	backend.faults.next = [FaultPlan.Outcome.LOSE]
	assert_eq(Net.run(backend, backend.open_socket).code, BackendResult.TIMEOUT)
	assert_true(Net.run(backend, backend.open_socket).ok)
	assert_true(backend._session != first)
	Net.run(backend, backend.call_rpc.bind("ping"))
	assert_eq(backend._host._sockets.keys(), [backend._session])
	backend.free()


func test_a_socket_with_too_much_waiting_is_closed() -> void:
	var path := _file("too much")
	_make(path)
	Net.sign_in(backend)
	Net.run(backend, backend.open_socket)
	Net.run(backend, backend.join_channel.bind("r"))
	var closed := [0]
	backend.socket_closed.connect(func(_reason: String) -> void: closed[0] += 1)
	DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
	for i: int in OnlineApi.PUSHES_WAITING + 1:
		backend._host.channels.write("2...r", "", "", {"n": i}, 5)
	backend._host.changed = true
	Net.run(backend, backend.call_rpc.bind("ping"))
	assert_eq([closed[0], backend._session], [1, ""])
	DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
	assert_true(Net.run(backend, backend.call_rpc.bind("ping")).ok)
	assert_true(backend._host.channels._pushes.is_empty(), "nothing waits for it")
	backend.free()
	DirAccess.remove_absolute(path)


## What waits for a write is for the user and the socket it was made for: whoever opens the next one, another user
## or the same, gets no line of it, and another user no notice.
func test_what_waits_reaches_nobody_else() -> void:
	for who: String in ["another", "the same"]:
		var path := _file("waits")
		_make(path)
		var ann := Net.sign_in(backend)
		var token := backend.token
		Net.sign_in(backend, "device-number-two")
		var others := backend.token
		backend.token = token
		Net.run(backend, backend.open_socket)
		Net.run(backend, backend.join_channel.bind("r"))
		var heard: Array[String] = []
		backend.message_received.connect(func(_line: Dictionary) -> void: heard.append("line"))
		backend.notification_received.connect(func(_notice: Dictionary) -> void: heard.append("notice"))
		DirAccess.make_dir_absolute(path + AtomicFile.TEMPORARY)
		backend._host.notify(ann, {"subject": "s", "code": 1, "content": {}, "sender_id": ""}, 5)
		backend._host.channels.write("2...r", "", "", {"n": 1}, 5)
		backend._host.changed = true
		assert_eq(Net.run(backend, backend.call_rpc.bind("ping")).code, BackendResult.TIMEOUT)
		DirAccess.remove_absolute(path + AtomicFile.TEMPORARY)
		if who == "another":
			backend.token = others
		assert_true(Net.run(backend, backend.open_socket).ok)
		assert_true(Net.run(backend, backend.call_rpc.bind("ping")).ok)
		assert_eq(heard, [] as Array[String] if who == "another" else ["notice"] as Array[String], who)
		backend.free()
		DirAccess.remove_absolute(path)
