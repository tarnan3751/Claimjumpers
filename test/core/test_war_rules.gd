extends TestCase
## Wars between alliances (docs/reference/online-rules.md, **Wars**), over the fixture's rules: 1 to 3 a side, 1000 s to
## prepare, 5000 s of battle, two attacks each, a level worth 100 points, 10 metal and 5 crystal a star at level 1, half of it
## for a draw and a fifth for a loss. The objects are kept here as a host keeps them, every answer's writes stored.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 5000
const BATTLE_AT := NOW + 1000
const ENDS_AT := BATTLE_AT + 5000

var catalog: Catalog
## "collection/key" -> the value stored.
var objects: Dictionary
var events: Array
## User id -> card.
var cards: Dictionary


func before_each() -> void:
	catalog = Fixtures.online_catalog()
	objects = {}
	cards = {}


# --- A host in small ------------------------------------------------------------

## Stores an answer as a host does, through JSON; its error.
func _keep(answer: Dictionary) -> String:
	for part: String in ["error", "writes", "events", "record", "war"]:
		assert_true(answer.has(part), part)
	if answer["error"] != "":
		assert_eq([answer["writes"], answer["events"], answer["record"], answer["war"]], [[], [], {}, {}], "an error alone")
		return answer["error"]
	var addresses := {}
	for write: Dictionary in answer["writes"]:
		var address := "%s/%s" % [write["collection"], write["key"]]
		assert_false(addresses.has(address), "one write of " + address)
		addresses[address] = true
		if write.get("delete", false):
			objects.erase(address)
		else:
			objects[address] = JSON.parse_string(JSON.stringify(write["value"]))
	events = answer["events"]
	return ""


func _of(collection: String, key: String) -> Dictionary:
	return objects.get("%s/%s" % [collection, key], {})


## An alliance of `people`, {user id: [cc, points]}, the first its leader and the second an officer.
func _alliance(id: String, people: Dictionary) -> Dictionary:
	var alliance := {"alliance_id": id, "name": id.to_upper(), "emblem": {"shape": 0, "color": 1}, "members": []}
	for user: String in people:
		cards[user] = {"user_id": user, "name": user.to_upper(), "cc": people[user][0], "points": people[user][1], "tier": 1}
		(alliance["members"] as Array).append({"user_id": user, "role": mini((alliance["members"] as Array).size(), 2), "joined_at": 0,
			"points": people[user][1]})
	objects["alliance/" + id] = alliance
	objects["alliance_war/" + id] = WarRules.new_record(id)
	return alliance


func _side(id: String) -> Dictionary:
	return {"alliance": _of("alliance", id), "record": _of("alliance_war", id), "cards": cards, "war": _war(id)}


## Two alliances of three, the foxes ann, bob and cid against the wolves dee, eve and fay, met at NOW.
func _meet(size: int = 2) -> void:
	_alliance("foxes", {"ann": [1, 500], "bob": [2, 400], "cid": [1, 100]})
	_alliance("wolves", {"dee": [2, 600], "eve": [1, 450], "fay": [1, 440]})
	assert_eq(_start("ann", "foxes", size), "")
	assert_eq(_keep(WarRules.matched(catalog, _side("foxes"), _side("wolves"), "w", {"ann": {}, "bob": {"user_id": "bob", "wars": ["old"]},
		"dee": {}}, NOW)), "")


func _start(by: String, id: String, size: int, at: int = NOW) -> String:
	return _keep(WarRules.start(catalog, by, _of("alliance", id), cards, _of("alliance_war", id), _war(id), size, at))


func _war(id: String = "foxes") -> Dictionary:
	return _of("war", _of("alliance_war", id)["war_id"])


## An attack's result put into the war.
func _hit(user: String, target: String, stars: int, destruction: int, at: int = BATTLE_AT) -> void:
	var id := "%s-%s" % [user, target]
	_keep(WarRules.enter(_war(), [WarRules.new_entry(id, WarRules.side_with(_war(), user), user, target, at, at + 70, WarRules.OPEN)]))
	_keep(WarRules.finish(_war(), id, stars, destruction, "a stamp"))


func _records() -> Dictionary:
	var records := {}
	for id: String in ["foxes", "wolves"]:
		if objects.has("alliance_war/" + id):
			records[id] = _of("alliance_war", id)
	return records


func _close(at: int = ENDS_AT) -> void:
	assert_eq(_keep(WarRules.close(_war(), _records(), at)), "")


func _stored_base(user: String, at: int, change: Callable = Callable()) -> Dictionary:
	var state := BaseState.create_new(catalog, 0)
	for res: String in catalog.resources:
		state.resources[res] = 0
	state.apply({"op": "link", "account": user, "seq": 3}, 0)
	state.advance_to(at)
	if change.is_valid():
		change.call(state)
	return BaseSnapshot.stored_state(state, 7, "device")


func _wars_of(user: String) -> Array:
	return _of("war_member", user).get("wars", [])


# --- Phases -----------------------------------------------------------------------

func _bare(closed_at: int = 0) -> Dictionary:
	return {"war_id": "a war", "matched_at": 100, "battle_at": 1100, "ends_at": 6100, "closed_at": closed_at}


func test_the_phases_at_their_edges() -> void:
	for case: Array in [[100, WarRules.PREP], [1099, WarRules.PREP], [1100, WarRules.BATTLE], [6099, WarRules.BATTLE],
			[6100, WarRules.COUNTING], [1 << 40, WarRules.COUNTING]]:
		assert_eq(WarRules.phase(_bare(), case[0]), case[1], "at %d" % case[0])
	assert_eq(WarRules.phase(_bare(6100), 6100), WarRules.ENDED)
	assert_eq(WarRules.phase(_bare(300), 400), WarRules.ENDED, "a disbanded side ends it before its battle")


func test_the_phases_through_json() -> void:
	var read: Dictionary = JSON.parse_string(JSON.stringify(_bare()))
	assert_eq(WarRules.phase(read, 1100), WarRules.BATTLE, "every number a float")


# --- Looking, and meeting -----------------------------------------------------------

func test_who_may_start_and_cancel() -> void:
	_alliance("foxes", {"ann": [1, 500], "bob": [1, 400], "cid": [1, 100]})
	assert_eq(_start("dee", "foxes", 2), "not_in_alliance")
	assert_eq(_start("cid", "foxes", 2), "not_allowed")
	assert_eq(_start("ann", "foxes", 4), "bad_war_size")
	assert_eq(_keep(WarRules.cancel("bob", _of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW)), "not_searching")
	assert_eq(_start("bob", "foxes", 3), "", "an officer")
	assert_eq(Catalog.ints(_of("alliance_war", "foxes")["search"]), {"size": 3, "strength": 1300, "at": NOW, "by": "bob"})
	assert_eq(_start("ann", "foxes", 2), "already_searching")
	assert_eq(_keep(WarRules.cancel("cid", _of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW)), "not_allowed")
	assert_eq(_keep(WarRules.cancel("ann", _of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW + 9)), "")
	assert_eq([_of("alliance_war", "foxes")["search"], int(_of("alliance_war", "foxes")["idle_at"])], [{}, NOW + 9])
	(_of("alliance", "foxes")["members"] as Array).pop_back()
	assert_eq(_start("ann", "foxes", 3), "not_enough_members")
	assert_eq(WarRules.sizes_for(catalog, 2), [1, 2] as Array[int])
	assert_eq(WarRules.sizes_for(catalog, 0), [] as Array[int])


func test_no_second_war_until_the_first_is_over() -> void:
	_meet()
	for at: int in [NOW, BATTLE_AT, ENDS_AT]:
		assert_eq(_start("ann", "foxes", 2, at), "war_open", "at %d" % at)
	_close()
	assert_eq(_start("ann", "foxes", 2, ENDS_AT), "")
	assert_eq(_of("alliance_war", "foxes")["war_id"], "w", "the last one stands until the next is met")


func test_a_roster_is_the_top_by_points_and_ties() -> void:
	var alliance := _alliance("foxes", {"dee": [1, 300], "bob": [2, 300], "ann": [1, 300], "cid": [1, 500]})
	var ids := func(size: int) -> Array: return WarRules.roster_of(catalog, alliance, cards, size).map(
		func(person: Dictionary) -> String: return person["user_id"])
	assert_eq(ids.call(1), ["cid"])
	assert_eq(ids.call(2), ["cid", "ann"], "of three with as many points the lowest id")
	assert_eq(ids.call(3), ["cid", "bob", "ann"], "listed by level and points: a level is worth a hundred of them")
	assert_eq(WarRules.strength_of(catalog, WarRules.roster_of(catalog, alliance, cards, 3)), 600 + 500 + 400)
	assert_eq(WarRules.roster_of(catalog, alliance, cards, 1)[0], {"user_id": "cid", "name": "CID", "cc": 1, "points": 500})


func test_the_nearest_in_strength_is_met() -> void:
	var crowd := {"members": [{}, {}, {}]}
	var looking := func(id: String, size: int, strength: int, at: int) -> Dictionary:
		return {"alliance": crowd, "record": WarRules.new_record(id).merged({"search": {"size": size, "strength": strength, "at": at, "by": "x"}}, true)}
	var me: Dictionary = looking.call("me", 2, 1000, 50)["record"]
	assert_eq(WarRules.opponent_of(me, []), "")
	assert_eq(WarRules.opponent_of(me, [looking.call("me", 2, 1000, 50)]), "", "not itself")
	assert_eq(WarRules.opponent_of(me, [looking.call("a", 3, 1000, 1), {"alliance": crowd, "record": WarRules.new_record("b")}]), "",
		"nor another size, nor one that is not looking")
	var others := [looking.call("far", 2, 9000, 1), looking.call("late", 2, 900, 9), looking.call("early", 2, 1100, 8),
		looking.call("z", 2, 1100, 8)]
	assert_eq(WarRules.opponent_of(me, others), "early", "as near, earlier, the lower id")
	others.reverse()
	assert_eq(WarRules.opponent_of(me, others), "early", "whatever the order")
	assert_eq(WarRules.opponent_of(me, [looking.call("far", 2, 9000, 1)]), "far", "none is too far")
	var short: Dictionary = looking.call("short", 2, 1000, 1)
	short["alliance"] = {"members": [{}]}
	assert_eq(WarRules.opponent_of(me, [short]), "", "one that has lost its members")


func test_a_search_ends_with_the_members_for_it() -> void:
	_alliance("foxes", {"ann": [1, 500], "bob": [1, 400]})
	assert_eq(WarRules.lapse(_of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW)["writes"], [], "none to end")
	_start("ann", "foxes", 2)
	assert_eq(WarRules.lapse(_of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW)["writes"], [])
	(_of("alliance", "foxes")["members"] as Array).pop_back()
	assert_eq(_keep(WarRules.lapse(_of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW + 5)), "")
	assert_eq([_of("alliance_war", "foxes")["search"], int(_of("alliance_war", "foxes")["idle_at"])], [{}, NOW + 5])


func test_a_match() -> void:
	_meet()
	var war: Dictionary = Catalog.ints(_war())
	assert_eq([war["matched_at"], war["battle_at"], war["ends_at"], war["closed_at"], war["winner"], war["attacks"]],
		[NOW, BATTLE_AT, ENDS_AT, 0, -1, []])
	assert_eq(war["sides"][0]["roster"].map(func(person: Dictionary) -> String: return person["user_id"]), ["ann", "bob"])
	assert_eq(war["sides"][1]["roster"].map(func(person: Dictionary) -> String: return person["user_id"]), ["dee", "eve"])
	for id: String in ["foxes", "wolves"]:
		assert_eq([_of("alliance_war", id)["war_id"], _of("alliance_war", id)["search"]], ["w", {}])
	assert_eq([_wars_of("ann"), _wars_of("bob"), _wars_of("dee")], [["w"], ["old", "w"], ["w"]])
	assert_false(objects.has("war_member/eve"), "a simulated player is given none")
	assert_eq(WarRules.matched(catalog, _side("foxes"), _side("wolves"), "x", {}, NOW)["error"], "not_searching")
	_alliance("few", {"gus": [1, 1]})
	_alliance("many", {"hal": [1, 1], "ida": [1, 1]})
	_start("hal", "many", 2)
	assert_eq(_keep(WarRules.matched(catalog, _side("many"), _side("few"), "x", {}, NOW)), "not_enough_members")


func test_no_alliance_meets_itself() -> void:
	_alliance("cubs", {"gus": [1, 10], "hal": [1, 9]})
	_start("gus", "cubs", 2)
	assert_eq(_keep(WarRules.matched(catalog, _side("cubs"), _side("cubs"), "x", {}, NOW)), "war_open")
	assert_eq(int(_of("alliance_war", "cubs")["search"]["size"]), 2, "its search goes on")


## Either side: one in a war that is not over, or whose war is not there to be asked, and one that looks for another size.
func test_neither_side_is_taken_out_of_a_war_or_a_search() -> void:
	_meet()
	_alliance("cubs", {"gus": [1, 10], "hal": [1, 9], "ida": [1, 8]})
	_start("gus", "cubs", 2)
	for at: int in [NOW, BATTLE_AT, ENDS_AT]:
		assert_eq(_keep(WarRules.matched(catalog, _side("cubs"), _side("wolves"), "x", {}, at)), "war_open", "at %d" % at)
	var gone := _side("wolves").merged({"war": {}}, true)
	_close()
	assert_eq(_keep(WarRules.matched(catalog, _side("cubs"), gone, "x", {}, ENDS_AT)), "war_open")
	_start("dee", "wolves", 3, ENDS_AT)
	assert_eq(_keep(WarRules.matched(catalog, _side("cubs"), _side("wolves"), "x", {}, ENDS_AT)), "bad_war_size")
	assert_eq(int(_of("alliance_war", "wolves")["search"]["size"]), 3, "its search goes on")
	var looking := _side("cubs").merged({"record": _of("alliance_war", "cubs").merged({"war_id": "w"}, true), "war": _bare()}, true)
	assert_eq(_keep(WarRules.matched(catalog, looking, _side("wolves"), "x", {}, ENDS_AT)), "war_open", "nor the one that looks")
	_keep(WarRules.cancel("dee", _of("alliance", "wolves"), _of("alliance_war", "wolves"), ENDS_AT))
	assert_eq(_keep(WarRules.matched(catalog, _side("cubs"), _side("wolves"), "x", {}, ENDS_AT)), "", "its last war over, not looking")


# --- Bases --------------------------------------------------------------------------

## A base frozen late is what it was when the battle began: finished building, nothing in its stores, and the same whenever
## it is done as long as nobody has written it.
func test_a_frozen_base_holds_no_resources_and_its_garrison() -> void:
	_meet()
	var base := _stored_base("dee", 0, func(state: BaseState) -> void:
		for res: String in catalog.resources:
			state.resources[res] = state.capacity(res)
		assert_eq(state.apply({"op": "place", "type": "hangar", "cell": [0, 3]}, 0), ""))
	base["reinforcements"] = {"melee": 2}
	var garrison := {"units": {"melee": 2}, "unit_levels": {"melee": 1}}
	assert_eq(_keep(WarRules.freeze(catalog, _war(), "dee", base, BATTLE_AT - 1)), "war_not_begun")
	assert_eq(_keep(WarRules.freeze(catalog, _war(), "fay", base, BATTLE_AT)), "not_in_war", "she did not make the roster")
	var first := WarRules.freeze(catalog, _war(), "dee", base, BATTLE_AT)
	assert_eq(first, WarRules.freeze(catalog, _war(), "dee", base, ENDS_AT), "whenever it is done")
	_keep(first)
	var frozen: Dictionary = Catalog.ints(_of("war_base", "w:dee"))
	assert_eq([frozen["war_id"], frozen["user_id"], frozen["defender"]["garrison"]], ["w", "dee", garrison])
	assert_true((frozen["defender"]["resources"] as Dictionary).values().all(func(amount: int) -> bool: return amount == 0))
	assert_eq((frozen["defender"]["resources"] as Dictionary).size(), catalog.resources.size())
	var hangar := (frozen["defender"]["buildings"] as Array).filter(func(entry: Dictionary) -> bool: return entry["type"] == "hangar")
	assert_eq(hangar[0]["level"], 1, "finished by then")
	base["reinforcements"] = {}
	assert_false(WarRules.freeze(catalog, _war(), "dee", base, BATTLE_AT)["writes"][0]["value"]["defender"].has("garrison"))


# --- Who may do what ----------------------------------------------------------------

func test_every_refusal_of_an_attack_in_order() -> void:
	_meet()
	var foxes := _of("alliance", "foxes")
	var check := func(user: String, target: String, at: int, alliance: Dictionary = foxes) -> String:
		return WarRules.check_attack(catalog, _war(), alliance, user, target, at)
	assert_eq(WarRules.check_attack(catalog, {}, foxes, "ann", "dee", BATTLE_AT), "no_war")
	assert_eq(check.call("ann", "dee", BATTLE_AT, {}), "no_war", "in no alliance")
	assert_eq(check.call("cid", "dee", NOW), "not_in_war", "a member who did not make the roster")
	assert_eq(check.call("ann", "dee", BATTLE_AT - 1), "war_not_begun")
	assert_eq(check.call("ann", "dee", BATTLE_AT), "")
	assert_eq(check.call("ann", "dee", ENDS_AT - 1), "")
	assert_eq(check.call("ann", "dee", ENDS_AT), "war_over")
	assert_eq(check.call("ann", "fay", BATTLE_AT), "no_such_base")
	assert_eq(check.call("ann", "bob", BATTLE_AT), "no_such_base", "nor one of their own side")
	_hit("ann", "dee", 0, 5)
	assert_eq(check.call("ann", "dee", BATTLE_AT), "already_attacked")
	assert_eq(check.call("ann", "eve", BATTLE_AT), "")
	_hit("ann", "eve", 0, 5)
	assert_eq(check.call("ann", "eve", BATTLE_AT), "already_attacked", "told before how many are left")
	var more := _war().duplicate(true)
	more["sides"][1]["roster"].append({"user_id": "gus", "name": "GUS", "cc": 1, "points": 1})
	assert_eq(WarRules.check_attack(catalog, more, foxes, "ann", "gus", BATTLE_AT), "no_attacks_left")


func test_one_who_left_or_came_back_attacks_no_more() -> void:
	_meet()
	var foxes: Dictionary = _of("alliance", "foxes").duplicate(true)
	foxes["members"][0]["joined_at"] = NOW
	assert_eq(WarRules.check_attack(catalog, _war(), foxes, "ann", "dee", BATTLE_AT), "", "in the second they met")
	foxes["members"][0]["joined_at"] = NOW + 1
	assert_eq(WarRules.check_attack(catalog, _war(), foxes, "ann", "dee", BATTLE_AT), "not_in_war", "come back")
	foxes["members"].remove_at(0)
	assert_eq(WarRules.check_attack(catalog, _war(), foxes, "ann", "dee", BATTLE_AT), "not_in_war", "gone")
	assert_eq(WarRules.check_attack(catalog, _war(), _of("alliance", "wolves"), "ann", "dee", BATTLE_AT), "not_in_war", "with the others")
	assert_eq(WarRules.check_attack(catalog, _war("wolves"), _of("alliance", "wolves"), "dee", "ann", BATTLE_AT), "", "the base stays")


func test_any_member_scouts_the_other_side() -> void:
	_meet()
	var foxes := _of("alliance", "foxes")
	for at: int in [NOW, BATTLE_AT, ENDS_AT]:
		assert_eq(WarRules.check_scout(_war(), foxes, "cid", "dee", at), "", "at %d" % at)
	assert_eq(WarRules.check_scout(_war(), foxes, "cid", "ann", NOW), "no_such_base")
	assert_eq(WarRules.check_scout(_war(), foxes, "gus", "dee", NOW), "no_war")
	assert_eq(WarRules.check_scout({}, foxes, "cid", "dee", NOW), "no_war")
	_close()
	assert_eq(WarRules.check_scout(_war(), foxes, "cid", "dee", ENDS_AT), "war_over")


# --- An attack, from its beginning to its result --------------------------------------

func _guard(user: String) -> Dictionary:
	return {"user_id": user, "shield_until": 0, "last_seen": 0, "device": "d", "lock": {}, "attacking": {}}


## ann's attack on dee, begun at `at`: her base and guard kept with the rest.
func _begin(at: int, id: String = "x") -> Dictionary:
	if not objects.has("base/ann"):
		objects["base/ann"] = _stored_base("ann", 400, func(state: BaseState) -> void: state.army["melee"] = 30)
		objects["guard/ann"] = _guard("ann")
		_keep(WarRules.freeze(catalog, _war(), "dee", _stored_base("dee", 0), BATTLE_AT))
	return WarRules.begin(catalog, _war(), _of("alliance", "foxes"), _of("base", "ann"), _of("guard", "ann"), _of("war_base", "w:dee"),
		id, 7, at, "a stamp")


func _verified(id: String = "x") -> Dictionary:
	var setup: Dictionary = Catalog.ints(_of("attacks", id)["setup"])
	return RaidRules.fought_out(catalog, setup, 5)


func test_an_attack_from_its_beginning_to_the_score() -> void:
	_meet()
	assert_eq(_begin(BATTLE_AT - 1)["error"], "war_not_begun")
	assert_eq(_keep(_begin(BATTLE_AT)), "")
	assert_eq(_war()["attacks"].map(func(entry: Dictionary) -> Array: return [entry["attack_id"], entry["state"], int(entry["until"])]),
		[["x", "open", BATTLE_AT + 70]], "it counts from its beginning")
	assert_eq(_begin(BATTLE_AT + 80, "y")["error"], "already_attacked")
	var verified := _verified()
	var stars := int(verified["result"]["stars"])
	assert_true(stars > 0, "a Command Center alone against thirty")
	var answer := WarRules.settle(catalog, _war(), _of("attacks", "x"), verified, _of("base", "ann"), _of("guard", "ann"), BATTLE_AT + 30)
	assert_eq(answer["outcome"]["war"], {"war_id": "w", "name": "DEE", "gained": stars})
	assert_eq(_keep(answer), "")
	assert_eq(WarRules.scores(_war())[0]["stars"], stars)
	assert_eq(_war()["attacks"][0]["battle_rules"], "a stamp", "to be seen again")
	assert_true(OnlineShapes.fits(answer["outcome"], OnlineShapes.RPCS["attack_submit"]["outcome"]))
	var again := WarRules.settle(catalog, _war(), _of("attacks", "x"), verified, _of("base", "ann"), _of("guard", "ann"), BATTLE_AT + 31)
	assert_eq([again["writes"], again["outcome"]], [[], answer["outcome"]], "the first answer, its war included")


func test_an_attack_never_fought_uses_one_up() -> void:
	for how: String in ["expired", "abandoned", "empty"]:
		before_each()
		_meet()
		_keep(_begin(BATTLE_AT))
		var attack := _of("attacks", "x")
		var answer: Dictionary
		match how:
			"expired": answer = WarRules.expire(_war(), attack, _of("guard", "ann"), BATTLE_AT + 70)
			"abandoned": answer = WarRules.abandon(_war(), attack, _of("guard", "ann"))
			"empty": answer = WarRules.settle(catalog, _war(), attack, BattleVerify.run(catalog, Catalog.ints(attack["setup"]), {}),
				_of("base", "ann"), _of("guard", "ann"), BATTLE_AT + 5)
		assert_eq(_keep(answer), "", how)
		assert_eq(Catalog.ints(_war()["attacks"][0]).merged({"at": 0, "until": 0}, true), {"attack_id": "x", "side": 0, "user_id": "ann",
			"target": "dee", "at": 0, "until": 0, "state": "done", "stars": 0, "destruction": 0, "gained": 0, "battle_rules": ""}, how)
		assert_eq(answer["outcome"]["war"]["gained"], 0)
	assert_eq(WarRules.expire(_war(), {"state": "open", "expires_at": 9, "attacker": "ann"}, _of("guard", "ann"), 8)["error"], "not_expired")


## An attack settled into a war that a disbanded side has ended: the units are spent, the result stands.
func test_a_war_that_is_over_takes_the_units_and_no_result() -> void:
	_meet()
	_keep(_begin(BATTLE_AT))
	_keep(WarRules.disbanded(_war(), _records(), "wolves", BATTLE_AT + 5))
	var over := _war().duplicate(true)
	var answer := WarRules.settle(catalog, _war(), _of("attacks", "x"), _verified(), _of("base", "ann"), _of("guard", "ann"), BATTLE_AT + 30)
	assert_eq(_keep(answer), "")
	assert_eq([_war(), events.size(), answer["outcome"]["war"]["gained"]], [over, 1, 0])


## A frozen garrison defends every attack afresh, and the base it was copied from loses nothing.
func test_a_frozen_garrison_defends_afresh() -> void:
	_meet()
	var base := _stored_base("dee", 0)
	base["reinforcements"] = {"melee": 2}
	objects["base/dee"] = base
	_keep(WarRules.freeze(catalog, _war(), "dee", base, BATTLE_AT))
	var before := JSON.stringify([_of("war_base", "w:dee"), base])
	objects["base/ann"] = _stored_base("ann", 400, func(state: BaseState) -> void: state.army["melee"] = 30)
	objects["guard/ann"] = _guard("ann")
	_keep(_begin(BATTLE_AT))
	_keep(WarRules.settle(catalog, _war(), _of("attacks", "x"), _verified(), _of("base", "ann"), _of("guard", "ann"), BATTLE_AT + 30))
	assert_eq(int(_of("attacks", "x")["setup"]["defender"]["garrison"]["units"]["melee"]), 2)
	assert_eq(JSON.stringify([_of("war_base", "w:dee"), _of("base", "dee")]), before)


func test_a_simulated_attack_is_fought_and_kept() -> void:
	_meet()
	_keep(WarRules.freeze(catalog, _war(), "ann", _stored_base("ann", 0), BATTLE_AT))
	var frozen := _of("war_base", "w:ann")
	assert_eq(WarRules.fight(catalog, _war(), "x", frozen, 7, 5, "a stamp")["writes"], [], "none such")
	_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 1, "dee", "ann", BATTLE_AT + 9, BATTLE_AT + 9, WarRules.DUE)]))
	var answer := WarRules.fight(catalog, _war(), "x", frozen, 7, 5, "a stamp")
	assert_eq(answer, WarRules.fight(catalog, _war(), "x", frozen, 7, 5, "a stamp"), "the same one again")
	assert_eq(_keep(answer), "")
	assert_eq(answer["events"], [], "nobody spends or loses anything")
	var kept: Dictionary = Catalog.ints(_of("attacks", "x"))
	assert_eq([kept["attacker"], kept["defender"], kept["state"], kept["begun_at"], kept["war"]], ["dee", "ann", "settled", BATTLE_AT + 9, {"war_id": "w"}])
	var entry: Dictionary = Catalog.ints(_war()["attacks"][0])
	assert_eq([entry["state"], entry["stars"], entry["destruction"], entry["battle_rules"]],
		["done", kept["result"]["stars"], kept["result"]["destruction"], "a stamp"])
	var replayed := BattleSim.run(catalog, kept["setup"].merged({"commands": kept["commands"]}, true))
	assert_eq(replayed["hash"], kept["result"]["hash"], "played again, it ends the same")
	assert_eq(WarRules.fight(catalog, _war(), "x", frozen, 7, 5, "a stamp")["writes"], [], "once")


## With no army there is a battle to run, and nobody in it: nothing to play again.
func test_a_simulated_attack_with_nobody_counts_nothing() -> void:
	catalog = Fixtures.online_catalog(func(online: Dictionary) -> void: online["raids"]["housing_pct"] = [0, 0])
	_meet()
	_keep(WarRules.freeze(catalog, _war(), "ann", _stored_base("ann", 0), BATTLE_AT))
	_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 1, "dee", "ann", BATTLE_AT, BATTLE_AT, WarRules.DUE)]))
	assert_eq(_keep(WarRules.fight(catalog, _war(), "x", _of("war_base", "w:ann"), 7, 5, "a stamp")), "")
	var entry: Dictionary = Catalog.ints(_war()["attacks"][0])
	assert_eq([entry["state"], entry["stars"], entry["destruction"], entry["battle_rules"]], ["done", 0, 0, ""])
	assert_false(objects.has("attacks/x"))


# --- The score ----------------------------------------------------------------------

func test_the_best_result_counts_for_a_base() -> void:
	_meet()
	_hit("ann", "dee", 1, 60)
	assert_eq(WarRules.scores(_war()), [{"stars": 1, "destruction": 60}, {"stars": 0, "destruction": 0}])
	_hit("bob", "dee", 1, 55)
	assert_eq(WarRules.scores(_war())[0], {"stars": 1, "destruction": 60}, "as many stars, less destruction")
	_hit("ann", "eve", 2, 51)
	assert_eq(WarRules.scores(_war())[0], {"stars": 3, "destruction": 111})
	_hit("bob", "eve", 3, 100)
	assert_eq(WarRules.scores(_war())[0], {"stars": 4, "destruction": 160})
	_hit("dee", "ann", 0, 30)
	assert_eq(WarRules.scores(_war())[1], {"stars": 0, "destruction": 30})
	assert_eq(_war()["attacks"].map(func(entry: Dictionary) -> int: return int(entry["gained"])), [1, 0, 2, 1, 0])


func test_a_result_comes_in_once() -> void:
	_meet()
	var entry := WarRules.new_entry("x", 0, "ann", "dee", BATTLE_AT, BATTLE_AT + 70, WarRules.OPEN)
	_keep(WarRules.enter(_war(), [entry]))
	assert_eq(WarRules.enter(_war(), [entry])["writes"], [], "entered already")
	var answer := WarRules.finish(_war(), "x", 2, 70, "a stamp")
	assert_eq(answer["gained"], 2)
	_keep(answer)
	answer = WarRules.finish(_war(), "x", 3, 100, "a stamp")
	assert_eq([answer["writes"], answer["gained"]], [[], 0])
	assert_eq(WarRules.finish(_war(), "y", 3, 100, "")["writes"], [], "of nobody's")
	var drawn := WarRules.new_entry("z", 0, "bob", "dee", BATTLE_AT, BATTLE_AT, WarRules.DONE).merged({"stars": 3, "destruction": 100}, true)
	assert_eq(WarRules.enter(_war(), [drawn])["war"]["attacks"][1]["gained"], 1, "one that comes done is reckoned with")


# --- The end ------------------------------------------------------------------------

func test_stars_then_destruction_then_a_draw() -> void:
	for case: Array in [[[2, 60], [1, 100], "won", "lost"], [[1, 60], [1, 61], "lost", "won"], [[1, 60], [1, 60], "drawn", "drawn"]]:
		before_each()
		_meet()
		_hit("ann", "dee", case[0][0], case[0][1])
		_hit("dee", "ann", case[1][0], case[1][1])
		_close()
		assert_eq([WarRules.result_of(_war(), 0), WarRules.result_of(_war(), 1)], [case[2], case[3]])
		for side: int in 2:
			var record: Dictionary = _of("alliance_war", ["foxes", "wolves"][side])
			for result: String in ["won", "lost", "drawn"]:
				assert_eq(int(record[result]), 1 if result == case[2 + side] else 0, result)


func test_an_attack_begun_in_time_is_waited_for() -> void:
	_meet()
	_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 0, "ann", "dee", ENDS_AT - 1, ENDS_AT + 69, WarRules.OPEN)]))
	assert_false(WarRules.can_close(_war(), ENDS_AT - 1), "the battle is on")
	assert_false(WarRules.can_close(_war(), ENDS_AT + 68))
	assert_eq(WarRules.close(_war(), _records(), ENDS_AT + 68)["writes"], [])
	assert_true(WarRules.can_close(_war(), ENDS_AT + 69), "one never submitted counts nothing")
	_keep(WarRules.finish(_war(), "x", 1, 50, "a stamp"))
	_close(ENDS_AT + 10)
	assert_eq(WarRules.result_of(_war(), 0), "won")
	assert_eq(WarRules.finish(_war(), "x", 3, 100, "")["writes"], [], "a result that stands takes no more")


func test_one_the_server_has_to_run_is_waited_for() -> void:
	_meet()
	_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 1, "eve", "ann", BATTLE_AT, BATTLE_AT, WarRules.DUE)]))
	assert_false(WarRules.can_close(_war(), 1 << 40), "however long that takes")
	_keep(WarRules.finish(_war(), "x", 0, 9, "a stamp"))
	assert_true(WarRules.can_close(_war(), ENDS_AT))


func test_the_close_is_the_same_whoever_asks() -> void:
	_meet()
	_hit("ann", "dee", 1, 60)
	var first := WarRules.close(_war(), _records(), ENDS_AT)
	assert_eq(first, WarRules.close(_war(), _records(), ENDS_AT + 999_999))
	_keep(first)
	assert_eq([int(_war()["closed_at"]), int(_of("alliance_war", "wolves")["idle_at"])], [ENDS_AT, ENDS_AT])
	assert_eq(WarRules.close(_war(), _records(), ENDS_AT)["writes"], [], "once")


func test_a_disbanded_alliance_loses() -> void:
	for at: int in [NOW + 5, BATTLE_AT, ENDS_AT - 1]:
		before_each()
		_meet()
		_hit("ann", "dee", 3, 100)
		assert_eq(_keep(WarRules.disbanded(_war(), _records(), "foxes", at)), "")
		assert_false(objects.has("alliance_war/foxes"), "its record goes")
		var war: Dictionary = Catalog.ints(_of("war", "w"))
		assert_eq([war["closed_at"], war["winner"], war["sides"][0]["gone_at"], war["sides"][1]["gone_at"]], [at, 1, at, 0])
		assert_eq(int(_of("alliance_war", "wolves")["won"]), 1, "whatever the score")
	before_each()
	_meet()
	_close()
	var over := _war().duplicate(true)
	_keep(WarRules.disbanded(_war(), _records(), "foxes", ENDS_AT + 5))
	assert_eq(_of("war", "w"), over, "one that is over stays as it ended")
	_start("dee", "wolves", 2, ENDS_AT + 5)
	_keep(WarRules.disbanded({}, {"wolves": _of("alliance_war", "wolves")}, "wolves", ENDS_AT + 6))
	assert_false(objects.has("alliance_war/wolves"), "a search ends with it")


## Past its end a war is decided by its score, whoever disbands, when, and whatever had been done by then: the last battle
## run before or after, the war closed before or after. The other side can go on, and those who were in it are paid.
func test_a_war_past_its_end_is_not_lost_by_disbanding() -> void:
	var late := ENDS_AT + 100_000
	var seen := []
	for first: String in ["closed", "run", "due"]:
		before_each()
		_meet()
		_hit("ann", "dee", 2, 60)
		_hit("dee", "ann", 1, 50)
		_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 1, "eve", "bob", ENDS_AT - 1, ENDS_AT - 1, WarRules.DUE)]))
		if first != "due":
			_keep(WarRules.finish(_war(), "x", 0, 20, ""))
		if first == "closed":
			_close(late)
		var before := _war().duplicate(true)
		assert_eq(_keep(WarRules.disbanded(_war(), _records(), "foxes", late)), "")
		assert_eq(_of("war", "w"), before, "%s: the war is left as it is" % first)
		assert_false(objects.has("alliance_war/foxes"), "its record goes")
		assert_eq([_wars_of("ann"), _wars_of("bob")], [["w"], ["old", "w"]], "and the right to be paid stays")
		if first != "closed":
			var state := WarRules.state_of(catalog, _of("alliance_war", "wolves"), _war("wolves"), _of("alliance", "wolves"), "dee", late)
			assert_true(OnlineShapes.fits(state, OnlineShapes.WAR_STATE), "the other side still sees it whole")
			assert_eq([state["phase"], state["war"]["theirs"]["name"]], ["counting", "FOXES"])
			assert_eq(_start("dee", "wolves", 2, late), "war_open", "and waits for it")
			if first == "due":
				_keep(WarRules.finish(_war("wolves"), "x", 0, 20, ""))
			assert_eq(_keep(WarRules.close(_war("wolves"), _records(), late + 5)), "")
		var war: Dictionary = Catalog.ints(_of("war", "w"))
		assert_eq(_keep(WarRules.pay(catalog, war, "ann", _stored_base("ann", 400), _of("war_member", "ann"))), "")
		seen.append([war, events, Catalog.ints(_of("alliance_war", "wolves"))])
		assert_eq([war["winner"], war["closed_at"], war["sides"][0]["gone_at"]], [0, ENDS_AT, 0])
		assert_eq(events[0]["event"]["reward"], {"metal": 20, "crystal": 10}, "a win's bonus")
		assert_eq(_start("dee", "wolves", 2, late + 5), "", "the other side is free")
	assert_eq([seen[1], seen[2]], [seen[0], seen[0]], "the same war, whatever came first")


# --- The bonus ----------------------------------------------------------------------

## No roster has such a level, but a table must never be read past its ends.
func test_a_level_the_table_has_not_is_paid_as_the_nearest() -> void:
	_meet()
	_hit("ann", "dee", 1, 50)
	_close()
	for case: Array in [[-3, 10], [0, 10], [1, 10], [10, 100], [11, 100], [999, 100]]:
		var war := _war().duplicate(true)
		for person: Dictionary in war["sides"][0]["roster"]:
			person["cc"] = case[0]
		assert_eq(WarRules.reward_of(catalog, war, "ann")["metal"], case[1], "level %d" % case[0])


func test_the_bonus_by_stars_level_and_result() -> void:
	_meet()
	_hit("bob", "dee", 2, 60)
	_hit("bob", "eve", 1, 50)
	_hit("ann", "dee", 2, 60)
	_hit("dee", "ann", 3, 100)
	_hit("eve", "bob", 0, 11)
	assert_eq(WarRules.reward_of(catalog, _war(), "bob"), {}, "not before the end")
	_close()
	assert_eq(WarRules.result_of(_war(), 0), "lost", "three stars each, less destroyed")
	assert_eq(WarRules.reward_of(catalog, _war(), "bob"), {"metal": 12, "crystal": 6}, "level 2, three stars, a fifth")
	assert_eq(WarRules.reward_of(catalog, _war(), "ann"), {"metal": 4, "crystal": 2}, "though her stars added nothing")
	assert_eq(WarRules.reward_of(catalog, _war(), "dee"), {"metal": 60, "crystal": 30})
	assert_eq(WarRules.reward_of(catalog, _war(), "eve"), {}, "no star")
	assert_eq(WarRules.reward_of(catalog, _war(), "fay"), {})


func test_a_bonus_is_paid_once() -> void:
	_meet()
	_hit("ann", "dee", 2, 60)
	var base := _stored_base("ann", 400)
	assert_eq(WarRules.pay(catalog, _war(), "ann", base, _of("war_member", "ann"))["writes"], [], "not before the end")
	_close()
	var kept: Dictionary = base.duplicate(true)
	assert_eq(_keep(WarRules.pay(catalog, _war(), "ann", base, _of("war_member", "ann"))), "")
	assert_eq(base, kept, "what came in is not changed")
	assert_eq(events, [{"user_id": "ann", "event": {"op": "war_reward", "seq": 4, "war_id": "w", "reward": {"metal": 20, "crystal": 10}}}])
	var after: Dictionary = Catalog.ints(_of("base", "ann"))
	assert_eq([after["now"], after["rev"], after["seq"], after["device"], after["resources"]["metal"]], [400, 8, 4, "device", 20],
		"at the time it stood at")
	assert_eq(_wars_of("ann"), [])
	assert_eq(WarRules.pay(catalog, _war(), "ann", after, _of("war_member", "ann"))["writes"], [], "once")
	assert_eq(_keep(WarRules.pay(catalog, _war(), "bob", _stored_base("bob", 400), _of("war_member", "bob"))), "")
	assert_eq([_wars_of("bob"), events, objects.has("base/bob")], [["old"], [], false], "no star, no event, and the right to it is over")
	assert_eq(_keep(WarRules.pay(catalog, _war(), "ann", _stored_base("bob", 400), {"user_id": "ann", "wars": ["w"]})), "wrong_player")


# --- Skipping, and what is shown ------------------------------------------------------

func test_a_skip_keeps_who_may_attack() -> void:
	_meet()
	_keep(WarRules.skip(_war(), NOW + 100))
	assert_eq([int(_war()["matched_at"]), int(_war()["battle_at"]), int(_war()["ends_at"])], [NOW, NOW + 100, NOW + 5100])
	_keep(WarRules.skip(_war(), NOW + 200))
	assert_eq(WarRules.phase(_war(), NOW + 200), WarRules.COUNTING)
	assert_eq(WarRules.skip(_war(), NOW + 200)["writes"], [])


func test_what_a_member_sees() -> void:
	_alliance("solo", {"gus": [1, 5]})
	var see := func(user: String, id: String, at: int) -> Dictionary:
		var war_id: String = _of("alliance_war", id)["war_id"]
		var state := WarRules.state_of(catalog, _of("alliance_war", id), _of("war", war_id), _of("alliance", id), user, at)
		assert_true(OnlineShapes.fits(state, OnlineShapes.WAR_STATE), "%s at %d" % [user, at])
		return state
	assert_eq(see.call("gus", "solo", NOW), {"phase": "none", "mark": "none", "record": {"won": 0, "lost": 0, "drawn": 0}, "size": 0,
		"since": 0, "war": {}})
	_start("gus", "solo", 1)
	var searching: Dictionary = see.call("gus", "solo", NOW + 9)
	assert_eq([searching["phase"], searching["size"], searching["since"], searching["war"]], ["searching", 1, NOW, {}])
	_meet()
	var prep: Dictionary = see.call("ann", "foxes", NOW)
	assert_eq([prep["phase"], prep["war"]["attacks_left"], prep["war"]["in_war"], prep["war"]["result"]], ["prep", 2, true, ""])
	_hit("ann", "dee", 2, 60)
	_hit("dee", "ann", 1, 50, BATTLE_AT + 1)
	_hit("eve", "ann", 3, 100, BATTLE_AT + 2)
	var war: Dictionary = see.call("ann", "foxes", BATTLE_AT + 5)["war"]
	assert_eq([war["attacks_left"], war["mine"]["stars"], war["theirs"]["stars"], war["theirs"]["destruction"]], [1, 2, 3, 100])
	assert_eq(war["theirs"]["roster"][0], {"user_id": "dee", "name": "DEE", "cc": 2, "points": 600, "stars": 2, "destruction": 60,
		"attacks": 1, "earned": 1, "hit": true})
	assert_eq(war["defenses"].map(func(row: Dictionary) -> Array: return [row["name"], row["stars"], row["battle_rules"]]),
		[["EVE", 3, "a stamp"], ["DEE", 1, "a stamp"]], "the newest first")
	var beside: Dictionary = see.call("cid", "foxes", BATTLE_AT + 5)["war"]
	assert_eq([beside["in_war"], beside["attacks_left"], beside["defenses"]], [false, 0, []])
	assert_eq(see.call("dee", "wolves", BATTLE_AT + 5)["war"]["mine"]["alliance_id"], "wolves", "each from their own side")
	assert_eq(see.call("ann", "foxes", ENDS_AT)["phase"], "counting")
	_close()
	var over: Dictionary = see.call("ann", "foxes", ENDS_AT)
	assert_eq([over["phase"], over["war"]["result"], over["war"]["reward"], over["record"]["lost"]], ["ended", "lost", {"metal": 4, "crystal": 2}, 1])


func test_the_mark_moves_with_what_there_is_to_read() -> void:
	_meet()
	var marks := []
	var look := func(at: int) -> void: marks.append(WarRules.mark_of(_of("alliance_war", "foxes"), _war(), at))
	look.call(NOW)
	look.call(BATTLE_AT)
	_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 0, "ann", "dee", BATTLE_AT, BATTLE_AT + 70, WarRules.OPEN)]))
	look.call(BATTLE_AT)
	_keep(WarRules.finish(_war(), "x", 1, 50, ""))
	look.call(BATTLE_AT)
	look.call(ENDS_AT)
	_close()
	look.call(ENDS_AT)
	_start("ann", "foxes", 1, ENDS_AT)
	look.call(ENDS_AT)
	for i: int in marks.size():
		assert_eq(marks.find(marks[i]), i, "each another: %s" % marks[i])
	assert_eq(WarRules.mark_of(_of("alliance_war", "foxes"), _war(), ENDS_AT), WarRules.mark_of(_of("alliance_war", "foxes"), _war(), ENDS_AT + 5))


## A search ended and another begun within one second, of another size.
func test_the_mark_tells_two_searches_of_one_second_apart() -> void:
	_alliance("foxes", {"ann": [1, 500], "bob": [1, 400]})
	var marks := []
	for size: int in [1, 2]:
		_start("ann", "foxes", size)
		marks.append(WarRules.mark_of(_of("alliance_war", "foxes"), {}, NOW))
		_keep(WarRules.cancel("ann", _of("alliance", "foxes"), _of("alliance_war", "foxes"), NOW))
	assert_true(marks[0] != marks[1], str(marks))


func test_nothing_given_is_changed() -> void:
	_meet()
	_hit("ann", "dee", 1, 50)
	_keep(WarRules.enter(_war(), [WarRules.new_entry("x", 0, "bob", "dee", BATTLE_AT, BATTLE_AT + 70, WarRules.OPEN)]))
	var before := JSON.stringify(objects)
	WarRules.enter(_war(), [WarRules.new_entry("y", 0, "bob", "eve", BATTLE_AT, BATTLE_AT + 70, WarRules.OPEN)])
	WarRules.finish(_war(), "x", 2, 60, "")
	WarRules.close(_war(), _records(), ENDS_AT + 999)
	WarRules.disbanded(_war(), _records(), "foxes", BATTLE_AT)
	WarRules.skip(_war(), BATTLE_AT)
	WarRules.state_of(catalog, _of("alliance_war", "foxes"), _war(), _of("alliance", "foxes"), "ann", BATTLE_AT)
	WarRules.matched(catalog, _side("foxes").merged({"record": _of("alliance_war", "foxes").merged({"search": {"size": 1}}, true)}, true),
		_side("wolves"), "v", {"ann": _of("war_member", "ann")}, NOW)
	assert_eq(JSON.stringify(objects), before)
