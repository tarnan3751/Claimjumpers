class_name OnlineChat
extends RefCounted
## The player's alliance's chat, as the game sees it (docs/reference/online.md, **The chat, as the client carries
## it**): the part of OnlineClient that holds it (OnlineClient.chat), and like it awaited by nobody. What is said
## is in lines() and `changed` says when that is not what it was.
##
## **The room is kept while there is a session.** Whenever a socket has opened, or the player's alliance is
## another, it is joined and then its newest lines are asked for, in that order, so a line is either among them or
## comes live, and is held once by its sender and id. When none of those that came was held before the room was last
## left (_whole), there may be lines between that nobody asked for, so the newest CHAT_KEPT are taken in the place of
## all of them. A line heard live since the join says nothing of that: it is among the newest whatever was missed.
## Until the lines have come the room is not open. A server that answers, and not with them, is asked again at the
## next beat, which comes sooner for it: after RETRY_SECONDS, twice as long each time.
##
## **A line of the player's** is here at once as `sending`. It is tried OnlineClient.TRIES times with the one id, by
## which the server knows it again, and is then `failed` with the reason, for the player to send again or drop: one
## that failed with `timeout` may have been sent after all, and when it turns up among the room's lines it takes
## the failed one's place.
##
## Nothing a server sends is believed: a line is of the shape its kind has, and of a kind its sender may send
## (ChatRules.is_line), or it is none. It costs nothing a frame.

## The lines, how many are unread, or whether the room is open, are not what they were.
signal changed
## A line of the player's could not be sent.
signal line_failed(key: String, reason: String)

## A line's `state`: said; on its way; not sent.
const SAID := ""
const SENDING := "sending"
const FAILED := "failed"
## Why a line failed that was never sent: the server answers, and does not give the room. It can be sent again.
const ERR_NOT_OPEN := "chat_not_open"
## How many of the newest lines are asked for when some are held: a socket is seldom gone for more.
const CATCH_UP := 25
## The first wait before a room that a server would not give is asked for again.
const RETRY_SECONDS := 2

var _client: OnlineClient
var _alliance_id: String = ""
## The channel joined on this socket, "" for none; whether it is to be joined and its lines asked for; whether that
## waits for the next beat, and for how long at most, 0 when nothing was refused.
var _channel: String = ""
var _behind: bool = false
var _put_off: bool = false
var _retry_seconds: int = 0
## The ids of the lines held when the room was last left, among which none was missing: what a page has to hold one
## of to join on to them.
var _whole: Dictionary[String, bool] = {}
## Whether the room was open when `changed` last said anything.
var _told_open: bool = false
## The tries in a row at coming into the room that nobody answered.
var _unheard: int = 0
## The room's lines, oldest first, and the player's that are not among them, in the order written (_line).
var _said: Array[Dictionary] = []
var _unsaid: Array[Dictionary] = []
## How far the player has read: {"alliance_id", "usec", "message_id"}, in the device's file.
var _read: Dictionary = {}
var _written: int = 0
## Unique to this run, so no line has the id of an earlier one's.
var _run_id: String = Crypto.new().generate_random_bytes(8).hex_encode()


func _init(client: OnlineClient) -> void:
	_client = client


func listen(backend: Backend) -> void:
	backend.message_received.connect(_hear)
	backend.socket_opened.connect(func() -> void: _come_in())
	backend.socket_closed.connect(func(_reason: String) -> void: _leave())
	# A session may be lost with its socket still open.
	_client.status_changed.connect(func(_status: OnlineClient.Status) -> void: _tell_if_open_or_shut())


# --- What a screen reads and asks -----------------------------------------------------

## The room's lines as far as they are held, oldest first, then the player's that are not said yet: [{"key", which
## no other has and stays, "kind" (ChatRules), "sender_id" ("" for the server), "name", "mine", "at" (unix time),
## "state", "reason", and what the kind has: "text", or "user_id", "by" and "by_name", with "asked_at" and "room" of a
## request for units, or "asked_at" and "units" of a gift}, ...].
func lines() -> Array[Dictionary]:
	return _said + _unsaid


## Whether lines arrive as they are said, and none that was said before is still to be asked for.
func is_open() -> bool:
	return _channel != "" and not _behind and _client.is_online()


## Says `text` in the alliance's room; the line's key. "" when there is no alliance to say it in, or a room's worth
## of lines waits already. What may be said is ChatRules.check_text's to tell before.
func send(text: String) -> String:
	if _alliance_id == "" or _unsaid.size() >= OnlineApi.CHAT_KEPT:
		return ""
	_written += 1
	var key := "%s-%d" % [_run_id, _written]
	_unsaid.append({"key": key, "kind": ChatRules.SAY, "sender_id": _client.session.user_id, "name": _client.session.username,
		"mine": true, "at": _client._time.now(), "state": SENDING, "reason": "", "text": ChatRules.cleaned(text)})
	_tell()
	_client._run(_send.bind(key))
	return key


## Tries a line that failed again, as the same line.
func send_again(key: String) -> void:
	var line := _unsaid_line(key)
	if line.get("state") == FAILED:
		line["state"] = SENDING
		line["reason"] = ""
		_tell()
		_client._run(_send.bind(key))


## Lets go of a line that failed.
func drop(key: String) -> void:
	var line := _unsaid_line(key)
	if line.get("state") == FAILED:
		_unsaid.erase(line)
		_tell()


## How many lines of other members' the player has not read, of those held; what the server says does not count.
func unread() -> int:
	return _said.filter(func(line: Dictionary) -> bool:
		return not line["mine"] and line["sender_id"] != "" and _is_after(line, _read)).size()


## The player has read every line there is, which the device remembers.
func mark_read() -> void:
	if not _said.is_empty() and _is_after(_said[-1], _read):
		_read_to_the_end()
		_tell()


# --- For the client ---------------------------------------------------------------------

## The player's alliance is `alliance_id`, "" for none: another one's lines are nobody's here any more.
func belong(alliance_id: String) -> void:
	if alliance_id == _alliance_id:
		return
	_alliance_id = alliance_id
	_channel = ""
	_said.clear()
	_unsaid.clear()
	_whole.clear()
	_behind = true
	_put_off = false
	_tell()


## The player has been out of the alliance and in again, perhaps with nothing else to show it: the server took them
## out of the room, and tells nobody.
func come_in_again() -> void:
	_come_in()


## Whether the room is to be come into now (follow).
func is_behind() -> bool:
	return _behind and not _put_off and _alliance_id != "" and _client._unready() == ""


## A beat has come: what was put off may be tried once more.
func try_again() -> void:
	_put_off = false


## In how many seconds the room wants the next beat, 0 when it waits for none.
func wanted_in() -> int:
	return _retry_seconds if _put_off else 0


## Joins the room and brings its lines up to date. When nobody answers it is tried again at once (is_behind), and
## after OnlineClient.TRIES in a row the server is gone; an answer that is not the room puts it off.
func follow() -> void:
	var joined := await _client._backend.join_channel(ChatRules.room_of(_alliance_id))
	if joined.ok and typeof(joined.payload.get("channel_id")) != TYPE_STRING:
		joined = BackendResult.failure(BackendResult.INTERNAL, "that is no channel")
	if not joined.ok:
		_not_followed(joined)
		return
	_channel = joined.payload["channel_id"]
	await _list(CATCH_UP if not _whole.is_empty() else OnlineApi.CHAT_KEPT)


## The device's file has `read` of what the player has read.
func load_read(read: Variant) -> void:
	if OnlineShapes.fits(read, OnlineShapes.CHAT_READ):
		_read = read


func kept_read() -> Dictionary:
	return _read


# --- The room -----------------------------------------------------------------------------

func _come_in() -> void:
	if not _behind:
		_whole.clear()
		for line: Dictionary in _said:
			_whole[line["message_id"]] = true
		_behind = true
		_tell_if_open_or_shut()
	_put_off = false


## The socket is gone, and the room with it.
func _leave() -> void:
	_channel = ""
	_tell_if_open_or_shut()


func _tell() -> void:
	_told_open = is_open()
	changed.emit()


## Whatever may have opened the room or shut it calls this, in whatever order the client's own parts hear of it.
func _tell_if_open_or_shut() -> void:
	if is_open() != _told_open:
		_tell()


func _not_followed(result: BackendResult) -> void:
	if not _client._is_unheard(result):
		_put_off = true
		_retry_seconds = clampi(_retry_seconds * 2, RETRY_SECONDS, OnlineClient.BEAT_SECONDS)
		return
	_unheard += 1
	if _unheard >= OnlineClient.TRIES:
		_unheard = 0
		_client._lose_session()


## Takes the room's newest `limit` lines, and the room is open.
func _list(limit: int) -> void:
	var result := await _client._called(_client._backend.list_messages.bind(_channel, limit))
	if result.ok and typeof(result.payload.get("messages")) != TYPE_ARRAY:
		result = BackendResult.failure(BackendResult.INTERNAL, "that is no page of a channel")
	if not result.ok:
		_not_followed(result)
		return
	var page: Array = result.payload["messages"].slice(0, limit)
	# One that is none of the room's is passed over, as it is live, and the others are as good as they were.
	var good := page.filter(_is_of_the_room)
	if good.is_empty() and not page.is_empty():
		_not_followed(BackendResult.failure(BackendResult.INTERNAL, "a page with nothing of the channel in it"))
		return
	var joins_on := good.any(func(message: Dictionary) -> bool: return _whole.has(message["message_id"]))
	if limit < OnlineApi.CHAT_KEPT and page.size() == limit and not joins_on:
		await _list(OnlineApi.CHAT_KEPT)
		return
	var is_first: bool = _read.get("alliance_id") != _alliance_id
	if not good.is_empty() and not joins_on:
		# What is older than all of these has a hole after it.
		var oldest := {"usec": good[-1]["create_usec"], "message_id": good[-1]["message_id"]}
		_said = _said.filter(_is_after.bind(oldest))
	for message: Dictionary in good:
		_take(message)
	if is_first:
		# What was said before the player came is not news to them.
		_read_to_the_end()
	_behind = false
	_unheard = 0
	_retry_seconds = 0
	_tell()


func _hear(message: Dictionary) -> void:
	if _take(message):
		if message["content"]["kind"] in OnlineShapes.UNIT_LINES:
			_client.donations.heard()
		_tell()


## Holds a line of the room where it belongs; whether it is one and was not held. The one way in for every line,
## live, listed or answered.
func _take(message: Dictionary) -> bool:
	var line := _line(message)
	if line.is_empty():
		return false
	for held: Dictionary in _said:
		# The server may keep twice what was sent twice.
		if held["message_id"] == line["message_id"] or held["key"] == line["key"]:
			return false
	if line["mine"]:
		_unsaid.erase(_unsaid_line(line["key"]))
	var place := _said.size()
	while place > 0 and _is_after(_said[place - 1], line):
		place -= 1
	_said.insert(place, line)
	if _said.size() > OnlineApi.CHAT_KEPT:
		_said.remove_at(0)
	return true


## Whether `message`, of any type, is a channel's line and of the room joined, whoever sent it and whatever it says.
func _is_of_the_room(message: Variant) -> bool:
	return Backend.is_message(message) and message["channel_id"] == _channel


## A message as lines() gives it, {} for one that is no line of this room, whatever it is instead. The key is made of
## its sender and their id for it, so nobody's line can pass for another's; the player's own is the id alone, as it
## was when it was written.
func _line(message: Variant) -> Dictionary:
	if not _is_of_the_room(message):
		return {}
	var sender: String = message["sender_id"]
	var content: Dictionary = message["content"]
	if not ChatRules.is_line(sender, content) or not OnlineShapes.fits(content, OnlineShapes.LINES[sender != ""]):
		return {}
	var mine := sender == _client.session.user_id
	var line := {"key": message["message_id"], "kind": content["kind"], "sender_id": sender, "name": message["username"], "mine": mine,
		"at": int(message["create_usec"]) / 1_000_000, "state": SAID, "reason": "", "usec": message["create_usec"],
		"message_id": message["message_id"]}
	if sender == "":
		var more: Dictionary = OnlineShapes.UNIT_LINES.get(content["kind"], {})
		if not OnlineShapes.fits(content, more):
			return {}
		for part: String in more:
			line[part] = content[part]
		line.merge({"user_id": content["user_id"], "name": content["name"], "by": content.get("by", ""), "by_name": content.get("by_name", "")}, true)
		return line
	if not ChatRules.is_id(content["id"]) or (content["text"] as String).length() > Catalog.MAX_CHAT_LINE:
		return {}
	line["key"] = content["id"] if mine else "%s:%s" % [sender, content["id"]]
	line["text"] = content["text"]
	return line


## Whether a line comes after `other`, a line or how far was read ({} for nothing).
static func _is_after(line: Dictionary, other: Dictionary) -> bool:
	var usec: int = other.get("usec", 0)
	return line["usec"] > usec or line["usec"] == usec and line["message_id"] > str(other.get("message_id", ""))


func _read_to_the_end() -> void:
	var last := _said[-1] if not _said.is_empty() else {"usec": 0, "message_id": ""}
	_read = {"alliance_id": _alliance_id, "usec": last["usec"], "message_id": last["message_id"]}
	# Written with whatever else the device's file is behind by, no more than once a second.
	_client._unwritten = true


# --- The player's lines -------------------------------------------------------------------

## The player's line `key` that is not said yet, {} for none.
func _unsaid_line(key: String) -> Dictionary:
	for line: Dictionary in _unsaid:
		if line["key"] == key:
			return line
	return {}


func _send(key: String) -> void:
	var tries := 0
	var reason := ""
	# The server has it: only the room's lines are still to show it.
	var is_there := false
	# Somebody has something to say: a room that was put off is tried now.
	try_again()
	while true:
		if _client._socket_lost:
			await _client._open_socket_again()
		if is_behind():
			await follow()
			# Nobody answered: is_behind still, or the session is over.
			if _client._socket_lost or is_behind():
				continue
		var line := _unsaid_line(key)
		if line.get("state") != SENDING:
			# The room has it, or the alliance is another by now.
			return
		reason = _client._unready()
		if reason == "" and _behind:
			reason = ERR_NOT_OPEN
		if reason != "":
			break
		if is_there:
			_unsaid.erase(line)
			_tell()
			return
		tries += 1
		var content := {"kind": ChatRules.SAY, "id": key, "text": line["text"]}
		var result := await _client._backend.send_message(_channel, content)
		var said := {"channel_id": _channel, "message_id": result.payload.get("message_id"), "sender_id": line["sender_id"],
			"username": line["name"], "content": content, "create_usec": result.payload.get("create_usec")}
		if result.ok and Backend.is_message(said):
			_take(said)
			# It is said, whether or not it was held already.
			_unsaid.erase(_unsaid_line(key))
			_tell()
			return
		reason = _client._reason(result) if not result.ok else BackendResult.INTERNAL
		if result.code == BackendResult.REJECTED and reason == ChatRules.ERR_SENT:
			# An earlier try got there, and nobody heard so: its place is among the room's lines.
			is_there = true
			_come_in()
			continue
		if result.code == BackendResult.INVALID:
			# Not in the room, whatever it was that took the player out of it.
			_come_in()
		elif not _client._is_unheard(result):
			if reason == AllianceRules.ERR_NOT_MEMBER:
				_client.wake()
			break
		if tries >= OnlineClient.TRIES:
			if _client._is_unheard(result):
				_client._lose_session()
			break
	var failed := _unsaid_line(key)
	if not failed.is_empty():
		failed["state"] = FAILED
		failed["reason"] = reason
		_tell()
		line_failed.emit(key, reason)
