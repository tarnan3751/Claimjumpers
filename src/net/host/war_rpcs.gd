class_name WarRpcs
extends RefCounted
## The server's functions for wars between alliances (docs/reference/online.md, **Wars**), beside the online game's others
## (OnlineRpcs, which makes this): each reads the stored objects, asks a rule (WarRules), stores what it gives in one
## batch, and has the games it concerns look again. Nothing is decided here. Plain logic, like the host.
##
## Nothing runs by itself, and what falls due by the clock, an opponent met, a war over, has to find everything as it stood
## then: the rosters are made from the cards, and the bases from what is stored. So **every call the server takes, whatever
## it is, is stood between two passes over the wars** (around, OnlineHost.around): what has fallen due since the last
## call is settled before this one reads anything, in the order of its times, and nothing has changed since; and what the call
## itself has brought about is settled as it ends, dated then. No function has to think of it.
##
## **A base is frozen before it is next written.** A war is fought on the bases as they stood when its battle began, and a
## stored base is that until somebody writes it. So whatever writes one, wherever, has it frozen first for every war
## that waits for it: all writes go through OnlineObjects.commit, which asks here (freeze). One nobody has written since is
## frozen as it is first needed.

const IDS := ["war_get", "war_start", "war_cancel"]
## How often something on a war, which everybody in it writes, is made again from what is stored when it came to a conflict.
const AGAIN := 3

## A player's stored base, made first for a simulated one who has none, as an attack on it at a time would find it:
## base_at(user_id: String, at: int) -> Dictionary, {} for no player.
var base_at: Callable

var _host: OnlineHost
var _catalog: Catalog
var _objects: OnlineObjects
var _alliances: AllianceRpcs


func _init(host: OnlineHost, catalog: Catalog, objects: OnlineObjects, alliances: AllianceRpcs) -> void:
	_host = host
	_catalog = catalog
	_objects = objects
	_alliances = alliances
	objects.before_base = freeze
	host.around = around
	alliances.ends = ending
	alliances.ended = ended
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
	if _objects.read(AttackRules.BASE, user_id, user_id).is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	var alliance := _alliance_with(user_id)
	if alliance.is_empty():
		return _rejected(AllianceRules.ERR_NOT_MEMBER)
	if id != "war_get":
		var record := record_of(alliance["alliance_id"])
		var answer := WarRules.cancel(user_id, alliance, record, at)
		if id == "war_start":
			answer = WarRules.start(_catalog, user_id, alliance, cards_of(alliance), record, war_of(record), int(body["size"]), at)
		if answer["error"] != "":
			return _rejected(answer["error"])
		var refused := _store(answer, at, [alliance["alliance_id"]], user_id)
		if refused != "":
			return OnlineHost.failure(refused, "the alliance's war changed meanwhile")
		# Another alliance may be looking already, which the answer is to say.
		settle(user_id, at, at)
	var record := record_of(alliance["alliance_id"])
	return OnlineHost.success(WarRules.state_of(_catalog, record, war_of(record), alliance, user_id, at))


## Whether `body` has a call's arguments, each of its type; "" or what is wrong. What else is in it is
## nobody's to read.
static func _check(body: Dictionary, id: String) -> String:
	if id == "war_start" and BaseState.bounded_whole(body.get("size")) < 1:
		return "size must be a whole number above 0"
	if id != "war_get" and (not Backend.is_text(body.get("request_id")) or (body["request_id"] as String).contains("\n")):
		return "request_id must be a text of 1 to %d characters on one line" % Backend.TEXT_MAX
	return ""


## The mark of how a player's alliance stands with wars (WarRules.mark_of), "" in none.
func mark(user_id: String, at: int) -> String:
	var alliance_id: String = _alliances.member_of(user_id)["alliance_id"]
	if alliance_id == "":
		return ""
	var record := record_of(alliance_id)
	return WarRules.mark_of(record, war_of(record), at)


# --- Around every call -------------------------------------------------------------

## Settles what is due, before a call and after it (OnlineHost.around). Whoever makes the call is not told of what
## came before it: its answer shows it, or their next sync's mark.
func around(user_id: String, at: int, is_over: bool) -> void:
	if _catalog.online.is_empty():
		return
	_objects.begin(at)
	settle("" if is_over else user_id, at, at if is_over else 0)


## Brings every war and every search to what they are by `at`, one thing after another in the order of the times they fall
## at. Nothing is dated before `from`: what a call at that time has made possible was not before. `by` is not told.
##
## What another server was in the way of is done again here, AGAIN times: only this pass knows `from`.
func settle(by: String, at: int, from: int) -> void:
	var refused := {}
	while true:
		for war_id: String in _unfinished(at):
			while refused.get(war_id, 0) <= AGAIN and _move_on(war_id, by, at) != "":
				_refused(refused, war_id, at)
		var next := {}
		for alliance_id: String in _waiting():
			var due := _due(alliance_id, at, from) if refused.get(alliance_id, 0) <= AGAIN else {}
			if not due.is_empty() and (next.is_empty() or [due["at"], alliance_id] < [next["at"], next["alliance_id"]]):
				next = due.merged({"alliance_id": alliance_id})
		if next.is_empty():
			return
		if (next["does"] as Callable).call(by, at) != "":
			_refused(refused, next["alliance_id"], at)


## Counts a refusal, and has everything read anew.
func _refused(refused: Dictionary, id: String, at: int) -> void:
	refused[id] = refused.get(id, 0) + 1
	_objects.begin(at)


## The wars whose battle has begun and whose result does not stand. Going through all there are is the stand-in's way, here and in
## _waiting; a real server asks an index.
func _unfinished(at: int) -> Array:
	var ids := _host.storage.all(WarRules.WAR).filter(func(object: Dictionary) -> bool:
		return int(object["value"]["closed_at"]) == 0 and int(object["value"]["battle_at"]) <= at).map(
		func(object: Dictionary) -> String: return object["key"])
	ids.sort()
	return ids


## Closes a war that can be; "" or why it was not stored.
func _move_on(war_id: String, by: String, at: int) -> String:
	var war := _objects.read(WarRules.WAR, war_id, "")
	if war.is_empty() or not WarRules.can_close(war, at):
		return ""
	return _store(WarRules.close(war, _records(war), at), at, _alliances_in(war), by)


## The alliances something may fall due for: those looking for a war.
func _waiting() -> Array:
	return _host.storage.all(WarRules.RECORD).filter(func(object: Dictionary) -> bool:
		return not (object["value"]["search"] as Dictionary).is_empty()).map(func(object: Dictionary) -> String: return object["key"])


## What is due for an alliance by `at`: {"at": when it fell due, "does": does(by: String, at: int) -> String, "" or why it was
## not stored}, {} for nothing. A search ends when there are too few members for it, or meets an opponent.
func _due(alliance_id: String, at: int, from: int) -> Dictionary:
	var alliance := _alliances.alliance_of(alliance_id)
	var record := record_of(alliance_id)
	if (record["search"] as Dictionary).is_empty():
		# Ended, with its alliance perhaps, by another server since it was found.
		return {}
	var lapsed := WarRules.lapse(alliance, record, at)
	if not (lapsed["writes"] as Array).is_empty():
		return {"at": at, "does": func(by: String, now: int) -> String: return _store(lapsed, now, [alliance_id], by)}
	var met := _opponent(record, at, from)
	return {"at": met["at"], "does": _meet.bind(alliance_id, met)} if not met.is_empty() else {}


## Whom an alliance that is looking meets, and when: {"alliance_id", "at"}, {} for nobody yet. Another that is looking is met
## as soon as both are.
func _opponent(record: Dictionary, _at: int, from: int) -> Dictionary:
	var others := []
	for id: String in _waiting():
		others.append({"record": record_of(id), "alliance": _alliances.alliance_of(id)})
	var id := WarRules.opponent_of(record, others)
	for other: Dictionary in others:
		if id != "" and other["record"]["alliance_id"] == id:
			return {"alliance_id": id, "at": maxi(from, maxi(int(record["search"]["at"]), int(other["record"]["search"]["at"])))}
	return {}


## A war between an alliance and the one it has met; "" or why it was not stored.
func _meet(by: String, at: int, alliance_id: String, met: Dictionary) -> String:
	var record := record_of(alliance_id)
	if (record["search"] as Dictionary).is_empty():
		# Ended by another server since it was found to be due.
		return WarRules.ERR_NOT_SEARCHING
	var sides := []
	var members := {}
	for id: String in [record["alliance_id"], met["alliance_id"]]:
		var alliance := _alliances.alliance_of(id)
		if alliance.is_empty():
			return AllianceRules.ERR_NO_ALLIANCE
		var stands := record_of(id)
		sides.append({"alliance": alliance, "record": stands, "cards": cards_of(alliance), "war": war_of(stands)})
		for entry: Dictionary in alliance["members"]:
			if is_player(entry["user_id"]):
				members[entry["user_id"]] = _member(entry["user_id"])
	# One search makes one war, and the war before tells two begun within a second apart.
	var war_id := ("war:%s:%d:%s" % [record["alliance_id"], record["search"]["at"], record["war_id"]]).md5_text()
	var answer := WarRules.matched(_catalog, sides[0], sides[1], war_id, members, met["at"])
	if answer["error"] != "":
		return answer["error"]
	var refused := _store(answer, at, _alliances_in(answer["war"]), by)
	if refused == "":
		for side: Dictionary in sides:
			_let_go(side["record"]["war_id"])
	return refused


# --- Bases -----------------------------------------------------------------------

## Freezes a player's base, which is about to be written, for every war of theirs whose battle has begun without
## it. `at` is the time of the call that writes it. One that another server has frozen meanwhile is as good.
func freeze(user_id: String, at: int) -> void:
	for war_id: String in _member(user_id).get("wars", []):
		var war := _objects.read(WarRules.WAR, war_id, "")
		if not war.is_empty() and not WarRules.phase(war, at) in [WarRules.PREP, WarRules.ENDED]:
			_frozen(war, user_id, at)


## The `war_base` of a player on a roster, made first when it is not there yet; {} for a player with no base.
func _frozen(war: Dictionary, user_id: String, at: int) -> Dictionary:
	var key := WarRules.base_key(war["war_id"], user_id)
	# Looked for before the base is read: one another server froze and then wrote is not taken for the one of then.
	var kept := _objects.read(WarRules.BASE, key, "")
	if not kept.is_empty():
		return kept
	var base: Dictionary = base_at.call(user_id, int(war["battle_at"]))
	if base.is_empty():
		return {}
	_objects.commit(WarRules.freeze(_catalog, war, user_id, base, at)["writes"], [], at)
	return _objects.read(WarRules.BASE, key, "")


# --- An attack ----------------------------------------------------------------------

## What a player may see of a base of the other side: {"error", "defender"}. As it stands now until the battle begins, then
## as it is fought on; its stores are empty in either, since nothing is to be had there.
func scout(user_id: String, war_id: String, target: String, at: int) -> Dictionary:
	var war := _war_with(user_id, war_id)
	var error := WarRules.check_scout(war, _alliance_with(user_id), user_id, target, at)
	if error != "":
		return {"error": error, "defender": {}}
	if WarRules.phase(war, at) != WarRules.PREP:
		return {"error": "", "defender": BaseSnapshot.scouted(_catalog, _frozen(war, target, at)["defender"])}
	var state := BaseState.from_dict(_catalog, base_at.call(target, at))
	state.advance_to(at)
	return {"error": "", "defender": BaseSnapshot.scouted(_catalog, WarRules.unstocked(_catalog, BaseSnapshot.defender_of(state)))}


## Begins a player's attack on a base of the war: WarRules.begin's answer, with "refused", why it was not stored, "" when it
## was.
func begin(user_id: String, war_id: String, target: String, base: Dictionary, guard: Dictionary, attack_id: String, ground_seed: int,
		stamp: String, at: int) -> Dictionary:
	var war := _war_with(user_id, war_id)
	var alliance := _alliance_with(user_id)
	# Asked before a base is made and frozen for it.
	var error := WarRules.check_attack(_catalog, war, alliance, user_id, target, at)
	if error != "":
		return {"error": error, "refused": ""}
	var answer := WarRules.begin(_catalog, war, alliance, base, guard, _frozen(war, target, at), attack_id, ground_seed, at, stamp)
	answer["refused"] = _store(answer, at, _alliances_in(war), user_id) if answer["error"] == "" else ""
	return answer


## An attack of `by` in `war` is closed and stored.
func settled(war: Dictionary, by: String, at: int) -> void:
	_nudge(_alliances_in(war), by, at)
	_let_go(war["war_id"])


## What `call` gives, a success() or a failure(), begun again from what is stored when that is a conflict. The client could not:
## it lets go of an attack whose submission is one.
func again(call: Callable, at: int) -> Dictionary:
	var result: Dictionary = call.call()
	for i: int in AGAIN:
		if result["ok"] or result["code"] != BackendResult.CONFLICT:
			break
		_objects.begin(at)
		result = call.call()
	return result


# --- The end ------------------------------------------------------------------------

## Pays a player what the wars that are over owe them, an event of their base each; whether their base has one more. Asked as
## their own sync is about to be answered, and by none that puts another base in its place: the bonus would go with
## the one before.
func pay(user_id: String, at: int) -> bool:
	var is_paid := false
	for war_id: String in _member(user_id).get("wars", []):
		var war := _objects.read(WarRules.WAR, war_id, "")
		# One that is gone another server has paid for.
		if war.is_empty() or WarRules.phase(war, at) != WarRules.ENDED:
			continue
		var answer := WarRules.pay(_catalog, war, user_id, _objects.read(AttackRules.BASE, user_id, user_id), _member(user_id))
		if answer["error"] == "" and _store(answer, at) == "":
			is_paid = is_paid or not (answer["events"] as Array).is_empty()
			_let_go(war_id)
	return is_paid


## What the end of an alliance does to its war: {"writes", which go in the batch that ends it, "war": the war as they leave
## it, {} for none}.
func ending(alliance_id: String, at: int) -> Dictionary:
	var war := war_of(record_of(alliance_id))
	return WarRules.disbanded(war, _records(war).merged(_records_of([alliance_id])), alliance_id, at)


## The alliance has ended, and `war` is what `ending` gave of it.
func ended(war: Dictionary, at: int) -> void:
	_nudge(_alliances_in(war), "", at)
	_let_go(war["war_id"])


## Lets go of a war's bases and battles once neither alliance is in it or was in it last, and of the war itself once it owes
## nobody anything. Not while its result is to come, nor while an attack in it is open: closing either needs both.
func _let_go(war_id: String) -> void:
	var war := _kept(WarRules.WAR, war_id)
	if war.is_empty() or int(war["closed_at"]) == 0 or _alliances_in(war).any(func(id: String) -> bool: return _kept(WarRules.RECORD, id).get("war_id", "") == war_id) \
			or (war["attacks"] as Array).any(func(entry: Dictionary) -> bool:
				return _kept(AttackRules.ATTACKS, entry["attack_id"]).get("state", "") == AttackRules.OPEN):
		return
	for entry: Dictionary in war["attacks"]:
		_objects.remove(AttackRules.ATTACKS, entry["attack_id"], "")
	var is_owed := false
	for side: Dictionary in war["sides"]:
		for person: Dictionary in side["roster"]:
			var user_id: String = person["user_id"]
			_objects.remove(WarRules.BASE, WarRules.base_key(war_id, user_id), "")
			is_owed = is_owed or (_kept(WarRules.MEMBER, user_id, user_id).get("wars", []) as Array).has(war_id)
	if not is_owed:
		_objects.remove(WarRules.WAR, war_id, "")


# --- Stored objects -----------------------------------------------------------------

func alliance_of(alliance_id: String) -> Dictionary:
	return _alliances.alliance_of(alliance_id)


## How an alliance stands with wars, as it is stored, or as it is before anything is.
func record_of(alliance_id: String) -> Dictionary:
	var record := _objects.read(WarRules.RECORD, alliance_id, "")
	return record if not record.is_empty() else WarRules.new_record(alliance_id)


## The war that a record names, or the `war` of an attack in one; {} for none.
func war_of(record: Dictionary) -> Dictionary:
	return _objects.read(WarRules.WAR, record["war_id"], "") if record["war_id"] != "" else {}


## The cards of an alliance's members by user id.
func cards_of(alliance: Dictionary) -> Dictionary:
	var cards := {}
	for entry: Dictionary in alliance["members"]:
		cards[entry["user_id"]] = _alliances.card_of(entry["user_id"])
	return cards


func is_player(_user_id: String) -> bool:
	return true


func _alliance_with(user_id: String) -> Dictionary:
	return _alliances.alliance_of(_alliances.member_of(user_id)["alliance_id"])


## The war `war_id` while the player's alliance is in it or was in it last, {} for any other.
func _war_with(user_id: String, war_id: String) -> Dictionary:
	var record := record_of(_alliances.member_of(user_id)["alliance_id"])
	return war_of(record) if record["war_id"] == war_id else {}


func _member(user_id: String) -> Dictionary:
	return _objects.read(WarRules.MEMBER, user_id, user_id)


static func _alliances_in(war: Dictionary) -> Array:
	return (war["sides"] as Array).map(func(side: Dictionary) -> String: return side["alliance_id"])


## The records of a war's alliances by id, without those that are gone.
func _records(war: Dictionary) -> Dictionary:
	return _records_of(_alliances_in(war)) if not war.is_empty() else {}


func _records_of(ids: Array) -> Dictionary:
	var records := {}
	for id: String in ids:
		var record := _objects.read(WarRules.RECORD, id, "")
		if not record.is_empty():
			records[id] = record
	return records


## A stored value to look at and not to change, {} for none.
func _kept(collection: String, key: String, user_id: String = "") -> Dictionary:
	return _host.storage.find(collection, key, user_id).get("value", {})


## Stores a rule's answer and has the players of the alliances `told` look again, but for `by`, who did it; "" or why it was
## not stored.
func _store(answer: Dictionary, at: int, told: Array = [], by: String = "") -> String:
	var refused := _objects.commit(answer["writes"], answer["events"], at)
	if refused == "":
		_nudge(told, by, at)
	return refused


## Has the players of some alliances read how they stand with wars again. Pushed and not kept: whoever misses it sees by the
## next sync's mark that it is another.
func _nudge(alliance_ids: Array, by: String, at: int) -> void:
	for id: String in alliance_ids:
		for entry: Dictionary in _kept(AllianceRules.ALLIANCE, id).get("members", []):
			if entry["user_id"] != by and is_player(entry["user_id"]):
				_host.push_once(entry["user_id"], {"id": "war:" + id, "subject": OnlineApi.WAR_NUDGE, "code": OnlineApi.NOTICE_WAR,
					"content": {"alliance_id": id}, "sender_id": "", "create_time": at})


static func _rejected(code: String) -> Dictionary:
	return OnlineHost.failure(BackendResult.REJECTED, code)
