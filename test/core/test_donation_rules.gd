extends TestCase
## Units given between members (docs/reference/online-rules.md, **Donations**), over the fixture's rules: the
## Hangar stands for the Beacon and holds 20 housing, a player asks every 100 s, a request is open for 500, and
## a member gives 6 housing at most. The objects are kept as a host keeps them, every answer's writes stored.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 5000
const ID := "a1"

var catalog: Catalog
var bases: Dictionary
var guards: Dictionary
var requests: Dictionary
var alliance: Dictionary


func before_each() -> void:
	catalog = Fixtures.online_catalog()
	bases = {}
	guards = {}
	requests = {}
	alliance = {"alliance_id": ID, "members": []}
	for user: String in ["ann", "bob", "cid", "dan", "eve"]:
		_player(user)
		alliance["members"].append({"user_id": user, "role": 2, "joined_at": 100})


func _player(user: String, change: Callable = Callable()) -> void:
	var state := BaseState.create_new(catalog, 0)
	state.apply({"op": "place", "type": "hangar", "cell": [0, 3]}, 0)
	state.advance_to(30)
	state.apply({"op": "place", "type": "academy", "cell": [9, 9]}, 30)
	state.apply({"op": "link", "account": user, "seq": 3}, 30)
	state.army["melee"] = 8
	state.army["walker"] = 2
	if change.is_valid():
		change.call(state)
	bases[user] = BaseSnapshot.stored_state(state, 1, "device")
	guards[user] = AttackRules.new_guard(catalog, user, "device", 30)


func _ask(user: String, now: int = NOW) -> String:
	return _keep(DonationRules.ask(catalog, user, bases[user], alliance, requests.get(user, {}), now))


func _give(by: String, to: String, units: Variant, now: int = NOW, asked_at: int = NOW) -> String:
	return _keep(_gift(by, to, units, now, asked_at))


func _gift(by: String, to: String, units: Variant, now: int = NOW, asked_at: int = NOW) -> Dictionary:
	var before := JSON.stringify([bases, guards, requests, alliance])
	var answer := DonationRules.give(catalog, units, asked_at, {"user_id": by, "base": bases.get(by, {}), "guard": guards.get(by, {}),
			"rev": (bases.get(by, {}) as Dictionary).get("rev", 0)},
		{"user_id": to, "base": bases.get(to, {})}, alliance, requests.get(to, {}), now)
	assert_eq(JSON.stringify([bases, guards, requests, alliance]), before, "the inputs are not changed")
	return answer


## Stores an answer as a host does, through JSON; its error.
func _keep(answer: Dictionary) -> String:
	assert_eq(answer.keys(), ["error", "writes", "events", "request"])
	if answer["error"] != "":
		assert_eq([answer["writes"], answer["events"], answer["request"]], [[], [], {}], "an error alone")
		return answer["error"]
	for write: Dictionary in answer["writes"]:
		assert_eq(write["key"], write["user_id"])
		var stored: Dictionary = JSON.parse_string(JSON.stringify(write["value"]))
		({"base": bases, "guard": guards, "unit_request": requests}[write["collection"]] as Dictionary)[write["key"]] = stored
	for entry: Dictionary in answer["events"]:
		assert_eq(int(bases[entry["user_id"]]["seq"]), entry["event"]["seq"], "the stored base has the event")
	return ""


func _held(user: String) -> Dictionary:
	return Catalog.ints(bases[user]["reinforcements"])


func _army(user: String) -> Dictionary:
	return Catalog.ints(bases[user]["army"])


# --- Asking ---------------------------------------------------------------------------

func test_a_member_asks_for_what_the_beacon_has_room_for() -> void:
	bases["ann"]["reinforcements"] = {"walker": 1}
	assert_eq(_ask("ann"), "")
	assert_eq(Catalog.ints(requests["ann"]), {"user_id": "ann", "alliance_id": ID, "asked_at": NOW, "room": 15, "gifts": []})
	assert_eq(_ask("ann", NOW + 99), "asked_lately")
	assert_eq(DonationRules.ask_at(catalog, requests["ann"]), NOW + 100)
	assert_eq(_ask("ann", NOW + 100), "")
	assert_eq(int(requests["ann"]["asked_at"]), NOW + 100, "in the place of the last")


func test_every_refusal_of_asking() -> void:
	alliance["members"].pop_back()
	assert_eq(_ask("eve"), "not_in_alliance")
	assert_eq(DonationRules.ask(catalog, "ann", bases["ann"], {}, {}, NOW)["error"], "not_in_alliance")
	bases["bob"]["reinforcements"] = {"walker": 4}
	assert_eq(_ask("bob"), "reinforcements_full")
	bases["bob"]["reinforcements"] = {"walker": 9}
	assert_eq(_ask("bob"), "reinforcements_full", "over a room that the data has made smaller")
	bases["cid"]["buildings"] = (bases["cid"]["buildings"] as Array).filter(func(entry: Dictionary) -> bool: return entry["type"] != "hangar")
	assert_eq(_ask("cid"), "needs_beacon")
	# The wait is the player's, whatever alliance they asked in.
	assert_eq(_ask("ann"), "")
	alliance["alliance_id"] = "a2"
	assert_eq(_ask("ann", NOW + 50), "asked_lately")


func test_the_room_goes_by_the_beacons_level() -> void:
	var state := BaseState.from_dict(catalog, bases["ann"])
	assert_eq(DonationRules.capacity(state), 20)
	state.buildings[3].level = 0
	assert_eq(DonationRules.capacity(state), 0, "under construction")
	state.buildings[3].level = 2
	assert_eq(DonationRules.capacity(state), 30)
	assert_eq([DonationRules.capacity_at(catalog, 1), DonationRules.capacity_at(catalog, 2)], [20, 30])
	var shipped := Catalog.load_default()
	assert_eq([DonationRules.capacity_at(shipped, 2), DonationRules.capacity_at(shipped, 3), DonationRules.capacity_at(shipped, 9),
		DonationRules.capacity_at(shipped, 10)], [0, 10, 35, 40])


# --- Giving ---------------------------------------------------------------------------

func test_a_gift_moves_units_from_one_base_to_the_other() -> void:
	_ask("ann")
	var answer := _gift("bob", "ann", {"melee": 1.0, "walker": 1})
	assert_eq(answer["events"], [
		{"user_id": "bob", "event": {"op": "units_given", "to": "ann", "units": {"melee": 1, "walker": 1}, "seq": 4}},
		{"user_id": "ann", "event": {"op": "reinforced", "from": "bob", "units": {"melee": 1, "walker": 1}, "seq": 4}}])
	assert_eq(_keep(answer), "")
	assert_eq([_army("bob"), _held("bob")], [{"melee": 7, "walker": 1}, {}])
	assert_eq([_army("ann"), _held("ann")], [{"melee": 8, "walker": 2}, {"melee": 1, "walker": 1}])
	assert_eq(int(guards["bob"]["gifts"]), 1)
	assert_eq(Catalog.ints(requests["ann"]["gifts"]), [{"user_id": "bob", "at": NOW, "units": {"melee": 1, "walker": 1}}])
	assert_eq(_give("cid", "ann", {"melee": 3}), "")
	assert_eq(_held("ann"), {"melee": 4, "walker": 1})
	# What the asker and what another member sees of it.
	var seen := DonationRules.seen(catalog, requests["ann"], "cid")
	assert_eq(Catalog.ints(seen), {"user_id": "ann", "asked_at": NOW, "until": NOW + 500, "room": 20, "given": 9, "mine": {"melee": 3}})
	assert_eq((DonationRules.seen(catalog, requests["ann"], "ann")["gifts"] as Array).size(), 2)


func test_every_refusal_of_giving() -> void:
	_ask("ann")
	_ask("bob")
	var gift := {"melee": 1}
	assert_eq(_give("ann", "ann", gift), "own_request")
	assert_eq(_give("bob", "ann", gift, NOW, NOW - 1), "no_such_request", "of another time")
	assert_eq(_give("bob", "cid", gift), "no_such_request")
	assert_eq(_give("bob", "nobody", gift), "no_such_request")
	assert_eq(_give("bob", "ann", {"walker": 1, "melee": 2}), "gift_too_large")
	assert_eq(_give("bob", "ann", {"walker": 3}), "gift_too_large", "asked before whether there are so many")
	for junk: Variant in [null, 3, "melee", [], ["melee"], {}, {"melee": 0}, {"melee": -1}, {"melee": 0.5}, {"melee": "1"}, {"melee": null},
			{"ghost": 1}, {"melee": 1, "ghost": 1}, {"melee": 1, "walker": 0}, {3: 1}, {"melee": INF}, {"melee": NAN}, {"melee": 1e300},
			{"melee": 9007199254740992}]:
		assert_eq(_give("bob", "ann", junk), "bad_gift", "%s" % [junk])
	assert_eq(_give("bob", "ann", {"melee": 9007199254740991}), "gift_too_large")
	bases["bob"]["army"] = {"melee": 2}
	assert_eq(_give("bob", "ann", {"melee": 3}), "not_enough_units")
	assert_eq(_give("bob", "ann", {"grunt": 1}), "not_enough_units")
	guards["bob"]["attacking"] = {"attack_id": "x", "until": NOW + 1}
	assert_eq(_give("bob", "ann", gift), "attack_open")
	guards["bob"]["attacking"]["until"] = NOW
	assert_eq(_give("bob", "ann", gift), "")
	assert_eq(_give("bob", "ann", gift), "already_gave")
	alliance["members"] = (alliance["members"] as Array).filter(func(entry: Dictionary) -> bool: return entry["user_id"] != "cid")
	assert_eq(_give("cid", "ann", gift), "not_in_alliance")
	for part: String in ["dan", "ann"]:
		var kept: Dictionary = bases[part].duplicate(true)
		bases[part]["online"]["account"] = "somebody"
		assert_eq(_give("dan", "ann", gift), "wrong_player", "the base of %s is another account's" % part)
		bases[part] = kept
	guards["dan"]["user_id"] = "eve"
	assert_eq(_give("dan", "ann", gift), "wrong_player")


## A gift is out of the stored base its giver's device knew: one that comes after another upload, or whatever else
## changed that base, gives nothing.
func test_a_gift_of_a_base_that_has_moved_on() -> void:
	_ask("ann")
	for rev: int in [0, 2]:
		assert_eq(_keep(DonationRules.give(catalog, {"melee": 1}, NOW, {"user_id": "bob", "base": bases["bob"], "guard": guards["bob"], "rev": rev},
			{"user_id": "ann", "base": bases["ann"]}, alliance, requests["ann"], NOW)), "base_moved_on")
	assert_eq(_give("bob", "ann", {"melee": 1}), "")


## Units in training are not the giver's to give yet; those whose time has come are, though the base was stored
## before it.
func test_units_in_training_are_not_given() -> void:
	_player("bob", func(state: BaseState) -> void:
		state.army["melee"] = 0
		state.army["walker"] = 0
		assert_eq(state.apply({"op": "train", "id": 4, "unit": "grunt", "count": 2}, 30), ""))
	assert_eq(_ask("ann", 200), "")
	requests["ann"]["asked_at"] = 32
	alliance["members"][0]["joined_at"] = 0
	assert_eq(_give("bob", "ann", {"grunt": 1}, 35, 32), "not_enough_units")
	assert_eq(_give("bob", "ann", {"grunt": 2}, 41, 32), "not_enough_units", "one has come")
	assert_eq(_give("bob", "ann", {"grunt": 1}, 41, 32), "")
	assert_eq(_army("bob"), {})


func test_a_request_is_full_and_no_more() -> void:
	bases["ann"]["reinforcements"] = {"walker": 2}
	_ask("ann")
	assert_eq(_give("bob", "ann", {"walker": 1}), "")
	assert_eq(_give("cid", "ann", {"walker": 1, "melee": 1}), "gift_too_large", "past the room left")
	assert_eq(_give("cid", "ann", {"walker": 1}), "")
	assert_false(DonationRules.is_open(catalog, requests["ann"], alliance, NOW))
	assert_eq(_give("dan", "ann", {"melee": 1}), "request_full")
	assert_eq(_give("cid", "ann", {"melee": 1}), "already_gave", "a repeat is told as one")
	assert_eq(_held("ann"), {"walker": 4})
	# Spending them opens the request no further: the room asked for has been given.
	bases["ann"]["reinforcements"] = {}
	assert_eq(_give("dan", "ann", {"melee": 1}), "request_full")


func test_the_room_there_is_now_counts_too() -> void:
	_ask("ann")
	bases["ann"]["reinforcements"] = {"melee": 18}
	assert_eq(_give("bob", "ann", {"melee": 3}), "gift_too_large")
	bases["ann"]["buildings"] = (bases["ann"]["buildings"] as Array).filter(func(entry: Dictionary) -> bool: return entry["type"] != "hangar")
	assert_eq(_give("bob", "ann", {"melee": 1}), "request_full", "another base, with no Beacon, took the place of the one that asked")


func test_a_request_ends_with_its_time_and_with_the_membership() -> void:
	_ask("ann")
	var request: Dictionary = requests["ann"]
	assert_true(DonationRules.is_open(catalog, request, alliance, NOW + 499))
	assert_false(DonationRules.is_open(catalog, request, alliance, NOW + 500))
	assert_eq(_give("bob", "ann", {"melee": 1}, NOW + 500), "no_such_request")
	assert_eq(_give("bob", "ann", {"melee": 1}, NOW + 499), "")
	var members: Array = alliance["members"]
	alliance["members"] = members.slice(1)
	assert_eq(_give("cid", "ann", {"melee": 1}), "no_such_request", "left, or put out")
	alliance["members"].append({"user_id": "ann", "role": 2, "joined_at": NOW + 1})
	assert_eq(_give("cid", "ann", {"melee": 1}), "no_such_request", "and come back")
	alliance["members"] = members
	alliance["alliance_id"] = "a2"
	assert_eq(_give("cid", "ann", {"melee": 1}), "no_such_request", "in another alliance")
	assert_eq(_held("ann"), {"melee": 1}, "what was given stays")


func test_a_request_that_is_none_is_none() -> void:
	_ask("ann")
	var good: Dictionary = requests["ann"].duplicate(true)
	good["gifts"] = [{"user_id": "cid", "at": NOW, "units": {"melee": 1}}]
	for part: String in good:
		for junk: Variant in [null, true, "x", -1, 1.5, [], [3], [{}], [{"user_id": 3, "units": {}}], [{"user_id": "x", "units": {"melee": "y"}}],
				[{"user_id": "x", "units": 3}], {}, {"a": 1}]:
			if part == "gifts" and typeof(junk) == TYPE_ARRAY and junk.is_empty():
				continue
			requests["ann"] = good.duplicate(true)
			requests["ann"][part] = junk
			var error := _give("bob", "ann", {"melee": 1})
			assert_true(error == "no_such_request", "%s as %s: '%s'" % [part, junk, error])
	requests["ann"] = {"asked_at": "x"}
	assert_eq(_ask("ann"), "", "and holds nobody up")


# --- The two bases ----------------------------------------------------------------------

## The receiver's base is not moved on, so a raid of the time away falls when it would have; the giver's is.
func test_the_receivers_base_stays_at_its_time() -> void:
	_ask("ann")
	assert_eq(_give("bob", "ann", {"melee": 1}), "")
	assert_eq([int(bases["ann"]["now"]), int(bases["bob"]["now"])], [30, NOW])


## Whichever of a gift and a raid's loss the server has first, the base is the same.
func test_a_gift_and_a_loss_commute() -> void:
	var gift := {"op": "reinforced", "from": "bob", "units": {"walker": 1}}
	var loss := {"op": "defence_loss", "attack_id": "x", "loot": {"metal": 70, "crystal": 90}}
	for loss_at: int in [30, 400, 90000]:
		var ends := []
		for order: Array in [[gift, loss], [loss, gift]]:
			var state := BaseState.from_dict(catalog, bases["ann"])
			for i: int in 2:
				var event: Dictionary = order[i].merged({"seq": 4 + i})
				assert_eq(state.apply(event, state.now if event["op"] == "reinforced" else loss_at), "")
			ends.append(JSON.stringify(state.to_dict()))
		assert_eq(ends[0], ends[1], "a loss at %d" % loss_at)


## A device that applies the same events, whenever it does, has what the server has.
func test_both_devices_end_with_the_servers_bases() -> void:
	_ask("ann")
	var devices := {"ann": BaseState.from_dict(catalog, bases["ann"]), "bob": BaseState.from_dict(catalog, bases["bob"])}
	var answer := _gift("bob", "ann", {"melee": 4})
	_keep(answer)
	for entry: Dictionary in answer["events"]:
		var device: BaseState = devices[entry["user_id"]]
		assert_eq(device.apply(entry["event"], NOW + 77), "")
		var stored := BaseState.from_dict(catalog, bases[entry["user_id"]])
		stored.advance_to(NOW + 77)
		assert_eq(JSON.stringify(device.to_dict()), JSON.stringify(stored.to_dict()), entry["user_id"])


## A simulated player has no base to give from or to hold in.
func test_simulated_players_give_and_take_from_nowhere() -> void:
	bases.erase("bob")
	guards.erase("bob")
	_ask("ann")
	assert_eq(_give("bob", "ann", {"flyer": 3}), "")
	assert_eq(_held("ann"), {"flyer": 3})
	var asked := DonationRules.asked("bob", ID, 7, NOW)
	assert_eq(_keep(asked), "")
	assert_eq(_give("cid", "bob", {"melee": 6}), "")
	assert_eq([_army("cid"), DonationRules.room_left(catalog, requests["bob"])], [{"melee": 2, "walker": 2}, 1])


## Units are neither made nor lost: over random asking, giving and spending, what the givers are short of is what
## the receivers have and have spent.
func test_nothing_is_made_or_lost() -> void:
	var rng := SeededRng.new(77)
	var users: Array = bases.keys()
	var total := func() -> int:
		var sum := 0
		for user: String in users:
			for part: Dictionary in [_army(user), _held(user)]:
				sum += int(part.get("melee", 0)) + 100 * int(part.get("walker", 0))
		return sum
	var start: int = total.call()
	var spent := 0
	var gifts := 0
	var now := NOW
	for step: int in 600:
		now += rng.range_int(0, 40)
		var who: String = users[rng.range_int(0, 4)]
		var other: String = users[rng.range_int(0, 4)]
		match rng.range_int(0, 5):
			0:
				_ask(who, now)
			1:
				var held := _held(who)
				if not held.is_empty():
					var state := BaseState.from_dict(catalog, bases[who])
					assert_eq(state.apply({"op": "attack_settled", "seq": state.online_seq + 1, "attack_id": "x", "deployed": held,
						"abilities_used": {}, "loot": {}, "reinforcements": held}, now), "")
					bases[who] = BaseSnapshot.stored_state(state, int(bases[who]["rev"]) + 1, "device")
					spent += int(held.get("melee", 0)) + 100 * int(held.get("walker", 0))
			_:
				var units := {"melee": rng.range_int(1, 4)} if rng.chance(2, 3) else {"walker": 1}
				if _give(who, other, units, now, int((requests.get(other, {}) as Dictionary).get("asked_at", 0))) == "":
					gifts += 1
		assert_eq(total.call() + spent, start, "step %d" % step)
	assert_true(gifts > 8, "%d gifts" % gifts)
