class_name LocalBackend
extends Backend
## The in-process fake (docs/reference/online.md, **The fake**): an OnlineHost behind the interface
## the real server will have, with that server's latency, failures and limits, so nothing built on
## it depends on being local.
##
## Requests and answers cross to the host as JSON text. They run one at a time, in order, each on a
## WorkerThreadPool task, because a server's work (a battle run again to verify it) would stall the
## frame; the main thread touches the host only between tasks. A request waits out its latency
## first, and its answer comes from pump() in a later frame than the call's.
##
## The host's file is read by a task before the first request, so a start does not wait for it. What a
## request changed is in the file before its answer is given, as with any server: an answer the player
## has seen is never one a killed game can take back. So a pause has nothing to write, and waits for
## nothing: a request under way is written as it ends, and one whose answer was never heard is asked
## again. When a write fails no answer comes (`timeout`), and the next request tries again.
##
## Processing stops while there is nothing to wait for, so an idle fake costs nothing a frame.

var faults: FaultPlan = FaultPlan.new()

var _host: OnlineHost = OnlineHost.new(Crypto.new().generate_random_bytes(32).hex_encode())
## The online game's functions and its players, held here: a Callable to a RefCounted keeps nothing.
var _rpcs: OnlineRpcs
var _world: SimulatedWorld
var _catalog: Catalog
var _path: String = ""
var _clock: Callable = func() -> int: return 0
## The requests sent and not answered, oldest first.
var _jobs: Array[Job] = []
## The task under way and what it runs, the first of _jobs or the reading of the file; -1 and null.
var _task: int = -1
var _running: Job
## Whose socket is open, "" for none.
var _socket_user: String = ""
var _closed: bool = false
## The functions added with add_rpc, for the host the file gives.
var _added: Dictionary[String, Callable] = {}


## One request on its way, or, with no `text`, the reading of the host's file.
class Job:
	signal done(result: BackendResult)

	var token: String = ""
	var text: String = ""
	var opens_socket: bool = false
	## The frame it was sent in, when it reaches the server (pump's clock, ms) and what becomes of it.
	var sent_frame: int = 0
	var due: int = 0
	var outcome: FaultPlan.Outcome = FaultPlan.Outcome.NONE
	## Set for a request that does not reach the host.
	var refused: BackendResult = null
	## What it runs on: the host (null as its file is read), its file, the simulated world's upkeep and
	## the server's time.
	var host: OnlineHost = null
	var path: String = ""
	var tidy: Callable
	var at: int = 0
	## What the task alone writes: the answer, "" for one that must not be given; or the host read.
	var answer: String = ""
	var read: OnlineHost = null
	## The task is over; the pushes the host queued as it ran.
	var finished: bool = false
	var pushes: Array[Dictionary] = []

	func run() -> void:
		if text == "":
			read = OnlineHost.from_dict(Backend.read_json(FileAccess.get_file_as_string(path), Backend.MAX_HOST_DEPTH))
			return
		answer = host.answer(text, at)
		if host.changed and tidy.is_valid():
			tidy.call()
		if not LocalBackend.write_file(path, host):
			answer = ""


## A fake kept in the file `path` ("" for none), its server's time read from `clock` (unix
## seconds). A file that is not one this version wrote is started afresh and written over. With a
## catalog it serves the online game (OnlineRpcs) among simulated players (SimulatedWorld); without,
## accounts and storage alone.
func setup(path: String, clock: Callable, fault_plan: FaultPlan, catalog: Catalog = null) -> void:
	_path = path
	_clock = clock
	faults = fault_plan
	_catalog = catalog
	_serve()
	if path != "" and FileAccess.file_exists(path):
		var reading := Job.new()
		reading.path = path
		_start(reading)


## Gives the host its functions.
func _serve() -> void:
	if _catalog != null:
		_world = SimulatedWorld.new(_catalog)
		_rpcs = OnlineRpcs.new(_host, _catalog)
		_rpcs.newcomers = _world.newcomers
		_rpcs.missing_base = _world.base_of
	for id: String in _added:
		_host.add_rpc(id, _added[id])


## Adds an RPC to the host (OnlineHost.add_rpc). Before the first call only: a task may be running
## the host after it.
func add_rpc(id: String, handler: Callable) -> void:
	_added[id] = handler
	_host.add_rpc(id, handler)


## Takes the server away, closing the socket, or brings it back (FaultPlan.down). A request it was
## at work on has its answer lost.
func set_down(down: bool) -> void:
	faults.down = down
	if not down:
		return
	if not _jobs.is_empty() and (_running == _jobs[0] or _jobs[0].finished):
		_jobs[0].outcome = FaultPlan.Outcome.LOSE
	_close_socket("the server is gone")


func _process(_delta: float) -> void:
	pump(Time.get_ticks_msec(), Engine.get_process_frames())


## Moves everything on to `msec` (the engine's counter) in frame `frame`: the requests whose latency has
## passed run one after the other, and the answers given of those sent in an earlier frame.
func pump(msec: int, frame: int) -> void:
	if _closed:
		return
	if _running != null and WorkerThreadPool.is_task_completed(_task):
		_finish()
	while _running == null and not _jobs.is_empty():
		var job := _jobs[0]
		if not job.finished and job.due > msec:
			break
		if not job.finished and job.refused == null and (faults.down or job.outcome == FaultPlan.Outcome.FAIL):
			job.refused = BackendResult.failure(BackendResult.OFFLINE, "the server was not reached")
		if not job.finished and job.refused == null:
			job.host = _host
			job.path = _path
			if _world != null:
				job.tidy = _world.tidy.bind(_host.storage, _rpcs)
			job.at = _clock.call()
			_start(job)
		elif frame > job.sent_frame:
			_jobs.pop_front()
			_deliver(job)
		else:
			break
	if _jobs.is_empty() and _running == null:
		set_process(false)


func close() -> void:
	if _closed:
		return
	_closed = true
	if _running != null:
		_finish()
	write_file(_path, _host)
	_close_socket("closed")
	var waiting := _jobs
	_jobs = []
	for job: Job in waiting:
		# One that ran may have changed something, and says so.
		var code := BackendResult.TIMEOUT if job.finished else BackendResult.OFFLINE
		job.done.emit(BackendResult.failure(code, "closed"))


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			# Only what an earlier write failed at is left to write, unless a request is at work.
			if not _closed and _running == null:
				write_file(_path, _host)
		NOTIFICATION_EXIT_TREE, NOTIFICATION_PREDELETE:
			close()


func _send(_kind: Kind, call_name: String, args: Dictionary) -> BackendResult:
	if _closed:
		return BackendResult.failure(BackendResult.OFFLINE, "closed")
	var job := Job.new()
	job.token = token
	job.text = JSON.stringify({"token": token, "call": call_name, "args": args})
	job.opens_socket = call_name == "open_socket"
	job.sent_frame = Engine.get_process_frames()
	job.due = Time.get_ticks_msec() + faults.latency()
	job.outcome = faults.outcome()
	_jobs.append(job)
	set_process(true)
	return await job.done


func _start(job: Job) -> void:
	_running = job
	_task = WorkerThreadPool.add_task(job.run, false, "The local server's work")


## Waits for the task under way, over already unless this node is stopping, and takes what it left.
func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var job := _running
	_task = -1
	_running = null
	if job.text != "":
		job.finished = true
		job.pushes = _host.take_pushes()
	elif job.read != null:
		_host = job.read
		_serve()
	else:
		push_warning("The local server's file is unreadable, starting a new one")
		_host.changed = true


## A request's answer to its caller, then the pushes that came with it.
func _deliver(job: Job) -> void:
	var result := job.refused if job.refused != null else BackendResult.parse(job.answer)
	if job.refused == null and (job.outcome == FaultPlan.Outcome.LOSE or job.answer == ""):
		result = BackendResult.failure(BackendResult.TIMEOUT, "no answer came")
	if job.opens_socket and result.ok:
		_socket_user = _host.user_of(job.token, job.at)
		socket_opened.emit()
	job.done.emit(result)
	for push: Dictionary in job.pushes:
		if push["user_id"] == _socket_user:
			notification_received.emit(push["notice"])


func _close_socket(reason: String) -> void:
	if _socket_user != "":
		_socket_user = ""
		socket_closed.emit(reason)


## Writes what the host has changed since it was last written; whether the file holds everything now
## (always for no file). Nothing is written that could not be read back (OnlineHost.to_text): the file as
## it was loses only what changed since.
static func write_file(path: String, host: OnlineHost) -> bool:
	if path == "":
		host.changed = false
	if not host.changed:
		return true
	var text := host.to_text()
	var error := AtomicFile.write(path, text) if text != "" else ERR_INVALID_DATA
	if error != OK:
		push_warning("Could not save the local server: %s" % error_string(error))
	host.changed = error != OK
	return error == OK
