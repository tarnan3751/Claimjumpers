extends RefCounted
## A LoopbackServer behind a real socket in the test's own process, and clients of it: the runner has
## no frames, so both ends are pumped here. The port is one the system finds free. Use with:
## const Loopback := preload("res://test/support/loopback.gd")

const World := preload("res://test/support/online_world.gd")
## How long a test waits for anything (tries of 1 ms), and a frame no call was made in.
const TRIES := 10_000
const NEXT_FRAME := 1 << 40
## A client's opening of a WebSocket, as bytes.
const OPENING := "GET / HTTP/1.1\r\nHost: 127.0.0.1\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n" \
	+ "Sec-WebSocket-Key: dGhlIHNhbXBsZSBub25jZQ==\r\nSec-WebSocket-Version: 13\r\n\r\n"

var server: LoopbackServer
var at: int = 1_000_000
var clients: Array[LoopbackBackend] = []
## Added to the engine's counter for the server, to run its deadlines out.
var later: int = 0
## Whether the server starts among simulated players.
var bots: bool = false
var _path: String
var _port: int = 0


func _init(path: String = "", with_bots: bool = false) -> void:
	_path = path
	bots = with_bots
	start()


## Starts the server, on the port it had if it was stopped.
func start() -> void:
	server = LoopbackServer.new()
	var problem := server.open(_path, func() -> int: return at, World.online_catalog(), bots)
	assert(problem == "", problem)
	server.add_rpc("echo", func(_user: String, body: Dictionary, _at: int) -> Dictionary: return OnlineHost.success(body))
	var error := server.listen(_port)
	assert(error == OK, error_string(error))
	_port = server.port()


func url() -> String:
	return "%s%d" % [LoopbackWire.URL_START, _port]


func client(faults: FaultPlan = FaultPlan.new()) -> LoopbackBackend:
	var made := LoopbackBackend.new()
	made.setup(url(), faults)
	clients.append(made)
	return made


func pump(frame: int = NEXT_FRAME) -> void:
	if server != null:
		server.pump(Time.get_ticks_msec() + later)
	for backend: LoopbackBackend in clients:
		backend.pump(Time.get_ticks_msec(), frame)


## Pumps until `done` says so; whether it did.
func settle(done: Callable) -> bool:
	for i: int in TRIES:
		if done.call():
			return true
		pump()
		OS.delay_msec(1)
	return done.call()


## Runs a call of a client's to its answer; null when none came.
func run(call: Callable) -> BackendResult:
	var box: Array[BackendResult] = []
	begin(call, box)
	settle(func() -> bool: return not box.is_empty())
	return box[0] if not box.is_empty() else null


## Makes a call whose answer goes into `box`.
static func begin(call: Callable, box: Array[BackendResult]) -> void:
	var result: BackendResult = await call.call()
	box.append(result)


## Signs a device in and gives the client its token; the user id.
func sign_in(backend: LoopbackBackend, device: String = "device-number-one") -> String:
	var result := run(backend.authenticate.bind(device))
	backend.token = str(result.payload.get("token", ""))
	return str(result.payload.get("user_id", ""))


## A bare connection, for sending what no client would; with `opened`, a WebSocket already.
func stranger(opened: bool = true) -> StreamPeerTCP:
	var stream := StreamPeerTCP.new()
	stream.connect_to_host(LoopbackWire.HOST, _port)
	settle(func() -> bool:
		stream.poll()
		return stream.get_status() == StreamPeerTCP.STATUS_CONNECTED)
	if opened:
		send(stream, OPENING.to_ascii_buffer())
		settle(func() -> bool: return stream.get_available_bytes() > 0)
		stream.get_data(stream.get_available_bytes())
	return stream


## Sends all of `bytes`, the server reading meanwhile, unless the connection ends first.
func send(stream: StreamPeerTCP, bytes: PackedByteArray) -> void:
	# In a list, since a function holds a copy of what is no object.
	var left: Array[PackedByteArray] = [bytes]
	settle(func() -> bool:
		stream.poll()
		if stream.get_status() != StreamPeerTCP.STATUS_CONNECTED or left[0].is_empty():
			return true
		left[0] = left[0].slice(stream.put_partial_data(left[0])[1])
		return left[0].is_empty())


## The next frame a stranger is sent, as text without its head; "" when none comes.
func hear(stream: StreamPeerTCP) -> String:
	if not settle(func() -> bool: return stream.poll() == OK and stream.get_available_bytes() >= 2):
		return ""
	stream.get_u8()
	stream.big_endian = true
	var size := stream.get_u8()
	if size == 126:
		size = stream.get_u16()
	return stream.get_utf8_string(size)


## Whether the server has ended a connection, or does while it is waited for.
func is_ended(stream: StreamPeerTCP) -> bool:
	return settle(func() -> bool:
		stream.poll()
		if stream.get_status() == StreamPeerTCP.STATUS_CONNECTED and stream.get_available_bytes() > 0:
			stream.get_data(stream.get_available_bytes())
		return stream.get_status() != StreamPeerTCP.STATUS_CONNECTED)


## A client's frame: 1 for text, 2 for bytes, 9 for a ping. Its mask is of noughts, which changes nothing.
static func frame(kind: int, body: PackedByteArray) -> PackedByteArray:
	var head := PackedByteArray([0x80 | kind])
	if body.size() < 126:
		head.append(0x80 | body.size())
	elif body.size() < 1 << 16:
		head.append_array([0x80 | 126, body.size() >> 8, body.size() & 0xFF])
	else:
		head.append(0x80 | 127)
		for i: int in 8:
			head.append(body.size() >> (56 - 8 * i) & 0xFF)
	head.append_array([0, 0, 0, 0])
	head.append_array(body)
	return head


## Ends it all, the clients first.
func stop() -> void:
	for backend: LoopbackBackend in clients:
		backend.free()
	clients.clear()
	if server != null:
		server.stop()
		server = null
