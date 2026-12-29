class_name AllianceRpcs
extends RefCounted
## The server's functions for alliances (docs/reference/online.md, **The RPCs**), beside the online game's
## others (OnlineRpcs, which makes this): each reads the stored objects, asks a rule (AllianceRules), and
## stores what it gives in one batch, then tells whom the rule says. Nothing about an alliance is decided
## here. Plain logic, like the host.

const IDS := ["alliance_found", "alliance_search", "alliance_get", "alliance_join", "alliance_cancel", "alliance_leave",
	"alliance_accept", "alliance_decline", "alliance_kick", "alliance_set_role", "alliance_settings"]
## The calls that only look, and take no request_id.
const LOOKS := ["alliance_search", "alliance_get"]

## The simulated players' alliances, null where there are none.
var bots: SimulatedAlliances
## Whether raids of a player's time away are still to be fought: is_raided(user_id: String, at: int) -> bool.
var is_raided: Callable
## Told of every alliance there was that has been stored anew: changed(before: Dictionary, after: Dictionary ({} for
## one that is gone), by: String (who changed it), at: int).
var changed: Callable
## What the end of an alliance does to its war: ends(alliance_id: String, at: int) -> {"writes", "war"}, the writes for the
## batch that ends it; and told once that is stored: ended(war: Dictionary, at: int).
var ends: Callable
var ended: Callable

var _host: OnlineHost
var _catalog: Catalog
var _objects: OnlineObjects


func _init(host: OnlineHost, catalog: Catalog, objects: OnlineObjects) -> void:
	_host = host
	_catalog = catalog
	_objects = objects
	for id: String in IDS:
		host.add_rpc(id, _call.bind(id))


# --- The calls -----------------------------------------------------------------

func _call(user_id: String, body: Dictionary, at: int, id: String) -> Dictionary:
	_objects.begin(at)
	var problem := _check(body, id)
	if problem != "":
		return OnlineHost.failure(BackendResult.INVALID, problem)
	if _catalog.online.is_empty():
		return _rejected(AttackRules.ERR_NO_RULES)
	if _objects.read(AttackRules.PLAYER, user_id, user_id).is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	# These read the player's stored base as it is now, and founding moves it on: the raids first.
	if id in ["alliance_found", "alliance_join"] and is_raided.is_valid() and is_raided.call(user_id, at):
		return _rejected(OnlineApi.ERR_RAIDED)
	if bots != null:
		bots.settle(self, user_id, at)
		bots.catch_up(self, user_id, at)
	match id:
		"alliance_search":
			return _search(body)
		"alliance_get":
			var alliance := alliance_of(body["alliance_id"])
			if alliance.is_empty():
				return _rejected(AllianceRules.ERR_NO_ALLIANCE)
			return OnlineHost.success({"view": _view(alliance, user_id)})
		"alliance_found":
			return _found(user_id, body, at)
		"alliance_join":
			var member := member_of(user_id)
			return _answer(user_id, AllianceRules.join(_catalog, _objects.read(AttackRules.BASE, user_id, user_id),
				alliance_of(body["alliance_id"]), member, card_of(user_id), asked_by(member), at), at)
		"alliance_cancel":
			return _answer(user_id, AllianceRules.cancel(alliance_of(body["alliance_id"]), member_of(user_id), card_of(user_id)), at)
	return _manage(user_id, body, at, id)


## What a member does in their own alliance, whichever it is.
func _manage(user_id: String, body: Dictionary, at: int, id: String) -> Dictionary:
	var member := member_of(user_id)
	var alliance := alliance_of(member["alliance_id"])
	if alliance.is_empty():
		return _rejected(AllianceRules.ERR_NOT_MEMBER)
	var other: String = body.get("user_id", "")
	var theirs := member_of(other)
	match id:
		"alliance_leave":
			var askers := []
			# Its name goes with it when the last one does.
			_objects.read(AllianceRules.NAME, AllianceRules.folded(alliance["name"]), "")
			if (alliance["members"] as Array).size() == 1:
				askers = (alliance["requests"] as Array).map(func(request: Dictionary) -> Dictionary:
					return {"member": member_of(request["user_id"]), "card": card_of(request["user_id"])})
			return _answer(user_id, AllianceRules.leave(alliance, member, card_of(user_id), askers), at)
		"alliance_accept":
			return _answer(user_id, AllianceRules.accept(_catalog, user_id, alliance, theirs, card_of(other), asked_by(theirs), at), at)
		"alliance_decline":
			return _answer(user_id, AllianceRules.decline(user_id, alliance, theirs, card_of(other)), at)
		"alliance_kick":
			return _answer(user_id, AllianceRules.kick(user_id, alliance, theirs, card_of(other)), at)
		"alliance_set_role":
			return _answer(user_id, AllianceRules.set_role(user_id, alliance, other, body["role"]), at)
	return _answer(user_id, AllianceRules.change(_catalog, user_id, alliance, body["description"], body["open"]), at)


## Whether `body` has a call's arguments, each of its type; "" or what is wrong. What else is in it is
## nobody's to read.
static func _check(body: Dictionary, id: String) -> String:
	var texts: Array[String] = []
	if not LOOKS.has(id):
		texts.append("request_id")
	match id:
		"alliance_found":
			if not Backend.is_text(body.get("name"), 0) or typeof(body.get("emblem")) != TYPE_DICTIONARY \
					or BaseState.bounded_whole(body.get("seq")) < 0:
				return "name must be a text, emblem an object and seq a whole number"
		"alliance_search":
			if not Backend.is_text(body.get("name"), 0) or not Backend.is_text(body.get("cursor"), 0):
				return "name and cursor must be texts"
		"alliance_get", "alliance_join", "alliance_cancel":
			texts.append("alliance_id")
		"alliance_accept", "alliance_decline", "alliance_kick", "alliance_set_role":
			texts.append("user_id")
	if id == "alliance_set_role" and typeof(body.get("role")) != TYPE_INT:
		return "role must be a whole number"
	if id in ["alliance_found", "alliance_settings"] and (typeof(body.get("description")) != TYPE_STRING \
			or typeof(body.get("open")) != TYPE_BOOL):
		return "description must be a text and open a truth value"
	for name: String in texts:
		if not Backend.is_text(body.get(name)) or (body[name] as String).contains("\n"):
			return "%s must be a text of 1 to %d characters on one line" % [name, Backend.TEXT_MAX]
	return ""


## Founds an alliance; the answer adds the events the player's base lacks, the charge among them.
func _found(user_id: String, body: Dictionary, at: int) -> Dictionary:
	var base := _objects.read(AttackRules.BASE, user_id, user_id)
	if base.is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	var member := member_of(user_id)
	var alliance_id := ("founded:%s:%s" % [user_id, body["request_id"]]).md5_text()
	# A name no alliance could have is asked for by nobody: the rule refuses it before it matters.
	var named := {}
	if AllianceRules.check_name(_catalog, body["name"]) == "":
		named = _objects.read(AllianceRules.NAME, AllianceRules.folded(body["name"]), "")
	var answer := AllianceRules.found(_catalog, body, alliance_id, alliance_of(alliance_id), base, member, card_of(user_id),
		named, asked_by(member), at)
	var result := _answer(user_id, answer, at)
	if result["ok"]:
		result["payload"]["events"] = (_objects.inbox(user_id)["events"] as Array).slice(0, OnlineApi.EVENTS_SENT)
	return result


## A page of the alliances whose name has `name` in it, whatever its case, all of them for "", in the order
## of their names. The fake's way: a real server asks an index.
func _search(body: Dictionary) -> Dictionary:
	var wanted := AllianceRules.folded(body["name"])
	var found := {}
	for object: Dictionary in _host.storage.all(AllianceRules.NAME):
		# No text has "" in it, by the engine's word.
		if (wanted == "" or (object["key"] as String).contains(wanted)) and object["key"] > body["cursor"]:
			found[object["key"]] = object["value"]["alliance_id"]
	var names := found.keys()
	names.sort()
	var page := names.slice(0, OnlineApi.ALLIANCES_SENT)
	return OnlineHost.success({"cursor": page[-1] if names.size() > page.size() else "",
		"alliances": page.map(func(name: String) -> Dictionary: return AllianceRules.summary(_catalog, alliance_of(found[name])))})


# --- Answers -----------------------------------------------------------------------

## Stores what a rule gave and answers with how the player stands after it.
func _answer(user_id: String, answer: Dictionary, at: int) -> Dictionary:
	if answer["error"] != "":
		return _rejected(answer["error"])
	var refused := store(answer, at, user_id)
	if refused != "":
		return OnlineHost.failure(refused, "the alliance changed meanwhile")
	var after := standing(user_id)
	after["view"] = _view(alliance_of(after["alliance"]["alliance_id"]), user_id) if not after["alliance"].is_empty() else {}
	return OnlineHost.success(after)


## Stores a rule's answer to something `by` did and tells whom it says, but for simulated players; "" or why it was
## not stored.
func store(answer: Dictionary, at: int, by: String = "") -> String:
	var changes := []
	var writes: Array = answer["writes"]
	var war := {}
	for write: Dictionary in answer["writes"]:
		if write["collection"] == AllianceRules.ALLIANCE:
			changes.append([_host.storage.find(AllianceRules.ALLIANCE, write["key"], "").get("value", {}), write["value"]])
			if write.get("delete", false):
				var end: Dictionary = ends.call(write["key"], at)
				writes = writes + end["writes"]
				war = end["war"]
	var refused := _objects.commit(writes, answer["events"], at)
	if refused != "":
		return refused
	if not war.is_empty():
		ended.call(war, at)
	for change: Array in changes:
		if (change[0] as Dictionary).is_empty():
			continue
		if changed.is_valid():
			changed.call(change[0], change[1], by, at)
		_nudge(change[0], change[1], by, at)
	for notice: Dictionary in answer["notices"]:
		if bots != null and SimulatedWorld.is_simulated(notice):
			continue
		if notice.get("withdrawn", false):
			_host.withdraw(notice["user_id"], notice["kind"], notice["content"], at)
			continue
		_host.notify(notice["user_id"], {"subject": notice["kind"], "code": OnlineApi.ALLIANCE_NOTICES[notice["kind"]],
			"content": notice["content"], "sender_id": ""}, at)
	return ""


## Has whoever the rule names look at their alliance again, if they are looking (AllianceRules.nudged). Pushed and not
## kept: whoever misses it sees the change the next time they look.
func _nudge(before: Dictionary, after: Dictionary, by: String, at: int) -> void:
	for user: String in AllianceRules.nudged(before, after, by):
		if bots == null or not SimulatedWorld.is_simulated({"user_id": user}):
			_host.push_once(user, {"id": "changed:" + after["alliance_id"], "subject": OnlineApi.ALLIANCE_NUDGE,
				"code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": after["alliance_id"]}, "sender_id": "", "create_time": at})


## How a player stands: {"alliance": theirs (AllianceRules.standing), "alliance_requests": the ids of those
## they have asked to join}.
func standing(user_id: String) -> Dictionary:
	var member := member_of(user_id)
	return {"alliance": AllianceRules.standing(_catalog, alliance_of(member["alliance_id"]), user_id),
		"alliance_requests": member["requests"]}


## An alliance with its members by their cards, for an officer or the leader those who have asked, and, once it has fought a
## war, how those ended.
func _view(alliance: Dictionary, user_id: String) -> Dictionary:
	var roster := (alliance["members"] as Array).map(func(entry: Dictionary) -> Dictionary: return _person(entry))
	var asking := AllianceRules.requests_seen(alliance, user_id).map(func(entry: Dictionary) -> Dictionary: return _person(entry))
	var view := AllianceRules.summary(_catalog, alliance).merged({"roster": roster, "asking": asking})
	var record := _objects.read(WarRules.RECORD, alliance["alliance_id"], "")
	var wars := {"won": record.get("won", 0), "lost": record.get("lost", 0), "drawn": record.get("drawn", 0)}
	if wars.values().any(func(count: int) -> bool: return count > 0):
		view["wars"] = wars
	return view


func _person(entry: Dictionary) -> Dictionary:
	var card := card_of(entry["user_id"])
	return entry.merged({"name": card["name"], "cc": card["cc"], "points": card["points"], "tier": card["tier"]}, true)


## The writes an attack's own bring with them: the alliances of the players whose cards they change, with their
## points. Two members of one alliance change it once.
func points_writes(writes: Array) -> Array:
	var changed := {}
	for write: Dictionary in writes:
		if write["collection"] != AttackRules.PLAYER or not write["value"].has("alliance"):
			continue
		var id: String = write["value"]["alliance"]["id"]
		var before: Dictionary = changed[id]["value"] if changed.has(id) else alliance_of(id)
		var after := AllianceRules.with_points(before, write["user_id"], write["value"]["points"])
		if not after.is_empty():
			changed[id] = after
	return changed.values()


# --- Stored objects ------------------------------------------------------------------

func objects() -> OnlineObjects:
	return _objects


func alliance_of(alliance_id: String) -> Dictionary:
	return _objects.read(AllianceRules.ALLIANCE, alliance_id, "")


func member_of(user_id: String) -> Dictionary:
	var member := _objects.read(AllianceRules.MEMBER, user_id, user_id)
	return member if not member.is_empty() else AllianceRules.new_member(user_id)


func card_of(user_id: String) -> Dictionary:
	return _objects.read(AttackRules.PLAYER, user_id, user_id)


## The alliances a player has asked to join.
func asked_by(member: Dictionary) -> Array:
	return (member["requests"] as Array).map(alliance_of)


static func _rejected(code: String) -> Dictionary:
	return OnlineHost.failure(BackendResult.REJECTED, code)
