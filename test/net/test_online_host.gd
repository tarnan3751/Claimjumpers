extends TestCase
## The host's accounts, sessions, storage and RPCs, asked directly at times the test names.

const DEVICE := "device-number-one"
const OTHER_DEVICE := "device-number-two"
## The most a byte of any text may cost the checks before it is parsed (microseconds).
const SLOWEST_USEC := 0.5

var host: OnlineHost
var me: String
var other: String


func before_each() -> void:
	host = OnlineHost.new("the test's secret")
	me = _sign_in(DEVICE)["user_id"]
	other = _sign_in(OTHER_DEVICE)["user_id"]


func _sign_in(device: String, at: int = 100) -> Dictionary:
	return host.handle("", {"call": "authenticate", "args": {"device_id": device, "create": true}}, at)["payload"]


func _ask(user: String, call_name: String, args: Dictionary, at: int = 100) -> Dictionary:
	return host.handle(user, {"call": call_name, "args": args}, at)


func _write(user: String, object: Dictionary) -> Dictionary:
	var given := {"collection": "notes", "key": "one", "value": {"n": 1}}
	given.merge(object, true)
	return _ask(user, "write_objects", {"objects": [given]})


func _read(user: String, key: String = "one", owner: String = me) -> Array:
	var ids := [{"collection": "notes", "key": key, "user_id": owner}]
	return _ask(user, "read_objects", {"ids": ids})["payload"]["objects"]


func _code(result: Dictionary) -> String:
	return str(result.get("code", ""))


# --- Sessions --------------------------------------------------------------------

func test_a_device_keeps_its_account() -> void:
	assert_true(me != other and me != "", "two devices, two users")
	assert_eq(_sign_in(DEVICE, 5000)["user_id"], me)


func test_signing_in_refusals() -> void:
	assert_eq(_code(_ask("", "authenticate", {"device_id": "short", "create": true})), BackendResult.INVALID)
	assert_eq(_code(_ask("", "authenticate", {"device_id": "never-seen-before", "create": false})),
		BackendResult.NOT_FOUND)
	var named := {"device_id": "a-third-device", "create": true, "username": "Colonist0001"}
	assert_eq(_code(_ask("", "authenticate", named)), BackendResult.EXISTS)


func test_a_name_someone_chose_blocks_nobody() -> void:
	# The next two that would be given.
	for name: String in ["Colonist0005", "Colonist0006"]:
		var named := {"device_id": "device-of-" + name, "create": true, "username": name}
		assert_eq(_ask("", "authenticate", named)["ok"], true)
	var names := []
	for i: int in 3:
		names.append(_sign_in("device-number-1%d" % i)["username"])
	assert_eq(names, ["Colonist0007", "Colonist0008", "Colonist0009"], "stepping over the ones taken")


func test_a_token_is_out_of_reach_without_the_secret() -> void:
	var token := str(_sign_in(DEVICE, 500)["token"])
	# Everything a token is for is known to others; only the secret is not.
	for guess: int in 20:
		for forged: String in [("%s:%d:%d" % [me, 500, guess]).md5_text(), ("%s:%d:%d" % [me, 500, guess]).sha256_text()]:
			assert_eq(host.user_of(forged, 500), "")
	var tokens := {}
	for secret: String in ["one", "one", "two"]:
		var made := OnlineHost.new(secret)
		var body: Dictionary = made.handle("", {"call": "authenticate", "args": {"device_id": DEVICE, "create": true}}, 500)["payload"]
		tokens[body["token"]] = true
		tokens[body["refresh_token"]] = true
	assert_eq(tokens.size(), 4, "the secret makes the tokens, and one kind is not the other")
	assert_eq(token.length(), 64)


func test_a_token_expires_and_is_refreshed() -> void:
	var session := _sign_in(DEVICE, 1000)
	var token := str(session["token"])
	assert_eq(int(session["expires_at"]), 1000 + OnlineHost.TOKEN_SECONDS)
	assert_eq(host.user_of(token, 1000 + OnlineHost.TOKEN_SECONDS - 1), me)
	assert_eq(host.user_of(token, 1000 + OnlineHost.TOKEN_SECONDS), "")
	var refresh := {"refresh_token": session["refresh_token"]}
	var renewed: Dictionary = _ask("", "refresh_session", refresh, 2000)["payload"]
	assert_true(renewed["token"] != token, "a new token")
	assert_eq(host.user_of(str(renewed["token"]), 2000), me)
	assert_eq(_ask("", "refresh_session", refresh, 2001)["ok"], true, "a lost refresh can be asked for again")
	assert_eq(_code(_ask("", "refresh_session", refresh, 1000 + OnlineHost.REFRESH_SECONDS)),
		BackendResult.UNAUTHENTICATED)


func test_a_call_needs_a_session() -> void:
	assert_eq(_code(_ask("", "read_objects", {"ids": []})), BackendResult.UNAUTHENTICATED)
	var text := JSON.stringify({"token": "made up", "call": "rpc", "args": {"id": "ping", "payload": {}}})
	assert_eq(BackendResult.parse(host.answer(text, 100)).code, BackendResult.UNAUTHENTICATED)


func test_malformed_requests_are_refused() -> void:
	assert_eq(BackendResult.parse(host.answer("not json", 100)).code, BackendResult.INVALID)
	assert_eq(_code(host.handle(me, {"call": "rpc"}, 100)), BackendResult.INVALID)
	assert_eq(_code(_ask(me, "no_such_call", {})), BackendResult.NOT_FOUND)
	assert_eq(_code(_ask(me, "rpc", {"id": "no_such_function", "payload": {}})), BackendResult.NOT_FOUND)
	assert_eq(_code(_ask(me, "rpc", {"id": "ping", "payload": 3})), BackendResult.INVALID)
	assert_eq(_code(_ask(me, "read_objects", {})), BackendResult.INVALID)
	assert_eq(_code(_ask(me, "write_objects", {"objects": [3]})), BackendResult.INVALID)


## What the engine's parser would log a warning for is refused before it, outside strings alone.
func test_numbers_out_of_all_proportion_are_refused() -> void:
	var digits := "1".repeat(Backend.MAX_DIGITS)
	for text: String in ["1e100", "1E+100", "1e-100", "-1e0001", digits + "1", "0." + digits + "1", '"\\\\",1e100', '"a\\"",1e100']:
		assert_true(Backend.holds_long_numbers('{"a":[%s]}' % text), text.left(20))
		assert_eq(Backend.read_json('{"a":[%s]}' % text), {}, text.left(20))
	for text: String in ["1e99", "-1E-99", digits, "0." + digits, str(Backend.MAX_NUMBER), '"1e999"', '"\\"1e999"', '"%s"' % (digits + "1"),
			'"%s"' % "\\\"".repeat(100_000), '"5e1000","e123"', "true,false,null"]:
		assert_false(Backend.holds_long_numbers('{"a":[%s]}' % text), text.left(20))
	assert_true(Backend.is_plain({"half": 0.5, "third": 1.0 / 3.0, "hash": "1e999" + digits + digits}))


## The time a text takes goes with its length, whatever is in it: each at the 256 KB of a request and the 512 KB
## of a server's frame, no number seen in any, and none slower a byte than SLOWEST_USEC allows.
func test_no_text_makes_the_door_slow() -> void:
	for size: int in [Backend.MAX_HTTP_BYTES, 512 * 1024]:
		for part: String in ['\\"', "\\", '"', '"\\', '\\\\"', '"\\\\', "\\\n", "1", "1,", "[", "e+", "é", "x"]:
			for open: String in ['{"a":"', '{"a":', ""]:
				for end: String in ["", "\\", '"']:
					var text := open + part.repeat((size - 10) / part.to_utf8_buffer().size()) + end
					var started := Time.get_ticks_usec()
					Backend.holds_long_numbers(text)
					Backend.holds_controls(text)
					var took := Time.get_ticks_usec() - started
					assert_true(took < size * SLOWEST_USEC, "%d of %s%s%s: %.0f ms" % [size, open, part.c_escape(), end, took / 1000.0])
	var hostile := '{"a":"' + '\\"'.repeat(Backend.MAX_HTTP_BYTES / 2 - 10)
	assert_false(Backend.holds_long_numbers(hostile + "1e999"), "all of it one string")
	assert_true(Backend.holds_long_numbers(hostile + '",1e999'), "ended, and a number after it")


# --- Storage ---------------------------------------------------------------------

func test_a_batch_takes_objects_away_with_the_rest() -> void:
	var storage := host.storage
	var version: String = storage.put("base", "a", "", {"n": 1}, 0, 0, "", 5)["payload"]["version"]
	var gone := {"collection": "base", "key": "a", "user_id": "", "value": {}, "read": 0, "write": 0, "version": version, "delete": true}
	var made := {"collection": "base", "key": "b", "user_id": "", "value": {"n": 2}, "read": 0, "write": 0, "version": "*"}
	assert_eq(storage.put_all([made, gone.merged({"version": "another"}, true)], 6)["code"], BackendResult.CONFLICT)
	assert_eq([storage.find("base", "a", "")["value"], storage.find("base", "b", "")], [{"n": 1}, {}], "all or none")
	assert_true(storage.put_all([gone, made], 6)["ok"])
	assert_eq([storage.find("base", "a", ""), storage.find("base", "b", "")["value"]], [{}, {"n": 2}])
	assert_eq(storage.put_all([gone], 7)["code"], BackendResult.CONFLICT, "gone already")
	assert_true(storage.put_all([made.merged({"key": "a"}, true)], 7)["ok"], "and may be made again")
	assert_eq(HostStorage.from_list(Catalog.ints(JSON.parse_string(storage.to_text())))._objects.size(), 2)


func test_a_read_names_so_many_objects_at_most() -> void:
	_write(me, {})
	var ids := []
	for i: int in Backend.MAX_PAGE:
		ids.append({"collection": "notes", "key": "one", "user_id": me})
	assert_eq(_ask(me, "read_objects", {"ids": ids})["payload"]["objects"].size(), Backend.MAX_PAGE)
	ids.append(ids[0])
	assert_eq(_code(_ask(me, "read_objects", {"ids": ids})), BackendResult.INVALID)


func test_a_write_is_read_back() -> void:
	var written := _write(me, {})
	assert_eq(written["ok"], true)
	var object: Dictionary = _read(me)[0]
	assert_eq(object["value"], {"n": 1})
	assert_eq(object["version"], written["payload"]["objects"][0]["version"])
	assert_eq(object["user_id"], me)


func test_a_value_must_be_an_object() -> void:
	for value: Variant in [3, "text", [1, 2], null]:
		assert_eq(_code(_write(me, {"value": value})), BackendResult.INVALID, str(value))
	assert_eq(_code(_write(me, {"key": ""})), BackendResult.INVALID)
	assert_eq(_code(_write(me, {"key": "a\nb"})), BackendResult.INVALID)
	assert_eq(_code(_write(me, {"read": 7})), BackendResult.INVALID)


func test_conditional_writes() -> void:
	assert_eq(_code(_write(me, {"version": "abc"})), BackendResult.CONFLICT, "no object at any version")
	var first: Dictionary = _write(me, {"version": "*"})["payload"]["objects"][0]
	assert_eq(_code(_write(me, {"version": "*"})), BackendResult.CONFLICT, "create only")
	var second: Dictionary = _write(me, {"version": first["version"], "value": {"n": 2}})["payload"]["objects"][0]
	assert_true(second["version"] != first["version"], "the version follows the value")
	assert_eq(_code(_write(me, {"version": first["version"], "value": {"n": 3}})), BackendResult.CONFLICT, "a stale version")
	assert_eq(_read(me)[0]["value"], {"n": 2})
	assert_eq(_write(me, {"value": {"n": 4}})["ok"], true, "unconditional")


func test_a_batch_is_written_whole_or_not_at_all() -> void:
	var objects := [
		{"collection": "notes", "key": "a", "value": {"n": 1}},
		{"collection": "notes", "key": "b", "value": {"n": 1}, "version": "stale"},
	]
	assert_eq(_code(_ask(me, "write_objects", {"objects": objects})), BackendResult.CONFLICT)
	assert_eq(_read(me, "a"), [])


func test_permissions() -> void:
	_write(me, {"key": "own"})
	_write(me, {"key": "public", "read": HostStorage.READ_PUBLIC})
	_write(me, {"key": "secret", "read": HostStorage.READ_NONE})
	assert_eq(_read(me, "own").size(), 1)
	assert_eq(_read(other, "own"), [])
	assert_eq(_read(other, "public").size(), 1)
	assert_eq(_read(me, "secret"), [], "not even its owner")
	host.storage.put("notes", "server", me, {"n": 1}, HostStorage.READ_OWNER, HostStorage.WRITE_NONE, "", 100)
	assert_eq(_code(_write(me, {"key": "server"})), BackendResult.DENIED)
	assert_eq(_read(me, "server").size(), 1)


func test_a_client_cannot_plant_the_servers_objects() -> void:
	for collection: String in HostStorage.RESERVED:
		var forged := {"collection": collection, "value": {"trophies": 9999}, "read": 2, "write": 0}
		assert_eq(_code(_write(me, forged)), BackendResult.DENIED, collection)
		assert_true(host.storage.put(collection, "one", me, {"n": 1}, 2, 0, HostStorage.CREATE_ONLY, 100)["ok"],
			"%s is the server's" % collection)
	host.storage.reserved.append("notes")
	assert_eq(_code(_write(me, {})), BackendResult.DENIED, "one more, once it is named")


func test_the_server_writes_conditionally_too() -> void:
	var put := func(by: String, version: String) -> Dictionary:
		return host.storage.put("guard", "lock", me, {"by": by}, 0, 0, version, 100)
	var first: Dictionary = put.call("a", HostStorage.CREATE_ONLY)
	assert_eq(first["ok"], true)
	assert_eq(_code(put.call("b", HostStorage.CREATE_ONLY)), BackendResult.CONFLICT, "of two who would take it, one does")
	assert_eq(host.storage.find("guard", "lock", me)["value"], {"by": "a"})
	assert_eq(put.call("c", first["payload"]["version"])["ok"], true)


func test_the_servers_batch_is_written_whole_or_not_at_all() -> void:
	var entry := func(key: String, version: String) -> Dictionary:
		return {"collection": "guard", "key": key, "user_id": me, "value": {"k": key}, "read": 0, "write": 0, "version": version}
	var written := host.storage.put_all([entry.call("a", "*"), entry.call("b", "")], 100)
	assert_eq((written["payload"]["versions"] as Array).size(), 2)
	var version: String = written["payload"]["versions"][0]
	assert_eq(host.storage.find("guard", "a", me)["version"], version)
	assert_eq(_code(host.storage.put_all([entry.call("c", "*"), entry.call("a", "stale")], 100)), BackendResult.CONFLICT)
	assert_eq(_code(host.storage.put_all([entry.call("c", "*"), entry.call("c", "*")], 100)), BackendResult.CONFLICT,
		"each against what the ones before it leave")
	assert_true(host.storage.find("guard", "c", me).is_empty())
	assert_eq(host.storage.put_all([entry.call("a", version)], 100)["ok"], true)
	host.storage.put("guard", "a", other, {}, 0, 0, "", 100)
	assert_eq([host.storage.all("guard").size(), host.storage.all("guard", me).size(), host.storage.all("base").size()], [3, 2, 0])
	host.storage.remove("guard", "a", me)
	host.storage.remove("guard", "nothing", me)
	assert_eq(host.storage.all("guard", me).size(), 1)


## What a function writes without having read it only creates: an id that something has already, however it was come
## by, is a conflict, and nothing of the batch is stored.
func test_an_unread_object_is_only_ever_created() -> void:
	host.storage.put("attacks", "a", "", {"n": 1}, HostStorage.READ_NONE, HostStorage.WRITE_NONE, "", 1000)
	var writes := ["b", "a"].map(func(key: String) -> Dictionary: return {"collection": "attacks", "key": key, "user_id": "", "value": {"n": 2}})
	assert_eq(OnlineObjects.new(host.storage).commit(writes, [], 1000), BackendResult.CONFLICT)
	assert_eq([host.storage.find("attacks", "a", "")["value"], host.storage.find("attacks", "b", "")], [{"n": 1}, {}])
	var objects := OnlineObjects.new(host.storage)
	for key: String in ["a", "b"]:
		objects.read("attacks", key, "")
	assert_eq(objects.commit(writes, [], 1000), "", "read first, it is written over")
	assert_eq(host.storage.find("attacks", "a", "")["value"], {"n": 2})


func test_listing_pages() -> void:
	for i: int in 5:
		_write(me, {"key": "k%d" % i})
	_write(other, {"key": "k9", "read": HostStorage.READ_PUBLIC})
	var seen := []
	var cursor := ""
	for page: int in 3:
		var body: Dictionary = _ask(me, "list_objects",
			{"collection": "notes", "user_id": me, "limit": 2, "cursor": cursor})["payload"]
		for object: Dictionary in body["objects"]:
			seen.append(object["key"])
		cursor = body["cursor"]
		assert_eq(cursor == "", page == 2, "the last page alone has no cursor")
	assert_eq(seen, ["k0", "k1", "k2", "k3", "k4"])
	var public: Dictionary = _ask(me, "list_objects", {"collection": "notes", "user_id": "", "limit": 10})["payload"]
	assert_eq((public["objects"] as Array).size(), 1, "everyone's public ones")
	var theirs: Dictionary = _ask(other, "list_objects", {"collection": "notes", "user_id": me, "limit": 10})["payload"]
	assert_eq(theirs["objects"], [], "another's own are not listed")


func test_a_page_is_1_to_100() -> void:
	for limit: Variant in [0, -1, 101, "many", null]:
		assert_eq(_code(_ask(me, "list_objects", {"collection": "notes", "user_id": me, "limit": limit})),
			BackendResult.INVALID, str(limit))


## Counts what the engine logs: errors, and lines of any kind.
class Errors extends Logger:
	var count: int = 0
	var lines: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		if error_type != ERROR_TYPE_WARNING:
			count += 1

	func _log_message(_message: String, _error: bool) -> void:
		lines += 1


## Asked as text, as a client would: a cursor no list gave is refused, and the engine logs nothing.
func test_a_cursor_no_list_gave_is_refused() -> void:
	var errors := Errors.new()
	OS.add_logger(errors)
	var token := str(_sign_in(DEVICE)["token"])
	for cursor: String in ["!!!", "/////w==", "bm9uc2Vuc2U=", "%", "notes", "notes\n", "notes\nk", "other\nk\nu",
			"notes\na\nb\nc", "\u00ff\u0001", "x".repeat(HostStorage.CURSOR_MAX + 1)]:
		var text := JSON.stringify({"token": token, "call": "list_objects",
			"args": {"collection": "notes", "user_id": me, "limit": 5, "cursor": cursor}})
		assert_eq(BackendResult.parse(host.answer(text, 100)).code, BackendResult.INVALID, cursor.left(20).c_escape())
	OS.remove_logger(errors)
	assert_eq(errors.count, 0)


# --- Arguments -------------------------------------------------------------------

## Every argument, given everything that is not of its type or its length: always `invalid`.
func test_every_argument_is_checked() -> void:
	var long := "x".repeat(Backend.TEXT_MAX + 1)
	var not_texts := [null, 3, 1.5, true, [], {}, long]
	var id := {"collection": "notes", "key": "one", "user_id": me}
	var object := {"collection": "notes", "key": "one", "value": {}}
	var page := {"collection": "notes", "user_id": me, "limit": 5, "cursor": ""}
	host.add_rpc("count", func(_user: String, _body: Dictionary, _at: int) -> Dictionary: return OnlineHost.success())
	for bad: Variant in not_texts:
		var what := str(bad).left(10)
		for part: String in ["device_id", "username"]:
			var args := {"device_id": "a-new-device-id", "create": true}
			args[part] = bad
			assert_eq(_code(_ask("", "authenticate", args)), BackendResult.INVALID, "%s %s" % [part, what])
		assert_eq(_code(_ask("", "refresh_session", {"refresh_token": bad})), BackendResult.INVALID, "refresh " + what)
		assert_eq(_code(host.handle(me, {"call": bad, "args": {}}, 100)), BackendResult.INVALID, "call " + what)
		assert_eq(_code(_ask(me, "rpc", {"id": bad, "payload": {}})), BackendResult.INVALID, "id " + what)
		assert_eq(_code(_ask(me, "rpc", {"id": "count", "payload": {"request_id": bad}})), BackendResult.INVALID,
			"request_id " + what)
		for part: String in id:
			var asked := id.duplicate()
			asked[part] = bad
			assert_eq(_code(_ask(me, "read_objects", {"ids": [asked]})), BackendResult.INVALID, "%s %s" % [part, what])
		for part: String in ["collection", "key", "version"]:
			var written := object.duplicate()
			written[part] = bad
			assert_eq(_code(_ask(me, "write_objects", {"objects": [written]})), BackendResult.INVALID, "%s %s" % [part, what])
		for part: String in ["collection", "user_id"]:
			var listed := page.duplicate()
			listed[part] = bad
			assert_eq(_code(_ask(me, "list_objects", listed)), BackendResult.INVALID, "%s %s" % [part, what])
	for bad: Variant in [null, 3, true, [], {}]:
		assert_eq(_code(_ask(me, "list_objects", page.merged({"cursor": bad}, true))), BackendResult.INVALID, "cursor " + str(bad))
	for bad: Variant in [null, "1", 1.5, true, -1, 3, [], {}]:
		for part: String in ["read", "write"]:
			var written := object.duplicate()
			written[part] = bad
			assert_eq(_code(_ask(me, "write_objects", {"objects": [written]})), BackendResult.INVALID, "%s %s" % [part, bad])
	assert_eq(_code(_ask("", "authenticate", {"device_id": "a-new-device-id", "create": 1})), BackendResult.INVALID)
	assert_eq(BackendResult.parse(host.answer('{"token":3,"call":"rpc","args":{}}', 100)).code, BackendResult.INVALID)
	assert_eq(host._users.size(), 2, "and none of it made an account")
	assert_eq(_read(me), [], "or an object")


# --- Everything stored can be loaded ------------------------------------------------

## The host as its file gives it back; null when it cannot.
func _reloaded() -> OnlineHost:
	return OnlineHost.from_dict(Backend.read_json(host.to_text(), Backend.MAX_HOST_DEPTH))


## Every code point to U+02FF, raw and as an escape, in a name, a key and a value: refused at the door
## or there after a reload.
func test_no_text_makes_the_file_unreadable() -> void:
	var refused: Array[int] = []
	for code: int in 0x300:
		var shapes := ["\\u%04x" % code, "\\u%04X" % code]
		if code != 0 and code != 0x22 and code != 0x5C:
			shapes.append(String.chr(code))
		var out := 0
		for shape: String in shapes:
			host = OnlineHost.new("the test's secret")
			me = _sign_in(DEVICE)["user_id"]
			var named := '{"call":"authenticate","args":{"device_id":"another-device","create":true,"username":"a%sb"}}' % shape
			var signed := BackendResult.parse(host.answer(named, 100))
			var token := str(_sign_in(DEVICE)["token"])
			var written := BackendResult.parse(host.answer(('{"token":"%s","call":"write_objects","args":{"objects":'
				+ '[{"collection":"c","key":"k","value":{"a%s":"%sb"}}]}}') % [token, shape, shape], 100))
			assert_eq(signed.ok, written.ok, "U+%04X as %s" % [code, shape.c_escape()])
			out += 0 if signed.ok else 1
			var again := _reloaded()
			assert_true(again != null, "U+%04X reloads" % code)
			if again != null:
				assert_eq(again.to_text(), host.to_text(), "U+%04X" % code)
				assert_eq(again._users.size(), 2 if signed.ok else 1)
		assert_true(out == 0 or out == shapes.size(), "U+%04X is refused however it is written, or never" % code)
		if out > 0:
			refused.append(code)
	var controls: Array[int] = []
	for code: int in 0x20:
		if not [0x09, 0x0A, 0x0D].has(code):
			controls.append(code)
	controls.append(0x7F)
	assert_eq(refused, controls)


func test_a_control_character_is_found_however_it_is_written() -> void:
	for text: String in ['"\\b"', '"\\f"', '"\\v"', '"\\u0000"', '"\\u000B"', '"\\u001f"', '"\\u007F"',
			'"\\\\\\u0000"', '"a\\\\\\\\\\u0001"', '"' + "\\\\".repeat(100_000) + '\\u0000"']:
		assert_true(Backend.holds_controls(text), text.left(30))
	for text: String in ['"\\t\\n\\r"', '"\\u0009\\u000a\\u000D"', '"\\\\u0000"', '"\\\\\\\\u0000"', '"\\\\b"', '"u0000"',
			'"\\u0020\\u0100\\u1000"', '"\\u00001"'.replace("0000", "0041"), '"' + "\\\\".repeat(100_000) + 'u0000"']:
		assert_false(Backend.holds_controls(text), text.left(30))


func test_a_request_full_of_nuls_logs_nothing() -> void:
	var logged := Errors.new()
	var text := '{"call":"authenticate","args":{"device_id":"%s"}}' % "\\u0000".repeat(43_000)
	assert_true(text.length() > 250_000)
	OS.add_logger(logged)
	var result := host.answer(text, 100)
	OS.remove_logger(logged)
	assert_eq(BackendResult.parse(result).code, BackendResult.INVALID)
	assert_eq(logged.lines + logged.count, 0)


func test_everything_the_host_stores_is_loaded_again() -> void:
	var long := "k".repeat(Backend.TEXT_MAX)
	var deep: Variant = "end"
	for i: int in Backend.MAX_DEPTH - 1:
		deep = [deep]
	var values: Array[Dictionary] = [{}, {"n": Backend.MAX_NUMBER, "m": -Backend.MAX_NUMBER, "half": 0.5, "none": null,
		"yes": true, "text": "tab\tline\nreturn\r \\ \" é 😀", "": "an empty key", "list": [1, [2, {"a": []}]]}, {"deep": deep}]
	for i: int in values.size():
		assert_eq(host.storage.put("base", "k%d" % i, me, values[i], i, i % 2, "", 100)["ok"], true, "value %d" % i)
	assert_eq(host.storage.put("attacks", "a1", "", {"state": "open"}, 0, 0, HostStorage.CREATE_ONLY, 100)["ok"], true,
		"nobody's")
	assert_eq(host.storage.put(long, long, long, {"n": 2.0}, 2, 1, "", 100)["ok"], true, "names at their longest")
	_write(me, {"value": {"from": "a client"}})
	host.add_rpc("echo", func(_user: String, body: Dictionary, _at: int) -> Dictionary: return OnlineHost.success(body))
	host.add_rpc("no", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		return OnlineHost.failure(BackendResult.REJECTED, "target_shielded"))
	for id: String in ["echo", "no"]:
		_ask(me, "rpc", {"id": id, "payload": {"request_id": "r", "values": values}})
	var again := _reloaded()
	assert_true(again != null)
	assert_eq(again.to_text(), host.to_text())
	assert_eq(again.storage.find("attacks", "a1", "")["value"], {"state": "open"})
	assert_eq(again.storage.find(long, long, long)["value"], {"n": 2})
	host = again
	assert_eq(_read(me, "a1", ""), [], "read of nobody's object: not public")
	assert_eq(host._kept_answer(me, "no", "r")["message"], "target_shielded", "an answer kept")


## The server's own code is held to the same, and told so where nobody can miss it.
func test_the_server_cannot_store_what_it_could_not_load() -> void:
	var before := host.to_text()
	var deep: Variant = 1
	for i: int in Backend.MAX_DEPTH:
		deep = [deep]
	var logged := Errors.new()
	OS.add_logger(logged)
	var wrong := 0
	for value: Dictionary in [{"n": Backend.MAX_NUMBER + 1}, {"n": INF}, {"n": NAN}, {"t": "a\u000bb"}, {"t\u0001": 1}, {1: 2},
			{"cell": Vector2i(1, 2)}, {"name": &"name"}, {"deep": deep}, {"bytes": PackedByteArray([1])}]:
		wrong += 1
		assert_eq(_code(host.storage.put("base", "k", me, value, 0, 0, "", 100)), BackendResult.INVALID, str(value).left(40))
	for name: String in ["", "a\nb", "k".repeat(Backend.TEXT_MAX + 1), "a\u000bb"]:
		wrong += 2
		assert_eq(_code(host.storage.put(name, "k", me, {}, 0, 0, "", 100)), BackendResult.INVALID)
		assert_eq(_code(host.storage.put("base", name, me, {}, 0, 0, "", 100)), BackendResult.INVALID)
	for permissions: Vector2i in [Vector2i(3, 0), Vector2i(0, 2), Vector2i(-1, 0)]:
		wrong += 1
		assert_eq(_code(host.storage.put("base", "k", me, {}, permissions.x, permissions.y, "", 100)), BackendResult.INVALID)
	var given := [null]
	host.add_rpc("bad", func(_user: String, _body: Dictionary, _at: int) -> Variant: return given[0])
	for answer: Variant in [null, 3, {}, {"ok": true}, {"ok": true, "payload": []}, {"ok": false, "code": "x"},
			{"ok": true, "payload": {"v": "\u000b"}}, {"ok": true, "payload": {"c": Vector2i.ZERO}}]:
		wrong += 1
		given[0] = answer
		assert_eq(_code(_ask(me, "rpc", {"id": "bad", "payload": {}})), BackendResult.INTERNAL, str(answer))
	OS.remove_logger(logged)
	assert_eq(logged.count, wrong, "each one an error in the log")
	assert_eq(host.to_text(), before, "and nothing kept")


func test_a_host_needs_a_secret_and_a_token() -> void:
	assert_eq(host.user_of("", 100), "")
	assert_eq(BackendResult.parse(host.answer('{"token":"","call":"rpc","args":{"id":"ping","payload":{}}}', 100)).code,
		BackendResult.UNAUTHENTICATED)
	var logged := Errors.new()
	OS.add_logger(logged)
	var open := OnlineHost.new("")
	OS.remove_logger(logged)
	assert_eq(logged.count, 1, "refused as it is made")
	assert_eq(open.handle("", {"call": "authenticate", "args": {"device_id": DEVICE, "create": true}}, 100)["code"],
		BackendResult.INTERNAL)
	assert_eq(BackendResult.parse(open.answer('{"call":"rpc","args":{"id":"ping","payload":{}}}', 100)).code,
		BackendResult.INTERNAL)
	open._tokens[""] = {"user_id": me, "expires_at": 1000}
	assert_eq(open.user_of("", 100), "", "an empty token is nobody's, whatever is held")


# --- RPCs and the file -------------------------------------------------------------

func test_an_rpc_carries_the_servers_time() -> void:
	assert_eq(_ask(me, "rpc", {"id": "ping", "payload": {}}, 777)["payload"], {"server_time": 777})


func test_a_request_id_runs_once_a_user() -> void:
	var runs := [0]
	host.add_rpc("count", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		runs[0] += 1
		return OnlineHost.success({"n": runs[0]}))
	var call_args := {"id": "count", "payload": {"request_id": "r1"}}
	assert_eq(_ask(me, "rpc", call_args, 100)["payload"], {"n": 1, "server_time": 100})
	assert_eq(_ask(me, "rpc", call_args, 105)["payload"], {"n": 1, "server_time": 105}, "the first answer, at its own time")
	assert_eq(_ask(other, "rpc", call_args)["payload"]["n"], 2, "another user's is another request")
	var other_runs := [0]
	host.add_rpc("other", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		other_runs[0] += 1
		return OnlineHost.success({"other": true}))
	assert_eq(_ask(me, "rpc", {"id": "other", "payload": {"request_id": "r1"}})["payload"]["other"], true,
		"nor is another call's")
	assert_eq(other_runs[0], 1)
	host = OnlineHost.from_dict(Backend.read_json(host.to_text()))
	host.add_rpc("count", func(_user: String, _body: Dictionary, _at: int) -> Dictionary: return OnlineHost.success({"n": 99}))
	assert_eq(_ask(me, "rpc", call_args)["payload"]["n"], 1, "a restarted host still knows")
	for i: int in OnlineHost.ANSWERS_KEPT:
		_ask(me, "rpc", {"id": "count", "payload": {"request_id": "later%d" % i}})
	assert_eq(_ask(me, "rpc", call_args)["payload"]["n"], 99, "the oldest are let go")


func test_a_host_survives_its_file() -> void:
	_write(me, {"value": {"n": 7, "list": [1, 2]}})
	var again := OnlineHost.from_dict(Backend.read_json(host.to_text()))
	assert_eq(again.to_text(), host.to_text())
	host = again
	assert_eq(_sign_in(DEVICE)["user_id"], me)
	assert_eq(_read(me)[0]["value"], {"n": 7, "list": [1, 2]})


func test_a_file_no_host_wrote_gives_none() -> void:
	_write(me, {})
	host.add_rpc("echo", func(_user: String, body: Dictionary, _at: int) -> Dictionary: return OnlineHost.success(body))
	_ask(me, "rpc", {"id": "echo", "payload": {"request_id": "r"}})
	var good := host.to_text()
	assert_true(OnlineHost.from_dict(Backend.read_json(good)) != null)
	assert_true(OnlineHost.from_dict({}) == null)
	assert_true(OnlineHost.from_dict({"devices": []}) == null)
	assert_true(OnlineHost.from_dict({"objects": [1]}) == null)
	var object: Dictionary = Backend.read_json(good)["objects"][0]
	var wrong := {
		"version": [null, 0, 2, "1", [], true],
		"secret": [null, "", 3],
		"users": [null, [], {me: 3}, {me: {}}, {me: {"username": 3, "create_time": 1}}, {me: {"username": "x"}}],
		"devices": [null, [], 3, {DEVICE: 3}, {DEVICE: "nobody"}, {"": me}],
		"answers": [null, [], {me: 3}, {me: [3]}, {me: [[]]}, {me: [["echo", "r"]]}, {me: [["echo", "r", 3]]},
			{me: [["echo", "r", {"ok": true}]]}, {me: [["echo", "r", {"ok": false}]]}, {"nobody": []}],
		"objects": [null, {}, [1], [{}], [object.merged({"key": 3}, true)], [object.merged({"value": []}, true)],
			[object.merged({"read": 9}, true)], [object.merged({"write": "1"}, true)],
			[object.merged({"update_time": null}, true)]],
	}
	for part: String in wrong:
		var missing := Backend.read_json(good)
		missing.erase(part)
		assert_true(OnlineHost.from_dict(missing) == null, "no %s" % part)
		for value: Variant in wrong[part]:
			var data := Backend.read_json(good)
			data[part] = value
			assert_true(OnlineHost.from_dict(data) == null, "%s: %s" % [part, value])


func test_only_a_change_marks_the_host_changed() -> void:
	host.changed = false
	_ask(me, "rpc", {"id": "ping", "payload": {}})
	_read(me)
	_sign_in(DEVICE)
	_write(me, {"version": "stale"})
	assert_false(host.changed)
	_write(me, {})
	assert_true(host.changed)


# --- Connections ----------------------------------------------------------------------

func test_a_connection_is_whoever_opened_its_socket() -> void:
	var open := func(user: String, session: String) -> bool:
		return host.handle(user, {"call": "open_socket", "args": {}}, 100, session)["ok"]
	assert_true(open.call(me, "one") and open.call(other, "two") and open.call(me, ""))
	assert_eq([host.socket_user("one"), host.socket_user("two"), host.socket_user(""), host.socket_user("none")], [me, other, "", ""])
	host.end_session("one")
	host.end_session("never there")
	assert_eq([host.socket_user("one"), host.socket_user("two")], ["", other])
	assert_true(open.call(me, "two"))
	assert_eq(host.socket_user("two"), me, "opened again by another")
	assert_true(_reloaded()._sockets.is_empty(), "and none outlives the host")
