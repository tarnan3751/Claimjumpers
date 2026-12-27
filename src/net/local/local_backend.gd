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
## The host's file is read once at setup. What is not in it yet is written by a task SAVE_AFTER_MSEC
## after the first change, and at once when the app is paused or this node leaves the tree; it stays
## unsaved until a write has worked, tried again as often. Processing stops while there is nothing to
## wait for, so an idle fake costs nothing a frame.

## How long a change waits for others before the file is written, as the base's own save does.
const SAVE_AFTER_MSEC := 10_000

var faults: FaultPlan = FaultPlan.new()

var _host: OnlineHost = OnlineHost.new(Crypto.new().generate_random_bytes(32).hex_encode())
## The online game's functions and its players, held here: a Callable to a RefCounted keeps nothing.
var _rpcs: OnlineRpcs
var _world: SimulatedWorld
var _path: String = ""
var _clock: Callable = func() -> int: return 0
## The requests sent and not answered, oldest first.
var _jobs: Array[Job] = []
## The task under way and what it runs, the first of _jobs or a write of the file; -1 and null.
var _task: int = -1
var _running: Job
## Whose socket is open, "" for none.
var _socket_user: String = ""
## The host holds what its file does not; and when the next write is due (pump's clock, ms).
var _unsaved: bool = false
var _save_at: int = 0
var _closed: bool = false


## One request on its way (or, with no `text`, one write of the host's file).
class Job:
	signal done(result: BackendResult)

	var host: OnlineHost
	var token: String = ""
	var text: String = ""
	var path: String = ""
	var opens_socket: bool = false
	## The frame it was sent in, when it reaches the server (pump's clock, ms) and what becomes of it.
	var sent_frame: int = 0
	var due: int = 0
	var outcome: FaultPlan.Outcome = FaultPlan.Outcome.NONE
	## Set for a request the host never sees: over its size limit, or not reaching it.
	var refused: BackendResult = null
	## The server's time as it runs, and what the task alone writes: its answer, or the write's error.
	var at: int = 0
	var answer: String = ""
	var error: Error = OK
	## The task is over; the pushes the host queued as it ran.
	var finished: bool = false
	var pushes: Array[Dictionary] = []

	func run() -> void:
		if text == "":
			error = LocalBackend.write_file(path, host)
		else:
			answer = host.answer(text, at)


## A fake kept in the file `path` ("" for none), its server's time read from `clock` (unix
## seconds). A file that is not one this version wrote is started afresh and written over. With a
## catalog it serves the online game (OnlineRpcs) among simulated players (SimulatedWorld); without,
## accounts and storage alone.
func setup(path: String, clock: Callable, fault_plan: FaultPlan, catalog: Catalog = null) -> void:
	_path = path
	_clock = clock
	faults = fault_plan
	if path != "" and FileAccess.file_exists(path):
		var kept := OnlineHost.from_dict(read_json(FileAccess.get_file_as_string(path), MAX_HOST_DEPTH))
		if kept == null:
			push_warning("The local server's file is unreadable, starting a new one")
			_unsaved = true
		else:
			_host = kept
	if catalog != null:
		_world = SimulatedWorld.new(catalog)
		_rpcs = OnlineRpcs.new(_host, catalog)
		_rpcs.newcomers = _world.newcomers
		_rpcs.missing_base = _world.base_of


## Adds an RPC to the host (OnlineHost.add_rpc). Before the first call only: a task may be running
## the host after it.
func add_rpc(id: String, handler: Callable) -> void:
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


## Moves everything on to `msec` (the engine's counter) in frame `frame`: the file written when it
## is due, the requests whose latency has passed run one after the other, and the answers given of
## those sent in an earlier frame.
func pump(msec: int, frame: int) -> void:
	if _closed:
		return
	if _running != null and WorkerThreadPool.is_task_completed(_task):
		_finish(msec)
	if _running == null and _unsaved and _save_at <= msec and _path != "":
		var saving := Job.new()
		saving.host = _host
		saving.path = _path
		_start(saving)
	while _running == null and not _jobs.is_empty():
		var job := _jobs[0]
		if not job.finished and job.due > msec:
			break
		if not job.finished and job.refused == null and (faults.down or job.outcome == FaultPlan.Outcome.FAIL):
			job.refused = BackendResult.failure(BackendResult.OFFLINE, "the server was not reached")
		if not job.finished and job.refused == null:
			job.at = _clock.call()
			_start(job)
		elif frame > job.sent_frame:
			_jobs.pop_front()
			_deliver(job)
		else:
			break
	if _jobs.is_empty() and _running == null and (not _unsaved or _path == ""):
		set_process(false)


func close() -> void:
	if _closed:
		return
	_closed = true
	if _running != null:
		_finish(0)
	_save_now()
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
			# The system may end a paused app without another word.
			if not _closed:
				if _running != null:
					_finish(Time.get_ticks_msec())
				_save_now()
		NOTIFICATION_EXIT_TREE, NOTIFICATION_PREDELETE:
			close()


func _send(kind: Kind, call_name: String, args: Dictionary) -> BackendResult:
	if _closed:
		return BackendResult.failure(BackendResult.OFFLINE, "closed")
	var job := Job.new()
	job.host = _host
	job.token = token
	job.text = JSON.stringify({"token": token, "call": call_name, "args": args})
	job.opens_socket = call_name == "open_socket"
	job.sent_frame = Engine.get_process_frames()
	job.due = Time.get_ticks_msec() + faults.latency()
	job.outcome = faults.outcome()
	var limit := MAX_SOCKET_BYTES if kind == Kind.SOCKET else MAX_HTTP_BYTES
	var size := job.text.to_utf8_buffer().size()
	if size > limit:
		job.refused = BackendResult.failure(BackendResult.TOO_LARGE, "%d bytes, over %d" % [size, limit])
	_jobs.append(job)
	set_process(true)
	return await job.done


func _start(job: Job) -> void:
	_running = job
	_task = WorkerThreadPool.add_task(job.run, false, "The local server's work")


## Waits for the task under way, over already unless this node is stopping, and takes what it left.
func _finish(msec: int) -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var job := _running
	_task = -1
	_running = null
	if job.text == "":
		_saved(job.error)
		_save_at = msec + SAVE_AFTER_MSEC
		return
	job.finished = true
	job.pushes = _host.take_pushes()
	if _host.changed:
		_host.changed = false
		if not _unsaved:
			_unsaved = true
			_save_at = msec + SAVE_AFTER_MSEC


## A request's answer to its caller, then the pushes that came with it.
func _deliver(job: Job) -> void:
	var result := job.refused if job.refused != null else BackendResult.parse(job.answer)
	if job.outcome == FaultPlan.Outcome.LOSE and job.refused == null:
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


func _save_now() -> void:
	if _unsaved and _path != "":
		_saved(write_file(_path, _host))


func _saved(error: Error) -> void:
	_unsaved = error != OK
	if _unsaved:
		push_warning("Could not save the local server: %s" % error_string(error))


## Nothing is written that could not be read back (OnlineHost.to_text): the file as it was loses only
## what changed since.
static func write_file(path: String, host: OnlineHost) -> Error:
	var text := host.to_text()
	return AtomicFile.write(path, text) if text != "" else ERR_INVALID_DATA
