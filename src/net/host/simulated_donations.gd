class_name SimulatedDonations
extends RefCounted
## What simulated members of an alliance ask for and give (docs/reference/online.md, **The simulated world**), so a
## player has somebody to give to and to be given by. Nothing runs by itself: an alliance is brought up to date
## when a player in it asks for anything (DonationRpcs.catch_up), each request and each gift at the time it falls
## at, and by the rules a player's go by (DonationRules).
##
## Who asks in a slot of time, and when, follows from the alliance and the slot; who gives for a request, when and
## what, from the request. How far an alliance has been brought is kept (`unit_bots`: {"alliance_id", "at"}), so what
## has been passed is not looked at again and the same comes of it however often it is asked for. Requests made in an
## absence are looked for no further back than BACK seconds, as the talk is; gifts for one that is open as far as
## there are any, since a player who asks and leaves comes back for them.
##
## A simulated player's units are nobody's: they are of the kinds and the number a raider of their level brings
## (RaidRules.army_of), made up as they are given, and what a player gives them is gone.

const COLLECTION := "unit_bots"
## In each slot one of them may ask, so many in a hundred.
const SLOT_SECONDS := 2400
const ASKED_PCT := 60
const BACK := SimulatedChat.SLOTS_BACK * SimulatedChat.SLOT_SECONDS
## How many of them would give for a request, the fewest and the most, and how long after it was made.
const GIVERS := [1, 4]
const GIVEN_SECONDS := [60, 2400]
const SALT := 0x64B2D90F

var _catalog: Catalog


func _init(catalog: Catalog) -> void:
	_catalog = catalog


## Does what the simulated members of an alliance would have done by `at`, the earliest first.
func catch_up(rpcs: DonationRpcs, alliance: Dictionary, at: int) -> void:
	var bots := (alliance["members"] as Array).filter(SimulatedWorld.is_simulated).map(
		func(entry: Dictionary) -> String: return entry["user_id"])
	if bots.is_empty():
		return
	var id: String = alliance["alliance_id"]
	var kept := rpcs.objects().read(COLLECTION, id, "")
	var from: int = kept.get("at", at - BACK)
	var done := {}
	while true:
		var next := _next(rpcs, alliance, bots, from, at, done)
		if next.is_empty():
			break
		done[next["id"]] = true
		if next.has("asks"):
			_ask(rpcs, alliance, next)
		else:
			# The talk goes back only so far, so a gift from before that has none before it.
			_give(rpcs, alliance, next, next["at"] > at - BACK)
	if not done.is_empty() or kept.is_empty():
		rpcs.objects().commit([{"collection": COLLECTION, "key": id, "user_id": "", "value": {"alliance_id": id, "at": at}}], [], at)


## The first thing that falls after `from` and by `at` and is not `done`: {"at", "id", "asks": who asks} or {"at", "id",
## "gives": who gives, "request", "seed"}; {} for none. Of two in one second the first by its id.
func _next(rpcs: DonationRpcs, alliance: Dictionary, bots: Array, from: int, at: int, done: Dictionary) -> Dictionary:
	var falling: Array[Dictionary] = []
	var alliance_seed := _seed_of(alliance["alliance_id"])
	for slot: int in range(maxi(from, at - BACK) / SLOT_SECONDS, at / SLOT_SECONDS + 1):
		var rng := SeededRng.new(Sector.mix(alliance_seed, slot))
		var due := slot * SLOT_SECONDS + rng.range_int(0, SLOT_SECONDS - 1)
		if rng.range_int(0, 99) < ASKED_PCT and due > at - BACK:
			falling.append({"at": due, "id": "asks %d" % slot, "asks": bots[rng.range_int(0, bots.size() - 1)]})
	for entry: Dictionary in alliance["members"]:
		var request := rpcs.request_of(entry["user_id"])
		if request.is_empty() or request["alliance_id"] != alliance["alliance_id"]:
			continue
		var of_request := "%s:%d" % [request["user_id"], request["asked_at"]]
		var rng := SeededRng.new(_seed_of(of_request))
		for i: int in rng.range_int(GIVERS[0], GIVERS[1]):
			var due: int = request["asked_at"] + rng.range_int(GIVEN_SECONDS[0], GIVEN_SECONDS[1])
			falling.append({"at": due, "id": "gives %s:%d" % [of_request, i], "gives": bots[rng.range_int(0, bots.size() - 1)],
				"request": request, "seed": rng.range_int(0, 1 << 30)})
	var first := {}
	for one: Dictionary in falling:
		if one["at"] > from and one["at"] <= at and not done.has(one["id"]) \
				and (first.is_empty() or one["at"] < first["at"] or one["at"] == first["at"] and one["id"] < first["id"]):
			first = one
	return first


func _ask(rpcs: DonationRpcs, alliance: Dictionary, one: Dictionary) -> void:
	var user_id: String = one["asks"]
	var room := DonationRules.capacity_at(_catalog, _cc_of(rpcs, user_id))
	if room > 0 and one["at"] >= DonationRules.ask_at(_catalog, rpcs.request_of(user_id)):
		rpcs.store(DonationRules.asked(user_id, alliance["alliance_id"], room, one["at"]), alliance, one["at"])


## A gift of one kind of unit, as many as were drawn of those that fit. One the rules refuse, for a giver who gave
## already or a request that is over by then, is none.
func _give(rpcs: DonationRpcs, alliance: Dictionary, one: Dictionary, talk: bool) -> void:
	var request: Dictionary = one["request"]
	var rng := SeededRng.new(one["seed"])
	var army: Dictionary = RaidRules.army_of(_catalog, _cc_of(rpcs, one["gives"]), one["seed"])["army"]
	var most := mini(DonationRules.room_left(_catalog, request), int(_catalog.online["donations"]["giver_housing"]))
	var fitting := army.keys().filter(func(unit: String) -> bool:
		return int(army[unit]) > 0 and _catalog.unit_housing(unit) <= most)
	if fitting.is_empty():
		return
	fitting.sort()
	var unit: String = fitting[rng.range_int(0, fitting.size() - 1)]
	var count := rng.range_int(1, mini(int(army[unit]), most / _catalog.unit_housing(unit)))
	rpcs.store(DonationRules.give(_catalog, {unit: count}, request["asked_at"], rpcs.side(one["gives"]),
		rpcs.side(request["user_id"]), alliance, request, one["at"]), alliance, one["at"], one["gives"], talk)


## Lets go of what simulated members asked for in alliances no player is in any more, and of how far those had been
## brought: so what the file holds goes with the players there are.
func tidy(storage: HostStorage, alliances: AllianceRpcs) -> void:
	var is_left := func(alliance_id: String) -> bool:
		return (alliances.alliance_of(alliance_id).get("members", []) as Array).all(SimulatedWorld.is_simulated)
	for object: Dictionary in storage.all(DonationRules.REQUEST):
		if SimulatedWorld.is_simulated(object["value"]) and is_left.call(object["value"]["alliance_id"]):
			storage.remove(DonationRules.REQUEST, object["key"], object["user_id"])
	for object: Dictionary in storage.all(COLLECTION):
		if is_left.call(object["key"]):
			storage.remove(COLLECTION, object["key"], "")


static func _cc_of(rpcs: DonationRpcs, user_id: String) -> int:
	return int(rpcs.objects().read(AttackRules.PLAYER, user_id, user_id)["cc"])


static func _seed_of(what: String) -> int:
	return Sector.mix(SALT, what.md5_text().left(8).hex_to_int())
