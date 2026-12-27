class_name AllianceRules
extends RefCounted
## Alliances (docs/reference/online-rules.md, **Alliances**): founding one, joining and asking to, and who
## may do what to whom, over online.json's `alliance`. Pure logic, like all of src/core, in the shape of
## every online rule: the stored objects come in with `now`, and what comes out is
##   {"error": "" or a code, "writes": [...], "events": [...],
##    "notices": [{"user_id", "kind", "content"}, ...], what others are to be told, or, with "withdrawn"
##       true, what one of them need not be told any more,
##    "alliance": the alliance as it is afterwards, {} for none}
## always all of them, an error with nothing in the others. A write may say "delete": true, for an object
## that is gone.
##
## The objects:
##   `alliance`, by its id, nobody's: {"alliance_id", "name", "description", "open", "emblem": {"shape",
##     "colour"}, "creator_id", "created_at", "points": the members' added up, "members": [{"user_id",
##     "role", "joined_at", "points"}] in the order they came, "requests": [{"user_id", "at"}] oldest first}
##   `alliance_name`, by the name as names are compared (folded), nobody's: {"alliance_id"}. Written only
##     where there is none, it is what makes a name one alliance's.
##   `member`, a player's own: {"user_id", "alliance_id": "" for none, "requests": [alliance id, ...]}.
##     Every change of a player's membership writes it, so of two at once only one is stored.
## and the player's card, which shows the alliance ("alliance": {"id", "name", "emblem"}, no such key without
## one). An alliance has one leader, always.

const ALLIANCE := "alliance"
const NAME := "alliance_name"
const MEMBER := "member"

## A member's roles, Nakama's group states; the lower the more they may do. A request is no role yet.
const LEADER := 0
const OFFICER := 1
const PLAIN := 2

## What a player is told of (a notice's `kind`).
const TOLD_ACCEPTED := "accepted"
const TOLD_DECLINED := "declined"
const TOLD_KICKED := "kicked"
const TOLD_PROMOTED := "promoted"
const TOLD_DEMOTED := "demoted"
const TOLD_LEADER := "leader"
const TOLD_DISSOLVED := "dissolved"
const TOLD_ASKED := "asked"

const ERR_BEACON := "needs_beacon"
const ERR_IN_ALLIANCE := "in_alliance"
const ERR_NOT_MEMBER := "not_in_alliance"
const ERR_NO_ALLIANCE := "no_such_alliance"
const ERR_BAD_NAME := "bad_name"
const ERR_NAME_TAKEN := "name_taken"
const ERR_BAD_TEXT := "bad_description"
const ERR_WORDS := "refused_words"
const ERR_BAD_EMBLEM := "bad_emblem"
const ERR_COST := "cannot_afford"
const ERR_MOVED_ON := "base_moved_on"
const ERR_EXISTS := "alliance_exists"
const ERR_FULL := "alliance_full"
const ERR_ASKED := "already_asked"
const ERR_ASKED_ENOUGH := "too_many_requests"
const ERR_ASKED_BY_ENOUGH := "alliance_has_too_many_requests"
const ERR_NO_REQUEST := "no_such_request"
const ERR_NO_MEMBER := "no_such_member"
const ERR_NOT_ALLOWED := "not_allowed"
const ERR_SELF := "not_yourself"
const ERR_NOT_OFFICER := "not_an_officer"
const ERR_LAST_LEADER := "last_leader"
const ERR_BAD_ROLE := "bad_role"


## Characters that break a line or turn the direction of the text, and ones that show nothing: spaces, joiners,
## fillers and selectors. Each a range, first to last.
const TURNING := [[0x061C, 0x061C], [0x200E, 0x200F], [0x2028, 0x202E], [0x2066, 0x2069]]
const UNSEEN := [[0x20, 0x20], [0xA0, 0xA0], [0xAD, 0xAD], [0x034F, 0x034F], [0x115F, 0x1160], [0x1680, 0x1680],
	[0x17B4, 0x17B5], [0x180B, 0x180F], [0x2000, 0x200D], [0x202F, 0x202F], [0x205F, 0x2065], [0x206A, 0x206F],
	[0x2800, 0x2800], [0x3000, 0x3000], [0x3164, 0x3164], [0xFE00, 0xFE0F], [0xFEFF, 0xFEFF], [0xFFA0, 0xFFA0],
	[0xFFF0, 0xFFFB], [0xE0000, 0xE0FFF]]


## A player's `member` object before they have one.
static func new_member(user_id: String) -> Dictionary:
	return {"user_id": user_id, "alliance_id": "", "requests": []}


# --- Names and words --------------------------------------------------------------

## A name as it is kept: no spaces at its ends, and one where there were several.
static func trimmed(name: String) -> String:
	return " ".join(name.strip_edges().split(" ", false))


## A name as names are compared: whatever its case.
static func folded(name: String) -> String:
	return trimmed(name).to_lower()


## "" when `name` can be an alliance's: within name_min and name_max characters once trimmed, each a letter
## or a digit of ASCII, a space or one of name_symbols, a letter or a digit among them, and no refused word.
static func check_name(catalog: Catalog, name: String) -> String:
	var rules: Dictionary = catalog.online["alliance"]
	# Before anything walks it.
	if name.length() > 4 * int(rules["name_max"]):
		return ERR_BAD_NAME
	var kept := trimmed(name)
	if kept.length() < int(rules["name_min"]) or kept.length() > int(rules["name_max"]):
		return ERR_BAD_NAME
	var plain := 0
	for i: int in kept.length():
		if _is_alphanumeric(kept.unicode_at(i)):
			plain += 1
		elif kept[i] != " " and not str(rules["name_symbols"]).contains(kept[i]):
			return ERR_BAD_NAME
	return check_words(catalog, kept) if plain > 0 else ERR_BAD_NAME


## "" when `text` can be an alliance's description: none at all, or at most description_max characters on one
## line, one of them to be seen, with no control character, none that turns the direction of the text, and no
## refused word.
static func check_description(catalog: Catalog, text: String) -> String:
	if text.length() > int(catalog.online["alliance"]["description_max"]):
		return ERR_BAD_TEXT
	var seen := text == ""
	for i: int in text.length():
		var character := text.unicode_at(i)
		if character < 0x20 or character >= 0x7F and character < 0xA0 or _is_among(character, TURNING):
			return ERR_BAD_TEXT
		seen = seen or not _is_among(character, UNSEEN)
	return check_words(catalog, text) if seen else ERR_BAD_TEXT


static func _is_among(character: int, ranges: Array) -> bool:
	return ranges.any(func(ends: Array) -> bool: return character >= ends[0] and character <= ends[1])


## The word filter: ERR_WORDS when one of `text`'s words, whatever its case, is among refused_words.
static func check_words(catalog: Catalog, text: String) -> String:
	var refused: Array = catalog.online["alliance"]["refused_words"]
	if refused.is_empty():
		return ""
	var word := ""
	for i: int in text.length() + 1:
		if i < text.length() and _is_alphanumeric(text.unicode_at(i)):
			word += text[i].to_lower()
			continue
		if word != "" and refused.has(word):
			return ERR_WORDS
		word = ""
	return ""


static func _is_alphanumeric(character: int) -> bool:
	return character >= 0x30 and character <= 0x39 or character >= 0x41 and character <= 0x5A \
		or character >= 0x61 and character <= 0x7A


static func _is_emblem(catalog: Catalog, emblem: Dictionary) -> bool:
	var rules: Dictionary = catalog.online["alliance"]
	for part: Array in [["shape", "emblem_shapes"], ["colour", "emblem_colours"]]:
		var index := BaseState.bounded_whole(emblem.get(part[0]))
		if index < 0 or index >= int(rules[part[1]]):
			return false
	return true


# --- What it needs ----------------------------------------------------------------

## "" when the base `state`, as it is now, has the Beacon that founding an alliance and joining one need, built and
## of the level.
static func check_beacon(catalog: Catalog, state: BaseState) -> String:
	var rules: Dictionary = catalog.online["alliance"]
	for id: int in state.buildings:
		var building: BuildingState = state.buildings[id]
		if building.type == rules["building"] and building.level >= int(rules["building_level"]):
			return ""
	return ERR_BEACON


## The resources that `state` has less of than founding costs, in the catalog's order.
static func short_of(catalog: Catalog, state: BaseState) -> Array[String]:
	var short: Array[String] = []
	var cost: Dictionary = catalog.online["alliance"]["cost"]
	for res: String in catalog.resources:
		if state.resources[res] < int(cost.get(res, 0)):
			short.append(res)
	return short


## "" when a player in the alliance `alliance_id`, "" for none, can found one from the base `state`: the one place
## that says what it needs, for the server (found) and for whoever shows it. `wanted` is as much as is known yet of
## what is to be founded: what it has is checked, whatever it is, and what is left out is not, so a form is asked
## about as it is filled in, and "" for {} says that the base will do. `named` is the `alliance_name` object there is
## for the name, which the server alone knows.
static func check_found(catalog: Catalog, state: BaseState, alliance_id: String, wanted: Dictionary = {},
		named: Dictionary = {}) -> String:
	if alliance_id != "":
		return ERR_IN_ALLIANCE
	var error := check_beacon(catalog, state)
	if error == "" and wanted.has("name"):
		error = check_name(catalog, wanted["name"]) if typeof(wanted["name"]) == TYPE_STRING else ERR_BAD_NAME
	if error == "" and wanted.has("description"):
		error = check_description(catalog, wanted["description"]) if typeof(wanted["description"]) == TYPE_STRING else ERR_BAD_TEXT
	if error == "" and wanted.has("emblem") and (typeof(wanted["emblem"]) != TYPE_DICTIONARY or not _is_emblem(catalog, wanted["emblem"])):
		error = ERR_BAD_EMBLEM
	if error == "" and not named.is_empty():
		error = ERR_NAME_TAKEN
	if error == "" and not short_of(catalog, state).is_empty():
		error = ERR_COST
	return error


## "" when a player can join the alliance that `seen` is the summary of, or ask to: {} for one that is not there, as
## which anything that is no summary counts. `alliance_id` is their own, "" for none, and `requests` the ids of those
## they have asked to join; one that holds anything else may hold this one too, and counts as if it did.
static func check_enter(catalog: Catalog, seen: Dictionary, alliance_id: String, requests: Array) -> String:
	var rules: Dictionary = catalog.online["alliance"]
	if alliance_id != "":
		return ERR_IN_ALLIANCE
	if typeof(seen.get("alliance_id")) != TYPE_STRING or BaseState.bounded_whole(seen.get("members")) < 0 or typeof(seen.get("open")) != TYPE_BOOL:
		return ERR_NO_ALLIANCE
	if int(seen["members"]) >= int(rules["members"]):
		return ERR_FULL
	if not requests.all(func(id: Variant) -> bool: return typeof(id) == TYPE_STRING):
		return ERR_ASKED
	if seen["open"]:
		return ""
	if requests.has(seen["alliance_id"]):
		return ERR_ASKED
	return ERR_ASKED_ENOUGH if requests.size() >= int(rules["requests_player"]) else ""


## The same for a player with the base `state`, which has to have the Beacon.
static func check_join(catalog: Catalog, state: BaseState, seen: Dictionary, alliance_id: String, requests: Array) -> String:
	var error := check_beacon(catalog, state)
	return error if error != "" else check_enter(catalog, seen, alliance_id, requests)


# --- Coming in --------------------------------------------------------------------

## Founds an alliance: `wanted` is {"name", "description", "open", "emblem", "seq"}. The stored base must have a
## built Beacon and hold the cost, which the event `alliance_founded` takes. `there` is the alliance there is
## at `alliance_id`, `named` the `alliance_name` object there is for the name, each {} for none, and `asked` the
## alliances the player has asked to join, whose requests end.
##
## `seq` is the number of the last event of the base it was asked from. Founding is an event itself, so the
## same request met again, however late and whatever has become of the alliance, is of a base that has moved
## on, and founds nothing.
static func found(catalog: Catalog, wanted: Dictionary, alliance_id: String, there: Dictionary, base: Dictionary,
		member: Dictionary, card: Dictionary, named: Dictionary, asked: Array, now: int) -> Dictionary:
	var state := _advanced(catalog, base, now)
	# What only the server knows; whoever is in an alliance is told that first.
	if member["alliance_id"] == "":
		if int(wanted["seq"]) != state.online_seq:
			return _refused(ERR_MOVED_ON)
		if not there.is_empty():
			return _refused(ERR_EXISTS)
	var error := check_found(catalog, state, member["alliance_id"], wanted, named)
	if error != "":
		return _refused(error)
	var cost: Dictionary = Catalog.ints(catalog.online["alliance"]["cost"])
	var event := {"op": "alliance_founded", "seq": state.online_seq + 1, "alliance_id": alliance_id, "cost": cost}
	error = state.apply(event, now)
	if error != "":
		return _refused(error)
	var user_id: String = member["user_id"]
	var alliance := _new_alliance(wanted, alliance_id, user_id, now)
	var answer := _enter(alliance, member, card, asked, LEADER, now)
	answer["writes"].append(_write(NAME, folded(alliance["name"]), "", {"alliance_id": alliance_id}))
	answer["writes"].append(_write(AttackRules.BASE, user_id, user_id,
		BaseSnapshot.stored_state(state, int(base["rev"]) + 1, str(base["device"]))))
	answer["events"] = [{"user_id": user_id, "event": event}]
	return answer


## An alliance there is already, `people` ([{"card", "role"}, ...], the leader first) in it: for a world that
## is filled with them. `wanted` is as for `found`, and nothing of it is checked.
static func made(wanted: Dictionary, alliance_id: String, people: Array, now: int) -> Dictionary:
	var alliance := _new_alliance(wanted, alliance_id, people[0]["card"]["user_id"], now)
	var writes := [_write(NAME, folded(alliance["name"]), "", {"alliance_id": alliance_id})]
	for person: Dictionary in people:
		var card: Dictionary = person["card"]
		alliance["members"].append({"user_id": card["user_id"], "role": person["role"], "joined_at": now, "points": int(card["points"])})
		writes.append(_own(MEMBER, {"user_id": card["user_id"], "alliance_id": alliance_id, "requests": []}))
		writes.append(_own(AttackRules.PLAYER, _carded(card, alliance)))
	return _done(alliance, writes, [])


## Joins an open alliance, or asks to join one that is not, for a player with a built Beacon.
static func join(catalog: Catalog, base: Dictionary, alliance: Dictionary, member: Dictionary, card: Dictionary,
		asked: Array, now: int) -> Dictionary:
	var error := check_beacon(catalog, _advanced(catalog, base, now))
	return _refused(error) if error != "" else enter(catalog, alliance, member, card, asked, now)


## `join` past the Beacon: what a simulated player, whose base has none, joins by.
static func enter(catalog: Catalog, alliance: Dictionary, member: Dictionary, card: Dictionary, asked: Array,
		now: int) -> Dictionary:
	var error := check_enter(catalog, summary(catalog, alliance) if not alliance.is_empty() else {}, member["alliance_id"],
		member["requests"])
	if error != "":
		return _refused(error)
	if alliance["open"]:
		return _enter(alliance, member, card, asked, PLAIN, now)
	# How many ask is only for its officers to know, so nothing shown says it.
	if (alliance["requests"] as Array).size() >= int(catalog.online["alliance"]["requests_alliance"]):
		return _refused(ERR_ASKED_BY_ENOUGH)
	var user_id: String = member["user_id"]
	var after := _copy(alliance)
	after["requests"].append({"user_id": user_id, "at": now})
	var asker := _copy(member)
	asker["requests"].append(after["alliance_id"])
	var notices := []
	for entry: Dictionary in after["members"]:
		if entry["role"] <= OFFICER:
			notices.append(_notice(entry["user_id"], TOLD_ASKED, after, {"player": _person(card)}))
	return _done(after, [_own(MEMBER, asker)], notices)


## Takes a request back.
static func cancel(alliance: Dictionary, member: Dictionary, card: Dictionary) -> Dictionary:
	if alliance.is_empty() or _index_of(alliance["requests"], member["user_id"]) < 0:
		return _refused(ERR_NO_REQUEST)
	return _without_request(alliance, member, card, [])


## An officer or the leader lets in a player who has asked. `member`, `card` and `asked` are that player's.
static func accept(catalog: Catalog, by: String, alliance: Dictionary, member: Dictionary, card: Dictionary, asked: Array,
		now: int) -> Dictionary:
	var error := _check_request(by, alliance, member)
	if error == "" and (alliance["members"] as Array).size() >= int(catalog.online["alliance"]["members"]):
		error = ERR_FULL
	if error == "" and member["alliance_id"] != "":
		error = ERR_IN_ALLIANCE
	if error != "":
		return _refused(error)
	var answer := _enter(alliance, member, card, asked, PLAIN, now)
	answer["notices"].append(_notice(member["user_id"], TOLD_ACCEPTED, alliance))
	return answer


static func decline(by: String, alliance: Dictionary, member: Dictionary, card: Dictionary) -> Dictionary:
	var error := _check_request(by, alliance, member)
	if error != "":
		return _refused(error)
	return _without_request(alliance, member, card, [_notice(member["user_id"], TOLD_DECLINED, alliance)])


# --- Going out --------------------------------------------------------------------

## Leaves the alliance. A leader who is not alone has to pass the lead on first; one who is alone
## dissolves it, its name free again, and those who have asked are told: `askers` is
## {"member", "card"} for each of them, needed for that alone.
static func leave(alliance: Dictionary, member: Dictionary, card: Dictionary, askers: Array) -> Dictionary:
	var role := role_of(alliance, member["user_id"])
	if role < 0:
		return _refused(ERR_NOT_MEMBER)
	if role != LEADER:
		return _go(alliance, member, card, [])
	if (alliance["members"] as Array).size() > 1:
		return _refused(ERR_LAST_LEADER)
	var writes := [_gone(ALLIANCE, alliance["alliance_id"]), _gone(NAME, folded(alliance["name"])),
		_own(MEMBER, _copy(member).merged({"alliance_id": ""}, true)), _own(AttackRules.PLAYER, _carded(card, {}))]
	var notices := []
	for asker: Dictionary in askers:
		var after := _copy(asker["member"])
		after["requests"].erase(alliance["alliance_id"])
		writes.append(_own(MEMBER, after))
		notices.append_array(_asks_no_more(alliance, asker["card"]))
		notices.append(_notice(after["user_id"], TOLD_DISSOLVED, alliance))
	return {"error": "", "writes": writes, "events": [], "notices": notices, "alliance": {}}


## Puts a member out: the leader anyone, an officer plain members only. `member` and `card` are that
## player's.
static func kick(by: String, alliance: Dictionary, member: Dictionary, card: Dictionary) -> Dictionary:
	var error := _check_over(by, alliance, member["user_id"])
	if error != "":
		return _refused(error)
	return _go(alliance, member, card, [_notice(member["user_id"], TOLD_KICKED, alliance)])


# --- Managing ---------------------------------------------------------------------

## Gives the member `user_id` the role `role`, by name rather than a step up or down, so that asking twice
## does it once. An officer or the leader makes a plain member an officer; the leader alone makes an
## officer a plain member, or the leader, and is an officer from then on.
static func set_role(by: String, alliance: Dictionary, user_id: String, role: int) -> Dictionary:
	var mine := role_of(alliance, by)
	var theirs := role_of(alliance, user_id)
	if mine < 0:
		return _refused(ERR_NOT_MEMBER)
	if not role in [LEADER, OFFICER, PLAIN]:
		return _refused(ERR_BAD_ROLE)
	if by == user_id:
		return _refused(ERR_SELF)
	if mine > OFFICER or mine == OFFICER and (role != OFFICER or theirs == LEADER):
		return _refused(ERR_NOT_ALLOWED)
	if theirs < 0:
		return _refused(ERR_NO_MEMBER)
	if theirs == role:
		return _done(alliance, [], [])
	if role == LEADER and theirs != OFFICER:
		return _refused(ERR_NOT_OFFICER)
	var after := _copy(alliance)
	after["members"][_index_of(after["members"], user_id)]["role"] = role
	if role == LEADER:
		after["members"][_index_of(after["members"], by)]["role"] = OFFICER
	var kind := TOLD_LEADER if role == LEADER else TOLD_PROMOTED if role < theirs else TOLD_DEMOTED
	return _done(after, [], [_notice(user_id, kind, alliance)])


## Changes what the leader may: the description, and whether anybody may join.
static func change(catalog: Catalog, by: String, alliance: Dictionary, description: String, open: bool) -> Dictionary:
	var role := role_of(alliance, by)
	if role != LEADER:
		return _refused(ERR_NOT_MEMBER if role < 0 else ERR_NOT_ALLOWED)
	var error := check_description(catalog, description)
	if error != "":
		return _refused(error)
	return _done(_copy(alliance).merged({"description": description, "open": open}, true), [], [])


## The write of an alliance whose member `user_id` now has `points`, {} when that changes nothing: for
## whoever closes an attack.
static func with_points(alliance: Dictionary, user_id: String, points: int) -> Dictionary:
	var index := _index_of(alliance.get("members", []), user_id)
	if index < 0 or alliance["members"][index]["points"] == points:
		return {}
	var after := _copy(alliance)
	after["members"][index]["points"] = points
	return _done(after, [], [])["writes"][0]


# --- What is shown ----------------------------------------------------------------

## A member's role, -1 for anybody else.
static func role_of(alliance: Dictionary, user_id: String) -> int:
	var index := _index_of(alliance.get("members", []), user_id)
	return int(alliance["members"][index]["role"]) if index >= 0 else -1


## An alliance as anybody may see it.
static func summary(catalog: Catalog, alliance: Dictionary) -> Dictionary:
	return {"alliance_id": alliance["alliance_id"], "name": alliance["name"], "description": alliance["description"],
		"open": alliance["open"], "emblem": alliance["emblem"], "points": alliance["points"],
		"members": (alliance["members"] as Array).size(), "max_members": int(catalog.online["alliance"]["members"])}


## An alliance as a member sees their own: its summary and their role; {} for nobody's.
static func standing(catalog: Catalog, alliance: Dictionary, user_id: String) -> Dictionary:
	var role := role_of(alliance, user_id)
	return summary(catalog, alliance).merged({"role": role}) if role >= 0 else {}


## Who `user_id` may see among those who have asked to join: only an officer or the leader sees any.
static func requests_seen(alliance: Dictionary, user_id: String) -> Array:
	var role := role_of(alliance, user_id)
	return (alliance["requests"] as Array).duplicate(true) if role >= 0 and role <= OFFICER else []


## Who is to be told that an alliance is not what it was, `by` having changed it, so that they look again if they are
## looking: its members as they are now, when who is in it, a role or its settings changed, and only those who may
## answer a request when nothing but the requests did, since nobody else sees any. Not `by`, who has the answer, and
## nobody for points alone.
static func nudged(before: Dictionary, after: Dictionary, by: String) -> Array[String]:
	var told: Array[String] = []
	if after.is_empty():
		return told
	var shown := func(alliance: Dictionary) -> Array:
		return [alliance["description"], alliance["open"], (alliance["members"] as Array).map(func(entry: Dictionary) -> Array:
			return [entry["user_id"], int(entry["role"])])]
	var askers := func(alliance: Dictionary) -> Array:
		return (alliance["requests"] as Array).map(func(entry: Dictionary) -> String: return entry["user_id"])
	var least := PLAIN
	if shown.call(before) == shown.call(after):
		if askers.call(before) == askers.call(after):
			return told
		least = OFFICER
	for entry: Dictionary in after["members"]:
		if int(entry["role"]) <= least and entry["user_id"] != by:
			told.append(entry["user_id"])
	return told


# --- Internals -----------------------------------------------------------------

static func _new_alliance(wanted: Dictionary, alliance_id: String, creator: String, now: int) -> Dictionary:
	var emblem: Dictionary = wanted["emblem"]
	return {
		"alliance_id": alliance_id, "name": trimmed(wanted["name"]), "description": wanted["description"],
		"open": wanted["open"], "emblem": {"shape": int(emblem["shape"]), "colour": int(emblem["colour"])},
		"creator_id": creator, "created_at": now, "points": 0, "members": [], "requests": [],
	}


static func _check_request(by: String, alliance: Dictionary, member: Dictionary) -> String:
	var role := role_of(alliance, by)
	if role < 0:
		return ERR_NOT_MEMBER
	if role > OFFICER:
		return ERR_NOT_ALLOWED
	return "" if _index_of(alliance["requests"], member["user_id"]) >= 0 else ERR_NO_REQUEST


## Whether `by` stands over the member `user_id`.
static func _check_over(by: String, alliance: Dictionary, user_id: String) -> String:
	var mine := role_of(alliance, by)
	var theirs := role_of(alliance, user_id)
	if mine < 0:
		return ERR_NOT_MEMBER
	if by == user_id:
		return ERR_SELF
	if mine > OFFICER or theirs >= 0 and theirs <= mine:
		return ERR_NOT_ALLOWED
	return "" if theirs >= 0 else ERR_NO_MEMBER


## A player is in the alliance with `role`, and every request of theirs, here or elsewhere, is over, and no news.
static func _enter(alliance: Dictionary, member: Dictionary, card: Dictionary, asked: Array, role: int,
		now: int) -> Dictionary:
	var user_id: String = member["user_id"]
	var after := _copy(alliance)
	after["members"].append({"user_id": user_id, "role": role, "joined_at": now, "points": int(card["points"])})
	_drop(after["requests"], user_id)
	var writes := [_own(MEMBER, {"user_id": user_id, "alliance_id": after["alliance_id"], "requests": []}),
		_own(AttackRules.PLAYER, _carded(card, after))]
	var notices := []
	for other: Dictionary in asked:
		notices.append_array(_asks_no_more(other, card))
		if other["alliance_id"] != after["alliance_id"]:
			var left := _copy(other)
			_drop(left["requests"], user_id)
			writes.append(_write(ALLIANCE, left["alliance_id"], "", left))
	return _done(after, writes, notices)


static func _go(alliance: Dictionary, member: Dictionary, card: Dictionary, notices: Array) -> Dictionary:
	var after := _copy(alliance)
	_drop(after["members"], member["user_id"])
	return _done(after, [_own(MEMBER, _copy(member).merged({"alliance_id": ""}, true)),
		_own(AttackRules.PLAYER, _carded(card, {}))], notices)


static func _without_request(alliance: Dictionary, member: Dictionary, card: Dictionary, notices: Array) -> Dictionary:
	var after := _copy(alliance)
	_drop(after["requests"], member["user_id"])
	var asker := _copy(member)
	asker["requests"].erase(alliance["alliance_id"])
	return _done(after, [_own(MEMBER, asker)], _asks_no_more(alliance, card) + notices)


## Takes the news that a player asks to join from every member, whoever was an officer when they did.
static func _asks_no_more(alliance: Dictionary, card: Dictionary) -> Array:
	return (alliance["members"] as Array).map(func(entry: Dictionary) -> Dictionary:
		return _notice(entry["user_id"], TOLD_ASKED, alliance, {"player": _person(card)}).merged({"withdrawn": true}))


static func _person(card: Dictionary) -> Dictionary:
	return {"user_id": card["user_id"], "name": card["name"]}


## The answer that stores `alliance`, its points added up again, with the `writes` beside it.
static func _done(alliance: Dictionary, writes: Array, notices: Array) -> Dictionary:
	var after := _copy(alliance)
	after["points"] = 0
	for entry: Dictionary in after["members"]:
		after["points"] += entry["points"]
	return {"error": "", "writes": [_write(ALLIANCE, after["alliance_id"], "", after)] + writes, "events": [],
		"notices": notices, "alliance": after}


static func _refused(error: String) -> Dictionary:
	return {"error": error, "writes": [], "events": [], "notices": [], "alliance": {}}


static func _carded(card: Dictionary, alliance: Dictionary) -> Dictionary:
	var after := _copy(card)
	after.erase("alliance")
	if not alliance.is_empty():
		after["alliance"] = {"id": alliance["alliance_id"], "name": alliance["name"], "emblem": alliance["emblem"]}
	return after


static func _notice(user_id: String, kind: String, alliance: Dictionary, more: Dictionary = {}) -> Dictionary:
	return {"user_id": user_id, "kind": kind,
		"content": {"alliance_id": alliance["alliance_id"], "name": alliance["name"]}.merged(more)}


static func _index_of(entries: Array, user_id: String) -> int:
	return entries.find_custom(func(entry: Dictionary) -> bool: return entry["user_id"] == user_id)


static func _drop(entries: Array, user_id: String) -> void:
	var index := _index_of(entries, user_id)
	if index >= 0:
		entries.remove_at(index)


static func _copy(object: Dictionary) -> Dictionary:
	return Catalog.ints(object).duplicate(true)


static func _advanced(catalog: Catalog, base: Dictionary, now: int) -> BaseState:
	var state := BaseState.from_dict(catalog, base)
	state.advance_to(now)
	return state


static func _own(collection: String, value: Dictionary) -> Dictionary:
	return _write(collection, value["user_id"], value["user_id"], value)


static func _write(collection: String, key: String, user_id: String, value: Dictionary) -> Dictionary:
	return {"collection": collection, "key": key, "user_id": user_id, "value": value}


static func _gone(collection: String, key: String) -> Dictionary:
	return _write(collection, key, "", {}).merged({"delete": true})
