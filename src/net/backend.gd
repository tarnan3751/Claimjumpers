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
signal socket_closed(reason: String)
## A notification, live: {"id", "subject", "content", "code", "sender_id", "create_time"}.
signal notification_received(notice: Dictionary)

## How a call travels: request and response over HTTP, or a message on the socket. The limits below
## go by it.
enum Kind { HTTP, SOCKET }

## Nakama's limits, not balance: every implementation holds the game to them, so it never comes to
## depend on more. The largest request, in bytes of its JSON text: Nakama's default
## socket.max_message_size_bytes and socket.max_request_size_bytes.
const MAX_SOCKET_BYTES := 4096
const MAX_HTTP_BYTES := 256 * 1024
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
	result.server_time = int(result.payload.get("server_time", 0))
	return result


## Opens the socket pushes come on (socket_opened).
func open_socket() -> BackendResult:
	return await _send(Kind.SOCKET, "open_socket", {})


## JSON text as an object, its whole numbers ints; {} for anything else, told by nothing: what comes
## off a wire or out of a file may be anything. The one way in for either, so everything after it
## may walk what it gives: text nested past `max_depth`, or with a number no payload may hold, is
## refused before anything recurses over it. (The engine's own parser stops by itself at 1,024.) Text
## with a control character in a string is refused before the engine's parser sees it.
static func read_json(text: String, max_depth: int = MAX_DEPTH) -> Dictionary:
	var json := JSON.new()
	if holds_controls(text) or json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY \
			or not _is_shallow(json.data, max_depth):
		return {}
	return Catalog.ints(json.data)


## Whether any string in JSON text holds a control character but tab, line feed and carriage return,
## raw or escaped. The engine writes one of them (a vertical tab) as an escape its own parser refuses,
## so a file with one in it could not be read again, and logs a line for each NUL it parses.
static func holds_controls(text: String) -> bool:
	# A pair of backslashes is one written out, and escapes nothing after it.
	return _controls.search(text.replace("\\\\", " ")) != null


## Whether `value` can be kept and read back as it is: JSON's own types with texts for keys, at most
## `max_depth` deep, no number or character read_json refuses. What a host stores is asked this first,
## whoever it came from.
static func is_plain(value: Variant, max_depth: int = MAX_DEPTH) -> bool:
	return _is_shallow(value, max_depth) and not holds_controls(JSON.stringify(value))


## Whether `value` is a text of `least` to `most` characters.
static func is_text(value: Variant, least: int = 1, most: int = TEXT_MAX) -> bool:
	return typeof(value) == TYPE_STRING and (value as String).length() >= least and (value as String).length() <= most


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
