extends HarnessScenario
## The online session on the in-process fake (docs/reference/online.md), headless: the client signs
## in at boot with a device id kept beside the save, an outage ends the session at once while the
## base plays on (an extractor placed and paid for offline), the server coming
## back finds the same account, and a beat without an answer, however often it is made again, is
## survived the same way. A pause of the app
## writes both files and reaches the clock. The files lie
## in the run's own directory. Throughout, sampled every frame, neither the game's clock nor one
## that follows a server without the harness's override ever runs backwards, whichever way the
## server's time jumps; a server far behind is reported and held.
##
## Then the backend a run gets: the fake in a debug build, none in a release one, and what
## --backend names over either.

## The longest a session may take to start or end, in frames.
const FRAMES := 600
## What the server's clock is off by, one after the other (seconds).
const SKEWS := [5, 4000, 3990, -20, -7200, 60]

var _last_game: int = 0
var _last_free: int = 0
var _back_steps: int = 0
var _free: TimeSource = TimeSource.new()


func run(main: MainScript) -> void:
	var online := main.online
	var fake := online.backend() as LocalBackend
	check(fake != null, "a debug build plays on the fake")
	check(FileAccess.file_exists(main.save_path) and main.state.online_account == "", "the new base is saved before the server hears of it")
	main.get_tree().process_frame.connect(_sample.bind(main))
	var statuses: Array[OnlineClient.Status] = []
	online.status_changed.connect(func(status: OnlineClient.Status) -> void: statuses.append(status))

	await _until(online, OnlineClient.Status.ONLINE, "it signs in")
	var user := online.session.user_id
	check(user != "" and online.session.username != "", "as %s" % online.session.username)
	for i: int in FRAMES:
		if main.state.online_account != "":
			break
		await frames(1)
	var saved := BaseState.from_dict(main.catalog, JSON.parse_string(FileAccess.get_file_as_string(main.save_path)))
	check(saved.online_account == user, "the base is tied to the account, and saved so at once")
	var directory := main.save_path.get_base_dir()
	check(FileAccess.file_exists(directory.path_join("device.json")), "the device's file lies beside the save")

	say("-- an outage")
	fake.set_down(true)
	await _until(online, OnlineClient.Status.OFFLINE, "the socket's end ends the session")
	online.wake()
	await frames(20)
	check(online.status == OnlineClient.Status.OFFLINE, "and there is no server to find")
	check(OnlineText.no_players(online, 0, now()) == "Offline", "which is all there is to say")
	online.offline_reason = OnlineApi.ERR_CLOCK
	check(OnlineText.no_players(online, 0, now()) == "The server's clock and this device's disagree", "unless its clock cannot be right")
	var held := main.state.resources.duplicate()
	var commands: Array[Dictionary] = []
	main.placement.command_applied.connect(func(command: Dictionary, _at: int) -> void: commands.append(command))
	main.placement.begin_place("metal_extractor")
	main.placement.confirm_place()
	check(main.state.count_of("metal_extractor") == 1 and main.state.resources != held, "the base plays on")
	check(commands.size() == 1 and commands[0]["op"] == "place", "and says what was done to it")
	check(main.placement.apply_online({"op": "no_such_op"}) == BaseState.ERR_UNKNOWN_OP and commands.size() == 1,
		"a server's command goes to the base and is not the player's")
	var id := main.state.last_added_id
	var left := main.state.seconds_left(id)
	main._on_rebase_needed(now() - 50)
	check(main.state.now == now() - 50 and left > 0 and main.state.seconds_left(id) == left,
		"a server's clock far behind takes the base's back with it, %d s left on the build as before" % left)
	advance(120)
	fake.set_down(false)
	online.wake()
	await _until(online, OnlineClient.Status.ONLINE, "the server is found again")
	check(online.session.user_id == user, "with the same account")
	check(main.time_source.now() == now(), "and the harness's clock still runs the game")

	say("-- the app paused and resumed")
	main.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(main.time_source._paused, "the clock hears of the pause")
	check(FileAccess.file_exists(directory.path_join("backend.json")) and FileAccess.file_exists(main.save_path),
		"the save and the server's file are written")
	main.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not main.time_source._paused and online._next_at == 0, "and that it is over, and the server is asked at once")

	say("-- a beat with no answer")
	for i: int in OnlineClient.TRIES:
		fake.faults.next.append(FaultPlan.Outcome.LOSE)
	online.wake()
	await _until(online, OnlineClient.Status.OFFLINE, "the session is given up")
	online.wake()
	await _until(online, OnlineClient.Status.ONLINE, "and made again")
	say("statuses %s" % str(statuses))

	say("-- a clock of its own following a server")
	var asked: Array[int] = []
	_free.rebase_needed.connect(func(at: int) -> void: asked.append(at))
	for skew: int in SKEWS:
		_free.heard(_free.device_now() + skew)
		await frames(5)
		say("server %+d s: the clock is %+d s from the device's" % [skew, _free.now() - _free.device_now()])
	check(asked.size() == 3, "three servers too far behind to wait for were reported (%d)" % asked.size())
	_free.session_lost()
	await frames(5)
	check(_back_steps == 0, "no clock ran backwards (%d)" % _back_steps)

	say("-- the backend of a build")
	check(MainScript.backend_choice([], true) == "local", "a debug build takes the fake")
	check(MainScript.backend_choice([], false) == "off", "a release build takes none")
	check(MainScript.backend_choice(["--backend=off"], true) == "off", "--backend=off takes none")
	check(MainScript.backend_choice(["--backend=local"], false) == "local", "--backend=local takes the fake")
	var loopback := "%s51000" % LoopbackWire.URL_START
	check(MainScript.backend_choice(["--backend=" + loopback], true) == loopback, "a loopback server's address takes it")
	check(MainScript.backend_choice(["--backend=" + loopback], false) == "off", "but not in a release build")


func _until(online: OnlineClient, status: OnlineClient.Status, what: String) -> void:
	for i: int in FRAMES:
		if online.status == status:
			break
		await frames(1)
	check(online.status == status, what)


func _sample(main: MainScript) -> void:
	var game := main.time_source.now()
	var free := _free.now()
	if game < _last_game or free < _last_free:
		_back_steps += 1
	_last_game = game
	_last_free = free
