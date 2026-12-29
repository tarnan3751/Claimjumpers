class_name OnlineWars
extends RefCounted
## The wars of the player's alliance, as the game sees them (docs/reference/online.md): the part of OnlineClient that holds
## them (OnlineClient.wars), and like it awaited by nobody. state() is how things stand (OnlineShapes.WAR_STATE), and
## `changed` says when that is not what it was. A war's base is scouted and attacked by OnlineClient.scout and
## begin_attack, with the war's id.
##
## It is read as a session starts, as the player's alliance is another, when the server says that it changed (heard), after
## an attack in it, after a refusal, and when a sync brings another `mark` than the one held (follows): what
## simulated players do is worked out as somebody looks, and nobody is told.

signal changed
## What the player asked for is done, or was refused for `reason`: `action` is "start", "cancel" or "skip". "get", which is
## never done but `changed`, fails when the state could not be read.
signal done(action: String)
signal failed(action: String, reason: String)

var _client: OnlineClient
var _alliance_id: String = ""
var _state: Dictionary = {}
## The state is to be read.
var _behind: bool = false


func _init(client: OnlineClient) -> void:
	_client = client


func listen(backend: Backend) -> void:
	backend.socket_opened.connect(func() -> void: _behind = true)


# --- What a screen reads and asks -----------------------------------------------------

## How the player's alliance stands with wars, as last read; {} in no alliance and before it was.
func state() -> Dictionary:
	return _state


## Looks for a war of `size` members a side.
func start(size: int) -> void:
	_client._run(_act.bind("start", {"size": size}))


## Ends the search.
func cancel() -> void:
	_client._run(_act.bind("cancel", {}))


## Reads the state again.
func refresh() -> void:
	_behind = true
	_client._run(_nothing)


## Has the in-process fake answer the search or move the war to its next phase at once, the base sent first so that it is the
## one a battle freezes: for whoever is building the game.
func skip() -> void:
	_client._run(_skip)


# --- For the client ---------------------------------------------------------------------

## The player's alliance is `alliance_id`, "" for none.
func belong(alliance_id: String) -> void:
	if alliance_id == _alliance_id:
		return
	_alliance_id = alliance_id
	_behind = true
	_take({})


## Whether the state is to be read now (follow).
func is_behind() -> bool:
	return _behind and _alliance_id != "" and _client._unready() == ""


func follow() -> void:
	_behind = false
	var result := await _client._call_rpc("war_get", {}, OnlineClient.TRIES)
	if result.ok:
		_take(result.payload)
	else:
		failed.emit("get", OnlineClient._reason(result))


## The server says that the war of `alliance_id` has changed.
func heard(alliance_id: String) -> void:
	if alliance_id == _alliance_id and alliance_id != "":
		refresh()


## A sync says that the state's mark is `mark`.
func follows(mark: String) -> void:
	_behind = _behind or mark != _state.get("mark", "")


# --- The calls ----------------------------------------------------------------------------

func _nothing() -> void:
	pass


func _act(action: String, body: Dictionary) -> void:
	var reason := _client._unready()
	if reason == "":
		var asked_in := _alliance_id
		var result := await _client._change("war_" + action, body)
		if result.ok:
			if asked_in == _alliance_id:
				_take(result.payload)
			done.emit(action)
			return
		reason = OnlineClient._reason(result)
		# What is shown may be why, or an earlier try took effect with its answers lost.
		_behind = true
	failed.emit(action, reason)


func _skip() -> void:
	var reason := _client._unready()
	if reason == "":
		_client._dirty = true
		reason = await _client._sync()
	if reason == "":
		var result := await _client._backend.skip_war()
		_behind = true
		if result.ok:
			done.emit("skip")
			return
		reason = OnlineClient._reason(result)
	failed.emit("skip", reason)


func _take(state_now: Dictionary) -> void:
	# Every answer has the server's time, which is nothing new about a war.
	state_now.erase("server_time")
	if state_now != _state:
		_state = state_now
		changed.emit()
