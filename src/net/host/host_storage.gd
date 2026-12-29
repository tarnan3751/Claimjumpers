class_name HostStorage
extends RefCounted
## The host's stored objects, by Nakama's rules (docs/reference/online.md, **Storage**): each at a
## collection, a key and its owner, its value a JSON object, its version a hash of the value, with
## who may read and write it. Part of OnlineHost, and like it no Node, file or clock.
##
## A client writes only its own objects, and only those it may; the server's side writes any
## (put). An object's permissions do not say who made it: a client may store one with write 0 too.
## So what the game trusts lives in the reserved collections, which only the server's side writes.
##
## An object's owner may be "", for one that is the server's own and no player's.
##
## One set of checks (_fault) stands before everything stored, whoever it came from, and before
## everything loaded, so whatever is stored can be loaded.

## Who may read an object: nobody but the server, its owner, or everyone.
const READ_NONE := 0
const READ_OWNER := 1
const READ_PUBLIC := 2
## Who may write it: nobody but the server, or its owner.
const WRITE_NONE := 0
const WRITE_OWNER := 1
## A write's version that only creates.
const CREATE_ONLY := "*"
## The collections the server's side keeps its objects in: the online rules' (online-rules.md), and
## what each player has been offered to attack (OnlineRpcs).
const RESERVED: Array[String] = ["base", "player", "guard", "attacks", "battle_log", "inbox", "offers", "away",
	"alliance", "alliance_name", "member", "notices", "unit_request", "unit_bots", "alliance_bots", "league_bots",
	"alliance_war", "war", "war_base", "war_member"]
## The longest cursor: a collection, a key and an owner, with the breaks between (_address).
const CURSOR_MAX := 3 * Backend.TEXT_MAX + 2

## The batches written so far, so the host knows when a request changed something.
var writes: int = 0
## The collections no client writes to.
var reserved: Array[String] = RESERVED.duplicate()

## Address (_address) -> the object, as read_objects gives it.
var _objects: Dictionary[String, Dictionary] = {}
## Address -> the object's text in the host's file, for those it has been made for since they last
## changed: a file of a megabyte is mostly bases and battles that have not.
var _texts: Dictionary[String, String] = {}


## The objects of `ids` that `caller` may read; missing and unreadable ones are left out alike, so
## neither tells the caller anything.
func read(caller: String, ids: Variant) -> Dictionary:
	if typeof(ids) != TYPE_ARRAY:
		return OnlineHost.failure(BackendResult.INVALID, "ids must be a list")
	# A short id may stand for a large object: without a bound one request could ask for a gigabyte.
	if (ids as Array).size() > Backend.MAX_PAGE:
		return OnlineHost.failure(BackendResult.INVALID, "over %d ids" % Backend.MAX_PAGE)
	var found := []
	for entry: Variant in ids:
		if typeof(entry) != TYPE_DICTIONARY or not _is_name(entry.get("collection")) \
				or not _is_name(entry.get("key")) or not _is_owner(entry.get("user_id")):
			return OnlineHost.failure(BackendResult.INVALID, "an id is a collection, a key and a user id or \"\"")
		var object := find(entry["collection"], entry["key"], entry["user_id"])
		if not object.is_empty() and _readable(object, caller):
			found.append(object)
	return OnlineHost.success({"objects": found})


## A client's write: every object checked against what the ones before it leave, then all of them
## written, or none.
func write(caller: String, objects: Variant, at: int) -> Dictionary:
	if typeof(objects) != TYPE_ARRAY:
		return OnlineHost.failure(BackendResult.INVALID, "objects must be a list")
	var staged: Dictionary[String, Dictionary] = {}
	var written := []
	for entry: Variant in objects:
		if typeof(entry) != TYPE_DICTIONARY:
			return OnlineHost.failure(BackendResult.INVALID, "an object must be an object")
		var given: Dictionary = entry
		var read_permission: Variant = given.get("read", READ_OWNER)
		var write_permission: Variant = given.get("write", WRITE_OWNER)
		var fault := _fault(given.get("collection"), given.get("key"), caller, given.get("value"), read_permission,
			write_permission)
		if fault != "":
			return OnlineHost.failure(BackendResult.INVALID, fault)
		var collection: String = given["collection"]
		var key: String = given["key"]
		var value: Dictionary = given["value"]
		if not Backend.is_text(given.get("version", ""), 0):
			return OnlineHost.failure(BackendResult.INVALID, "the version of '%s' must be a text" % key)
		if reserved.has(collection):
			return OnlineHost.failure(BackendResult.DENIED, "'%s' is the server's to write" % collection)
		var address := _address(collection, key, caller)
		var before: Dictionary = staged.get(address, _objects.get(address, {}))
		if not before.is_empty() and before["write"] != WRITE_OWNER:
			return OnlineHost.failure(BackendResult.DENIED, "'%s' is not the client's to write" % key)
		if not _version_holds(before, given.get("version", "")):
			return OnlineHost.failure(BackendResult.CONFLICT, "'%s' is at another version" % key)
		var object := _object(before, collection, key, caller, value, read_permission, write_permission, at)
		staged[address] = object
		written.append({"collection": collection, "key": key, "user_id": caller, "version": object["version"]})
	_take(staged)
	return OnlineHost.success({"objects": written})


## The server's own write, whatever the permissions there: {"version"} of what it wrote, `conflict`
## when the object is not at `version` ("" for any, CREATE_ONLY for none), or, with an error logged,
## `invalid` for what could not be loaded again. `user_id` "" for an object of nobody's.
func put(collection: String, key: String, user_id: String, value: Dictionary, read_permission: int,
		write_permission: int, version: String, at: int) -> Dictionary:
	var result := put_all([{"collection": collection, "key": key, "user_id": user_id, "value": value,
		"read": read_permission, "write": write_permission, "version": version}], at)
	if result["ok"]:
		return OnlineHost.success({"version": result["payload"]["versions"][0]})
	return result


## Several of the server's own writes, each as put takes them, all or none: {"versions": [...]} in
## their order. Each is checked against what the ones before it leave. One with "delete" true takes the object
## away instead, at the version it names, and its own version is "".
func put_all(entries: Array, at: int) -> Dictionary:
	var staged: Dictionary[String, Dictionary] = {}
	var versions := []
	for entry: Dictionary in entries:
		var fault := _fault(entry.get("collection"), entry.get("key"), entry.get("user_id"), entry.get("value"),
			entry.get("read"), entry.get("write"))
		if fault != "":
			push_error("The server cannot store '%s' in '%s': %s" % [str(entry.get("key")).c_escape(),
				str(entry.get("collection")).c_escape(), fault])
			return OnlineHost.failure(BackendResult.INVALID, fault)
		var address := _address(entry["collection"], entry["key"], entry["user_id"])
		var before: Dictionary = staged.get(address, _objects.get(address, {}))
		if not _version_holds(before, entry.get("version", "")):
			return OnlineHost.failure(BackendResult.CONFLICT, "'%s' is at another version" % entry["key"])
		if entry.get("delete", false):
			staged[address] = {}
			versions.append("")
			continue
		staged[address] = _object(before, entry["collection"], entry["key"], entry["user_id"],
			Catalog.ints(entry["value"]), entry["read"], entry["write"], at)
		versions.append(staged[address]["version"])
	_take(staged)
	return OnlineHost.success({"versions": versions})


## Forgets an object, whatever its permissions; nothing when there is none.
func remove(collection: String, key: String, user_id: String) -> void:
	var address := _address(collection, key, user_id)
	if _objects.erase(address):
		_texts.erase(address)
		writes += 1


## Every object of a collection, or of one owner's in it, in no order that means anything: for the
## server's side alone. Read them, never change them.
func all(collection: String, user_id: String = "") -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for address: String in _objects:
		var object := _objects[address]
		if object["collection"] == collection and (user_id == "" or object["user_id"] == user_id):
			found.append(object)
	return found


## An object whatever its permissions, for the server's side; {} for none. Read it, never change it.
func find(collection: String, key: String, user_id: String) -> Dictionary:
	return _objects.get(_address(collection, key, user_id), {})


## A page (Backend.list_objects): `args` {"collection", "user_id", "limit", "cursor"}, in order of
## key, then owner. The cursor is the last address given, as it is, so objects added or gone between
## two pages neither repeat nor hide another, and what comes back as one is decoded by nothing.
func list(caller: String, args: Dictionary) -> Dictionary:
	if typeof(args.get("limit")) != TYPE_INT or args["limit"] < 1 or args["limit"] > Backend.MAX_PAGE:
		return OnlineHost.failure(BackendResult.INVALID, "a page has 1 to %d entries" % Backend.MAX_PAGE)
	if not _is_name(args.get("collection")) or not _is_owner(args.get("user_id", "")):
		return OnlineHost.failure(BackendResult.INVALID, "a collection is a name, and a user id one or \"\"")
	var limit: int = args["limit"]
	var collection: String = args["collection"]
	var owner: String = args.get("user_id", "")
	if not Backend.is_text(args.get("cursor", ""), 0, CURSOR_MAX):
		return OnlineHost.failure(BackendResult.INVALID, "the cursor must be a text")
	var after: String = args.get("cursor", "")
	if after != "" and (not after.begins_with(collection + "\n") or after.count("\n") != 2):
		return OnlineHost.failure(BackendResult.INVALID, "the cursor is not this list's")
	var addresses := PackedStringArray()
	for address: String in _objects:
		var object := _objects[address]
		if object["collection"] != collection or address <= after:
			continue
		if owner == "" and object["read"] != READ_PUBLIC or owner != "" and object["user_id"] != owner:
			continue
		if _readable(object, caller):
			addresses.append(address)
	addresses.sort()
	var page := []
	for address: String in addresses.slice(0, limit):
		page.append(_objects[address])
	var next := addresses[limit - 1] if addresses.size() > limit else ""
	return OnlineHost.success({"objects": page, "cursor": next})


## Makes the text of every object that has changed since it last was, and reads it back; whether all of
## them can be.
func prove() -> bool:
	for address: String in _objects:
		if not _texts.has(address):
			var text := JSON.stringify(_objects[address])
			if not _is_object(Backend.read_json(text, Backend.MAX_HOST_DEPTH)):
				push_error("'%s' could not be read back from a file" % address.c_escape())
				return false
			_texts[address] = text
	return true


## Every object as a JSON list, for the host's file; "" when one of them could not be read back.
func to_text() -> String:
	if not prove():
		return ""
	var texts := PackedStringArray()
	for address: String in _objects:
		texts.append(_texts[address])
	return "[%s]" % ",".join(texts)


## The storage of a list to_text() gave, read back; null when any of it is not such an object.
static func from_list(objects: Variant) -> HostStorage:
	if typeof(objects) != TYPE_ARRAY:
		return null
	var storage := HostStorage.new()
	for entry: Variant in objects:
		if not _is_object(entry):
			return null
		var address := _address(entry["collection"], entry["key"], entry["user_id"])
		storage._objects[address] = entry
		storage._texts[address] = JSON.stringify(entry)
	return storage


func _take(staged: Dictionary[String, Dictionary]) -> void:
	for address: String in staged:
		if staged[address].is_empty():
			_objects.erase(address)
		else:
			_objects[address] = staged[address]
		_texts.erase(address)
	writes += 1


## Whether a value read back (Backend.read_json) is an object as _object makes them.
static func _is_object(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var object: Dictionary = value
	return _fault(object.get("collection"), object.get("key"), object.get("user_id"), object.get("value"),
		object.get("read"), object.get("write")) == "" and Backend.is_text(object.get("version")) \
		and typeof(object.get("create_time")) == TYPE_INT and typeof(object.get("update_time")) == TYPE_INT


static func _object(before: Dictionary, collection: String, key: String, user_id: String, value: Dictionary,
		read_permission: int, write_permission: int, at: int) -> Dictionary:
	return {"collection": collection, "key": key, "user_id": user_id, "value": value,
		"version": JSON.stringify(value).md5_text(), "read": read_permission, "write": write_permission,
		"create_time": before.get("create_time", at), "update_time": at}


static func _version_holds(before: Dictionary, version: String) -> bool:
	if version == "":
		return true
	if version == CREATE_ONLY:
		return before.is_empty()
	return before.get("version", "") == version


static func _readable(object: Dictionary, caller: String) -> bool:
	return object["read"] == READ_PUBLIC or object["read"] == READ_OWNER and object["user_id"] == caller


## Why an object cannot be stored, "" when it can.
static func _fault(collection: Variant, key: Variant, user_id: Variant, value: Variant, read_permission: Variant,
		write_permission: Variant) -> String:
	if not _is_name(collection) or not _is_name(key) or not _is_owner(user_id):
		return "a collection, a key and an owner are texts of 1 to %d characters on one line, the owner \"\" for nobody" \
			% Backend.TEXT_MAX
	if typeof(value) != TYPE_DICTIONARY or not Backend.is_plain(value):
		return "a value is an object that JSON gives back as it was, at most %d deep" % Backend.MAX_DEPTH
	if not _is_permission(read_permission, READ_PUBLIC) or not _is_permission(write_permission, WRITE_OWNER):
		return "unknown permissions"
	return ""


## A text with no line break, so an address splits one way only.
static func _is_name(value: Variant) -> bool:
	return Backend.is_text(value) and not (value as String).contains("\n") and Backend.is_plain(value)


static func _is_owner(value: Variant) -> bool:
	return typeof(value) == TYPE_STRING and (value == "" or _is_name(value))


static func _is_permission(value: Variant, most: int) -> bool:
	return typeof(value) == TYPE_INT and value >= 0 and value <= most


static func _address(collection: String, key: String, user_id: String) -> String:
	return "%s\n%s\n%s" % [collection, key, user_id]
