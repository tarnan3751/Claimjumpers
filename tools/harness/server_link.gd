class_name HarnessServer
extends RefCounted
## A driver's own line to the loopback server its run plays on (tools/online_server.gd, started by
## run_pair.sh), apart from the game's: the clock every driver shares, which only an admin call moves.
## A call waits for its answer there and then, so the time has moved for everybody before the scenario
## goes on.
##
## The run's folder of the server holds what the runner and the drivers tell each other: `url`, `secret`,
## `pid`, `store.json` (the server's file), and what a driver asks of the runner (restart) or tells the
## other (meet/).

const TRIES := 10_000
const STORE := "store.json"
const RESTART := "restart"

var dir: String

var _secret: String
var _socket: WebSocketPeer


func _init(folder: String) -> void:
	dir = folder
	_secret = read("secret")


## What one of the folder's files says, without the line's end.
func read(name: String) -> String:
	return FileAccess.get_file_as_string(dir.path_join(name)).strip_edges()


## Moves the shared clock on by `seconds` and gives the time it shows; -1 with no server there.
func clock(seconds: int) -> int:
	var answer := _ask({"id": 1, "admin": _secret, "call": "clock", "args": {"seconds": seconds}})
	return answer["payload"]["now"] if answer.get("ok") == true else -1


## Kills the server where it stands (SIGKILL), and has the runner start it again on its file and port with
## its clock at `now`.
func kill(now: int) -> void:
	AtomicFile.write(dir.path_join(RESTART), str(now))
	OS.kill(read("pid").to_int())
	_socket = null


func _ask(request: Dictionary) -> Dictionary:
	for i: int in TRIES:
		if _socket == null:
			_socket = WebSocketPeer.new()
			_socket.connect_to_url(read("url"))
		_socket.poll()
		match _socket.get_ready_state():
			WebSocketPeer.STATE_OPEN:
				if not request.is_empty():
					_socket.send_text(JSON.stringify(request))
					request = {}
				if _socket.get_available_packet_count() > 0:
					return Backend.read_json(_socket.get_packet().get_string_from_utf8())
			WebSocketPeer.STATE_CLOSED:
				# Moving the clock twice would be worse than failing.
				if request.is_empty():
					return {}
				_socket = null
		OS.delay_msec(1)
	return {}
