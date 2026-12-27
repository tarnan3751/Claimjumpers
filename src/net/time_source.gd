class_name TimeSource
extends RefCounted
## The game's one clock, in unix seconds (docs/reference/online.md, **Time**). main hands `now` to
## everything that needs the time; nothing else in the game reads a clock of the day.
##
## In a session it is the server's: the last server time heard plus the time run since by the
## engine's own counter, so changing the device's clock does nothing. Out of one it is the device's
## clock, corrected by how far the session's was from it as the session ended, if there was one.
##
## The engine's counter may stand still while a phone sleeps, so main says when the app is paused and
## when it resumes (paused, resumed), and a session's clock is moved on by what the device's clock ran
## across the pause beyond the counter: a phone that slept wakes at the right time with or without a
## network.
##
## It never runs backwards, as BaseState.advance_to never does. A server ahead moves it forward; a
## server behind by HOLD_SECONDS or less holds it until the server catches up; behind by more, it
## holds too, and says which time the base would have to be moved back to (rebase_needed).

## The server is behind this clock by more than HOLD_SECONDS, at `server_time`: a hold would freeze
## the base for that long, so its times have to be moved back by the difference.
signal rebase_needed(server_time: int)

## The longest a base stands still while the server catches up: past what two honest clocks differ
## by, short enough to pass unseen.
const HOLD_SECONDS := 30
## The furthest a server's time may be from the device's clock and still be believed: two days, more than
## a time zone or a date set wrong. A server is one more thing that can be broken or not what it seems, and
## the base is advanced to the time it gives and saved so: one far ahead would finish every timer there
## is and leave the base standing still for years.
const BELIEVED_SECONDS := 2 * 24 * 3600

## Replaces the device's clock when set, and the server's with it: the harness's clock, which moves
## only when a scenario says.
var override: Callable

var _in_session: bool = false
## The server time last heard, and the engine's counter then (ms).
var _server_time: int = 0
var _heard_msec: int = 0
## The session's clock less the device's, as the last session ended.
var _offset: int = 0
var _last: int = 0
## While the app is paused: the counter and the device's clock as it was, or as last caught up with.
var _paused: bool = false
var _paused_msec: int = 0
var _paused_device: int = 0


func now() -> int:
	_last = maxi(_last, _reading())
	return _last


## The device's own clock (or the override): what an in-process server runs on.
func device_now() -> int:
	if override.is_valid():
		return override.call()
	return int(Time.get_unix_time_from_system())


## The base as loaded has lived until `time`. When that is later than the device's clock, one of the two
## was wrong, and only a server can say which: the clock stands there until it is caught up with, and
## the next server heard measures from it, so a base left far ahead is reported (rebase_needed).
func start_from(time: int) -> void:
	_last = maxi(_last, time)


## Every time of the base's has been moved back so that it stands at `time`: the clock goes on from
## there. The one way it ever runs backwards.
func rebased(time: int) -> void:
	_last = time


## The app is paused: the phone may sleep from here on. Said again before it has resumed, it changes
## nothing: what was slept since the first is still to be counted.
func paused() -> void:
	if not _paused:
		_begin_pause()


func _begin_pause() -> void:
	_paused = true
	_paused_msec = _counter()
	_paused_device = device_now()


func resumed() -> void:
	_catch_up()
	_paused = false


## The server's time, just heard; false, and nothing changed, when it is no time or further than
## BELIEVED_SECONDS from the device's clock as it is now. How long the base has been left does not come into
## it. The answer's way back is not counted: it is well under a second, and it can only make the clock late,
## never early.
func heard(server_time: int) -> bool:
	if override.is_valid():
		return true
	if server_time <= 0 or absi(server_time - device_now()) > BELIEVED_SECONDS:
		return false
	_last = now()
	if _paused:
		_begin_pause()
	_in_session = true
	_server_time = server_time
	_heard_msec = _counter()
	if _last - server_time > HOLD_SECONDS:
		rebase_needed.emit(server_time)
	return true


## The session is gone: the time goes on from where the session's clock stands, by the device's. How
## far apart the two are is taken now, not when the server was last heard, so a device's clock
## changed during the session moves nothing.
func session_lost() -> void:
	if not _in_session:
		return
	_offset = _reading() - device_now()
	_in_session = false


func _reading() -> int:
	if override.is_valid():
		return override.call()
	if _in_session:
		_catch_up()
		return _server_time + (_counter() - _heard_msec) / 1000
	return device_now() + _offset


## In a pause, moves a session's clock on by what the counter missed. The first reading after a sleep
## may come before the word that the app has resumed, so every reading in a pause does it. A second or
## less is only the two clocks' rounding, and is left.
func _catch_up() -> void:
	if not _paused or override.is_valid():
		return
	var device := device_now()
	var msec := _counter()
	var missed := (device - _paused_device) - (msec - _paused_msec) / 1000
	if missed > 1:
		if _in_session:
			_server_time += missed
		_paused_msec = msec
		_paused_device = device


## The engine's counter, ms.
func _counter() -> int:
	return Time.get_ticks_msec()
