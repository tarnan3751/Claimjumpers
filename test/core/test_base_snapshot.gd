extends TestCase
## What the online rules take from a base (docs/reference/online-rules.md): the sim's defender, the
## scouted one, the card, the stored form and the bounds of an uploaded save.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_a_snapshot_runs_as_the_sims_defender() -> void:
	var state := _base()
	var defender := BaseSnapshot.defender_of(state)
	assert_eq(defender["buildings"][0], {"id": 1, "type": "command_center", "level": 1, "cell": [0, 0]})
	assert_eq(defender["resources"], {"metal": 350, "crystal": 390, "antimatter": 0})
	var setup := {"seed": 1, "attacker": {"army": {"melee": 20}}, "defender": defender, "commands": []}
	for i: int in 20:
		setup["commands"].append(Fixtures.deploy(0, "melee", 19, 19))
	var sim := BattleSim.create(state.catalog, setup)
	assert_eq(sim.setup_error, "")
	sim.run_to_end()
	var result := sim.result()
	assert_true(int(result["stars"]) > 0, "the army takes something: %s" % result)
	assert_true(int(result["loot"]["metal"]) > 0)
	# The save's own buildings and resources give the same battle: the extra keys are ignored.
	var save := state.to_dict()
	setup["defender"] = {"buildings": save["buildings"], "resources": save["resources"]}
	assert_eq(BattleSim.run(state.catalog, setup), result)


func test_a_building_under_first_construction_is_not_in_the_battle() -> void:
	var state := _base()
	var id := state.last_added_id
	assert_eq(state.buildings[id].type, "extractor")
	assert_eq(state.buildings[id].level, 0)
	var defender := BaseSnapshot.defender_of(state)
	assert_eq((defender["buildings"] as Array).size(), state.buildings.size(), "listed at level 0")
	var sim := BattleSim.create(state.catalog, {"attacker": {"army": {"melee": 1}}, "defender": defender})
	assert_eq(sim.setup_error, "")
	assert_false(sim.building_ids().has(id))
	assert_eq(sim.building_ids().size(), state.buildings.size() - 1)


func test_a_scout_sees_nothing_hidden() -> void:
	var state := _base()
	var defender := BaseSnapshot.defender_of(state)
	var before := JSON.stringify(defender)
	var shown := BaseSnapshot.scouted(state.catalog, defender)
	var types := PackedStringArray()
	for entry: Dictionary in shown["buildings"]:
		types.append(str(entry["type"]))
	assert_eq(types, PackedStringArray(["command_center", "drone_bay", "hangar", "academy", "foundry", "extractor"]),
		"neither the mine nor the sentry")
	assert_eq(shown["resources"], defender["resources"])
	shown["buildings"][0]["level"] = 9
	assert_eq(JSON.stringify(defender), before, "a copy")


func test_a_card() -> void:
	assert_eq(BaseSnapshot.card_of(_base(), "u1", "Ada", 650),
		{"user_id": "u1", "name": "Ada", "cc": 1, "points": 650, "tier": 2})


func test_the_stored_base_leaves_the_raids_out_and_loads() -> void:
	var state := _base()
	state.online_account = "u1"
	state.online_seq = 7
	state.raids.append({"at": 1, "battle": {}, "result": {}})
	var save := state.to_dict()
	var base := BaseSnapshot.stored_state(state, 3, "phone")
	assert_false(base.has("raids"))
	assert_eq([base["rev"], base["seq"], base["device"]], [3, 7, "phone"])
	var upload: Dictionary = JSON.parse_string(JSON.stringify(save))
	upload["extra"] = {"anything": [1, 2]}
	assert_eq(BaseSnapshot.check_save(state.catalog, upload), "")
	assert_eq(JSON.stringify(BaseSnapshot.stored(state.catalog, upload, 3, "phone")), JSON.stringify(base),
		"an upload is stored as the game would write it, and nothing else in it is")
	assert_true(upload.has("raids"), "the upload is not changed")
	var loaded := BaseState.from_dict(state.catalog, base).to_dict()
	save["raids"] = []
	assert_eq(JSON.stringify(loaded), JSON.stringify(save))


func test_check_save_passes_what_play_leads_to() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(BaseSnapshot.check_save(catalog, BaseState.create_new(catalog, 100).to_dict()), "")
	var state := _base()
	assert_eq(BaseSnapshot.check_save(catalog, state.to_dict()), "")
	assert_eq(BaseSnapshot.check_save(catalog, JSON.parse_string(JSON.stringify(state.to_dict()))), "", "from JSON")
	assert_eq(BaseSnapshot.check_save(catalog, BaseSnapshot.stored_state(state, 1, "")), "", "without raids")
	state.apply({"op": "scan"}, 100)
	state.apply({"op": "rebase_clock", "to": 5}, 200)
	state.apply({"op": "scan"}, 5)
	state.sector.last_scan = -80
	assert_eq(BaseSnapshot.check_save(catalog, state.to_dict()), "", "a scan from before a clock set back")
	state.resources = {"metal": 1000, "crystal": 1000, "antimatter": 0}
	assert_eq(state.apply({"op": "upgrade", "id": 1}, 100), "")
	assert_eq(BaseSnapshot.check_save(catalog, state.to_dict()), "", "the Command Center under upgrade")


func test_check_save_passes_every_step_of_random_play() -> void:
	var catalog := Fixtures.online_catalog()
	var types := catalog.types()
	var rng := SeededRng.new(11)
	var done: Dictionary[String, int] = {}
	for game: int in 8:
		var state := BaseState.create_new(catalog, 1000)
		for step: int in 150:
			for res: String in ["metal", "crystal"]:
				state.resources[res] = state.capacity(res)
			var id := rng.range_int(1, maxi(1, state.buildings.size()))
			var op := rng.range_int(0, 9)
			var command: Dictionary = [
				{"op": "place", "type": types[rng.range_int(0, types.size() - 1)],
					"cell": [rng.range_int(0, 19), rng.range_int(0, 19)]},
				{"op": "upgrade", "id": id},
				{"op": "train", "id": id, "unit": "grunt", "count": rng.range_int(1, 3)},
				{"op": "train", "id": id, "unit": "flyer"},
				{"op": "make", "id": id, "ability": "burst"},
				{"op": "research", "unit": "grunt"},
				{"op": "cancel_training", "id": id, "unit": "grunt"},
				{"op": "scan"},
				{"op": "rebase_clock", "to": maxi(1, state.now - 7)},
				{"op": "attack_settled", "seq": state.online_seq + 1, "attack_id": "x", "deployed": {"grunt": 1},
					"abilities_used": {}, "loot": {"metal": 5}},
			][op]
			if rng.chance(1, 2):
				command = {"op": "place", "type": types[rng.range_int(0, types.size() - 1)],
					"cell": [rng.range_int(0, 19), rng.range_int(0, 19)]}
			if state.apply(command, state.now + rng.range_int(0, 25)) == "":
				done[command["op"]] = done.get(command["op"], 0) + 1
			var said := BaseSnapshot.check_save(catalog, JSON.parse_string(JSON.stringify(state.to_dict())))
			if said != "":
				assert_eq(said, "", "game %d, step %d, after %s" % [game, step, command])
				return
	assert_true(done.size() >= 8, "%s" % done)


func test_check_save_refuses_impossible_bases() -> void:
	var catalog := Fixtures.online_catalog()
	var cases := {
		"more metal than": func(save: Dictionary) -> void: save["resources"]["metal"] = 1001,
		"a larger army": func(save: Dictionary) -> void: save["army"]["melee"] = 20,
		"more abilities": func(save: Dictionary) -> void: save["abilities"]["stock"]["burst"] = 2,
		"no Command Center": func(save: Dictionary) -> void: (save["buildings"] as Array).remove_at(0),
		"2 hangar at Command Center 1": func(save: Dictionary) -> void: _add(save, "hangar", 15, 15, 1),
		"1 lab at Command Center 1": func(save: Dictionary) -> void: _add(save, "lab", 15, 15, 1),
		"hangar level 2 at Command Center 1": func(save: Dictionary) -> void:
			save["buildings"][2]["level"] = 2
			save["buildings"][2]["target_level"] = 2,
		"building 1 has no such level": func(save: Dictionary) -> void: save["buildings"][0]["level"] = 3,
		"building 50 has an unknown type": func(save: Dictionary) -> void: _add(save, "castle", 15, 15, 1),
		"off the field or over another": func(save: Dictionary) -> void: save["buildings"][1]["cell"] = [1, 1],
		"id must be its own": func(save: Dictionary) -> void: save["buildings"][1]["id"] = 1,
		"is not being built": func(save: Dictionary) -> void: save["buildings"][2]["target_level"] = 0,
	}
	for problem: String in cases:
		var save := _base().to_dict()
		(cases[problem] as Callable).call(save)
		var said := BaseSnapshot.check_save(catalog, save)
		assert_true(said.contains(problem), "'%s' in '%s'" % [problem, said])


func test_check_save_refuses_junk_in_every_field() -> void:
	# Each value the save holds, at every depth, in turn replaced by junk of every shape, and missing.
	# run_tests.sh fails on any script error, so none of it reaches code that cannot take it.
	var catalog := Fixtures.online_catalog()
	var state := _base()
	state.apply({"op": "make", "id": 5, "ability": "swarm"}, 40)
	state.research_unit = "grunt"
	state.research_done_at = 99
	state.apply({"op": "scan"}, 40)
	var whole: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	assert_eq(BaseSnapshot.check_save(catalog, whole), "")
	assert_true(BaseSnapshot.check_save(catalog, {}) != "")
	var paths: Array[Array] = []
	_paths(whole, [], paths)
	assert_true(paths.size() > 80, "%d fields" % paths.size())
	for path: Array in paths:
		# Nothing reads the grid or the raids.
		if path[0] in ["grid", "raids"]:
			continue
		var original: Variant = _at(whole, path)
		for junk: Variant in [null, true, "x", {}, [], {"a": "b"}, [3], [[]], [{}], -1, 1.5, NAN, INF, -INF, 1e300,
				9223372036854775807, 4294967305.0, 9007199254740992.0]:
			var save := whole.duplicate(true)
			_put(save, path, junk)
			var said := BaseSnapshot.check_save(catalog, save)
			assert_true(said != "" or _may_pass(path, original, junk), "%s as %s passed" % [path, junk])
			if said == "":
				_defends(catalog, save, "%s as %s" % [path, junk])
		var without := whole.duplicate(true)
		var holder: Variant = _at(without, path.slice(0, -1))
		if typeof(holder) == TYPE_DICTIONARY:
			(holder as Dictionary).erase(path[-1])
			# A count left out is none, in the objects that list only what there is.
			assert_true(BaseSnapshot.check_save(catalog, without) != "" or path[0] == "army" or "stock" in path,
				"no %s" % [path])


func test_check_save_refuses_numbers_that_would_wrap() -> void:
	var catalog := Fixtures.online_catalog()
	for cell: Array in [[4294967305.0, 9], [9, 4294967305.0], [20, 0], [0, 20], [-1, 0], [0.5, 0], [0], [0, 0, 0]]:
		var save := _base().to_dict()
		save["buildings"][1]["cell"] = cell
		assert_true(BaseSnapshot.check_save(catalog, save).contains("building 2"), "%s" % [cell])
	var wrapped := _base().to_dict()
	wrapped["buildings"][1]["id"] = 4294967298
	assert_true(BaseSnapshot.check_save(catalog, wrapped).contains("below next_id"))
	wrapped["next_id"] = 4294967299
	assert_true(BaseSnapshot.check_save(catalog, wrapped).contains("next_id must be at most"))
	for amount: Variant in [250000000000000000, 2.5e17, 9007199254740991]:
		var rich := _base().to_dict()
		rich["resources"]["metal"] = amount
		assert_true(BaseSnapshot.check_save(catalog, rich) != "", "%s metal" % amount)
		var many := _base().to_dict()
		many["army"]["melee"] = amount
		assert_true(BaseSnapshot.check_save(catalog, many) != "", "%s melee" % amount)
	var owed := _base().to_dict()
	owed["remainders"]["metal"] = 3600
	assert_true(BaseSnapshot.check_save(catalog, owed).contains("remainders"))


func test_check_save_checks_the_whole_footprint_of_a_building_at_level_0() -> void:
	var catalog := Fixtures.online_catalog()
	# Listed before the Command Center it stands on, it would have the Command Center dropped.
	var over := BaseState.create_new(catalog, 0).to_dict()
	over["next_id"] = 10
	(over["buildings"] as Array).push_front({"id": 9, "type": "extractor", "cell": [0, 0], "level": 0,
		"target_level": 1, "finish_at": 60})
	assert_eq(BaseSnapshot.check_save(catalog, over), "building 1 is off the field or over another")
	var hanging := BaseState.create_new(catalog, 0).to_dict()
	hanging["next_id"] = 10
	(hanging["buildings"] as Array).append({"id": 9, "type": "extractor", "cell": [19, 19], "level": 0,
		"target_level": 1, "finish_at": 60})
	assert_eq(BaseSnapshot.check_save(catalog, hanging), "building 9 is off the field or over another")
	hanging["buildings"][2]["cell"] = [18, 18]
	assert_eq(BaseSnapshot.check_save(catalog, hanging), "", "in the corner it fits")
	_defends(catalog, hanging, "in the corner")
	var bare := BaseState.create_new(catalog, 0).to_dict()
	bare["buildings"] = []
	assert_eq(BaseSnapshot.check_save(catalog, bare), "no Command Center")


func test_check_save_refuses_what_would_not_be_kept() -> void:
	var catalog := Fixtures.online_catalog()
	var cases := {
		"army": func(save: Dictionary) -> void: save["army"]["ghost"] = 1,
		"reinforcements": func(save: Dictionary) -> void: save["reinforcements"]["ghost"] = 1,
		"unit_levels": func(save: Dictionary) -> void: save["unit_levels"]["grunt"] = 9,
		"training": func(save: Dictionary) -> void: save["training"][0]["units"] = ["ghost"],
		"research": func(save: Dictionary) -> void: save["research"] = {"unit": "ghost", "done_at": 90},
		"resources": func(save: Dictionary) -> void: save["resources"]["gold"] = 1,
		"abilities": func(save: Dictionary) -> void: save["abilities"]["levels"]["ghost"] = 2,
		"sector": func(save: Dictionary) -> void: save["sector"]["cleared"] = [99],
		"buildings": func(save: Dictionary) -> void: save["buildings"][0]["extra"] = 1,
	}
	for key: String in cases:
		var save := _base().to_dict()
		(cases[key] as Callable).call(save)
		assert_eq(BaseSnapshot.check_save(catalog, save), "%s is not as the game writes it" % key)


func test_a_type_nested_deep_is_refused_unread() -> void:
	# run_tests.sh fails on an engine error, which turning one of these into text would log.
	var catalog := Fixtures.online_catalog()
	var deep: Array = []
	for i: int in 3000:
		deep = [deep]
	var whole := _base().to_dict()
	whole["research"] = {"unit": "grunt", "done_at": 90}
	var paths: Array[Array] = []
	_paths(whole, [], paths)
	for path: Array in paths:
		if path[0] in ["grid", "raids"]:
			continue
		var save := whole.duplicate(true)
		_put(save, path, deep)
		assert_true(BaseSnapshot.check_save(catalog, save) != "", "%s" % [path])


func test_every_base_that_passes_is_a_defender_the_verifier_takes() -> void:
	# Random layouts of a few buildings, their cells, levels and stores on both sides of every edge.
	var catalog := Fixtures.online_catalog()
	var types := catalog.types()
	var rng := SeededRng.new(5)
	var passed := 0
	for round_index: int in 3000:
		var save := BaseState.create_new(catalog, 0).to_dict()
		save["next_id"] = 20
		for id: int in range(3, 3 + rng.range_int(1, 3)):
			var type := types[rng.range_int(1, types.size() - 1)]
			var level := rng.range_int(0, 2)
			(save["buildings"] as Array).insert(rng.range_int(0, 2), {"id": id, "type": type,
				"cell": [rng.range_int(0, 21), rng.range_int(0, 21)], "level": level,
				"target_level": maxi(1, level), "finish_at": 60 if level == 0 else 0})
		save["resources"]["metal"] = rng.range_int(900, 1010)
		if BaseSnapshot.check_save(catalog, save) == "":
			passed += 1
			_defends(catalog, save, "round %d" % round_index)
	assert_true(passed > 100 and passed < 2900, "%d of 3000 passed" % passed)


func test_only_the_reinforcements_given_pass() -> void:
	var catalog := Fixtures.online_catalog()
	var state := _base()
	assert_eq(state.apply({"op": "reinforced", "seq": 1, "from": "x", "units": {"melee": 4, "walker": 1}}, 40), "")
	var stored := BaseSnapshot.stored_state(state, 1, "")
	var save: Dictionary = JSON.parse_string(JSON.stringify(state.to_dict()))
	assert_eq([BaseSnapshot.check_save(catalog, save), BaseSnapshot.check_lent(catalog, save, stored)], ["", ""])
	for claim: Variant in [{}, {"melee": 5, "walker": 1}, {"melee": 3, "walker": 1}, {"melee": 4}, {"melee": 4, "walker": 1, "grunt": 1},
			{"grunt": 4, "walker": 1}, {"melee": 9007199254740991, "walker": 1}]:
		save["reinforcements"] = claim
		assert_eq(BaseSnapshot.check_save(catalog, save), "", "%s could be" % claim)
		assert_true(BaseSnapshot.check_lent(catalog, save, stored) != "", "%s is not" % claim)
	for junk: Variant in [null, [], 3, "x", {"melee": -4}, {"melee": 0}, {"melee": 1.5}, {"ghost": 1}, {"melee": 9007199254740992}, {"melee": {}}]:
		save["reinforcements"] = junk
		assert_true(BaseSnapshot.check_save(catalog, save) != "", "%s" % [junk])
		assert_true(BaseSnapshot.check_lent(catalog, save, stored) != "", "%s is not" % [junk])
	# A stored base of version 7, and a unit the data has no more, hold none.
	save["reinforcements"] = {}
	stored["reinforcements"] = {"ghost": 3}
	assert_eq(BaseSnapshot.check_lent(catalog, save, stored), "")
	stored.erase("reinforcements")
	stored["version"] = 7
	assert_eq(BaseSnapshot.check_lent(catalog, save, stored), "")


## They defend the base, and whoever looks at it before the attack is told nothing of them.
func test_reinforcements_are_not_scouted() -> void:
	var state := _base()
	var before := JSON.stringify(BaseSnapshot.defender_of(state))
	var seen := JSON.stringify(BaseSnapshot.scouted(state.catalog, BaseSnapshot.defender_of(state)))
	state.reinforcements["walker"] = 3
	assert_eq(JSON.stringify(BaseSnapshot.defender_of(state)), before)
	assert_eq(JSON.stringify(BaseSnapshot.scouted(state.catalog, BaseSnapshot.defender_of(state))), seen)


func test_a_garrison_is_what_is_held_and_free() -> void:
	var state := _base()
	assert_eq(BaseSnapshot.garrison_of(state, {}), {}, "nobody, and no key for it")
	state.reinforcements["walker"] = 3
	state.reinforcements["melee"] = 5
	state.unit_levels["melee"] = 2
	assert_eq(JSON.stringify(BaseSnapshot.garrison_of(state, {})),
		JSON.stringify({"units": {"melee": 5, "walker": 3}, "unit_levels": {"melee": 2, "walker": 1}}), "in order, at the base's levels")
	assert_eq(BaseSnapshot.garrison_of(state, {"melee": 2.0, "gunner": 4, "walker": 9}),
		{"units": {"melee": 3}, "unit_levels": {"melee": 2}}, "without those in another battle")
	assert_eq(BaseSnapshot.garrison_of(state, {"melee": 5, "walker": 3}), {})
	state.catalog.garrison = {}
	assert_eq(BaseSnapshot.garrison_of(state, {}), {}, "a catalog without garrisons refuses one")


func test_no_base_holds_too_large_a_garrison() -> void:
	var state := _base()
	state.reinforcements["walker"] = 1000
	state.reinforcements["gunner"] = BaseState.MAX_WHOLE
	state.reinforcements["breaker"] = BattleSim.MAX_GARRISON - 1
	var garrison := BaseSnapshot.garrison_of(state, {})
	assert_eq(garrison["units"], {"breaker": BattleSim.MAX_GARRISON - 1, "gunner": 1})
	var defender := BaseSnapshot.defender_of(state).merged({"garrison": garrison})
	assert_eq(BattleSim.create(state.catalog, {"attacker": {"army": {"melee": 1}}, "defender": defender}).setup_error, "")


func test_check_save_never_reads_the_raids() -> void:
	var catalog := Fixtures.online_catalog()
	var deep := {}
	for i: int in 2000:
		deep = {"a": deep}
	for raids: Variant in [null, 3, "x", [3], [deep], deep]:
		var save := _base().to_dict()
		save["raids"] = raids
		assert_eq(BaseSnapshot.check_save(catalog, save), "")
		assert_false(BaseSnapshot.stored(catalog, save, 1, "").has("raids"))


## On the online catalog at time 40: a hangar (id 3), an academy, a foundry, a mine and a sentry, one
## grunt in training, two melee housed, a swarm in stock, and an extractor (the last) being built.
func _base() -> BaseState:
	var state := BaseState.create_new(Fixtures.online_catalog(), 0)
	state.apply({"op": "place", "type": "hangar", "cell": [0, 3]}, 0)
	state.advance_to(30)
	for entry: Array in [["academy", 9, 9], ["foundry", 5, 5], ["mine", 7, 7], ["sentry", 8, 3]]:
		assert_eq(state.apply({"op": "place", "type": entry[0], "cell": [entry[1], entry[2]]}, 30), "", str(entry[0]))
	assert_eq(state.apply({"op": "place", "type": "extractor", "cell": [12, 5]}, 40), "")
	assert_eq(state.apply({"op": "train", "id": 4, "unit": "grunt"}, 40), "")
	state.army["melee"] = 2
	state.ability_stock["swarm"] = 1
	return state


## Checks that a save check_save passed is stored whole and fights: the verifier runs a battle against
## it, as it is stored and after a day.
func _defends(catalog: Catalog, save: Dictionary, what: String) -> void:
	var base := BaseSnapshot.stored(catalog, save, 1, "")
	assert_eq((base["buildings"] as Array).size(), (save["buildings"] as Array).size(), "kept whole: %s" % what)
	var state := BaseState.from_dict(catalog, base)
	for wait: int in [0, 86400]:
		state.advance_to(state.now + wait)
		var setup := {"seed": 1, "attacker": {"army": {"melee": 1}, "unit_levels": {}, "abilities": {},
			"ability_levels": {}}, "defender": BaseSnapshot.defender_of(state),
			"commands": [{"op": "surrender", "tick": 0}]}
		assert_eq(BattleVerify.run(catalog, setup, {})["refused"], "", what)


static func _add(save: Dictionary, type: String, x: int, y: int, level: int) -> void:
	save["next_id"] = 51
	(save["buildings"] as Array).append({"id": 50, "type": type, "cell": [x, y], "level": level,
		"target_level": level, "finish_at": 0})


## The path (keys and indices) of every value in `value`, containers included.
static func _paths(value: Variant, path: Array, found: Array[Array]) -> void:
	if not path.is_empty():
		found.append(path)
	if typeof(value) == TYPE_DICTIONARY:
		for key: Variant in value:
			_paths(value[key], path + [key], found)
	elif typeof(value) == TYPE_ARRAY:
		for i: int in (value as Array).size():
			_paths(value[i], path + [i], found)


static func _at(root: Variant, path: Array) -> Variant:
	for key: Variant in path:
		root = root[key]
	return root


static func _put(root: Variant, path: Array, value: Variant) -> void:
	_at(root, path.slice(0, -1))[path[-1]] = value


## Junk a save may hold all the same, being what the game could have written there: nothing at all in
## a list or an object that may be empty, another account's name, and a large whole number for a time
## or a count that nothing here bounds.
static func _may_pass(path: Array, original: Variant, junk: Variant) -> bool:
	match typeof(original):
		TYPE_DICTIONARY, TYPE_ARRAY:
			return typeof(junk) == typeof(original) and junk.is_empty() \
				and path[-1] in ["army", "reinforcements", "unit_levels", "research", "training", "stock", "levels", "making", "cleared"]
		TYPE_STRING:
			return path == ["online", "account"] and typeof(junk) == TYPE_STRING
	if path == ["sector", "last_scan"] and typeof(junk) == TYPE_INT and junk == -1:
		return true
	return typeof(junk) == TYPE_FLOAT and junk == 4294967305.0 \
		and (path in [["now"], ["online", "seq"], ["sector", "seed"], ["sector", "epoch"], ["research", "done_at"]]
			or path[-1] is String and path[-1] in ["finish_at", "done_at", "left"] or "capacity" in path)
