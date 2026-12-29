@abstract
class_name Backend
extends Node
## The one interface to a server (docs/reference/online.md): the swap point beneath OnlineClient,
## which is its only caller. Its calls and shapes are Nakama's concepts, so the real adapter
## translates and does not redesign.
##
## Every call is a coroutine giving a BackendResult: it can fail, and its answer never comes in the
## frame of the call, but on a closed backend. A Node, because every implementation has a
## queue or a socket to poll.
##
## Each call is by default one request of the host's shape ({"call", "args"}, OnlineHost) through
## _send, which is all an implementation in front of an OnlineHost writes: the in-process fake
## (LocalBackend) and the loopback server's client. An adapter with a protocol of its own overrides
## the calls instead.

## The socket is open: pushes arrive until it closes.
signal socket_opened
## Told before the calls that it takes with it are answered.
signal socket_closed(reason: String)
## A notification, live: {"id", "subject", "content", "code", "sender_id", "create_time"}.
signal notification_received(notice: Dictionary)
## A line of a channel this socket has joined, live, its own lines too, before or after the answer to their
## sending: {"channel_id", "message_id", "sender_id" ("" for the server), "username", "content", "create_usec"
## (unix time in microseconds)}. Lines are in the order of `create_usec`, then `message_id`.
signal message_received(message: Dictionary)

## How a call travels: request and response over HTTP, or a message on the socket. The limits below
## go by it.
enum Kind { HTTP, SOCKET }

## Nakama's limits, not balance: every implementation holds the game to them, so it never comes to
## depend on more. The largest request, in bytes of its JSON text: Nakama's default
## socket.max_message_size_bytes and socket.max_request_size_bytes.
const MAX_SOCKET_BYTES := 4096
const MAX_HTTP_BYTES := 256 * 1024
## The longest answer, in bytes of its JSON text, which a host holds itself to: ours, not Nakama's. A
## client reads an answer on its main thread, and one this long made of the smallest values there are takes
## about 0.2 s on the development Mac. The largest the game asks for is 37 KB (docs/reference/online.md,
## **Limits**).
const MAX_ANSWER_BYTES := 511 * 1024
## The most entries a list call may ask for (Nakama refuses a limit outside 1 to 100), and the most objects
## a read may name.
const MAX_PAGE := 100
## How many objects and lists deep a request may be, itself included. A battle's setup, the deepest
## thing sent, takes eight; a script that walks a payload by calling itself (Catalog.ints) ends the
## process at about 350 on a worker thread, and the engine's own deep copy stops at 100.
const MAX_DEPTH := 32
## The same for what a host wrote, its answers and its file, which wrap what it was sent.
const MAX_HOST_DEPTH := 2 * MAX_DEPTH
## The largest number a payload may hold, either way of zero: the last whole one a JSON number, a
## float, holds that no other whole number is read as.
const MAX_NUMBER := (1 << 53) - 1
## The longest run of digits in JSON text, the whole or the broken part of a number: the largest whole one
## has 16, and a fraction written in full a few more. With an exponent of MAX_EXPONENT_DIGITS at most, no
## number within it is past what the engine's parser can hold.
const MAX_DIGITS := 24
const MAX_EXPONENT_DIGITS := 2
## The longest name, id, version or token, and the shortest device id, in characters: Nakama refuses
## others.
const TEXT_MAX := 128
const DEVICE_ID_MIN := 10

## A control character in JSON text whose escaped backslashes are taken out: raw, or as an escape. Tab,
## line feed and carriage return are let through. No repetition in it, so no text can make it slow.
## Compiled once; a search changes nothing in it, so any thread may make one.
static var _controls := RegEx.create_from_string("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F\\x7F]|"
	+ "\\\\(?:u00(?:0[0-8bceBCEfF]|1[0-9a-fA-F]|7[fF])|[bfv])")

## The token the calls carry, "" before a sign-in: set by whoever holds the session.
var token: String = ""


## Signs in with this device's id, making its account when `create`; `username` "" lets the server
## pick one. Payload: OnlineSession's fields.
func authenticate(device_id: String, create: bool = true, username: String = "") -> BackendResult:
	return await _send(Kind.HTTP, "authenticate", {"device_id": device_id, "create": create, "username": username})


## A new pair of tokens for a refresh token; payload as authenticate's.
func refresh_session(refresh_token: String) -> BackendResult:
	return await _send(Kind.HTTP, "refresh_session", {"refresh_token": refresh_token})


## The objects of `ids` ([{"collection", "key", "user_id"}], MAX_PAGE at most) that exist and the caller
## may read, the others left out: {"objects": [{"collection", "key", "user_id", "value", "version", "read",
## "write", "create_time", "update_time"}]}.
func read_objects(ids: Array) -> BackendResult:
	return await _send(Kind.HTTP, "read_objects", {"ids": ids})


## Writes the caller's own objects, all or none: [{"collection", "key", "value" (an object),
## "version", "read", "write"}], the last three optional. `version` "" writes whatever is there,
## "*" only creates, and a version only replaces that one. Payload: {"objects": [{"collection",
## "key", "user_id", "version"}]}.
func write_objects(objects: Array) -> BackendResult:
	return await _send(Kind.HTTP, "write_objects", {"objects": objects})


## A page of `user_id`'s objects of a collection that the caller may read, or of everyone's public
## ones for "": {"objects": as read_objects, "cursor": "" on the last page}.
func list_objects(collection: String, user_id: String, limit: int = MAX_PAGE, cursor: String = "") -> BackendResult:
	return await _send(Kind.HTTP, "list_objects",
		{"collection": collection, "user_id": user_id, "limit": limit, "cursor": cursor})


## A server function. Its answer carries the server's time (BackendResult.server_time), the only
## server clock there is. One that changes something is given a `request_id` in its payload, unique
## to the attempt's purpose, so repeating it after a timeout gives the first answer again.
func call_rpc(id: String, body: Dictionary = {}) -> BackendResult:
	var result := await _send(Kind.HTTP, "rpc", {"id": id, "payload": body})
	if not result.ok:
		return result
	if typeof(result.payload.get("server_time")) != TYPE_INT:
		return BackendResult.failure(BackendResult.INTERNAL, "the answer has no server_time")
	result.server_time = result.payload["server_time"]
	return result


## A page of the caller's notices that have been kept for them, the oldest first, from after `cursor`:
## {"notifications": [as notification_received gives one], "cursor": the last one's}. They stay until they are
## deleted.
func list_notifications(limit: int = MAX_PAGE, cursor: String = "") -> BackendResult:
	return await _send(Kind.HTTP, "list_notifications", {"limit": limit, "cursor": cursor})


## Lets go of the notices with these ids; one that is gone already is no error.
func delete_notifications(ids: Array) -> BackendResult:
	return await _send(Kind.HTTP, "delete_notifications", {"ids": ids})


## Opens the socket pushes come on (socket_opened).
func open_socket() -> BackendResult:
	return await _send(Kind.SOCKET, "open_socket", {})


## Comes into the room `room`, whose lines arrive from then on (message_received) until the socket closes or the
## server takes it out, which nothing tells. Payload: {"channel_id"}. Joining twice does no more than once.
func join_channel(room: String) -> BackendResult:
	return await _send(Kind.SOCKET, "channel_join", {"target": room})


## Sends a line, `content`, to a channel this socket has joined. Payload: {"channel_id", "message_id",
## "create_usec"}. Made again after a timeout it may send the line twice: whoever sends knows it by its content.
func send_message(channel_id: String, content: Dictionary) -> BackendResult:
	return await _send(Kind.SOCKET, "channel_message_send", {"channel_id": channel_id, "content": content})


## A channel's newest `limit` lines, MAX_PAGE at most, the newest first: {"messages": [as message_received gives
## one]}.
func list_messages(channel_id: String, limit: int = MAX_PAGE) -> BackendResult:
	return await _send(Kind.HTTP, "channel_messages_list", {"channel_id": channel_id, "limit": limit})


## One raid by a simulated player on the one signed in, at once and whatever shield they have: for whoever
## is building the game. The in-process fake alone does it; no server takes a call for it.
func raid_now() -> BackendResult:
	return BackendResult.failure(BackendResult.NOT_FOUND, "only the in-process fake raids when asked to")


## The war of the signed-in player's alliance moved on to its next phase, or its search answered, at once: for whoever is
## building the game. The in-process fake alone does it, as with raid_now.
func skip_war() -> BackendResult:
	return BackendResult.failure(BackendResult.NOT_FOUND, "only the in-process fake skips when asked to")


## JSON text as an object, its whole numbers ints; {} for anything else, told by nothing: what comes
## off a wire or out of a file may be anything. The one way in for either, so everything after it
## may walk what it gives: text nested past `max_depth`, or with a number no payload may hold, is
## refused before anything recurses over it. (The engine's own parser stops by itself at 1,024.) Text
## with a control character in a string or a number out of all proportion is refused before the
## engine's parser sees it.
static func read_json(text: String, max_depth: int = MAX_DEPTH) -> Dictionary:
	var json := JSON.new()
	if holds_controls(text) or holds_long_numbers(text) or json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY \
			or not _is_shallow(json.data, max_depth):
		return {}
	return Catalog.ints(json.data)


## Whether any string in JSON text holds a control character but tab, line feed and carriage return,
## raw or escaped. The engine writes one of them (a vertical tab) as an escape its own parser refuses,
## so a file with one in it could not be read again, and logs a line for each NUL it parses.
static func holds_controls(text: String) -> bool:
	# A pair of backslashes is one written out, and escapes nothing after it.
	return _controls.search(text.replace("\\\\", " ")) != null


## Whether JSON text holds, outside its strings, a number with an exponent of three digits or more, or
## a longer run of digits than MAX_DIGITS. The engine's parser logs six lines for each it cannot hold, so
## a request full of them wrote megabytes.
##
## One walk from end to end, a string stepped over whole and no byte come back to, so its time goes with
## the length whatever the text: a pattern that has to find a string's end first can be made to look
## for it again from every quote.
static func holds_long_numbers(text: String) -> bool:
	var bytes := text.to_utf8_buffer()
	var size := bytes.size()
	var digits := 0
	# The most digits the number may go on for: fewer after an exponent's e.
	var most := MAX_DIGITS
	var i := 0
	while i < size:
		var byte := bytes[i]
		i += 1
		if byte >= 0x30 and byte <= 0x39:
			digits += 1
			if digits > most:
				return true
			continue
		if byte == 0x22:
			i = _string_end(bytes, i)
		# The e, or a sign straight after it.
		var in_exponent := byte == 0x65 or byte == 0x45 or most == MAX_EXPONENT_DIGITS and digits == 0 \
			and (byte == 0x2B or byte == 0x2D)
		most = MAX_EXPONENT_DIGITS if in_exponent else MAX_DIGITS
		digits = 0
	return false


## The place past the end of the JSON string whose first byte is at `from`; past the last byte for one that
## never ends.
static func _string_end(bytes: PackedByteArray, from: int) -> int:
	while true:
		var quote := bytes.find(0x22, from)
		if quote < 0:
			return bytes.size()
		var before := quote - 1
		while before >= from and bytes[before] == 0x5C:
			before -= 1
		from = quote + 1
		# It ends the string unless an odd number of backslashes stands before it.
		if (quote - before) % 2 == 1:
			break
	return from


## Whether `value` can be kept and read back as it is: JSON's own types with texts for keys, at most
## `max_depth` deep, no number or character read_json refuses. What a host stores is asked this first,
## whoever it came from.
static func is_plain(value: Variant, max_depth: int = MAX_DEPTH) -> bool:
	if not _is_shallow(value, max_depth):
		return false
	var text := JSON.stringify(value)
	return not holds_controls(text) and not holds_long_numbers(text)


## Whether `value` is a text of `least` to `most` characters.
static func is_text(value: Variant, least: int = 1, most: int = TEXT_MAX) -> bool:
	return typeof(value) == TYPE_STRING and (value as String).length() >= least and (value as String).length() <= most


## Whether `value` is a notification as notification_received gives one, every part of its type.
static func is_notice(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var notice: Dictionary = value
	return is_text(notice.get("id")) and is_text(notice.get("subject")) and typeof(notice.get("code")) == TYPE_INT \
		and typeof(notice.get("content")) == TYPE_DICTIONARY and is_text(notice.get("sender_id"), 0) \
		and typeof(notice.get("create_time")) == TYPE_INT


## Whether `value` is a line of a channel as message_received gives one, every part of its type.
static func is_message(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var message: Dictionary = value
	return is_text(message.get("channel_id")) and is_text(message.get("message_id")) and is_text(message.get("sender_id"), 0) \
		and is_text(message.get("username"), 0) and typeof(message.get("content")) == TYPE_DICTIONARY \
		and typeof(message.get("create_usec")) == TYPE_INT and message["create_usec"] > 0


## Whether a value is of JSON's types, at most `max_depth` objects and lists deep, every number finite
## and within MAX_NUMBER. It goes level by level, never by calling itself.
static func _is_shallow(root: Variant, max_depth: int) -> bool:
	var level: Array = [root]
	var depth := 0
	while not level.is_empty():
		var below: Array = []
		for value: Variant in level:
			match typeof(value):
				TYPE_DICTIONARY:
					if depth == max_depth:
						return false
					var object: Dictionary = value
					for key: Variant in object:
						if typeof(key) != TYPE_STRING:
							return false
					below.append_array(object.values())
				TYPE_ARRAY:
					if depth == max_depth:
						return false
					below.append_array(value)
				TYPE_FLOAT, TYPE_INT:
					if not is_finite(value) or value > MAX_NUMBER or value < -MAX_NUMBER:
						return false
				TYPE_NIL, TYPE_BOOL, TYPE_STRING:
					pass
				_:
					return false
		level = below
		depth += 1
	return true


## Sends one request and gives its answer.
@abstract func _send(kind: Kind, call_name: String, args: Dictionary) -> BackendResult


## Answers every call still waiting `offline`, and every later one at once. Leaving the tree does it.
@abstract func close() -> void
