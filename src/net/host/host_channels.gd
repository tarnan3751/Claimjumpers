class_name HostChannels
extends RefCounted
## The host's chat channels, by Nakama's rules for a room (docs/reference/online.md, **Channels**): a room is
## there by being joined, a connection that has joined it hears every line sent there, its own too, and what was
## sent is kept. Part of OnlineHost, and like it no Node, file or clock.
##
## **Nothing here asks who somebody is.** Anybody signed in may join any room by its name, listen hidden, send
## lines that are never kept, and list a room without joining it, as on the real server: whoever a room is for is
## the business of the hooks in front of the calls (OnlineHost.add_before), and a hook forgotten lets everybody
## in here as it would there. Arguments are checked for being what they should be, and no more.
##
## A line is {"channel_id", "message_id", "sender_id" ("" for the server), "username", "content", "create_usec"}.
## The newest OnlineApi.CHAT_KEPT of a room are kept, in the order they came: `create_usec`, unix time in
## microseconds, rises with every one. Who is in a room is not kept, since every connection ends with the host.

## A channel's type in a join: a room, and what stands for one when none is named. The others are not built.
const ROOM := 1
const ROOM_TYPES := [0, ROOM]
## The longest name of a room, in bytes.
const NAME_BYTES := 64
const _ID_START := "2..."
const _USEC := 1_000_000

## The lines kept or let go of so far, so the host knows when a request changed something.
var writes: int = 0

## Channel id -> its lines, oldest first, and the text of each in the host's file, made once.
var _lines: Dictionary[String, Array] = {}
var _texts: Dictionary[String, Array] = {}
## Channel id -> the time of its last line, kept or not.
var _last: Dictionary[String, int] = {}
## Channel id -> connection -> {"user_id", "persistence", "hidden"}.
var _present: Dictionary[String, Dictionary] = {}
var _pushes: Array[Dictionary] = []


## The channel id of the room `room`.
static func id_of(room: String) -> String:
	return _ID_START + room


## A connection comes into a room: `args` {"target" (its name), "type", "persistence", "hidden"}, the last three
## optional. One that is in it already stays as it came. {"channel_id"}.
func join(user_id: String, session: String, args: Dictionary) -> Dictionary:
	if not _is_room(args.get("target")) or typeof(args.get("type", 0)) != TYPE_INT or not ROOM_TYPES.has(args.get("type", 0)) \
			or typeof(args.get("persistence", true)) != TYPE_BOOL or typeof(args.get("hidden", false)) != TYPE_BOOL:
		return OnlineHost.failure(BackendResult.INVALID, "a room's name has 1 to %d bytes on one line" % NAME_BYTES)
	var channel_id := id_of(args["target"])
	var there: Dictionary = _present.get_or_add(channel_id, {})
	if not there.has(session):
		there[session] = {"user_id": user_id, "persistence": args.get("persistence", true), "hidden": args.get("hidden", false)}
	return OnlineHost.success({"channel_id": channel_id})


## A line from a connection in the room: `args` {"channel_id", "content" (an object)}. {"channel_id", "message_id",
## "create_usec"}.
func send(user_id: String, username: String, session: String, args: Dictionary, at: int) -> Dictionary:
	if not _is_channel(args.get("channel_id")) or typeof(args.get("content")) != TYPE_DICTIONARY:
		return OnlineHost.failure(BackendResult.INVALID, "channel_id must be a channel's and content an object")
	var there: Dictionary = _present.get(args["channel_id"], {})
	if not there.has(session):
		return OnlineHost.failure(BackendResult.INVALID, "a channel is joined before anything is sent to it")
	return write(args["channel_id"], user_id, username, args["content"], at, there[session]["persistence"])


## A room's newest lines, the newest first, joined or not: `args` {"channel_id", "limit"}. {"messages"}.
func list(args: Dictionary) -> Dictionary:
	if not _is_channel(args.get("channel_id")) or typeof(args.get("limit")) != TYPE_INT or args["limit"] < 1 \
			or args["limit"] > Backend.MAX_PAGE:
		return OnlineHost.failure(BackendResult.INVALID, "a page of a channel has 1 to %d lines" % Backend.MAX_PAGE)
	return OnlineHost.success({"messages": newest(args["channel_id"], args["limit"])})


## The server's own line, or one it sends for somebody, to everybody in the room; `sender_id` "" for the server.
func write(channel_id: String, sender_id: String, username: String, content: Dictionary, at: int,
		persistence: bool = true) -> Dictionary:
	var line := {"channel_id": channel_id, "sender_id": sender_id, "username": username, "content": content.duplicate(true),
		"create_usec": maxi(at * _USEC, _last.get(channel_id, 0) + 1)}
	line["message_id"] = ("%s:%d" % [channel_id, line["create_usec"]]).md5_text()
	var text := JSON.stringify(line)
	if not _is_line(Backend.read_json(text), channel_id):
		push_error("A line in '%s' could not be read back from a file" % channel_id.c_escape())
		return OnlineHost.failure(BackendResult.INTERNAL, "the line cannot be kept")
	_last[channel_id] = line["create_usec"]
	if persistence:
		var lines: Array = _lines.get_or_add(channel_id, [])
		var texts: Array = _texts.get_or_add(channel_id, [])
		lines.append(line)
		texts.append(text)
		if lines.size() > OnlineApi.CHAT_KEPT:
			lines.remove_at(0)
			texts.remove_at(0)
		writes += 1
	for session: String in _present.get(channel_id, {}):
		_pushes.append({"session": session, "message": line})
	return OnlineHost.success({"channel_id": channel_id, "message_id": line["message_id"], "create_usec": line["create_usec"]})


## The newest `limit` lines of a room, the newest first. Read them, never change them.
func newest(channel_id: String, limit: int) -> Array:
	var lines: Array = _lines.get(channel_id, [])
	var page := lines.slice(-mini(limit, lines.size())) if not lines.is_empty() else []
	page.reverse()
	return page


## Who is in a room, hidden or not: connection -> user id.
func present(channel_id: String) -> Dictionary:
	var there: Dictionary = _present.get(channel_id, {})
	var users := {}
	for session: String in there:
		users[session] = there[session]["user_id"]
	return users


## Takes a connection out of a room, with what of it still waited for them: whoever opens a socket there next is
## somebody else. Nobody tells it: the real server's event of a leave goes to those still there.
func leave(session: String, channel_id: String) -> void:
	_pushes = _pushes.filter(func(push: Dictionary) -> bool:
		return push["session"] != session or push["message"]["channel_id"] != channel_id)
	if _present.has(channel_id):
		_present[channel_id].erase(session)
		if _present[channel_id].is_empty():
			_present.erase(channel_id)


## Takes a connection that is over out of every room.
func end_session(session: String) -> void:
	for channel_id: String in _present.keys():
		leave(session, channel_id)


## The rooms with lines, by channel id.
func rooms() -> Array[String]:
	return _lines.keys()


## Lets go of a room's lines.
func forget(channel_id: String) -> void:
	if _lines.erase(channel_id):
		_texts.erase(channel_id)
		writes += 1


## Lets the newest OnlineApi.PUSHES_WAITING of the queued lines wait on; the connections the others were for, each once.
func hold_pushes() -> Array[String]:
	var gone := maxi(0, _pushes.size() - OnlineApi.PUSHES_WAITING)
	var missed: Array[String] = []
	for push: Dictionary in _pushes.slice(0, gone):
		if not missed.has(push["session"]):
			missed.append(push["session"])
	_pushes = _pushes.slice(gone)
	return missed


## The lines queued for connections since the last call, oldest first: [{"session", "message"}].
func take_pushes() -> Array[Dictionary]:
	var taken := _pushes
	_pushes = []
	return taken


## Everything kept, as JSON text for the host's file.
func to_text() -> String:
	var rooms_kept := PackedStringArray()
	for channel_id: String in _texts:
		rooms_kept.append("%s:[%s]" % [JSON.stringify(channel_id), ",".join(PackedStringArray(_texts[channel_id]))])
	return "{%s}" % ",".join(rooms_kept)


## The channels of what to_text() gave, read back; null when any of it is not of their shape.
static func from_dict(value: Variant) -> HostChannels:
	if typeof(value) != TYPE_DICTIONARY:
		return null
	var channels := HostChannels.new()
	for channel_id: Variant in value:
		if not _is_channel(channel_id) or typeof(value[channel_id]) != TYPE_ARRAY:
			return null
		var last := 0
		for line: Variant in value[channel_id]:
			if not _is_line(line, channel_id) or line["create_usec"] <= last:
				return null
			last = line["create_usec"]
		var kept: Array = (value[channel_id] as Array).slice(-mini(OnlineApi.CHAT_KEPT, (value[channel_id] as Array).size()))
		channels._lines[channel_id] = kept
		channels._texts[channel_id] = kept.map(func(line: Dictionary) -> String: return JSON.stringify(line))
		channels._last[channel_id] = last
	return channels


static func _is_line(value: Variant, channel_id: String) -> bool:
	return Backend.is_message(value) and value["channel_id"] == channel_id


static func _is_room(value: Variant) -> bool:
	return Backend.is_text(value) and (value as String).to_utf8_buffer().size() <= NAME_BYTES and not (value as String).contains("\n")


static func _is_channel(value: Variant) -> bool:
	return Backend.is_text(value) and (value as String).begins_with(_ID_START) and _is_room((value as String).trim_prefix(_ID_START))
