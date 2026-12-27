extends SceneTree
## The loopback server as a process of its own (docs/reference/online.md, **The loopback server**): the
## online game's host and rules (LoopbackServer) for games on this machine, run by
## tools/harness/run_pair.sh. A tool for building and testing, never a server for players.
##
##   $GODOT --headless --log-file <file> --path . -s res://tools/online_server.gd -- --store=<file> \
##       [--port=<n>] [--bots] [--lifetime=<s>] [--harness --secret=<text> [--clock=<unix seconds>]]
##
## --store is the one file it keeps, made when there is none; one no server wrote is refused, never
## written over. --port 0, the default, takes any that is free, and the line "online_server: listening on
## 127.0.0.1:<port>" says which. --bots fills the world with simulated players as the in-process fake
## does; without it the only players are the clients that sign in. --lifetime ends it after so long
## whatever happens, so a runner that dies leaves none behind. (The engine keeps a log under user://
## unless --log-file names another file.)
##
## Its time is the machine's clock. With --harness it is a clock of its own, from --clock on, that only
## an admin call moves, so several harness drivers share one. Admin calls carry the --secret, and there
## are none without --harness: `clock` {"seconds"} moves the clock on (0 only asks) and answers
## {"now"}; `stop` ends the server.
##
## Everything a request changed is in the file before its answer leaves, so however the process ends the
## file is whole and nobody was told of anything it lacks.

## How long the loop sleeps between two rounds (microseconds): with a request at work or lately, and
## with nothing asked for IDLE_MSEC.
const BUSY_USEC := 1_000
const IDLE_USEC := 10_000
const IDLE_MSEC := 1_000

var _server := LoopbackServer.new()
var _open: bool = false
var _harness: bool = false
var _now: int = 0
var _ends_at: int = 0
var _stopping: bool = false
var _busy_at: int = 0


func _initialize() -> void:
	var given: Dictionary[String, String] = {}
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		given[parts[0]] = parts[1] if parts.size() > 1 else ""
	for name: String in given:
		if not name in ["store", "port", "bots", "lifetime", "harness", "secret", "clock"]:
			_refuse("unknown argument --" + name)
			return
	var store: String = given.get("store", "")
	_harness = given.has("harness")
	if store == "" or store.begins_with("user://") or store.begins_with("res://"):
		_refuse("--store=<file> is needed, outside user:// and res://")
		return
	if _harness == (given.get("secret", "") == "") or given.has("clock") and not _harness:
		_refuse("--harness and --secret=<text> go together, and --clock with them")
		return
	_now = str(given.get("clock", "0")).to_int()
	if _now <= 0:
		_now = _machine_time()
	if _harness:
		_server.secret = given["secret"]
		_server.admin = _admin
	var problem := _server.open(store, _time, Catalog.load_default(), given.has("bots"))
	if problem == "":
		var error := _server.listen(str(given.get("port", "0")).to_int())
		if error != OK:
			problem = "cannot listen: %s" % error_string(error)
	if problem != "":
		_refuse(problem)
		return
	_open = true
	if given.has("lifetime"):
		_ends_at = Time.get_ticks_msec() + given["lifetime"].to_int() * 1000
	OS.low_processor_usage_mode = true
	print("online_server: listening on %s:%d" % [LoopbackWire.HOST, _server.port()])


func _process(_delta: float) -> bool:
	if not _open:
		return true
	var msec := Time.get_ticks_msec()
	if _server.pump(msec):
		_busy_at = msec
	OS.low_processor_usage_mode_sleep_usec = BUSY_USEC if msec - _busy_at < IDLE_MSEC else IDLE_USEC
	if _stopping or _ends_at > 0 and msec > _ends_at:
		print("online_server: %s" % ("stopped" if _stopping else "its lifetime is over"))
		return true
	return false


func _finalize() -> void:
	if _open:
		_server.stop()


func _refuse(problem: String) -> void:
	printerr("online_server: " + problem)
	quit(2)


func _time() -> int:
	return _now if _harness else _machine_time()


func _machine_time() -> int:
	return int(Time.get_unix_time_from_system())


func _admin(call: String, args: Dictionary) -> Dictionary:
	match call:
		"clock":
			var seconds: Variant = args.get("seconds")
			if typeof(seconds) != TYPE_INT or seconds < 0:
				return OnlineHost.failure(BackendResult.INVALID, "seconds must be a whole number, not negative")
			_now += seconds
			return OnlineHost.success({"now": _now})
		"stop":
			_stopping = true
			return OnlineHost.success()
	return OnlineHost.failure(BackendResult.NOT_FOUND, "no admin call '%s'" % call)
