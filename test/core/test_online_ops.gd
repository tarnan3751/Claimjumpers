extends TestCase
## The ops of the online game (docs/reference/core-economy.md, **Events from a server**): tying a
## base to an account, setting its clock back, and the events of an attack.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_link_ties_the_base_to_an_account() -> void:
	var state := Fixtures.new_base()
	for bad: Dictionary in [{"op": "link", "seq": 0}, {"op": "link", "account": "", "seq": 0},
			{"op": "link", "account": 7, "seq": 0}]:
		_refused(state, bad, state.check_link(bad), BaseState.ERR_BAD_ACCOUNT)
	for seq: Variant in [-1, 1.5, "1", null, [], {}, 9007199254740992, 1e300, INF, NAN]:
		var bad := {"op": "link", "account": "a", "seq": seq}
		_refused(state, bad, state.check_link(bad), BaseState.ERR_BAD_SEQ)
	var good := {"op": "link", "account": "a", "seq": 4.0}
	assert_eq(state.check_link(good), "")
	assert_eq(state.apply(good, 0), "")
	assert_eq(state.online_account, "a")
	assert_eq(state.online_seq, 4)


func test_rebase_clock_refuses_a_time_that_is_not_earlier() -> void:
	var state := Fixtures.new_base(100)
	for to: Variant in [0, -5, 100, 101, null, "50", 1e300, INF, NAN]:
		_refused(state, {"op": "rebase_clock", "to": to}, state.check_rebase_clock(BaseState.bounded_whole(to)),
			BaseState.ERR_BAD_CLOCK)


func test_rebase_clock_leaves_every_timer_as_much_time() -> void:
	# A Command Center under upgrade, a head training, one stopped by its producer's upgrade, an
	# ability being made, a research, a scan and a raid.
	for to: int in [1, 40, 900]:
		var original := _busy_base()
		var rebased := BaseState.from_dict(original.catalog, original.to_dict())
		var back := original.now - to
		assert_eq(rebased.apply({"op": "rebase_clock", "to": to}, original.now), "")
		assert_eq(rebased.now, to)
		for id: int in original.buildings:
			assert_eq(rebased.seconds_left(id), original.seconds_left(id), "building %d" % id)
			assert_eq(rebased.training_seconds_left(id), original.training_seconds_left(id), "training at %d" % id)
			assert_eq(rebased.training_status(id), original.training_status(id), "status at %d" % id)
			assert_eq(rebased.making_seconds_left(id), original.making_seconds_left(id), "making at %d" % id)
		assert_eq(rebased.research_seconds_left(), original.research_seconds_left())
		assert_eq(rebased.scan_seconds_left(), original.scan_seconds_left())
		assert_eq(rebased.now - int(rebased.raids[0]["at"]), original.now - int(original.raids[0]["at"]))
		# The same future, step by step, the clock apart: every time in the save is `back` earlier.
		for step: int in [1, 4, 5, 10, 30, 50, 200, 5000]:
			original.advance_to(original.now + step)
			rebased.advance_to(rebased.now + step)
			assert_eq(_shifted(rebased.to_dict(), back), JSON.stringify(original.to_dict()), "to %d, %d s on" % [to, step])
		var json := JSON.stringify(rebased.to_dict())
		assert_eq(JSON.stringify(BaseState.from_dict(rebased.catalog, JSON.parse_string(json)).to_dict()), json)


func test_rebase_clock_leaves_what_is_not_set() -> void:
	var state := Fixtures.army_base()
	assert_eq(state.apply({"op": "rebase_clock", "to": 10}, 30), "")
	assert_eq(state.sector.last_scan, 0, "no scan yet")
	assert_eq(state.research_done_at, 0)
	assert_eq(state.buildings[1].finish_at, 0)


func test_rebase_clock_moves_everything_whatever_a_raid_holds() -> void:
	# A raid loads as it was saved, unchecked: one whose time cannot be read keeps it, and the clock,
	# the timers and the other raids still move together.
	for at: Variant in [null, "x", [], {}, true, INF, NAN, 1e300]:
		var state := _busy_base()
		var good: Dictionary = state.raids[0].duplicate(true)
		state.raids.insert(0, {"at": at, "battle": {}, "result": {}})
		state.raids.insert(1, {})
		var left := state.seconds_left(1)
		assert_eq(state.apply({"op": "rebase_clock", "to": 400}, 1000), "")
		assert_eq(state.now, 400)
		assert_eq(state.seconds_left(1), left)
		assert_eq(str(state.raids[0]["at"]), str(at), "left as it is")
		assert_eq(state.raids[1], {})
		assert_eq(state.raids[2]["at"], int(good["at"]) - 600)


func test_an_attack_settled_spends_and_banks() -> void:
	var state := _army()
	var event := _settled(1, {"melee": 2}, {"swarm": 1}, {"metal": 100, "crystal": 50})
	assert_eq(state.check_attack_settled(event), "")
	var metal: int = state.resources["metal"]
	var crystal: int = state.resources["crystal"]
	assert_eq(state.apply(event, 30), "")
	assert_eq(state.army_count("melee"), 4)
	assert_eq(state.stock("swarm"), 1)
	assert_eq(state.resources["metal"], metal + 100)
	assert_eq(state.resources["crystal"], crystal + 50)
	assert_eq(state.online_seq, 1)
	assert_eq(state.raids.size(), 0, "a server's attack is not a raid of the save's")


func test_an_attack_settled_clamps() -> void:
	var state := _army()
	state.resources["metal"] = 950
	state.resources["crystal"] = 1500
	var event := _settled(1, {"melee": 50, "ghost": 3}, {"swarm": 9, "ghost": 1},
		{"metal": 100, "crystal": 5, "gold": 5})
	assert_eq(state.apply(event, 30), "")
	assert_eq(state.army_count("melee"), 0)
	assert_eq(state.stock("swarm"), 0)
	assert_eq(state.resources["metal"], 1000, "up to storage")
	assert_eq(state.resources["crystal"], 1500, "never removing what is there")
	assert_false(state.resources.has("gold"))
	assert_false(state.army.has("ghost"))
	assert_false(state.ability_stock.has("ghost"))


func test_the_largest_amounts_bank_to_the_brim() -> void:
	var most := 9007199254740991
	var state := _army()
	assert_eq(state.apply(_settled(1, {"melee": most}, {"swarm": most}, {"metal": most}), 30), "")
	assert_eq(state.resources["metal"], 1000)
	assert_eq(state.army_count("melee"), 0)
	assert_eq(state.stock("swarm"), 0)
	assert_eq(state.apply({"op": "defense_loss", "seq": 2, "attack_id": "x", "loot": {"metal": most}}, 30), "")
	assert_eq(state.resources["metal"], 0)


func test_a_waiting_unit_is_housed_in_the_room_an_attack_frees() -> void:
	var state := _army()
	state.army["melee"] = 19
	assert_eq(state.apply({"op": "train", "id": 4, "unit": "grunt"}, 30), "")
	state.army["melee"] = 20
	state.advance_to(50)
	assert_eq(state.training_status(4), BaseState.TRAINING_WAITING)
	assert_eq(state.apply(_settled(1, {"melee": 1}, {}, {}), 50), "")
	assert_eq(state.army_count("grunt"), 1)


func test_a_defense_loss_takes_no_more_than_is_stored() -> void:
	var state := _army()
	state.resources["metal"] = 300
	state.resources["crystal"] = 40
	var event := {"op": "defense_loss", "seq": 1, "attack_id": "x", "loot": {"metal": 100, "crystal": 90, "gold": 1}}
	assert_eq(state.check_defense_loss(event), "")
	assert_eq(state.apply(event, 30), "")
	assert_eq(state.resources["metal"], 200)
	assert_eq(state.resources["crystal"], 0)
	assert_eq(state.army_count("melee"), 6, "the army is not touched")
	assert_eq(state.online_seq, 1)


func test_a_defense_loss_takes_the_reinforcements_that_fell() -> void:
	var state := _army()
	assert_eq(state.apply(_gift("reinforced", 1, {"melee": 4, "gunner": 2}), 30), "")
	var event := {"op": "defense_loss", "seq": 2, "attack_id": "x", "loot": {}, "reinforcements": {"melee": 3, "gunner": 9, "ghost": 1}}
	assert_eq(state.check_defense_loss(event), "")
	assert_eq(state.apply(event, 30), "")
	assert_eq(state.to_dict()["reinforcements"], {"melee": 1}, "no more than are held")
	assert_eq(state.army_count("melee"), 6, "the army is not touched")
	_refused(state, event, _check(state, event), BaseState.ERR_BAD_SEQ)
	for junk: Variant in [null, 3, "x", [], {"melee": -1}, {"melee": 1.5}, {"melee": "1"}, {"melee": 1e300}]:
		var bent := event.merged({"seq": 3, "reinforcements": junk}, true)
		_refused(state, bent, _check(state, bent), BaseState.ERR_BAD_EVENT)
	assert_eq(state.apply({"op": "defense_loss", "seq": 3, "attack_id": "y", "loot": {}}, 30), "")
	assert_eq(state.to_dict()["reinforcements"], {"melee": 1}, "none named, none lost")


func test_an_event_applies_once_and_in_order() -> void:
	var state := _army()
	state.apply({"op": "link", "account": "a", "seq": 6}, 30)
	for op: String in ["attack_settled", "defense_loss"]:
		for seq: Variant in [0, 6, 8, -1, 7.5, "7", null, 1e300, INF]:
			var event := _settled(0, {}, {}, {"metal": 10})
			event["op"] = op
			event["seq"] = seq
			_refused(state, event, _check(state, event), BaseState.ERR_BAD_SEQ)
	var loss := {"op": "defense_loss", "seq": 7, "attack_id": "x", "loot": {"metal": 10}}
	assert_eq(state.apply(loss, 30), "")
	_refused(state, loss, _check(state, loss), BaseState.ERR_BAD_SEQ)
	assert_eq(state.apply(_settled(8, {}, {}, {"metal": 10}), 30), "")
	assert_eq(state.online_seq, 8)


func test_a_malformed_event_is_refused() -> void:
	var state := _army()
	var cases: Array[Dictionary] = []
	for op: String in ["attack_settled", "defense_loss"]:
		for change: Dictionary in [{"attack_id": ""}, {"attack_id": 4}, {"loot": 3}, {"loot": {"metal": -1}},
				{"loot": {"metal": 1.5}}, {"loot": {"metal": "1"}}, {"loot": {"metal": 9223372036854775807}},
				{"loot": {"metal": 9007199254740992}}, {"loot": {"metal": 1e300}}, {"loot": {"metal": INF}}]:
			var event := _settled(1, {}, {}, {})
			event["op"] = op
			event.merge(change, true)
			cases.append(event)
	for change: Dictionary in [{"deployed": {"melee": -1}}, {"deployed": null}, {"abilities_used": {"swarm": 0.5}},
			{"deployed": {"melee": 1e300}}, {"abilities_used": {"swarm": 9223372036854775807}},
			{"abilities_used": []}]:
		var event := _settled(1, {}, {}, {})
		event.merge(change, true)
		cases.append(event)
	for event: Dictionary in cases:
		_refused(state, event, _check(state, event), BaseState.ERR_BAD_EVENT)


# --- Helpers -------------------------------------------------------------------

func _refused(state: BaseState, command: Dictionary, checked: String, expected: String) -> void:
	assert_eq(checked, expected, "check: %s" % command)
	var before := JSON.stringify(state.to_dict())
	assert_eq(state.apply(command, state.now), expected, "apply: %s" % command)
	assert_eq(JSON.stringify(state.to_dict()), before, "changes nothing: %s" % command)


func _check(state: BaseState, event: Dictionary) -> String:
	return state.check_attack_settled(event) if event["op"] == "attack_settled" else state.check_defense_loss(event)


func _settled(seq: int, deployed: Dictionary, used: Dictionary, loot: Dictionary) -> Dictionary:
	return {"op": "attack_settled", "seq": seq, "attack_id": "x", "deployed": deployed, "abilities_used": used,
		"loot": loot}


## The army base on the battle catalog (a hangar for 20, an academy, id 4) with six melee housed and
## two swarms in stock, at time 30.
func _army() -> BaseState:
	var state := BaseState.create_new(Fixtures.battle_catalog(), 0)
	state.apply({"op": "place", "type": "hangar", "cell": [0, 3]}, 0)
	state.advance_to(30)
	state.apply({"op": "place", "type": "academy", "cell": [9, 9]}, 30)
	state.army["melee"] = 6
	state.ability_stock["swarm"] = 2
	return state


## A base at time 1000 on the expedition catalog's cooldown rules, with one of every timer running.
func _busy_base() -> BaseState:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.RULES))
	rules["grid"] = {"width": 40, "height": 40}
	var expedition: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.EXPEDITION_RULES))
	rules["expedition"] = expedition["expedition"]
	var catalog := Catalog.from_json(JSON.stringify(rules), FileAccess.get_file_as_string(Fixtures.BUILDINGS),
		FileAccess.get_file_as_string(Fixtures.UNITS), FileAccess.get_file_as_string(Fixtures.ABILITIES))
	assert_eq(catalog.load_error, "")
	var state := BaseState.create_new(catalog, 900)
	for entry: Array in [["hangar", 0, 3], ["silo", 5, 5], ["drone_bay", 12, 0], ["academy", 10, 10],
			["academy", 12, 10], ["foundry", 14, 10], ["lab", 16, 10]]:
		state._add_building(entry[0], Vector2i(entry[1], entry[2]))
		var added: BuildingState = state.buildings[state.last_added_id]
		added.level = 1
		added.target_level = 1
	state.now = 980
	state.resources = {"metal": 2000, "crystal": 1000, "antimatter": 0}
	var commands: Array[Dictionary] = [
		{"op": "train", "id": 6, "unit": "grunt", "count": 3},
		{"op": "train", "id": 7, "unit": "flyer", "count": 2},
		{"op": "make", "id": 8, "ability": "burst", "count": 2},
		{"op": "scan"},
		{"op": "raid_result", "battle": {"commands": []}, "result": {"deployed": {}, "loot": {}, "ticks": 1,
			"hash": 1, "destruction": 0, "stars": 0}},
	]
	for command: Dictionary in commands:
		assert_eq(state.apply(command, 980), "", str(command["op"]))
	state.research_unit = "grunt"
	state.research_done_at = 1040
	assert_eq(state.apply({"op": "upgrade", "id": 1}, 995), "")
	assert_eq(state.apply({"op": "upgrade", "id": 7}, 996), "", "stops the flyers with time left")
	state.advance_to(1000)
	assert_true(state.scan_seconds_left() > 0)
	assert_eq(state.training_status(6), BaseState.TRAINING_RUNNING)
	assert_eq(state.training_status(7), BaseState.TRAINING_PAUSED)
	assert_eq(state.making_status(8), BaseState.TRAINING_RUNNING)
	return state


## A save as text with every set time `by` later.
func _shifted(saved: Dictionary, by: int) -> String:
	saved["now"] += by
	for building: Dictionary in saved["buildings"]:
		if int(building["finish_at"]) > 0:
			building["finish_at"] += by
	for queue: Dictionary in (saved["training"] as Array) + (saved["abilities"]["making"] as Array):
		if int(queue["done_at"]) > 0:
			queue["done_at"] += by
	if not (saved["research"] as Dictionary).is_empty():
		saved["research"]["done_at"] += by
	saved["sector"]["last_scan"] += by
	for raid: Dictionary in saved["raids"]:
		raid["at"] += by
	return JSON.stringify(saved)


func test_founding_an_alliance_takes_its_cost() -> void:
	var state := Fixtures.new_base()
	state.apply({"op": "link", "account": "a", "seq": 4}, 0)
	var metal := state.resources["metal"]
	for bad: Dictionary in [{"alliance_id": ""}, {"alliance_id": 7}, {"cost": []}, {"cost": {"metal": -1}}, {"cost": {"metal": 0.5}},
			{"cost": {"metal": "9"}}]:
		var command := {"op": "alliance_founded", "seq": 5, "alliance_id": "x", "cost": {"metal": 10}}.merged(bad, true)
		_refused(state, command, state.check_alliance_founded(command), BaseState.ERR_BAD_EVENT)
	for seq: Variant in [4, 6, null]:
		var command := {"op": "alliance_founded", "seq": seq, "alliance_id": "x", "cost": {"metal": 10}}
		_refused(state, command, state.check_alliance_founded(command), BaseState.ERR_BAD_SEQ)
	assert_eq(state.apply({"op": "alliance_founded", "seq": 5, "alliance_id": "x", "cost": {"metal": 10.0, "unobtainium": 3}}, 0), "")
	assert_eq([state.resources["metal"], state.online_seq], [metal - 10, 5])
	assert_eq(state.apply({"op": "alliance_founded", "seq": 6, "alliance_id": "x", "cost": {"metal": 1 << 40}}, 0), "")
	assert_eq([state.resources["metal"], state.online_seq], [0, 6], "never refused for a shortage")


func test_units_given_leave_the_army() -> void:
	var state := _army()
	var event := _gift("units_given", 1, {"melee": 4})
	assert_eq(state.check_units_given(event), "")
	assert_eq(state.apply(event, 30), "")
	assert_eq([state.army_count("melee"), state.online_seq], [2, 1])
	assert_eq(state.apply(_gift("units_given", 2, {"melee": 50, "ghost": 3, "grunt": 1}), 30), "")
	assert_eq([state.army_count("melee"), state.army_count("grunt"), state.army.has("ghost")], [0, 0, false], "no more than there are")
	assert_eq(state.reinforcements_used(), 0)


func test_a_waiting_unit_is_housed_in_the_room_a_gift_frees() -> void:
	var state := _army()
	state.army["melee"] = 19
	assert_eq(state.apply({"op": "train", "id": 4, "unit": "grunt"}, 30), "")
	state.army["melee"] = 20
	state.advance_to(50)
	assert_eq(state.apply(_gift("units_given", 1, {"melee": 1}), 50), "")
	assert_eq(state.army_count("grunt"), 1)


func test_reinforcements_are_held_apart() -> void:
	var state := _army()
	state.army["melee"] = 20
	var event := _gift("reinforced", 1, {"melee": 4.0, "walker": 1, "ghost": 2})
	assert_eq(state.check_reinforced(event), "")
	assert_eq(state.apply(event, 30), "")
	assert_eq([state.reinforcements["melee"], state.reinforcements["walker"], state.reinforcements.has("ghost")], [4, 1, false])
	assert_eq([state.army_count("melee"), state.housing_used(), state.online_seq], [20, 20, 1], "a full Hangar holds nobody up")
	assert_eq(state.apply(_gift("reinforced", 2, {"melee": 9007199254740991}), 30), "")
	assert_eq(state.apply(_gift("reinforced", 3, {"melee": 9007199254740991}), 30), "")
	assert_eq(state.reinforcements["melee"], BaseState.MAX_WHOLE, "nothing overflows")


func test_an_attack_settled_spends_the_reinforcements_it_names() -> void:
	var state := _army()
	state.reinforcements["melee"] = 5
	state.reinforcements["gunner"] = 2
	var event := _settled(1, {"melee": 7, "gunner": 1}, {}, {}).merged({"reinforcements": {"melee": 5, "gunner": 1}})
	assert_eq(state.apply(event, 30), "")
	assert_eq([state.army_count("melee"), state.reinforcements["melee"], state.reinforcements["gunner"]], [4, 0, 1])
	assert_eq(state.apply(_settled(2, {"melee": 1}, {}, {}), 30), "", "an event with none named")
	assert_eq([state.army_count("melee"), state.reinforcements["gunner"]], [3, 1])
	# More named than were deployed, or than are held, takes no more than either.
	assert_eq(state.apply(_settled(3, {"gunner": 3}, {}, {}).merged({"reinforcements": {"gunner": 90, "ghost": 4, "melee": 2}}), 30), "")
	assert_eq([state.army_count("gunner"), state.reinforcements["gunner"], state.army_count("melee")], [0, 0, 3])


func test_a_tie_leaves_no_reinforcements() -> void:
	var state := _army()
	state.apply(_gift("reinforced", 1, {"melee": 4}), 30)
	assert_eq(state.apply({"op": "link", "account": "a", "seq": 8}, 30), "")
	assert_eq(state.reinforcements_used(), 0)
	assert_eq(state.army_count("melee"), 6)


func test_a_malformed_gift_is_refused() -> void:
	var state := _army()
	for op: String in ["units_given", "reinforced"]:
		var check := func(event: Dictionary) -> String:
			return state.check_units_given(event) if op == "units_given" else state.check_reinforced(event)
		for change: Dictionary in [{"to": "", "from": ""}, {"to": 3, "from": 3}, {"units": null}, {"units": []}, {"units": {"melee": -1}},
				{"units": {"melee": 0.5}}, {"units": {"melee": "1"}}, {"units": {"melee": 1e300}}, {"units": {"melee": 9007199254740992}}]:
			var event := _gift(op, 1, {"melee": 1}).merged(change, true)
			_refused(state, event, check.call(event), BaseState.ERR_BAD_EVENT)
		for seq: Variant in [0, 2, null, "1"]:
			var event := _gift(op, 1, {"melee": 1}).merged({"seq": seq}, true)
			_refused(state, event, check.call(event), BaseState.ERR_BAD_SEQ)
	for junk: Variant in [null, [], 3, {"melee": -1}, {"melee": 0.5}]:
		var event := _settled(1, {}, {}, {}).merged({"reinforcements": junk})
		_refused(state, event, state.check_attack_settled(event), BaseState.ERR_BAD_EVENT)


func _gift(op: String, seq: int, units: Dictionary) -> Dictionary:
	return {"op": op, "seq": seq, "to" if op == "units_given" else "from": "bob", "units": units}


func _reward(seq: int, amounts: Dictionary) -> Dictionary:
	return {"op": "war_reward", "seq": seq, "war_id": "a war", "reward": amounts}


func test_a_war_reward_is_banked_up_to_storage() -> void:
	var state := _army()
	state.resources["metal"] = 0
	var room := state.capacity("crystal")
	state.resources["crystal"] = room - 3
	var seq := state.online_seq
	var before := state.to_dict()
	assert_eq(state.apply(_reward(seq + 1, {"metal": 40.0, "crystal": 10, "gold": 5}), state.now), "")
	assert_eq([state.resources["metal"], state.resources["crystal"]], [mini(40, state.capacity("metal")), room])
	assert_eq(state.online_seq, seq + 1)
	assert_eq(before.keys(), state.to_dict().keys(), "the save has nothing about wars")


func test_a_war_reward_is_applied_once() -> void:
	var state := _army()
	var reward := _reward(state.online_seq + 1, {"metal": 1})
	assert_eq(state.apply(reward, state.now), "")
	_refused(state, reward, state.check_war_reward(reward), BaseState.ERR_BAD_SEQ)


func test_a_malformed_war_reward_is_refused() -> void:
	var state := _army()
	for bad: Dictionary in [{"war_id": ""}, {"war_id": 7}, {"war_id": null}, {"reward": []}, {"reward": null}, {"reward": {"metal": -1}},
			{"reward": {"metal": 0.5}}, {"reward": {"metal": 1e300}}]:
		var command := _reward(state.online_seq + 1, {"metal": 10}).merged(bad, true)
		_refused(state, command, state.check_war_reward(command), BaseState.ERR_BAD_EVENT)
