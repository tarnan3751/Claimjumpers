class_name OnlineDonations
extends RefCounted
## The units members of the player's alliance ask for and give, as the game sees them (docs/reference/online.md,
## **Units given, as the client carries them**): the part of OnlineClient that holds them (OnlineClient.donations),
## and like it awaited by nobody. requests() is what is asked for, and `changed` says when that is not what it was.
##
## The requests are read as a session starts, as the player's alliance is another, and whenever the alliance's room
## tells of one or of a gift (heard): what a line says is never taken for what is so.
##
## **Units on their way.** From give() until the server has answered and the base has the event, the units are still
## in the army here and may be the receiver's already, so OnlineClient.committed() counts them and no battle takes
## them. They are noted in the device's file before the gift is sent. An answer that never came leaves them so until
## the base is next in step: by then it has the event, or there was no gift and will be none, since a gift names the
## stored base it is out of (`rev`), and bringing the base in step has moved that on.

signal changed
## What the player asked for is done, or was refused for `reason`: `action` is "ask" or "give".
signal done(action: String)
signal failed(action: String, reason: String)

## Another gift of the player's has not been answered yet.
const ERR_GIVING := "gift_on_its_way"
## The units are in a battle that is being fought here.
const ERR_IN_BATTLE := "units_in_battle"

## The units of the army that are in a battle fought here which the server knows nothing of, an expedition's:
## in_battle() -> {unit: count}, {} for none. They may be spent as it ends, so they are not to give; the game sets it.
var in_battle: Callable

var _client: OnlineClient
var _alliance_id: String = ""
var _requests: Array = []
var _ask_at: int = 0
## The requests are to be read.
var _behind: bool = false
## The gift on its way: {} or {"units", "sent": whether the server may have it}.
var _gift: Dictionary = {}


func _init(client: OnlineClient) -> void:
	_client = client


func listen(backend: Backend) -> void:
	backend.socket_opened.connect(func() -> void: _behind = true)


# --- What a screen reads and asks -----------------------------------------------------

## The alliance's requests that are open, the oldest first: [{"user_id", "name", "asked_at", "until", "room",
## "given", "mine": what this player gave}, ...], the player's own with "gifts", who gave what.
func requests() -> Array:
	return _requests.filter(func(request: Dictionary) -> bool: return request["until"] > _client._time.now())


## When the player may ask again, unix time.
func ask_at() -> int:
	return _ask_at


## Asks the alliance for units, the base sent first so the server knows the Beacon and what it holds.
func ask() -> void:
	_client._run(_ask)


## Gives `units` ({unit: count}) out of the army for the request `user_id` made at `asked_at`, the base sent first.
func give(user_id: String, asked_at: int, units: Dictionary) -> void:
	if not _gift.is_empty():
		failed.emit("give", ERR_GIVING)
		return
	var fighting: Dictionary = in_battle.call() if in_battle.is_valid() else {}
	var army := (_client._base.call() as BaseState).army
	for unit: Variant in units:
		if int(fighting.get(unit, 0)) > 0 and int(units[unit]) + int(fighting[unit]) > int(army.get(unit, 0)):
			failed.emit("give", ERR_IN_BATTLE)
			return
	# A battle that begins from here on finds them out (committed).
	_gift = {"units": units.duplicate(), "sent": false}
	_client._run(_give.bind(user_id, asked_at, _gift))


## Reads the requests again.
func refresh() -> void:
	_behind = true
	_client._run(_nothing)


# --- For the client ---------------------------------------------------------------------

## The player's alliance is `alliance_id`, "" for none.
func belong(alliance_id: String) -> void:
	if alliance_id == _alliance_id:
		return
	_alliance_id = alliance_id
	_requests = []
	_behind = true
	changed.emit()


## Whether the requests are to be read now (follow).
func is_behind() -> bool:
	return _behind and _alliance_id != "" and _client._unready() == ""


func follow() -> void:
	_behind = false
	var result := await _client._call_rpc("units_requests", {}, OnlineClient.TRIES)
	if result.ok:
		_requests = result.payload["requests"]
		_ask_at = result.payload["ask_at"]
		changed.emit()


## The room has just told of a request or a gift. Units given to this player are an event of their base's, which the
## next beat brings.
func heard() -> void:
	_behind = true
	_client.wake()


## The units on their way to somebody, which the base still shows.
func on_their_way() -> Dictionary:
	return _gift.get("units", {})


## The base is in step: whatever became of a gift that was sent, the base shows it.
func in_step() -> void:
	if _gift.get("sent", false):
		let_go()


## Nothing is on its way any more: the base shows it, or it is no base of the server's now.
func let_go() -> void:
	var was_sent: bool = _gift.get("sent", false)
	_gift = {}
	if was_sent:
		_client._write_device()


## The device's file has `gift`, whatever it is.
func load_gift(gift: Variant) -> void:
	if OnlineShapes.fits(gift, {"units": OnlineShapes.AMOUNTS}):
		_gift = {"units": gift["units"], "sent": true}


## What the device's file is to have, {} for nothing.
func kept_gift() -> Dictionary:
	return {"units": _gift["units"]} if _gift.get("sent", false) else {}


# --- The calls ----------------------------------------------------------------------------

func _nothing() -> void:
	pass


func _in_step() -> String:
	var reason := _client._unready()
	if reason == "":
		_client._dirty = true
		reason = await _client._sync()
	return reason


func _ask() -> void:
	var reason := await _in_step()
	if reason == "":
		var result := await _client._change("units_ask", {})
		if result.ok:
			_ask_at = result.payload["ask_at"]
			_take(result.payload["request"])
			done.emit("ask")
			return
		reason = OnlineClient._reason(result)
		_behind = true
	failed.emit("ask", reason)


## `gift` is the one asked for with this call, which stands while it is `_gift`: another base may take this one's place
## as it waits, and another gift be asked for after that.
func _give(user_id: String, asked_at: int, gift: Dictionary) -> void:
	var result: BackendResult = null
	for i: int in 2:
		var reason := AttackRules.ERR_ATTACKING if _client.is_attacking() else await _in_step()
		if not is_same(_gift, gift):
			reason = OnlineApi.TAKEN_OVER
		elif reason != "":
			_gift = {}
		if reason != "":
			failed.emit("give", reason)
			return
		gift["sent"] = true
		_client._write_device()
		result = await _client._change("units_give", {"user_id": user_id, "asked_at": asked_at, "units": gift["units"], "rev": _client._rev})
		if result.code != BackendResult.REJECTED or result.message != AllianceRules.ERR_MOVED_ON or not is_same(_gift, gift):
			break
		# Something reached the stored base since it was brought in step, a gift to this player perhaps: refused, and
		# asked for once more of the base as it is then.
		gift["sent"] = false
	if not is_same(_gift, gift):
		# What it did is a base's that is not here any more.
		failed.emit("give", OnlineApi.TAKEN_OVER)
		return
	if result.ok:
		_client._apply(result.payload["events"])
		let_go()
		_take(result.payload["request"])
		done.emit("give")
		if _client._dirty:
			await _client._sync()
		return
	_behind = true
	# Refused, perhaps because an earlier one was taken and nobody heard, or not heard of at all: the base says, once
	# it is in step. It is sent for that whether it changed or not, so that the stored one moves on (`rev`) and a gift
	# still on its way somewhere is refused when it gets there.
	_client._dirty = true
	if not _client._is_unheard(result) and _client._unready() == "":
		await _client._sync()
	failed.emit("give", OnlineClient._reason(result))


## A request as it is now, in the place of what was held of that member's.
func _take(request: Dictionary) -> void:
	_requests = _requests.filter(func(held: Dictionary) -> bool: return held["user_id"] != request["user_id"])
	if int(request["given"]) < int(request["room"]):
		_requests.append(request)
		_requests.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return a["asked_at"] < b["asked_at"] or a["asked_at"] == b["asked_at"] and a["user_id"] < b["user_id"])
	changed.emit()
