extends RefCounted
## Drives a LocalBackend from a test: the runner has no frames, so its queue is pumped here. Use
## with: const Net := preload("res://test/support/net.gd")

## Long past any latency a test sets (ms), a frame no call was made in, and how long a test waits for a
## task (tries of 1 ms).
const LATER := 60_000
const TRIES := 5000
const NEXT_FRAME := 1 << 40

## The server's clock, which a test moves by hand.
var at: int = 1_000_000


func clock() -> int:
	return at


## A backend with no faults and no file, not in a tree: the test frees it.
func backend(path: String = "", faults: FaultPlan = FaultPlan.new()) -> LocalBackend:
	var made := LocalBackend.new()
	made.setup(path, clock, faults)
	return made


## Runs a call to its answer; null when none came. `call` is a Callable giving a BackendResult.
static func run(target: LocalBackend, call: Callable) -> BackendResult:
	var box: Array[BackendResult] = []
	start(call, box)
	settle(target, func() -> bool: return not box.is_empty())
	return box[0] if not box.is_empty() else null


## Starts a call whose answer goes into `box`.
static func start(call: Callable, box: Array[BackendResult]) -> void:
	var result: BackendResult = await call.call()
	box.append(result)


## Pumps until `done` says so, at `later` ms from now and in `frame`.
static func settle(target: LocalBackend, done: Callable, later: int = LATER, frame: int = NEXT_FRAME) -> void:
	for i: int in TRIES:
		if done.call():
			return
		target.pump(Time.get_ticks_msec() + later, frame)
		OS.delay_msec(1)


## Signs a device in and gives the backend its token; the user id.
static func sign_in(target: LocalBackend, device: String = "device-number-one") -> String:
	var result := run(target, target.authenticate.bind(device))
	target.token = str(result.payload.get("token", ""))
	return str(result.payload.get("user_id", ""))
