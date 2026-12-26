class_name OnlineClient
extends Node
## Everything online, as the game sees it (docs/reference/online.md, **The client**): the one long-lived
## object the game layer talks to. It keeps the session on a Backend, which nothing else calls, and
## tells what happened through signals. No screen awaits a call: a screen can close before an answer
## comes, and a coroutine resuming on a freed node is an engine error.
##
## It signs in with this device's id, takes the server's time (TimeSource), opens the socket, and
## then asks for the time again every BEAT_SECONDS, which also says whether the server is still
## there. When it is not, the game plays on offline, and the client tries again after
## RETRY_MIN_SECONDS, twice as long each time up to RETRY_MAX_SECONDS. The token is renewed when it
## is about to expire, as a call is made, and an unknown one signs in afresh.
##
## Without a backend (setup with null: a release build, until there is a server) it is OFF for
## good and does nothing.
##
## A frame costs it one reading of the engine's counter and a few comparisons, online or not.

signal status_changed(status: Status)

## No backend; signing in; in a session; out of one, trying again later.
enum Status { OFF, CONNECTING, ONLINE, OFFLINE }

const BEAT_SECONDS := 45
const RETRY_MIN_SECONDS := 2
const RETRY_MAX_SECONDS := 60
## A token this close to its end is renewed before a call uses it.
const RENEW_SECONDS := 10
## _next_at while an attempt or a beat is under way.
const UNSET := -1

var status: Status = Status.OFF
## Who is signed in; kept while offline, null before the first sign-in.
var session: OnlineSession

var _backend: Backend
var _time: TimeSource
var _device_id: String = ""
## When the next beat or attempt is due (the engine's counter, ms).
var _next_at: int = 0
var _retry_seconds: int = RETRY_MIN_SECONDS
## An attempt or a beat is under way.
var _busy: bool = false


func _ready() -> void:
	set_process(_backend != null)


## Before adding to the tree. `backend` becomes this node's child; null for none. `device_path` is
## this device's own file, which holds its id and is made on the first run.
func setup(backend: Backend, time: TimeSource, device_path: String) -> void:
	_backend = backend
	_time = time
	if backend == null:
		return
	_device_id = _load_device_id(device_path)
	add_child(backend)
	backend.socket_closed.connect(_on_socket_closed)


func backend() -> Backend:
	return _backend


func is_online() -> bool:
	return status == Status.ONLINE


## Beats, or tries to connect, now rather than when it is next due.
func wake() -> void:
	_next_at = 0


func _process(_delta: float) -> void:
	tick(Time.get_ticks_msec())


## What is due at `msec` (the engine's counter) begins.
func tick(msec: int) -> void:
	if _busy or msec < _next_at or _backend == null:
		return
	_busy = true
	_next_at = UNSET
	if status == Status.ONLINE:
		await _call_rpc("ping")
	else:
		await _connect_session()
	_busy = false
	var wait := BEAT_SECONDS
	if status != Status.ONLINE:
		wait = _retry_seconds
		_retry_seconds = mini(_retry_seconds * 2, RETRY_MAX_SECONDS)
	# Woken meanwhile, the next is due at once.
	if _next_at == UNSET:
		_next_at = Time.get_ticks_msec() + wait * 1000


func _notification(what: int) -> void:
	# A phone may have slept for hours, its counter standing still: the time is asked for at once.
	if what == NOTIFICATION_APPLICATION_RESUMED:
		wake()


func _connect_session() -> void:
	_set_status(Status.CONNECTING)
	var result := await _sign_in()
	if result.ok:
		result = await _call_rpc("ping")
	if result.ok:
		result = await _backend.open_socket()
	if not result.ok:
		_lose_session()
		return
	_retry_seconds = RETRY_MIN_SECONDS
	_set_status(Status.ONLINE)


func _sign_in() -> BackendResult:
	var result := await _backend.authenticate(_device_id)
	_take_session(result)
	return result


## Every RPC goes through here: the token renewed first when it is about to expire, a call the
## server does not know the token of made once more after signing in again, the server's time taken
## from the answer, and the session given up when the server was not reached, did not answer or
## would not sign this device in again.
func _call_rpc(id: String, body: Dictionary = {}) -> BackendResult:
	if session.expires_at - _time.now() <= RENEW_SECONDS:
		var renewed := await _backend.refresh_session(session.refresh_token)
		_take_session(renewed)
	var result := await _backend.call_rpc(id, body)
	if result.code == BackendResult.UNAUTHENTICATED:
		result = await _sign_in()
		if not result.ok:
			_lose_session()
			return result
		result = await _backend.call_rpc(id, body)
	if result.ok:
		_time.heard(result.server_time)
	elif [BackendResult.OFFLINE, BackendResult.TIMEOUT, BackendResult.UNAUTHENTICATED].has(result.code):
		_lose_session()
	return result


func _take_session(result: BackendResult) -> void:
	if result.ok:
		session = OnlineSession.from_payload(result.payload)
		_backend.token = session.token


func _on_socket_closed(_reason: String) -> void:
	if status != Status.ONLINE:
		return
	_lose_session()
	if not _busy:
		_next_at = Time.get_ticks_msec() + _retry_seconds * 1000


func _lose_session() -> void:
	_time.session_lost()
	_set_status(Status.OFFLINE)


func _set_status(new_status: Status) -> void:
	if status != new_status:
		status = new_status
		status_changed.emit(status)


## This device's id, random and kept: the operating system's own is missing or shared on some
## devices. A file that cannot be read, or holds an id no server would take, gets a new one, which is
## a new account.
static func _load_device_id(path: String) -> String:
	if FileAccess.file_exists(path):
		var known: Variant = Backend.read_json(FileAccess.get_file_as_string(path)).get("device_id")
		if Backend.is_text(known, Backend.DEVICE_ID_MIN):
			return known
		push_warning("The device's file is unreadable, starting a new one")
	var id := Crypto.new().generate_random_bytes(16).hex_encode()
	var error := AtomicFile.write(path, JSON.stringify({"device_id": id}))
	if error != OK:
		push_warning("Could not save the device's file: %s" % error_string(error))
	return id
