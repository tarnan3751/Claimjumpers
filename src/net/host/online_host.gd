class_name OnlineHost
extends RefCounted
## The server's side in GDScript (docs/reference/online.md, **The host**): accounts, sessions,
## storage and RPCs, as Nakama has them, for the in-process fake and the loopback server alike.
## Plain logic: no Node, no socket, no file, no clock and no randomness; the time comes in with each
## request, and the secret its tokens are made from when it is created.
##
## A transport hands it a request as JSON text and gets the answer as JSON text (answer), so both
## sides see only what a wire carries. One request runs at a time, and nothing else touches the
## host meanwhile: that is what lets a transport run it off the main thread.
##
## A request is checked before it is used: every argument is of its own type and within its length,
## or the request is `invalid`. Nothing is turned into text to pass for it.
##
## It holds no rules of the game. An RPC is a handler (add_rpc) that reads stored objects, asks the
## rules in src/core/online, and writes what they give: "stored objects in, writes out", so the
## same rules can serve the real server from a process that keeps nothing.

## A file of another version is not read (from_dict): there is no converter, as the development server's world
## is nobody's progress. Version 2 has the emblem's `color`, the side `defense` and the event `defense_loss`.
const SAVE_VERSION := 2
## Nakama's default lifetimes: session.token_expiry_sec and session.refresh_token_expiry_sec.
const TOKEN_SECONDS := 60
const REFRESH_SECONDS := 3600
## The answers kept a user, so a call repeated with its request_id does not run twice. Far more than
## a client has in the air at once.
const ANSWERS_KEPT := 32
## The notices kept a user, and the collection they are kept in.
const NOTICES_KEPT := 100
const NOTICES := "notices"
## The calls that need no session, and those that travel on the socket, whose messages are shorter.
const OPEN_CALLS: Array[String] = ["authenticate", "refresh_session"]
const SOCKET_CALLS: Array[String] = ["open_socket", "channel_join", "channel_message_send"]

var storage: HostStorage = HostStorage.new()
var channels: HostChannels = HostChannels.new()
## Set by every request that changed what to_text() holds; the transport clears it when it saves.
var changed: bool = false

## Device id -> user id, and user id -> {"username", "create_time"}.
var _devices: Dictionary = {}
var _users: Dictionary = {}
## User id -> the last answers given to calls with a request_id, oldest first:
## [[RPC id, request id, answer], ...].
var _answers: Dictionary = {}
## User id -> the texts of those entries in the host's file, "" until one is made.
var _answer_texts: Dictionary = {}
## The key every token is made with (_make_token). Kept with the rest, never sent.
var _secret: String
## Token -> {"user_id", "expires_at"}, for each kind. Not saved: a client signs in again.
var _tokens: Dictionary = {}
var _refresh_tokens: Dictionary = {}
var _tokens_made: int = 0
var _rpcs: Dictionary[String, Callable] = {}
## The hooks in front of a call and behind it, by the call's name (add_before, add_after).
var _before: Dictionary[String, Callable] = {}
var _after: Dictionary[String, Callable] = {}
## What the server settles of its own around every call and every work of its own, whatever it is and whoever makes it:
## around(user_id: String, at: int, is_over: bool), once before anything of the call is read, and once when it is done.
## What falls due by the clock has nobody to do it as it does; done here, it finds everything as it was then.
var around: Callable
var _pushes: Array[Dictionary] = []
## Whose socket each connection is, by the transport's name for it (open_socket). Not saved: a host starts with
## none open.
var _sockets: Dictionary[String, String] = {}


## `secret` is from a cryptographic source for a host anyone else can reach. Without one no token
## could be told from a made-up one, so a host given none answers nothing.
func _init(secret: String) -> void:
	if secret == "":
		push_error("A host needs a secret to make its tokens with")
	_secret = secret
	add_rpc("ping", _ping)


## Answers RPC `id` with handler(user_id: String, payload: Dictionary, at: int) -> Dictionary: a
## success() or a failure().
func add_rpc(id: String, handler: Callable) -> void:
	_rpcs[id] = handler


## Has `hook` asked before every `call_name`, one a call: hook(user_id: String, args: Dictionary, at: int) ->
## Dictionary, a success() with the arguments to go on with, or the failure() that is the answer. The arguments
## are as the client sent them, checked by nobody. What Nakama's before-hooks are, and like them the only guard of a
## call that has none of its own.
func add_before(call_name: String, hook: Callable) -> void:
	_before[call_name] = hook


## Has `hook` called after every `call_name` that was done, one a call: hook(user_id: String, session: String,
## args: Dictionary, at: int). It changes nothing of the answer.
func add_after(call_name: String, hook: Callable) -> void:
	_after[call_name] = hook


## One request as text ({"token", "call", "args"}) to its answer as text: {"ok": true, "payload"}
## or {"ok": false, "code", "message"}. `session` is the transport's name for the connection the request came on,
## any text it never gives to two; "" for none, on which nothing can stay open.
func answer(text: String, at: int, session: String = "") -> String:
	return answer_read(read_request(text), at, session)


## The first half of answer(): the text read, once, as {"request", "refusal"}, for a transport with something
## of its own in the envelope. `request` is {} for a text that is none; `refusal` is the failure() that
## answers one the host will not take, {} for the rest.
static func read_request(text: String) -> Dictionary:
	var size := text.to_utf8_buffer().size()
	if size > Backend.MAX_HTTP_BYTES:
		return {"request": {},
			"refusal": failure(BackendResult.TOO_LARGE, "%d bytes, over %d" % [size, Backend.MAX_HTTP_BYTES])}
	var request := Backend.read_json(text)
	var refusal := {}
	if request.is_empty():
		refusal = failure(BackendResult.INVALID,
			"the request is not a JSON object, or is too deep, or holds a number too large or a control character")
	elif size > Backend.MAX_SOCKET_BYTES and str(request.get("call")) in SOCKET_CALLS:
		refusal = failure(BackendResult.TOO_LARGE, "%d bytes, over %d" % [size, Backend.MAX_SOCKET_BYTES])
	elif not Backend.is_text(request.get("token", ""), 0):
		refusal = failure(BackendResult.INVALID, "the token must be a text")
	return {"request": request, "refusal": refusal}


## The second half: the answer, as text, to what read_request() gave.
func answer_read(given: Dictionary, at: int, session: String = "") -> String:
	if _secret == "":
		return JSON.stringify(failure(BackendResult.INTERNAL, "the host has no secret"))
	if not (given["refusal"] as Dictionary).is_empty():
		return JSON.stringify(given["refusal"])
	var request: Dictionary = given["request"]
	var token: String = request.get("token", "")
	var result := JSON.stringify(handle(user_of(token, at), request, at, session))
	if changed:
		_prove()
	var size := result.to_utf8_buffer().size()
	if size > Backend.MAX_ANSWER_BYTES:
		return JSON.stringify(failure(BackendResult.INTERNAL,
			"the answer is %d bytes, over %d" % [size, Backend.MAX_ANSWER_BYTES]))
	return result


## The user a token is for; "" for an unknown or an expired one.
func user_of(token: String, at: int) -> String:
	return _holder(_tokens, token, at)


## Whose socket a connection is; "" for one that has none open.
func socket_user(session: String) -> String:
	return _sockets.get(session, "")


## A connection is over, however it ended: nothing of it stays. The transport says so between requests.
func end_session(session: String) -> void:
	_sockets.erase(session)
	channels.end_session(session)


## Runs one request of `user_id` ("" for nobody signed in) at unix time `at`, come on `session` (answer).
func handle(user_id: String, request: Dictionary, at: int, session: String = "") -> Dictionary:
	if _secret == "":
		return failure(BackendResult.INTERNAL, "the host has no secret")
	var writes := storage.writes + channels.writes
	_settle(user_id, at, false)
	var result := _run(user_id, request, at, session)
	_settle(user_id, at, true)
	changed = changed or storage.writes + channels.writes != writes
	return result


## Runs something of the server's own that no request asked for, as one is run: work(at: int) -> Dictionary, a
## success() or a failure(), given back as text.
func run_own(work: Callable, at: int) -> String:
	var writes := storage.writes + channels.writes
	_settle("", at, false)
	var result := JSON.stringify(work.call(at))
	_settle("", at, true)
	changed = changed or storage.writes + channels.writes != writes
	if changed:
		_prove()
	return result


## A user's name; "" for no user of this host's.
func username_of(user_id: String) -> String:
	return _users[user_id]["username"] if _users.has(user_id) else ""


## Keeps a notification for a user until they delete it (list_notifications), the newest NOTICES_KEPT of them,
## and queues it for their socket. `notice` is {"subject", "code", "content", "sender_id"}; its id is given
## here, each after the one before as texts go. One that says the same as one that waits takes its place, so that
## nobody pushes other news out by doing one thing over and over.
func notify(user_id: String, notice: Dictionary, at: int) -> void:
	var kept := _notices_of(user_id)
	_drop_notice(kept, notice["subject"], notice["content"])
	kept["last"] += 1
	var whole := notice.merged({"id": "%012d" % kept["last"], "create_time": at}, true)
	kept["notices"].append(whole)
	if (kept["notices"] as Array).size() > NOTICES_KEPT:
		kept["notices"].remove_at(0)
	storage.put(NOTICES, user_id, user_id, kept, HostStorage.READ_NONE, HostStorage.WRITE_NONE, "", at)
	push(user_id, whole)


## Takes back a notice that says this, if it waits for a user still.
func withdraw(user_id: String, subject: String, content: Dictionary, at: int) -> void:
	var kept := _notices_of(user_id)
	if _drop_notice(kept, subject, content):
		storage.put(NOTICES, user_id, user_id, kept, HostStorage.READ_NONE, HostStorage.WRITE_NONE, "", at)


static func _drop_notice(kept: Dictionary, subject: String, content: Dictionary) -> bool:
	var index: int = kept["notices"].find_custom(func(notice: Dictionary) -> bool:
		return notice["subject"] == subject and notice["content"] == content)
	if index >= 0:
		kept["notices"].remove_at(index)
	return index >= 0


## Whether notices wait for a user.
func has_notices(user_id: String) -> bool:
	return not (storage.find(NOTICES, user_id, user_id).get("value", {}).get("notices", []) as Array).is_empty()


## Queues a notification for a user's socket.
func push(user_id: String, notice: Dictionary) -> void:
	_pushes.append({"user_id": user_id, "notice": notice})


## The same for one that says no more said twice: not queued while one with its id waits for the user.
func push_once(user_id: String, notice: Dictionary) -> void:
	if not _pushes.any(func(push: Dictionary) -> bool:
			return push["user_id"] == user_id and push["notice"]["id"] == notice["id"]):
		push(user_id, notice)


## The file has not what the queued pushes tell of, so they wait for the next request: the newest
## OnlineApi.PUSHES_WAITING of the notices, and of the lines. A notice that goes is made good as any lost push is: news
## that is kept (notify) is in its player's list, one of an attack only hurries the next sync, and one that an alliance
## changed the next look at it. A line that goes would leave a hole in a room its connection takes for whole, so such
## a connection is to be ended, as the real server ends one with too much waiting: the names of those, for the
## transport.
func hold_pushes() -> Array[String]:
	_pushes = _pushes.slice(maxi(0, _pushes.size() - OnlineApi.PUSHES_WAITING))
	return channels.hold_pushes()


## The pushes queued since the last call, oldest first: [{"user_id", "notice"}], for every connection of a user's,
## then [{"session", "message"}], a channel's lines, each for one connection.
func take_pushes() -> Array[Dictionary]:
	var taken := _pushes
	_pushes = []
	return taken + channels.take_pushes()


static func success(body: Dictionary = {}) -> Dictionary:
	return {"ok": true, "payload": body}


static func failure(code: String, message: String) -> Dictionary:
	return {"ok": false, "code": code, "message": message}


## Everything kept, as JSON text; "" when something in it could not be read back, with an error logged:
## a file that could not would lose everything in it. The objects and the answers are made into text
## and proven once each, by the request that changed them (answer), so this only puts them together. A
## transport calls it after each request, on the worker, and on the main thread only as it stops, or to
## try again after a write that failed.
func to_text() -> String:
	var rest := {"version": SAVE_VERSION, "secret": _secret, "devices": _devices, "users": _users}
	var text := JSON.stringify(rest)
	var back := Backend.read_json(text, Backend.MAX_HOST_DEPTH)
	if not _are_users(back.get("users")) or not _are_devices(back.get("devices"), back["users"]):
		push_error("The accounts could not be read back from a file")
		return ""
	if not _prove():
		return ""
	var by_user := PackedStringArray()
	for user: String in _answers:
		by_user.append("%s:[%s]" % [JSON.stringify(user), ",".join(PackedStringArray(_answer_texts[user]))])
	var objects := storage.to_text()
	return '%s,"answers":{%s},"objects":%s,"channels":%s}' % [text.left(-1), ",".join(by_user), objects, channels.to_text()]


## Makes the text of every object and every answer that has none, and reads each back; whether all of
## them can be.
func _prove() -> bool:
	for user: String in _answers:
		var texts: Array = _answer_texts[user]
		for i: int in texts.size():
			if texts[i] == "":
				var text := JSON.stringify(_answers[user][i])
				if not _is_kept(Backend.read_json('{"kept":%s}' % text, Backend.MAX_HOST_DEPTH).get("kept")):
					push_error("An answer of '%s' could not be read back from a file" % _answers[user][i][0])
					return false
				texts[i] = text
	return storage.prove()


## A host from to_text() output read back (Backend.read_json, to MAX_HOST_DEPTH); null for anything
## else, another version included. Every part is checked before any of it is kept, so a host never
## stands on a file it cannot run from.
static func from_dict(data: Dictionary) -> OnlineHost:
	if not _is_int(data.get("version")) or data["version"] != SAVE_VERSION:
		return null
	if not Backend.is_text(data.get("secret"), 1) or not _are_users(data.get("users")):
		return null
	var users: Dictionary = data["users"]
	if not _are_devices(data.get("devices"), users) or not _are_answers(data.get("answers"), users):
		return null
	var kept := HostStorage.from_list(data.get("objects"))
	# A file from before there were any has none.
	var kept_channels := HostChannels.from_dict(data.get("channels", {}))
	if kept == null or kept_channels == null:
		return null
	var host := OnlineHost.new(data["secret"])
	host._devices = data["devices"]
	host._users = users
	host._answers = data["answers"]
	for user: String in host._answers:
		host._answer_texts[user] = host._answers[user].map(func(entry: Array) -> String: return JSON.stringify(entry))
	host.storage = kept
	host.channels = kept_channels
	return host


# --- Internals -----------------------------------------------------------------

func _settle(user_id: String, at: int, is_over: bool) -> void:
	if around.is_valid():
		around.call(user_id, at, is_over)


func _run(user_id: String, request: Dictionary, at: int, session: String) -> Dictionary:
	var given: Variant = request.get("args")
	if not Backend.is_text(request.get("call")) or typeof(given) != TYPE_DICTIONARY:
		return failure(BackendResult.INVALID, "call must be a text and args an object")
	var call_name: String = request["call"]
	var args: Dictionary = given
	if SOCKET_CALLS.has(call_name) and call_name != "open_socket":
		# A socket is its user's from its opening on, whatever has become of the token.
		user_id = socket_user(session)
		if user_id == "":
			return failure(BackendResult.OFFLINE, "no socket is open")
	elif user_id == "" and not OPEN_CALLS.has(call_name):
		return failure(BackendResult.UNAUTHENTICATED, "no session")
	if _before.has(call_name):
		var asked: Dictionary = _before[call_name].call(user_id, args, at)
		if not asked["ok"]:
			return asked
		args = asked["payload"]
	var result := _do(call_name, user_id, args, at, session)
	if result["ok"] and _after.has(call_name):
		_after[call_name].call(user_id, session, args, at)
	return result


func _do(call_name: String, user_id: String, args: Dictionary, at: int, session: String) -> Dictionary:
	match call_name:
		"authenticate":
			return _authenticate(args, at)
		"refresh_session":
			return _refresh(args, at)
		"read_objects":
			return storage.read(user_id, args.get("ids"))
		"write_objects":
			return storage.write(user_id, args.get("objects"), at)
		"list_objects":
			return storage.list(user_id, args)
		"rpc":
			return _rpc(user_id, args, at)
		"list_notifications":
			return _list_notices(user_id, args)
		"delete_notifications":
			return _delete_notices(user_id, args.get("ids"), at)
		"open_socket":
			return _open_socket(user_id, session)
		"channel_join":
			return channels.join(user_id, session, args)
		"channel_message_send":
			return channels.send(user_id, username_of(user_id), session, args, at)
		"channel_messages_list":
			return channels.list(args)
	return failure(BackendResult.NOT_FOUND, "no call '%s'" % call_name)


func _authenticate(args: Dictionary, at: int) -> Dictionary:
	if not Backend.is_text(args.get("device_id"), Backend.DEVICE_ID_MIN):
		return failure(BackendResult.INVALID, "a device id is a text of %d to %d characters" % [Backend.DEVICE_ID_MIN, Backend.TEXT_MAX])
	if typeof(args.get("create", false)) != TYPE_BOOL or not Backend.is_text(args.get("username", ""), 0):
		return failure(BackendResult.INVALID, "create must be a truth value and username a text")
	var device: String = args["device_id"]
	if not _devices.has(device):
		if args.get("create", false) == false:
			return failure(BackendResult.NOT_FOUND, "no account for this device")
		var username: String = args.get("username", "")
		if username == "":
			username = _free_name()
		elif _is_taken(username):
			return failure(BackendResult.EXISTS, "the name '%s' is taken" % username)
		var digest := ("user:%d:%s" % [_users.size(), device]).md5_text()
		var user_id := "%s-%s-%s-%s-%s" % [digest.substr(0, 8), digest.substr(8, 4), digest.substr(12, 4),
			digest.substr(16, 4), digest.substr(20)]
		_devices[device] = user_id
		_users[user_id] = {"username": username, "create_time": at}
		changed = true
	return _open_session(_devices[device], at)


## A connection opened again by another user is a new one: nothing the last had open passes to them.
func _open_socket(user_id: String, session: String) -> Dictionary:
	if session != "":
		if socket_user(session) != user_id:
			end_session(session)
		_sockets[session] = user_id
	return success()


func _notices_of(user_id: String) -> Dictionary:
	var kept: Dictionary = storage.find(NOTICES, user_id, user_id).get("value", {})
	return kept.duplicate(true) if not kept.is_empty() else {"last": 0, "notices": []}


func _list_notices(user_id: String, args: Dictionary) -> Dictionary:
	if typeof(args.get("limit")) != TYPE_INT or args["limit"] < 1 or args["limit"] > Backend.MAX_PAGE \
			or not Backend.is_text(args.get("cursor", ""), 0):
		return failure(BackendResult.INVALID, "a page has 1 to %d entries, and its cursor is a text" % Backend.MAX_PAGE)
	var after: String = args.get("cursor", "")
	var page := (_notices_of(user_id)["notices"] as Array).filter(func(notice: Dictionary) -> bool:
		return notice["id"] > after).slice(0, args["limit"])
	return success({"notifications": page, "cursor": page[-1]["id"] if not page.is_empty() else after})


func _delete_notices(user_id: String, ids: Variant, at: int) -> Dictionary:
	if typeof(ids) != TYPE_ARRAY or (ids as Array).size() > Backend.MAX_PAGE \
			or not (ids as Array).all(func(id: Variant) -> bool: return Backend.is_text(id)):
		return failure(BackendResult.INVALID, "ids must be a list of at most %d texts" % Backend.MAX_PAGE)
	var kept := _notices_of(user_id)
	var left := (kept["notices"] as Array).filter(func(notice: Dictionary) -> bool: return not ids.has(notice["id"]))
	if left.size() < (kept["notices"] as Array).size():
		kept["notices"] = left
		storage.put(NOTICES, user_id, user_id, kept, HostStorage.READ_NONE, HostStorage.WRITE_NONE, "", at)
	return success()


func _is_taken(username: String) -> bool:
	for id: String in _users:
		if _users[id]["username"] == username:
			return true
	return false


## The first free name from the count of users on: another user may have chosen one of them.
func _free_name() -> String:
	var number := _users.size() + 1
	while _is_taken("Colonist%04d" % number):
		number += 1
	return "Colonist%04d" % number


## The old refresh token stays good until it expires, so a refresh whose answer was lost can be
## asked for again.
func _refresh(args: Dictionary, at: int) -> Dictionary:
	if not Backend.is_text(args.get("refresh_token")):
		return failure(BackendResult.INVALID, "the refresh token must be a text")
	var user_id := _holder(_refresh_tokens, args["refresh_token"], at)
	if user_id == "":
		return failure(BackendResult.UNAUTHENTICATED, "the refresh token is unknown or expired")
	return _open_session(user_id, at)


func _open_session(user_id: String, at: int) -> Dictionary:
	_drop_expired(_tokens, at)
	_drop_expired(_refresh_tokens, at)
	var token := _make_token(user_id, at)
	var refresh_token := _make_token(user_id, at)
	_tokens[token] = {"user_id": user_id, "expires_at": at + TOKEN_SECONDS}
	_refresh_tokens[refresh_token] = {"user_id": user_id, "expires_at": at + REFRESH_SECONDS}
	return success({"token": token, "refresh_token": refresh_token, "user_id": user_id,
		"username": _users[user_id]["username"], "expires_at": at + TOKEN_SECONDS,
		"refresh_expires_at": at + REFRESH_SECONDS})


## Unique (the count), and out of anyone's reach without the secret: HMAC-SHA256 keyed by it over
## what the token is for, all of which another user could know.
func _make_token(user_id: String, at: int) -> String:
	_tokens_made += 1
	var subject := "%s:%d:%d" % [user_id, at, _tokens_made]
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, _secret.to_utf8_buffer(),
		subject.to_utf8_buffer()).hex_encode()


static func _holder(tokens: Dictionary, token: String, at: int) -> String:
	if token == "" or not tokens.has(token) or int(tokens[token]["expires_at"]) <= at:
		return ""
	return tokens[token]["user_id"]


static func _drop_expired(tokens: Dictionary, at: int) -> void:
	for token: String in tokens.keys():
		if int(tokens[token]["expires_at"]) <= at:
			tokens.erase(token)


## An RPC's answer carries the server's time in its payload, as the real server's functions will.
## With a request_id, the answer is kept and given again to the same call of the same user, at its
## new time.
func _rpc(user_id: String, args: Dictionary, at: int) -> Dictionary:
	if not Backend.is_text(args.get("id")) or typeof(args.get("payload")) != TYPE_DICTIONARY:
		return failure(BackendResult.INVALID, "the function's id must be a text and its payload an object")
	var id: String = args["id"]
	var body: Dictionary = args["payload"]
	if not _rpcs.has(id):
		return failure(BackendResult.NOT_FOUND, "no function '%s'" % id)
	var repeatable := body.has("request_id")
	if repeatable and not Backend.is_text(body["request_id"]):
		return failure(BackendResult.INVALID, "a request_id is a text of 1 to %d characters" % Backend.TEXT_MAX)
	var result: Dictionary = {}
	if repeatable:
		result = _kept_answer(user_id, id, body["request_id"])
	if result.is_empty():
		var given: Variant = _rpcs[id].call(user_id, body, at)
		if not _is_answer(given):
			push_error("The function '%s' gave no answer that can be kept" % id)
			given = failure(BackendResult.INTERNAL, "the function '%s' failed" % id)
		result = given
		if repeatable:
			_keep_answer(user_id, id, body["request_id"], result)
	if result["ok"] == true:
		result = result.duplicate(true)
		result["payload"]["server_time"] = at
	return result


func _kept_answer(user_id: String, id: String, request_id: String) -> Dictionary:
	for entry: Array in _answers.get(user_id, []):
		if entry[0] == id and entry[1] == request_id:
			return entry[2]
	return {}


func _keep_answer(user_id: String, id: String, request_id: String, result: Dictionary) -> void:
	if not _answers.has(user_id):
		_answers[user_id] = []
	var kept: Array = _answers[user_id]
	var texts: Array = _answer_texts.get_or_add(user_id, [])
	kept.append([id, request_id, result])
	texts.append("")
	if kept.size() > ANSWERS_KEPT:
		kept.remove_at(0)
		texts.remove_at(0)
	changed = true


## The server's time and nothing else: what a client signs in with and keeps its clock by.
func _ping(_user_id: String, _body: Dictionary, _at: int) -> Dictionary:
	return success()


# The shapes of a file's parts, as to_text() writes them.

static func _is_int(value: Variant) -> bool:
	return typeof(value) == TYPE_INT


static func _are_users(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var users: Dictionary = value
	for id: Variant in users:
		if not Backend.is_text(id) or typeof(users[id]) != TYPE_DICTIONARY:
			return false
		var user: Dictionary = users[id]
		if not Backend.is_text(user.get("username")) or not _is_int(user.get("create_time")):
			return false
	return true


static func _are_devices(value: Variant, users: Dictionary) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var devices: Dictionary = value
	for device: Variant in devices:
		if not Backend.is_text(device) or not Backend.is_text(devices[device]) or not users.has(devices[device]):
			return false
	return true


static func _are_answers(value: Variant, users: Dictionary) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var answers: Dictionary = value
	for user: Variant in answers:
		if not users.has(user) or typeof(answers[user]) != TYPE_ARRAY:
			return false
		for entry: Variant in answers[user]:
			if not _is_kept(entry):
				return false
	return true


static func _is_kept(entry: Variant) -> bool:
	return typeof(entry) == TYPE_ARRAY and (entry as Array).size() == 3 and Backend.is_text(entry[0]) \
		and Backend.is_text(entry[1]) and _is_answer(entry[2])


## What a handler may give and a file may hold: the same, so an answer kept can be read back.
static func _is_answer(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY or not Backend.is_plain(value, Backend.MAX_DEPTH + 1):
		return false
	var result: Dictionary = value
	if typeof(result.get("ok")) != TYPE_BOOL:
		return false
	if result["ok"]:
		return typeof(result.get("payload")) == TYPE_DICTIONARY
	return typeof(result.get("code")) == TYPE_STRING and typeof(result.get("message")) == TYPE_STRING
