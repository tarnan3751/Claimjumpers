class_name LoopbackBackend
extends Backend
## The interface in front of a server in another process on this machine (LoopbackServer,
## docs/reference/online.md, **The loopback server**): every call a frame on one WebSocket, its answer
## a frame back, and the server's pushes between them.
##
## The connection is made by the first call that needs one, so whoever paces the calls (OnlineClient's
## back-off) paces the attempts. When it ends, however it does, the calls sent and not answered are
## `timeout`, those not sent `offline`, and the socket is closed; the next call tries again. Answers
## come in the order the calls were made, each from pump() in a later frame than its call's.
##
## Nothing a server sends is trusted. A frame that is neither the answer to the oldest call nor a push,
## every part of it of its type, ends the connection, and that call is a `timeout`.
##
## Faults (FaultPlan) are real here: one that fails breaks the connection instead of sending, one whose
## answer is lost breaks it as the answer comes.

## How long a connection may take to open, and an answer to come (ms), before the connection is given up.
const CONNECT_MSEC := 5_000
const ANSWER_MSEC := 30_000

var faults: FaultPlan

var _url: String = ""
var _link: WebSocketPeer
var _link_since: int = 0
var _last_id: int = 0
## The calls made and not answered, oldest first; those sent stand before the others.
var _calls: Array[Call] = []
## What is known and not told yet, in the order it came.
var _news: Array[News] = []
## open_socket has been answered on this connection.
var _socket_open: bool = false
var _closed: bool = false


class Call:
	signal done(result: BackendResult)

	var id: int = 0
	var text: String = ""
	var opens_socket: bool = false
	## The frame it was made in, when it is to be sent (pump's clock, ms) and what becomes of it.
	var made_frame: int = 0
	var due: int = 0
	var outcome: FaultPlan.Outcome = FaultPlan.Outcome.NONE
	## When it was sent; -1 before.
	var sent_at: int = -1


## A call's result, or a push, a notice or a channel's line, or, with none of them, the connection's end.
class News:
	var call: Call
	var result: BackendResult
	var notice: Dictionary = {}
	var message: Dictionary = {}
	var reason: String = ""


func setup(url: String, fault_plan: FaultPlan) -> void:
	_url = url
	faults = fault_plan


func _process(_delta: float) -> void:
	pump(Time.get_ticks_msec(), Engine.get_process_frames())


## Moves everything on to `msec` (the engine's counter) in frame `frame`: what has come is read, what is
## due is sent, and what is known is told.
func pump(msec: int, frame: int) -> void:
	if _closed:
		return
	_read(msec)
	_send_due(msec)
	while not _closed and not _news.is_empty():
		if _news[0].call != null and _news[0].call.made_frame >= frame:
			break
		_tell(_news.pop_front())
	if _link == null and _calls.is_empty() and _news.is_empty():
		set_process(false)


## Takes the server away as this client sees it, ending the connection, or brings it back
## (FaultPlan.down).
func set_down(down: bool) -> void:
	faults.down = down
	if down:
		_drop("the server is gone")


func close() -> void:
	if _closed:
		return
	_closed = true
	_drop("closed", 1000)
	var left := _news
	_news = []
	for news: News in left:
		if news.call != null:
			news.call.done.emit(news.result)
		elif news.notice.is_empty() and news.message.is_empty() and _socket_open:
			_socket_open = false
			socket_closed.emit(news.reason)


func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE or what == NOTIFICATION_PREDELETE:
		close()


func _send(_kind: Kind, call_name: String, args: Dictionary) -> BackendResult:
	if _closed:
		return BackendResult.failure(BackendResult.OFFLINE, "closed")
	_last_id += 1
	var call := Call.new()
	call.id = _last_id
	call.text = JSON.stringify({"id": call.id, "call": call_name, "args": args, "token": token})
	call.opens_socket = call_name == "open_socket"
	call.made_frame = Engine.get_process_frames()
	call.due = Time.get_ticks_msec() + faults.latency()
	call.outcome = faults.outcome()
	_calls.append(call)
	set_process(true)
	return await call.done


func _connect(msec: int) -> void:
	_link = WebSocketPeer.new()
	_link.inbound_buffer_size = LoopbackWire.ANSWER_BYTES
	_link.outbound_buffer_size = LoopbackWire.REQUEST_BYTES
	_link_since = msec
	if _link.connect_to_url(_url) != OK:
		_drop("no connection to '%s'" % _url)


## Takes what the connection has brought, its end included.
func _read(msec: int) -> void:
	if _link == null:
		return
	_link.poll()
	while _link != null and _link.get_ready_state() == WebSocketPeer.STATE_OPEN and _link.get_available_packet_count() > 0:
		_hear(_link.get_packet())
	if _link == null:
		return
	match _link.get_ready_state():
		WebSocketPeer.STATE_CLOSED:
			_drop("the connection ended")
		WebSocketPeer.STATE_CONNECTING:
			if msec - _link_since > CONNECT_MSEC:
				_drop("no connection was made")
		WebSocketPeer.STATE_OPEN:
			if not _calls.is_empty() and _calls[0].sent_at >= 0 and msec - _calls[0].sent_at > ANSWER_MSEC:
				_drop("no answer came")


## One frame of the server's.
func _hear(bytes: PackedByteArray) -> void:
	var message := {}
	if LoopbackWire.is_text(bytes):
		message = read_json(bytes.get_string_from_utf8(), MAX_HOST_DEPTH)
	var news := News.new()
	if message.has("notice") and is_notice(message["notice"]):
		news.notice = message["notice"]
		_news.append(news)
		return
	# A refusal has a `message` too, a text, and an `ok`.
	if not message.has("ok") and is_message(message.get("message")):
		news.message = message["message"]
		_news.append(news)
		return
	news.result = BackendResult.of(message)
	if news.result == null or typeof(message.get("server_time")) != TYPE_INT or _calls.is_empty() \
			or _calls[0].sent_at < 0 or not _is_for(message.get("id"), _calls[0].id, news.result.ok):
		_drop("what the server said is not an answer")
		return
	if _calls[0].outcome == FaultPlan.Outcome.LOSE:
		_drop("a fault: the answer is lost")
		return
	news.call = _calls.pop_front()
	_news.append(news)


## Whether an answer's `id` is that of call `call_id`. A request the server could not read has none to give
## back, only a refusal, and since it answers in order that is the oldest's.
static func _is_for(id: Variant, call_id: int, ok: bool) -> bool:
	if id == null:
		return not ok
	return typeof(id) == TYPE_INT and id == call_id


## Sends what is due, one frame after the other has left.
func _send_due(msec: int) -> void:
	for call: Call in _calls.duplicate():
		if call.sent_at >= 0:
			continue
		if call.due > msec:
			return
		if faults.down or call.outcome == FaultPlan.Outcome.FAIL:
			# The connection's end is told before the call's, as when it breaks by itself.
			_drop("a fault: the server was not reached")
			return
		if call.text.to_utf8_buffer().size() > LoopbackWire.REQUEST_BYTES:
			_fail(call, BackendResult.TOO_LARGE, "over %d bytes" % LoopbackWire.REQUEST_BYTES)
			continue
		if _link == null:
			_connect(msec)
		if _link == null or _link.get_ready_state() != WebSocketPeer.STATE_OPEN \
				or _link.get_current_outbound_buffered_amount() > 0:
			return
		call.sent_at = msec
		if _link.send_text(call.text) != OK:
			_drop("the connection broke")
			return


func _fail(call: Call, code: String, reason: String) -> void:
	_calls.erase(call)
	var news := News.new()
	news.call = call
	news.result = BackendResult.failure(code, reason)
	_news.append(news)


## Ends the connection, if there is one, and with it every call that waits. At once, telling the server
## nothing, but with a `code`.
func _drop(reason: String, code: int = -1) -> void:
	if _link != null:
		_link.close(code)
		_link.poll()
		_link = null
		var news := News.new()
		news.reason = reason
		_news.append(news)
	for call: Call in _calls.duplicate():
		_fail(call, BackendResult.TIMEOUT if call.sent_at >= 0 else BackendResult.OFFLINE, reason)


func _tell(news: News) -> void:
	if news.call != null:
		if news.call.opens_socket and news.result.ok:
			_socket_open = true
			socket_opened.emit()
		news.call.done.emit(news.result)
	elif not news.notice.is_empty():
		if _socket_open:
			notification_received.emit(news.notice)
	elif not news.message.is_empty():
		if _socket_open:
			message_received.emit(news.message)
	elif _socket_open:
		_socket_open = false
		socket_closed.emit(news.reason)
