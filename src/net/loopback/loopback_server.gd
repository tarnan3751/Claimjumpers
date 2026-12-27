class_name LoopbackServer
extends RefCounted
## An OnlineHost behind a real socket (docs/reference/online.md, **The loopback server**), for games on
## the same machine: what tools/online_server.gd runs, and what a test runs in its own process. For
## building and testing with, never for players: it listens on this machine alone, keeps everything in
## one file, and knows a player by a device id.
##
## Everything comes from pump(). A request is read, run and written to the file by a worker
## (HostWork), one at a time over all the connections, since the host is one; every connection is polled
## meanwhile. Whose turn it is goes round the connections, and a connection's next request waits until
## its last answer has left, so its answers are in order and one that never reads is not served.
##
## A stranger may send anything. What is not a request is answered `invalid` by the host's own door; a
## frame too long, a binary one, or bytes that are no WebSocket end that connection and no other.

## Connections past this many are turned away.
const MAX_LINKS := 100
## How long a connection may take to open, or to close, and how long it may leave what it was sent
## unread (ms).
const SHAKE_MSEC := 5_000
const UNREAD_MSEC := 30_000
## How much a connection may leave unread: the longest answer, and room for pushes behind it.
const UNREAD_BYTES := LoopbackWire.ANSWER_BYTES + LoopbackWire.REQUEST_BYTES

## Answers an admin call with the host at rest: admin(call: String, args: Dictionary) -> Dictionary, a
## success() or a failure(). Taken only with `secret`, and with none set there are no admin calls.
var admin: Callable
var secret: String = ""

var _host: OnlineHost
var _rpcs: OnlineRpcs
var _world: SimulatedWorld
var _path: String = ""
var _clock: Callable
var _listener: TCPServer = TCPServer.new()
var _links: Array[Link] = []
## The connections accepted so far, which numbers them: none has another's name (Link.id). And the names of those
## that have ended and the host has not been told of, which waits until no request is at work.
var _accepted: int = 0
var _ended: Array[String] = []
## The place in _links whose turn is next.
var _turn: int = 0
## The request at work and its task; null and -1.
var _running: Request
var _task: int = -1
## The requests run since a raid became due, or since the last one (HostWork.REQUESTS_BEFORE_RAID).
var _passed: int = 0


## One client's connection.
class Link:
	var id: String = ""
	var socket: WebSocketPeer = WebSocketPeer.new()
	## When it came, or was last seen open with nothing left to read (ms).
	var since: int = 0
	## Whose pushes it takes, "" before open_socket.
	var user: String = ""


## A request as it came off a socket, and its answer as it goes back; or, with no `link`, a raid that is due
## (OnlineRpcs.work_raid), which nobody asked for.
class Request extends HostWork:
	var link: Link
	var bytes: PackedByteArray
	var secret: String = ""
	## What the task finds: the request's id, null when it has none that can be told; whose socket it
	## opens; and the admin call it is, {} for any other request.
	var id: Variant = null
	var opens_for: String = ""
	var admin: Dictionary = {}


	func run() -> void:
		if work.is_valid():
			super.run()
			return
		# What is no text is "", which the host's door refuses.
		var given := OnlineHost.read_request(bytes.get_string_from_utf8() if LoopbackWire.is_text(bytes) else "")
		var request: Dictionary = given["request"]
		if typeof(request.get("id")) == TYPE_INT:
			id = request["id"]
		if secret != "" and typeof(request.get("admin")) == TYPE_STRING and request["admin"] == secret:
			admin = request
			return
		serve(given)
		if typeof(request.get("call")) == TYPE_STRING and request["call"] == "open_socket" \
				and BackendResult.parse(answer).ok:
			opens_for = host.user_of(request["token"], at)


	## The frame that answers with `body`, what the host gave as text.
	func frame(body: String) -> String:
		return '{"id":%s,"server_time":%d,%s' % [JSON.stringify(id), at, body.substr(1)]


## The host kept in the file `path`, made with the first request when there is none, its time read from
## `clock` (unix seconds), serving the online game by `catalog`, among simulated players with `bots`; ""
## or why not. A file that is not a host's is left as it is.
func open(path: String, clock: Callable, catalog: Catalog, bots: bool) -> String:
	_path = path
	_clock = clock
	if FileAccess.file_exists(path):
		_host = HostWork.read_file(path)
		if _host == null:
			return "'%s' is not a server's file, or another version's" % path
	else:
		_host = OnlineHost.new(Crypto.new().generate_random_bytes(32).hex_encode())
	_rpcs = OnlineRpcs.new(_host, catalog)
	if bots:
		_world = SimulatedWorld.new(catalog)
		_world.fill(_rpcs)
	return ""


## Adds a function to the host (OnlineHost.add_rpc), before the first request.
func add_rpc(id: String, handler: Callable) -> void:
	_host.add_rpc(id, handler)


## Listens on `port`, 0 for any that is free (port()).
func listen(at_port: int) -> Error:
	return _listener.listen(at_port, LoopbackWire.HOST)


func port() -> int:
	return _listener.get_local_port()


## Moves everything on to `msec` (the engine's counter); whether there is anything to wait for but the
## next frame of somebody's.
func pump(msec: int) -> bool:
	while _listener.is_connection_available():
		_accept(_listener.take_connection(), msec)
	if _running != null and WorkerThreadPool.is_task_completed(_task):
		_finish()
	for link: Link in _links.duplicate():
		if not _poll(link, msec):
			_links.erase(link)
			_ended.append(link.id)
	if _running == null:
		for session: String in _ended:
			_host.end_session(session)
		_ended.clear()
	if _running == null and not (_rpcs.has_raids() and _passed >= HostWork.REQUESTS_BEFORE_RAID):
		_begin_next()
	if _running == null and _rpcs.has_raids():
		var raid := Request.new()
		raid.work = _rpcs.work_raid
		_put_to_work(raid)
	return _running != null


## Ends every connection, once the request at work is answered and the file is written.
func stop() -> void:
	_listener.stop()
	if _running != null:
		_finish()
	if _host != null:
		HostWork.write_file(_path, _host)
	for link: Link in _links:
		link.socket.close(1001, "the server is stopping")
		link.socket.poll()
	_links.clear()


func _accept(stream: StreamPeerTCP, msec: int) -> void:
	if _links.size() >= MAX_LINKS:
		stream.disconnect_from_host()
		return
	var link := Link.new()
	_accepted += 1
	link.id = "link-%d" % _accepted
	link.since = msec
	link.socket.inbound_buffer_size = LoopbackWire.REQUEST_BYTES
	link.socket.outbound_buffer_size = 2 * LoopbackWire.ANSWER_BYTES
	if link.socket.accept_stream(stream) == OK:
		_links.append(link)


## Moves a connection on; false once it is over.
func _poll(link: Link, msec: int) -> bool:
	var state := link.socket.get_ready_state()
	if state == WebSocketPeer.STATE_CONNECTING:
		# The engine logs an error for every opening it cannot make out, one a poll for some, so
		# anybody could fill the log. One of a request at work in the same instant is lost with it.
		Engine.print_error_messages = false
		link.socket.poll()
		Engine.print_error_messages = true
		if link.socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			link.socket.set_no_delay(true)
	else:
		link.socket.poll()
	state = link.socket.get_ready_state()
	var is_open := state == WebSocketPeer.STATE_OPEN
	# What it was sent, and the engine's answers to its pings.
	var unread := link.socket.get_current_outbound_buffered_amount()
	if is_open and unread == 0:
		link.since = msec
	if state == WebSocketPeer.STATE_CLOSED or msec - link.since > (UNREAD_MSEC if is_open else SHAKE_MSEC) \
			or unread > UNREAD_BYTES:
		link.socket.close(-1)
		return false
	return true


## Starts the next request, from whichever connection's turn it is.
func _begin_next() -> void:
	for i: int in _links.size():
		var place := (_turn + i) % _links.size()
		var link := _links[place]
		if link.socket.get_ready_state() != WebSocketPeer.STATE_OPEN or link.socket.get_available_packet_count() == 0 \
				or link.socket.get_current_outbound_buffered_amount() > 0:
			continue
		var bytes := link.socket.get_packet()
		if not link.socket.was_string_packet():
			link.socket.close(1003, "text frames only")
			continue
		_turn = place + 1
		var request := Request.new()
		request.link = link
		request.session = link.id
		request.bytes = bytes
		request.secret = secret
		_put_to_work(request)
		return


func _put_to_work(request: Request) -> void:
	_passed = _passed + 1 if request.link != null and _rpcs.has_raids() else 0
	_running = request
	_running.host = _host
	_running.path = _path
	if _world != null:
		_running.tidy = _world.tidy.bind(_host.storage, _rpcs)
	_running.at = _clock.call()
	_task = WorkerThreadPool.add_task(_running.run, false, "The loopback server's work")


## Waits for the request at work, over already unless the server is stopping, and sends its answer and
## the pushes that came of it.
func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	var request := _running
	_running = null
	_task = -1
	if not request.admin.is_empty():
		var args: Variant = request.admin.get("args")
		request.answer = JSON.stringify(admin.call(str(request.admin.get("call")), args if typeof(args) == TYPE_DICTIONARY else {}))
	if request.answer == "":
		# What it changed could not be written, so nobody may be told: no answer is one that may have worked, and what
		# there is to push waits with the host until a write has it.
		var missed := _host.hold_pushes()
		for link: Link in _links:
			if missed.has(link.id):
				link.socket.close(-1)
		if request.link != null:
			request.link.socket.close(-1)
		return
	if request.link != null:
		_send(request.link, request.frame(request.answer))
		if request.opens_for != "":
			request.link.user = request.opens_for
	for push: Dictionary in _host.take_pushes():
		var is_line := push.has("session")
		var text := JSON.stringify({"message": push["message"]} if is_line else {"notice": push["notice"]})
		for link: Link in _links:
			if link.id == push["session"] if is_line else link.user == push["user_id"]:
				_send(link, text)


static func _send(link: Link, text: String) -> void:
	if link.socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		link.socket.send_text(text)
