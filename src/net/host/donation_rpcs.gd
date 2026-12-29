class_name DonationRpcs
extends RefCounted
## The server's functions for units given between members of an alliance (docs/reference/online.md, **Units
## given**), beside the online game's others (OnlineRpcs, which makes this): each reads the stored objects, asks a
## rule (DonationRules), stores what it gives in one batch, and then has the alliance's room told. A line lost on the
## way there loses nothing: the request is what is stored, and units_requests reads it. Nothing is decided here.
## Plain logic, like the host.

const IDS := ["units_ask", "units_give", "units_requests"]

## The simulated members who ask and give, null where there are none.
var bots: SimulatedDonations
## Whether raids of a player's time away are still to be fought: is_raided(user_id: String, at: int) -> bool.
var is_raided: Callable
## Closes the attacks past their time that any of some players has a part in: close_late(players: Array, at: int).
var close_late: Callable

var _host: OnlineHost
var _catalog: Catalog
var _objects: OnlineObjects
var _alliances: AllianceRpcs
var _chat: AllianceChat


func _init(host: OnlineHost, catalog: Catalog, objects: OnlineObjects, alliances: AllianceRpcs, chat: AllianceChat) -> void:
	_host = host
	_catalog = catalog
	_objects = objects
	_alliances = alliances
	_chat = chat
	for id: String in IDS:
		host.add_rpc(id, _call.bind(id))


func _call(user_id: String, body: Dictionary, at: int, id: String) -> Dictionary:
	_objects.begin(at)
	var problem := _check(body, id)
	if problem != "":
		return OnlineHost.failure(BackendResult.INVALID, problem)
	if _catalog.online.is_empty():
		return _rejected(AttackRules.ERR_NO_RULES)
	if _objects.read(AttackRules.BASE, user_id, user_id).is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	if id != "units_requests":
		# Both read the player's stored base as it is now, and a gift moves it on: an attack past its time is closed
		# and the raids are fought first. Whom a gift is for has neither waited for (DonationRules.give).
		close_late.call([user_id], at)
		if is_raided.call(user_id, at):
			return _rejected(OnlineApi.ERR_RAIDED)
	_chat.catch_up(user_id, at)
	var alliance := _alliances.alliance_of(_alliances.member_of(user_id)["alliance_id"])
	match id:
		"units_ask":
			return _ask(user_id, alliance, at)
		"units_give":
			return _give(user_id, body, alliance, at)
	return _requests(user_id, alliance, at)


## Whether `body` has a call's arguments, each of its type; "" or what is wrong. What else is in it is
## nobody's to read.
static func _check(body: Dictionary, id: String) -> String:
	var texts: Array[String] = []
	if id != "units_requests":
		texts.append("request_id")
	if id == "units_give":
		texts.append("user_id")
		if BaseState.bounded_whole(body.get("asked_at")) < 0 or BaseState.bounded_whole(body.get("rev")) < 0 \
				or typeof(body.get("units")) != TYPE_DICTIONARY:
			return "asked_at and rev must be whole numbers and units an object"
	for name: String in texts:
		if not Backend.is_text(body.get(name)) or (body[name] as String).contains("\n"):
			return "%s must be a text of 1 to %d characters on one line" % [name, Backend.TEXT_MAX]
	return ""


func _ask(user_id: String, alliance: Dictionary, at: int) -> Dictionary:
	var answer := DonationRules.ask(_catalog, user_id, _objects.read(AttackRules.BASE, user_id, user_id), alliance,
		request_of(user_id), at)
	var refused := store(answer, alliance, at)
	if refused != "":
		return _refusal(refused, answer)
	return OnlineHost.success({"request": _shown(answer["request"], user_id), "ask_at": DonationRules.ask_at(_catalog, answer["request"])})


func _give(user_id: String, body: Dictionary, alliance: Dictionary, at: int) -> Dictionary:
	var to: String = body["user_id"]
	var answer := DonationRules.give(_catalog, body["units"], int(body["asked_at"]),
		side(user_id).merged({"rev": int(body["rev"])}), side(to), alliance, request_of(to), at)
	var refused := store(answer, alliance, at, user_id)
	if refused != "":
		return _refusal(refused, answer)
	return OnlineHost.success({"request": _shown(answer["request"], user_id),
		"events": (_objects.inbox(user_id)["events"] as Array).slice(0, OnlineApi.EVENTS_SENT)})


## The requests of the player's alliance that are open, the oldest first, their own among them, and when they may
## ask again.
func _requests(user_id: String, alliance: Dictionary, at: int) -> Dictionary:
	var open := (alliance.get("members", []) as Array).map(func(entry: Dictionary) -> Dictionary: return request_of(entry["user_id"])).filter(
		func(request: Dictionary) -> bool: return DonationRules.is_open(_catalog, request, alliance, at))
	open.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["asked_at"] < b["asked_at"] or a["asked_at"] == b["asked_at"] and a["user_id"] < b["user_id"])
	return OnlineHost.success({"requests": open.map(_shown.bind(user_id)), "ask_at": DonationRules.ask_at(_catalog, request_of(user_id))})


## Has the simulated members of an alliance ask and give what they would have by `at`.
func catch_up(alliance: Dictionary, at: int) -> void:
	if bots != null:
		bots.catch_up(self, alliance, at)


# --- Stored objects ------------------------------------------------------------------

func objects() -> OnlineObjects:
	return _objects


## A player's last request, {} for none.
func request_of(user_id: String) -> Dictionary:
	return _objects.read(DonationRules.REQUEST, user_id, user_id)


## A player as a side of a gift. A simulated one's base is nobody's: {}.
func side(user_id: String) -> Dictionary:
	if SimulatedWorld.is_simulated({"user_id": user_id}):
		return {"user_id": user_id, "base": {}, "guard": {}}
	return {"user_id": user_id, "base": _objects.read(AttackRules.BASE, user_id, user_id),
		"guard": _objects.read(AttackRules.GUARD, user_id, user_id)}


## Stores a rule's answer, a request made or, `by` a member, a gift for it, and has the alliance's room told of it; ""
## or why it was not stored. `talk`: whether the room's simulated talk is brought up to it first.
func store(answer: Dictionary, alliance: Dictionary, at: int, by: String = "", talk: bool = true) -> String:
	if answer["error"] != "":
		return answer["error"]
	var refused := _objects.commit(answer["writes"], answer["events"], at)
	if refused == "":
		_chat.tell(alliance, ChatRules.units_line(answer["request"], by), at, talk)
	return refused


## What a call is answered when `store` gave `refused`: the rule's refusal, or that something was changed meanwhile.
static func _refusal(refused: String, answer: Dictionary) -> Dictionary:
	return _rejected(refused) if answer["error"] != "" else OnlineHost.failure(refused, "the request or a base changed meanwhile")


func _shown(request: Dictionary, user_id: String) -> Dictionary:
	var shown := DonationRules.seen(_catalog, request, user_id)
	shown["name"] = _name_of(request["user_id"])
	for gift: Dictionary in shown.get("gifts", []):
		gift["name"] = _name_of(gift["user_id"])
	return shown


func _name_of(user_id: String) -> String:
	return _alliances.card_of(user_id).get("name", "")


static func _rejected(code: String) -> Dictionary:
	return OnlineHost.failure(BackendResult.REJECTED, code)
