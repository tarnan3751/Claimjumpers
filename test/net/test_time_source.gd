extends TestCase
## The game's clock: the server's in a session, the device's out of one, never running backwards.


## The source's time as it stands, with the seconds the test itself takes allowed for.
func _near(actual: int, expected: int, message: String) -> void:
	assert_true(actual >= expected and actual <= expected + 2, "%s: %d, expected about %d" % [message, actual, expected])


func test_the_device_clock_runs_it_with_no_server() -> void:
	var source := TimeSource.new()
	_near(source.now(), int(Time.get_unix_time_from_system()), "offline")


func test_a_server_ahead_moves_it_forward() -> void:
	var source := TimeSource.new()
	var ahead := source.now() + 5000
	source.heard(ahead)
	_near(source.now(), ahead, "in the session")
	source.session_lost()
	_near(source.now(), ahead, "the correction outlives the session")


func test_a_server_a_little_behind_holds_it() -> void:
	var source := TimeSource.new()
	var needed: Array[int] = []
	source.rebase_needed.connect(func(at: int) -> void: needed.append(at))
	var before := source.now()
	source.heard(before - TimeSource.HOLD_SECONDS + 5)
	_near(source.now(), before, "held")
	assert_true(needed.is_empty(), "a short hold needs no rebase")


func test_a_server_far_behind_is_reported_and_held() -> void:
	var source := TimeSource.new()
	var needed: Array[int] = []
	source.rebase_needed.connect(func(at: int) -> void: needed.append(at))
	var before := source.now()
	source.heard(before - 3600)
	assert_eq(needed, [before - 3600] as Array[int])
	assert_true(source.now() >= before, "it does not step back by itself")
	source.session_lost()
	assert_true(source.now() >= before, "nor when the session goes")
	source.heard(before + 100)
	_near(source.now(), before + 100, "a server that has caught up runs it again")


## A source on a device whose clock and whose engine's counter the test sets.
class SetDevice extends TimeSource:
	var device: int = 1_000_000
	var msec: int = 5000

	func _counter() -> int:
		return msec

	func device_now() -> int:
		return device


func test_a_device_clock_moved_in_a_session_moves_nothing() -> void:
	for moved: int in [86_400, -86_400]:
		var source := SetDevice.new()
		source.heard(source.device + 50)
		source.device += moved
		_near(source.now(), 1_000_050, "in the session, the device moved %d s" % moved)
		source.session_lost()
		_near(source.now(), 1_000_050, "as it is lost")
		source.device += 100
		_near(source.now(), 1_000_150, "and on from there by the device's clock")
		source.session_lost()
		_near(source.now(), 1_000_150, "losing it twice changes nothing")


const HOURS := 3600


## A source in a session with a server on the device's time.
func _in_session() -> SetDevice:
	var source := SetDevice.new()
	source.heard(source.device)
	return source


func _run(source: SetDevice, seconds: int) -> void:
	source.device += seconds
	source.msec += seconds * 1000


func test_a_phone_that_slept_wakes_at_the_right_time() -> void:
	for network: bool in [true, false]:
		var source := _in_session()
		source.paused()
		source.device += 8 * HOURS
		source.resumed()
		assert_eq(source.now(), source.device, "the counter stood still for eight hours")
		if not network:
			source.session_lost()
			assert_eq(source.now(), source.device, "and there was no server to hear")
		# A build started now, and the server heard a minute later: it has run that minute.
		var started := source.now()
		_run(source, 60)
		source.heard(source.device)
		assert_eq(source.now() - started, 60)
	# Paused twice, the sleep between.
	var twice := _in_session()
	twice.paused()
	twice.device += 8 * HOURS
	twice.paused()
	twice.resumed()
	assert_eq(twice.now(), twice.device)
	# Lost before the app hears that it has resumed.
	var early := _in_session()
	early.paused()
	early.device += 8 * HOURS
	early.session_lost()
	early.resumed()
	assert_eq(early.now(), early.device)


func test_a_sleep_is_counted_once() -> void:
	var source := _in_session()
	source.paused()
	source.device += 100
	assert_eq(source.now(), source.device, "read in the pause")
	source.device += 100
	source.heard(source.device)
	source.device += 100
	source.resumed()
	source.resumed()
	_run(source, 10)
	source.paused()
	_run(source, 50)
	source.resumed()
	assert_eq(source.now(), source.device, "a counter that ran on adds nothing, and a pause begins afresh")
	# The clocks' rounding, a second either way, never adds up.
	var rounded := _in_session()
	for i: int in 100:
		rounded.paused()
		rounded.device += 1 if i % 2 == 0 else 0
		rounded.resumed()
	assert_eq(rounded.now(), 1_000_000)


func test_a_device_clock_set_across_a_pause() -> void:
	var back := _in_session()
	back.paused()
	_run(back, 600)
	back.device -= 8 * HOURS
	back.resumed()
	assert_eq(back.now(), 1_000_600, "set back: nothing gained or lost")
	back.session_lost()
	assert_eq(back.now(), 1_000_600)
	# Set forward it cannot be told from a sleep, until the server is heard: then it holds, and says so.
	var forward := _in_session()
	var needed: Array[int] = []
	forward.rebase_needed.connect(func(at: int) -> void: needed.append(at))
	forward.paused()
	forward.device += 8 * HOURS
	forward.resumed()
	assert_eq(forward.now(), 1_000_000 + 8 * HOURS)
	forward.heard(1_000_010)
	assert_eq(needed, [1_000_010] as Array[int])
	_run(forward, 100)
	assert_eq(forward.now(), 1_000_000 + 8 * HOURS, "held, never back")


func test_a_base_ahead_of_the_clock_is_measured_from() -> void:
	# Saved on a clock an hour ahead: it stands still, and the first server heard says how far to go back.
	var source := SetDevice.new()
	var needed: Array[int] = []
	source.rebase_needed.connect(func(at: int) -> void:
		needed.append(at)
		source.rebased(at))
	source.start_from(source.device + HOURS)
	assert_eq(source.now(), 1_000_000 + HOURS)
	source.heard(1_000_000)
	assert_eq(needed, [1_000_000] as Array[int])
	_run(source, 10)
	assert_eq(source.now(), 1_000_010, "on from there")
	# One a few seconds ahead waits, and one behind changes nothing.
	source = SetDevice.new()
	source.start_from(source.device + 10)
	source.heard(source.device)
	assert_eq(source.now(), 1_000_010)
	source.start_from(5)
	assert_eq(source.now(), 1_000_010)


func test_the_override_is_the_clock_and_no_server_moves_it() -> void:
	var source := TimeSource.new()
	var at := [500]
	source.override = func() -> int: return at[0]
	assert_eq(source.now(), 500)
	assert_eq(source.device_now(), 500)
	source.heard(9000)
	source.paused()
	source.resumed()
	assert_eq(source.now(), 500)
	at[0] = 700
	assert_eq(source.now(), 700)
	at[0] = 600
	assert_eq(source.now(), 700, "never backwards")


func test_a_servers_time_is_believed_within_two_days_of_the_devices() -> void:
	var most := TimeSource.BELIEVED_SECONDS
	for off: int in [0, 1, -1, 3600, most, -most]:
		var source := SetDevice.new()
		assert_true(source.heard(source.device + off), "%+d s" % off)
		assert_eq(source.now(), source.device + maxi(off, 0))
	for given: int in [1_000_000 + most + 1, 1_000_000 - most - 1, Backend.MAX_NUMBER, 0, -1, -Backend.MAX_NUMBER]:
		for in_session: bool in [false, true]:
			var source := _in_session() if in_session else SetDevice.new()
			var asked := [0]
			source.rebase_needed.connect(func(_at: int) -> void: asked[0] += 1)
			assert_false(source.heard(given), str(given))
			_run(source, 10)
			assert_eq([source.now(), asked[0]], [1_000_010, 0], "%d: the clock goes on as it was" % given)
	# It is the device's clock now that counts, not when the base was last played.
	var away := SetDevice.new()
	away.start_from(away.device - 300 * 24 * HOURS)
	assert_true(away.heard(away.device + 5))
	assert_eq(away.now(), 1_000_005)
