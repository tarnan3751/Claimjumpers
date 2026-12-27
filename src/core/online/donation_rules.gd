class_name DonationRules
extends RefCounted
## Units given between members of an alliance (docs/reference/online-rules.md, **Donations**): asking for some,
## giving some, and what a member sees of a request, over online.json's `donations`. Pure logic, like all of
## src/core, in the shape of every online rule: the stored objects come in with `now`, and what comes out is
##   {"error": "" or a code, "writes": [...], "events": [...], "request": the request as it is afterwards}
## always all of them, an error with nothing in the others.
##
## A player's request is one object, `unit_request`, their own:
##   {"user_id", "alliance_id", "asked_at", "room": the housing it is for,
##    "gifts": [{"user_id", "at", "units": {unit: count}}, ...] in the order they came}
## The next request takes its place, so `asked_at` tells one from another. It is of use while it is open
## (is_open), which nothing has to write when it ends: a player who has left the alliance, or come back to it
## since, has no request there.
##
## A gift is two events, `units_given` for the giver's base and `reinforced` for the receiver's, and both bases
## are written with them. A simulated player's base is {}: their units are made up as they are given and gone
## as they are taken, as a raider's army is (RaidRules).

const REQUEST := "unit_request"

const ERR_ASKED_LATELY := "asked_lately"
const ERR_FULL := "reinforcements_full"
const ERR_OWN := "own_request"
const ERR_GAVE := "already_gave"
const ERR_REQUEST_FULL := "request_full"
const ERR_BAD_GIFT := "bad_gift"
const ERR_TOO_LARGE := "gift_too_large"


# --- Room ------------------------------------------------------------------------

## The housing a base has for reinforcements: the `capacity` of its finished Beacon (online.json's
## alliance.building) at its level, busy or not, as the Hangars'.
static func capacity(state: BaseState) -> int:
	var type: String = state.catalog.online["alliance"]["building"]
	var total := 0
	for id: int in state.buildings:
		var building: BuildingState = state.buildings[id]
		if building.type == type and building.level >= 1:
			total += int(state.catalog.level_stats(type, building.level)["capacity"])
	return total


## The most a base of Command Center `cc` could have: what a simulated player asks for.
static func capacity_at(catalog: Catalog, cc: int) -> int:
	var type: String = catalog.online["alliance"]["building"]
	if catalog.max_count(type, cc) < 1:
		return 0
	for level: int in range(catalog.max_level(type), 0, -1):
		if int(catalog.level_stats(type, level).get("requires_cc", 1)) <= cc:
			return int(catalog.level_stats(type, level)["capacity"])
	return 0


## The housing `units` take, a gift's.
static func housing_of(catalog: Catalog, units: Dictionary) -> int:
	var total := 0
	for unit: String in units:
		total += int(units[unit]) * catalog.unit_housing(unit)
	return total


## The housing a request still has room for.
static func room_left(catalog: Catalog, request: Dictionary) -> int:
	var left := int(request["room"])
	for gift: Dictionary in request["gifts"]:
		left -= housing_of(catalog, gift["units"])
	return left


# --- Asking ------------------------------------------------------------------------

## Whether units can still be given for a request of a member of `alliance`: asked there, since they last came to
## it, no more than open_seconds ago, with room left.
static func is_open(catalog: Catalog, request: Dictionary, alliance: Dictionary, now: int) -> bool:
	return _stands(catalog, request, alliance, now) and room_left(catalog, request) > 0


## When the player whose last request this is ({} for none) may ask again; 0 for at once.
static func ask_at(catalog: Catalog, request: Dictionary) -> int:
	return int(request["asked_at"]) + int(catalog.online["donations"]["wait_seconds"]) if _is_request(request) else 0


## Asks the alliance for units, whichever, as much as the Beacon has room for now. `request` is the player's
## last, {} for none, which this one takes the place of; it is what the wait is counted from, whatever alliance
## it was made in.
static func ask(catalog: Catalog, user_id: String, base: Dictionary, alliance: Dictionary, request: Dictionary,
		now: int) -> Dictionary:
	if AllianceRules.role_of(alliance, user_id) < 0:
		return _refused(AllianceRules.ERR_NOT_MEMBER)
	if now < ask_at(catalog, request):
		return _refused(ERR_ASKED_LATELY)
	var state := _advanced(catalog, base, now)
	var most := capacity(state)
	if most == 0:
		return _refused(AllianceRules.ERR_BEACON)
	if state.reinforcements_used() >= most:
		return _refused(ERR_FULL)
	return asked(user_id, alliance["alliance_id"], most - state.reinforcements_used(), now)


## A request made, nothing asked of a base: a simulated player's.
static func asked(user_id: String, alliance_id: String, room: int, now: int) -> Dictionary:
	var request := {"user_id": user_id, "alliance_id": alliance_id, "asked_at": now, "room": room, "gifts": []}
	return {"error": "", "writes": [_own(REQUEST, request)], "events": [], "request": request}


# --- Giving ------------------------------------------------------------------------

## Gives `units` ({unit: count}, whatever the client sent) for the request a member made at `asked_at`: once a
## member and request, at most giver_housing of housing and what there is room for, out of the units standing in
## the giver's army. `giver` is {"user_id", "base", "guard", "rev"} and `receiver` {"user_id", "base"}, their stored
## objects, a simulated player's base {}. `rev` is the stored base's as the giver's device knew it: a request that
## comes late, after that device has brought its base in step without it, is of a base that has moved on, and gives
## nothing the device has gone on using.
##
## The giver's army may be frozen in an attack that is open, where these units would fight too, so none is given
## then. An attack begins by reading the base and writing the guard, a gift the other way round, so the gift
## counts itself in the guard (`gifts`): of the two at once only one is stored. A time would not do, since a
## version is made of the value and the same second is the same value.
##
## The receiver's base is written at the time it stands at and not moved on: a raid of a time away falls no
## earlier than that time (RaidRules.falls_at), and a gift is not to put one off.
static func give(catalog: Catalog, units: Variant, asked_at: int, giver: Dictionary, receiver: Dictionary,
		alliance: Dictionary, request: Dictionary, now: int) -> Dictionary:
	var by: String = giver["user_id"]
	var to: String = receiver["user_id"]
	if AllianceRules.role_of(alliance, by) < 0:
		return _refused(AllianceRules.ERR_NOT_MEMBER)
	if by == to:
		return _refused(ERR_OWN)
	if not _stands(catalog, request, alliance, now) or request["user_id"] != to or int(request["asked_at"]) != asked_at:
		return _refused(AllianceRules.ERR_NO_REQUEST)
	if (request["gifts"] as Array).any(func(gift: Dictionary) -> bool: return gift["user_id"] == by):
		return _refused(ERR_GAVE)
	var left := room_left(catalog, request)
	var taker: BaseState = null
	if not (receiver["base"] as Dictionary).is_empty():
		taker = BaseState.from_dict(catalog, receiver["base"])
		if taker.online_account != to:
			return _refused(AttackRules.ERR_WRONG_PLAYER)
		# The base may be another than the one that asked, with less of a Beacon or none.
		left = mini(left, capacity(_advanced(catalog, receiver["base"], now)) - taker.reinforcements_used())
	if left <= 0:
		return _refused(ERR_REQUEST_FULL)
	var given := _units_of(catalog, units)
	if given.is_empty():
		return _refused(ERR_BAD_GIFT)
	# A unit takes at least one, so a count is within this before it is multiplied.
	var most := mini(left, int(catalog.online["donations"]["giver_housing"]))
	for unit: String in given:
		if given[unit] > most:
			return _refused(ERR_TOO_LARGE)
	if housing_of(catalog, given) > most:
		return _refused(ERR_TOO_LARGE)
	var writes := []
	var events := []
	if not (giver["base"] as Dictionary).is_empty():
		var state := _advanced(catalog, giver["base"], now)
		if state.online_account != by or (giver["guard"] as Dictionary).get("user_id") != by:
			return _refused(AttackRules.ERR_WRONG_PLAYER)
		if int(giver["base"]["rev"]) != int(giver["rev"]):
			return _refused(AllianceRules.ERR_MOVED_ON)
		var guard: Dictionary = Catalog.ints(giver["guard"])
		if not (guard["attacking"] as Dictionary).is_empty() and int(guard["attacking"]["until"]) > now:
			return _refused(AttackRules.ERR_ATTACKING)
		for unit: String in given:
			if state.army[unit] < given[unit]:
				return _refused(BaseState.ERR_NOT_ENOUGH_UNITS)
		var error := _apply(state, now, giver, {"op": "units_given", "to": to, "units": given}, writes, events)
		if error != "":
			return _refused(error)
		guard["gifts"] = int(guard.get("gifts", 0)) + 1
		writes.append(_own(AttackRules.GUARD, guard))
	if taker != null:
		var error := _apply(taker, taker.now, receiver, {"op": "reinforced", "from": by, "units": given}, writes, events)
		if error != "":
			return _refused(error)
	var after: Dictionary = Catalog.ints(request)
	after["gifts"].append({"user_id": by, "at": now, "units": given})
	writes.append(_own(REQUEST, after))
	return {"error": "", "writes": writes, "events": events, "request": after}


# --- What is shown -------------------------------------------------------------------

## A request as the member `user_id` sees it: whose, when it was made and until when it is open, the housing it is
## for and given so far, and `mine`, what they gave. Who gave what is in the asker's own alone (`gifts`).
static func seen(catalog: Catalog, request: Dictionary, user_id: String) -> Dictionary:
	var mine := {}
	for gift: Dictionary in request["gifts"]:
		if gift["user_id"] == user_id:
			mine = gift["units"]
	var shown := {"user_id": request["user_id"], "asked_at": request["asked_at"],
		"until": int(request["asked_at"]) + int(catalog.online["donations"]["open_seconds"]), "room": request["room"],
		"given": int(request["room"]) - room_left(catalog, request), "mine": mine}
	if request["user_id"] == user_id:
		shown["gifts"] = (request["gifts"] as Array).duplicate(true)
	return shown


# --- Internals -----------------------------------------------------------------

## Whether a stored request is whole: any other counts as none.
static func _is_request(request: Dictionary) -> bool:
	if typeof(request.get("user_id")) != TYPE_STRING or typeof(request.get("alliance_id")) != TYPE_STRING \
			or BaseState.bounded_whole(request.get("asked_at")) < 0 or BaseState.bounded_whole(request.get("room")) < 0 \
			or typeof(request.get("gifts")) != TYPE_ARRAY:
		return false
	for gift: Variant in request["gifts"]:
		if typeof(gift) != TYPE_DICTIONARY or typeof(gift.get("user_id")) != TYPE_STRING or typeof(gift.get("units")) != TYPE_DICTIONARY:
			return false
		for unit: Variant in gift["units"]:
			if BaseState.bounded_whole(gift["units"][unit]) < 0:
				return false
	return true


static func _stands(catalog: Catalog, request: Dictionary, alliance: Dictionary, now: int) -> bool:
	if not _is_request(request) or alliance.is_empty() or request["alliance_id"] != alliance["alliance_id"] \
			or now >= int(request["asked_at"]) + int(catalog.online["donations"]["open_seconds"]):
		return false
	return (alliance["members"] as Array).any(func(entry: Dictionary) -> bool:
		return entry["user_id"] == request["user_id"] and int(entry["joined_at"]) <= int(request["asked_at"]))


## What a client asks to give as {unit: count}, {} unless it is one unit at least, each known and a whole number
## above 0 of it.
static func _units_of(catalog: Catalog, units: Variant) -> Dictionary[String, int]:
	var none: Dictionary[String, int] = {}
	if typeof(units) != TYPE_DICTIONARY or (units as Dictionary).size() > catalog.unit_types().size():
		return none
	var known: Dictionary[String, int] = {}
	for unit: Variant in units:
		var count := BaseState.bounded_whole(units[unit])
		if typeof(unit) != TYPE_STRING or not catalog.has_unit(unit) or count < 1:
			return none
		known[unit] = count
	return known


## Applies an event to a side's base at `at` and adds what comes of it to `writes` and `events`.
static func _apply(state: BaseState, at: int, side: Dictionary, event: Dictionary, writes: Array, events: Array) -> String:
	event["seq"] = state.online_seq + 1
	var error := state.apply(event, at)
	if error == "":
		var user_id: String = side["user_id"]
		writes.append(_write(AttackRules.BASE, user_id, BaseSnapshot.stored_state(state, int(side["base"]["rev"]) + 1,
			str(side["base"]["device"]))))
		events.append({"user_id": user_id, "event": event})
	return error


static func _advanced(catalog: Catalog, base: Dictionary, now: int) -> BaseState:
	var state := BaseState.from_dict(catalog, base)
	state.advance_to(now)
	return state


static func _own(collection: String, value: Dictionary) -> Dictionary:
	return _write(collection, value["user_id"], value)


static func _write(collection: String, user_id: String, value: Dictionary) -> Dictionary:
	return {"collection": collection, "key": user_id, "user_id": user_id, "value": value}


static func _refused(error: String) -> Dictionary:
	return {"error": error, "writes": [], "events": [], "request": {}}
