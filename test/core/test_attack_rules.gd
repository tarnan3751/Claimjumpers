extends TestCase
## An attack on another player's base (docs/reference/online-rules.md), on the fixture's online
## rules: an attack stays open 70 s (the battle's 60 and 10), loot is half of what is stored, and
## the points, shields and bonus are in the fixture's round numbers.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 10000

var catalog: Catalog


func before_each() -> void:
	catalog = Fixtures.online_catalog()


func test_begin_freezes_the_battle() -> void:
	var world := _world()
	var before := JSON.stringify(world)
	var answer := _begin(world)
	assert_eq(answer["error"], "")
	assert_eq(answer["events"], [])
	assert_eq(JSON.stringify(world), before, "the stored objects are not changed")
	var attack: Dictionary = answer["attack"]
	assert_eq(attack["attacker"], "ann")
	assert_eq(attack["defender"], "bob")
	assert_eq(attack["state"], AttackRules.OPEN)
	assert_eq(attack["begun_at"], NOW)
	assert_eq(attack["expires_at"], NOW + 70)
	assert_eq(attack["battle_rules"], "rules-1")
	var setup: Dictionary = attack["setup"]
	assert_eq(setup["seed"], 77)
	assert_eq(setup["attacker"], {"army": {"melee": 12}, "unit_levels": {"melee": 2}, "abilities": {"swarm": 2},
		"ability_levels": {"swarm": 2}})
	# Advanced to now: 60 s of the extractor since the base was saved.
	assert_eq(setup["defender"]["resources"], {"metal": 800, "crystal": 400, "antimatter": 0})
	var last: Dictionary = (setup["defender"]["buildings"] as Array)[-1]
	assert_eq([last["type"], last["level"]], ["extractor", 1])
	assert_eq(_keys(answer), ["attacks/x1/", "guard/ann/ann", "guard/bob/bob"])
	assert_eq(_value(answer, "attacks"), attack)
	var mine := _value(answer, "guard", "ann")
	assert_eq(mine["attacking"], {"attack_id": "x1", "until": NOW + 70})
	assert_eq(mine["shield_until"], NOW + 150, "the attack's cost off a shield of 200 s")
	var theirs := _value(answer, "guard", "bob")
	assert_eq(theirs["lock"], {"attacker": "ann", "attack_id": "x1", "until": NOW + 70})
	assert_eq(theirs["shield_until"], 0)


func test_a_seed_survives_json() -> void:
	var world := _world()
	var answer := AttackRules.begin(catalog, world["ann"]["base"], world["ann"]["guard"], world["bob"]["base"],
		world["bob"]["guard"], "x1", -1, NOW)
	assert_eq(answer["attack"]["setup"]["seed"], 0xFFFFFFFF, "32 bits, never negative")
	assert_eq(BattleSim.create(catalog, answer["attack"]["setup"]).setup_error, "")


func test_every_refusal_of_begin() -> void:
	var cases := {
		Matchmaking.ERR_SHIELDED: func(world: Dictionary) -> void: world["bob"]["guard"]["shield_until"] = NOW + 1,
		Matchmaking.ERR_LOCKED: func(world: Dictionary) -> void:
			world["bob"]["guard"]["lock"] = {"attacker": "cat", "attack_id": "x0", "until": NOW + 1},
		Matchmaking.ERR_SEEN: func(world: Dictionary) -> void: world["bob"]["guard"]["last_seen"] = NOW - 9,
		AttackRules.ERR_ATTACKING: func(world: Dictionary) -> void:
			world["ann"]["guard"]["attacking"] = {"attack_id": "x0", "until": NOW + 1},
		AttackRules.ERR_NO_ARMY: func(world: Dictionary) -> void: world["ann"]["base"]["army"] = {},
		AttackRules.ERR_SELF: func(world: Dictionary) -> void: world["bob"] = world["ann"],
	}
	for code: String in cases:
		_refuses(code, cases[code])
	catalog = Fixtures.online_catalog(func(online: Dictionary) -> void: online["matchmaking"]["cc_window"] = 0)
	_refuses(Matchmaking.ERR_LEVELS, func(world: Dictionary) -> void: _set_cc(world["bob"], 2))
	catalog = Fixtures.online_catalog(func(online: Dictionary) -> void: online["matchmaking"]["min_cc"] = 2)
	_refuses(Matchmaking.ERR_LEVELS, func(world: Dictionary) -> void: _set_cc(world["ann"], 2))
	_refuses(BaseState.ERR_CC_LEVEL, func(world: Dictionary) -> void: _set_cc(world["bob"], 2))
	var world := _world()
	catalog = Fixtures.battle_catalog()
	assert_eq(_begin(world)["error"], AttackRules.ERR_NO_RULES)
	assert_eq(AttackRules.check_begin(catalog, world["ann"]["base"], world["ann"]["guard"], world["bob"]["base"],
		world["bob"]["guard"], NOW), AttackRules.ERR_NO_RULES)


func test_an_attack_needs_an_id() -> void:
	var answer := _begin(_world(), "ann", "bob", "")
	assert_eq(answer, {"error": AttackRules.ERR_BAD_ID, "writes": [], "events": [], "attack": {}})


func test_a_malformed_battle_is_refused_and_leaves_the_attack_open() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var good := _verified(world)
	var cases: Array[Dictionary] = [{}]
	for key: String in good:
		var without := good.duplicate(true)
		without.erase(key)
		cases.append(without)
		for junk: Variant in [null, {}, [], 3, "x" if key != "refused" else null]:
			var changed := good.duplicate(true)
			changed[key] = junk
			cases.append(changed)
	for key: String in good["result"]:
		var without := good.duplicate(true)
		without["result"].erase(key)
		cases.append(without)
		for junk: Variant in [null, "x", true, -1, 1.5, 1e300, INF, {"metal": -1}, {"metal": "x"}, {"metal": 1e300}]:
			var changed := good.duplicate(true)
			changed["result"][key] = junk
			cases.append(changed)
	for over: Dictionary in [{"stars": 4}, {"stars": 7}, {"destruction": 101}, {"commands": [3]},
			{"commands": good["result"]["commands"] + [null]}]:
		var changed := good.duplicate(true)
		changed["result"].merge(over, true)
		cases.append(changed)
	for verified: Dictionary in cases:
		var answer := AttackRules.settle(catalog, world["attacks"], verified, world["ann"]["player"],
			world["bob"]["player"], world["ann"]["base"], world["bob"]["base"], world["ann"]["guard"],
			world["bob"]["guard"], NOW + 20)
		assert_eq(answer, {"error": AttackRules.ERR_BAD_BATTLE, "writes": [], "events": [], "corrected": false,
			"outcome": {}}, "%s" % verified)
	assert_eq(_settle(world, good)["error"], "", "still open")


func test_only_the_attacks_own_players_close_it() -> void:
	var world := _world()
	world["cat"] = _player("cat", 500)
	_commit(world, _begin(world))
	var refusal := {"error": AttackRules.ERR_WRONG_PLAYER, "writes": [], "events": [], "corrected": false,
		"outcome": {}}
	for part: String in ["player", "guard"]:
		for user: String in ["ann", "bob"]:
			var mixed := world.duplicate(true)
			mixed[user][part] = world["cat"][part]
			assert_eq(_settle(mixed, _verified(world)), refusal, "settle: cat's %s for %s's" % [part, user])
			assert_eq(_expire(mixed, NOW + 70), refusal, "expire: cat's %s for %s's" % [part, user])
	var swapped := world.duplicate(true)
	swapped["ann"] = world["bob"]
	swapped["bob"] = world["ann"]
	assert_eq(_settle(swapped, _verified(world)), refusal, "the two swapped")
	var crossed := world.duplicate(true)
	crossed["ann"]["base"] = world["bob"]["base"]
	crossed["bob"]["base"] = world["ann"]["base"]
	assert_eq(_settle(crossed, _verified(world)), refusal, "only the bases swapped")
	for user: String in ["ann", "bob"]:
		for account: Variant in ["", "cat", 3, null]:
			var other := world.duplicate(true)
			other[user]["base"]["online"]["account"] = account
			assert_eq(_settle(other, _verified(world)), refusal, "%s's base linked to %s" % [user, account])
		for part: String in ["player", "guard"]:
			for id: Variant in [3, null, "", [], {}]:
				var odd := world.duplicate(true)
				odd[user][part]["user_id"] = id
				assert_eq(_settle(odd, _verified(world)), refusal, "settle: %s's %s says %s" % [user, part, id])
				assert_eq(_expire(odd, NOW + 70), refusal, "expire: %s's %s says %s" % [user, part, id])


func test_only_linked_bases_take_part() -> void:
	for user: String in ["ann", "bob"]:
		for account: Variant in ["", "cat", 3, null]:
			_refuses(AttackRules.ERR_WRONG_PLAYER, func(world: Dictionary) -> void:
				world[user]["base"]["online"]["account"] = account)
		for id: Variant in ["", "cat", 3, null]:
			_refuses(AttackRules.ERR_WRONG_PLAYER, func(world: Dictionary) -> void:
				world[user]["guard"]["user_id"] = id)
	_refuses(AttackRules.ERR_WRONG_PLAYER, func(world: Dictionary) -> void:
		var mine: Dictionary = world["ann"]["base"]
		world["ann"]["base"] = world["bob"]["base"]
		world["bob"]["base"] = mine)


func test_an_attack_fought_and_verified_for_real() -> void:
	# The whole way a host takes it: begun under today's rules, fought from the frozen setup by the
	# attacker's sim, sent as JSON, run again by the verifier, settled.
	var world := _world()
	var stamp := BattleSim.rules_stamp(catalog)
	var begun := AttackRules.begin(catalog, world["ann"]["base"], world["ann"]["guard"], world["bob"]["base"],
		world["bob"]["guard"], "x1", 77, NOW, stamp)
	assert_eq(begun["error"], "")
	assert_eq(begun["attack"]["battle_rules"], stamp)
	_commit(world, _json(begun))
	var setup: Dictionary = begun["attack"]["setup"]
	setup["commands"] = ScriptedAttack.commands(catalog, setup, "edge", 3)
	var claimed := BattleSim.run(catalog, setup)
	setup["commands"] = claimed["commands"]
	assert_true(int(claimed["stars"]) > 0, "%s" % claimed)
	var verified := BattleVerify.run(catalog, _json(setup), _json(claimed))
	assert_eq(verified["refused"], "")
	assert_true(verified["matches"])
	var lie := claimed.duplicate(true)
	lie["loot"]["metal"] = int(lie["loot"]["metal"]) + 1
	var caught := BattleVerify.run(catalog, _json(setup), _json(lie))
	assert_true(_settle(world, caught)["corrected"], "a claim of more is corrected")
	var answer := _settle(world, verified)
	assert_eq(answer["error"], "")
	assert_eq(answer["corrected"], false)
	assert_eq(answer["outcome"]["stars"], claimed["stars"])
	assert_eq(JSON.stringify(_settle(world, caught)["writes"].slice(1)), JSON.stringify(answer["writes"].slice(1)),
		"and gains nothing by it")
	var deployed: Dictionary = claimed["deployed"]
	var loot: Dictionary = claimed["loot"]
	var bonus: Dictionary = answer["outcome"]["bonus"]
	var mine := _value(answer, "base", "ann")
	assert_eq(int(mine["army"].get("melee", 0)), 12 - int(deployed["melee"]))
	assert_eq(int(mine["abilities"]["stock"].get("swarm", 0)), 2 - int(claimed["abilities_used"].get("swarm", 0)))
	assert_eq(mine["resources"]["metal"], mini(1000, 300 + int(loot["metal"]) + int(bonus["metal"])))
	var theirs := _value(answer, "base", "bob")
	assert_eq(theirs["resources"]["metal"], 800 + 20 - int(loot["metal"]), "20 s of the extractor, less the loot")
	assert_eq(theirs["resources"]["crystal"], 400 - int(loot["crystal"]))
	assert_eq(_value(answer, "player", "ann")["points"] + _value(answer, "player", "bob")["points"], 1000)
	var kept := _value(answer, "attacks")
	assert_eq(kept["battle_rules"], stamp)
	var replay: Dictionary = (kept["setup"] as Dictionary).duplicate()
	replay["commands"] = kept["commands"]
	assert_true(BattleVerify.run(catalog, replay, kept["result"])["matches"], "the kept attack replays")


func test_a_refusal_of_the_verifier_closes_the_attack() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var setup: Dictionary = (world["attacks"]["setup"] as Dictionary).duplicate(true)
	setup["commands"] = [Fixtures.deploy(0, "hunter", 0, 0)]
	var verified := BattleVerify.run(catalog, setup, {})
	assert_eq(verified["refused"], BattleVerify.ERR_COMMAND_REJECTED)
	var answer := _settle(world, verified)
	assert_eq(answer["error"], "")
	assert_eq(answer["outcome"]["state"], AttackRules.EXPIRED)
	assert_eq(answer["outcome"]["refused"], BattleVerify.ERR_COMMAND_REJECTED)


func test_two_raiders_and_one_lock() -> void:
	var world := _world()
	world["cat"] = _player("cat", 500)
	_commit(world, _begin(world))
	assert_eq(_begin(world, "cat", "bob", "x2")["error"], Matchmaking.ERR_LOCKED)
	assert_eq(_begin(world, "ann", "cat", "x3")["error"], AttackRules.ERR_ATTACKING, "one open attack a player")
	assert_eq(_begin(world, "cat", "bob", "x2", NOW + 69)["error"], Matchmaking.ERR_LOCKED)
	var late := _begin(world, "cat", "bob", "x2", NOW + 70)
	assert_eq(late["error"], "", "the lock ends with the attack, released or not")
	_commit(world, late)
	var closed := _expire(world, NOW + 71)
	assert_eq(closed["error"], "")
	assert_eq(_value(closed, "guard", "bob")["lock"]["attack_id"], "x2", "the second raider's lock is not released")


func test_a_second_raider_finds_the_reduced_stores() -> void:
	var world := _world()
	world["cat"] = _player("cat", 500)
	_commit(world, _begin(world))
	var loot := _loot(world)
	_commit(world, _settle(world))
	world["bob"]["guard"]["shield_until"] = 0
	var second := _begin(world, "cat", "bob", "x2", NOW + 30)
	assert_eq(second["error"], "")
	var left: Dictionary = second["attack"]["setup"]["defender"]["resources"]
	assert_eq(left["metal"], 800 - int(loot["metal"]) + 30, "less the first's loot, and 30 s of the extractor")


func test_settle_for_both_sides() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var verified := _verified(world)
	var result: Dictionary = verified["result"]
	assert_eq(result["stars"], 3, "the army takes the base: %s" % result)
	assert_eq(result["loot"], {"antimatter": 0, "crystal": 200, "metal": 400})
	var before := JSON.stringify([world, verified])
	var answer := _settle(world, verified)
	assert_eq(JSON.stringify([world, verified]), before, "the stored objects are not changed")
	assert_eq(answer["error"], "")
	assert_eq(answer["corrected"], false)
	# 3 stars at equal points, and 10% of a storage of 1000 a resource.
	assert_eq(answer["outcome"], {"attack_id": "x1", "state": "settled", "refused": "", "stars": 3,
		"destruction": 100, "loot": {"antimatter": 0, "crystal": 200, "metal": 400},
		"bonus": {"metal": 100, "crystal": 100, "antimatter": 0}, "points": 30})
	assert_eq(answer["events"], [
		{"user_id": "ann", "event": {"op": "attack_settled", "seq": 1, "attack_id": "x1", "deployed": {"melee": 10},
			"abilities_used": {"swarm": 1}, "loot": {"metal": 500, "crystal": 300, "antimatter": 0}}},
		{"user_id": "bob", "event": {"op": "defense_loss", "seq": 5, "attack_id": "x1",
			"loot": {"antimatter": 0, "crystal": 200, "metal": 400}}},
	])
	assert_eq(_keys(answer), ["attacks/x1/", "player/ann/ann", "player/bob/bob", "guard/ann/ann", "guard/bob/bob",
		"battle_log/x1/ann", "battle_log/x1/bob", "base/ann/ann", "base/bob/bob"])
	var mine := _value(answer, "base", "ann")
	assert_eq([mine["rev"], mine["seq"], mine["online"]["seq"], mine["device"]], [4, 1, 1, "ann's"])
	assert_eq(mine["army"], {"melee": 2})
	assert_eq(mine["abilities"]["stock"], {"swarm": 1})
	assert_eq(mine["resources"], {"metal": 800, "crystal": 700, "antimatter": 0})
	var theirs := _value(answer, "base", "bob")
	assert_eq([theirs["rev"], theirs["seq"], theirs["now"]], [4, 5, NOW + 20])
	assert_eq(theirs["resources"], {"metal": 420, "crystal": 200, "antimatter": 0}, "20 s of the extractor since")
	assert_eq(_value(answer, "player", "ann"), {"user_id": "ann", "name": "ANN", "cc": 1, "points": 530, "tier": 1})
	assert_eq(_value(answer, "player", "bob")["points"], 470)
	assert_eq(_value(answer, "guard", "ann")["attacking"], {})
	assert_eq(_value(answer, "guard", "bob")["lock"], {})
	assert_eq(_value(answer, "guard", "bob")["shield_until"], NOW + 20 + 300)
	assert_eq(_value(answer, "battle_log", "ann"), {"attack_id": "x1", "side": "attack", "opponent": "bob",
		"opponent_name": "BOB", "stars": 3, "destruction": 100, "loot": {"antimatter": 0, "crystal": 200, "metal": 400},
		"bonus": {"metal": 100, "crystal": 100, "antimatter": 0}, "points": 30, "battle_rules": "rules-1",
		"at": NOW + 20})
	assert_eq(_value(answer, "battle_log", "bob"), {"attack_id": "x1", "side": "defense", "opponent": "ann",
		"opponent_name": "ANN", "stars": 3, "destruction": 100, "loot": {"metal": 400, "crystal": 200, "antimatter": 0},
		"bonus": {}, "points": -30, "battle_rules": "rules-1", "at": NOW + 20})
	var attack := _value(answer, "attacks")
	assert_eq(attack["state"], AttackRules.SETTLED)
	assert_eq(attack["commands"], result["commands"])
	assert_false((attack["result"] as Dictionary).has("commands"))
	# The kept inputs replay to the kept result.
	var replay: Dictionary = (attack["setup"] as Dictionary).duplicate()
	replay["commands"] = attack["commands"]
	assert_eq(BattleSim.run(catalog, replay)["hash"], attack["result"]["hash"])


func test_the_client_applies_the_same_events() -> void:
	# The attacker's own copy, which has gone its own way since, takes the same event.
	var world := _world()
	var client := BaseState.from_dict(catalog, world["ann"]["base"])
	_commit(world, _begin(world))
	var answer := _settle(world)
	client.army["melee"] = 5
	var event: Dictionary = answer["events"][0]["event"]
	assert_eq(client.check_attack_settled(event), "")
	assert_eq(client.apply(event, NOW + 25), "")
	assert_eq(client.army_count("melee"), 0, "spent as far as there are any")
	assert_eq(client.online_seq, _value(answer, "base", "ann")["seq"])
	assert_eq(client.apply(event, NOW + 26), BaseState.ERR_BAD_SEQ)


func test_settle_clamps_at_storage_and_at_what_is_stored() -> void:
	var world := _world()
	_commit(world, _begin(world))
	world["ann"]["base"]["resources"]["metal"] = 900
	world["bob"]["base"]["resources"] = {"metal": 0, "crystal": 50, "antimatter": 0}
	var answer := _settle(world)
	assert_eq(_value(answer, "base", "ann")["resources"], {"metal": 1000, "crystal": 700, "antimatter": 0},
		"up to storage, from the frozen battle's loot")
	assert_eq(_value(answer, "base", "bob")["resources"]["crystal"], 0)
	assert_eq(_value(answer, "battle_log", "bob")["loot"]["crystal"], 50, "the row says what was lost")
	assert_eq(answer["outcome"]["loot"]["crystal"], 200)


func test_a_defeat() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var answer := _settle(world, _verified(world, [Fixtures.deploy(0, "melee", 19, 19), {"op": "surrender", "tick": 5}]))
	assert_eq(answer["outcome"]["stars"], 0)
	assert_eq(answer["outcome"]["points"], -20)
	assert_eq(answer["outcome"]["bonus"], {"metal": 0, "crystal": 0, "antimatter": 0})
	assert_eq(_value(answer, "player", "bob")["points"], 520)
	assert_eq(_value(answer, "guard", "bob")["shield_until"], 0, "no shield without a star")
	assert_eq(_value(answer, "base", "ann")["army"], {"melee": 11}, "the one deployed is spent")


func test_a_claim_that_does_not_match_is_corrected() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var verified := _verified(world)
	verified["matches"] = false
	var answer := _settle(world, verified)
	assert_true(answer["corrected"])
	assert_eq(answer["outcome"]["stars"], 3, "the server's own result counts")


func test_settling_twice_gives_the_first_answer() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var verified := _verified(world)
	var first := _settle(world, verified)
	_commit(world, first)
	var other := verified.duplicate(true)
	other["result"]["stars"] = 1
	for again: Dictionary in [_settle(world, verified), _settle(world, other, NOW + 500), _expire(world, NOW + 500)]:
		assert_eq(again["writes"], [])
		for key: String in ["error", "events", "corrected", "outcome"]:
			assert_eq(JSON.stringify(again[key]), JSON.stringify(first[key]), key)


func test_an_attack_never_submitted_expires() -> void:
	var world := _world()
	_commit(world, _begin(world))
	assert_eq(_expire(world, NOW + 69), {"error": AttackRules.ERR_NOT_EXPIRED, "writes": [], "events": [],
		"corrected": false, "outcome": {}})
	var answer := _expire(world, NOW + 70)
	assert_eq(answer["error"], "")
	assert_eq(answer["events"], [], "no base changes")
	assert_eq(answer["corrected"], false)
	assert_eq(answer["outcome"], {"attack_id": "x1", "state": "expired", "refused": "", "stars": 0, "destruction": 0,
		"loot": {}, "bonus": {}, "points": -20})
	assert_eq(_keys(answer), ["attacks/x1/", "player/ann/ann", "player/bob/bob", "guard/ann/ann", "guard/bob/bob",
		"battle_log/x1/ann", "battle_log/x1/bob"])
	for user: String in ["ann", "bob"]:
		assert_eq(_value(answer, "battle_log", user)["battle_rules"], "rules-1")
	assert_eq(_value(answer, "player", "ann")["points"], 480)
	assert_eq(_value(answer, "player", "bob")["points"], 520)
	assert_eq(_value(answer, "guard", "bob")["lock"], {})
	assert_eq(_value(answer, "guard", "bob")["shield_until"], 0)
	_commit(world, answer)
	var again := _expire(world, NOW + 80)
	assert_eq(again["writes"], [])
	assert_eq(again["outcome"], answer["outcome"])


func test_an_attack_is_abandoned_before_its_time() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var abandon := func(now: int) -> Dictionary:
		return AttackRules.abandon(catalog, world["attacks"], world["ann"]["player"], world["bob"]["player"],
			world["ann"]["guard"], world["bob"]["guard"], now)
	var answer: Dictionary = abandon.call(NOW + 5)
	assert_eq([answer["error"], answer["outcome"]["state"], answer["outcome"]["points"], answer["events"]],
		["", AttackRules.EXPIRED, -20, []])
	_commit(world, answer)
	assert_eq([world["ann"]["guard"]["attacking"], world["bob"]["guard"]["lock"]], [{}, {}], "nobody is held up")
	assert_eq(_settle(world, {"result": {}, "matches": false, "refused": ""}, NOW + 6)["outcome"], answer["outcome"], "nothing settles after it")
	assert_eq(abandon.call(NOW + 9)["writes"], [], "nor again")
	world["ann"]["guard"]["user_id"] = "cat"
	world["attacks"]["state"] = AttackRules.OPEN
	assert_eq(abandon.call(NOW + 9)["error"], AttackRules.ERR_WRONG_PLAYER)


func test_an_attack_is_fought_once_a_unit_is_deployed() -> void:
	var world := _world()
	_commit(world, _begin(world))
	assert_false(AttackRules.was_fought(world["attacks"]), "open")
	var settled := _settle(world)
	assert_true(AttackRules.was_fought(_value(settled, "attacks")))
	for commands: Array in [[{"op": "surrender", "tick": 0}], [{"op": "ability", "tick": 0, "ability": "swarm", "cell": [6, 6]}, {"op": "surrender", "tick": 1}]]:
		settled = _settle(world, _verified(world, commands))
		assert_eq(settled["outcome"]["state"], AttackRules.SETTLED)
		assert_false(AttackRules.was_fought(_value(settled, "attacks")), "nothing deployed")
	assert_false(AttackRules.was_fought(_value(_expire(world, NOW + 900), "attacks")), "expired")
	assert_false(AttackRules.was_fought(_value(_settle(world, {"result": {}, "matches": false, "refused": "bad_setup"}), "attacks")))


func test_a_refused_or_late_battle_settles_as_an_expired_one() -> void:
	var world := _world()
	_commit(world, _begin(world))
	var refused := _settle(world, {"result": {}, "matches": false, "refused": "bad_commands"})
	assert_eq(refused["outcome"]["state"], AttackRules.EXPIRED)
	assert_eq(refused["outcome"]["refused"], "bad_commands")
	assert_eq(refused["outcome"]["points"], -20)
	assert_true(refused["corrected"])
	assert_eq(refused["events"], [])
	var verified := _verified(world)
	assert_eq(_settle(world, verified, NOW + 69)["outcome"]["state"], AttackRules.SETTLED)
	var late := _settle(world, verified, NOW + 70)
	assert_eq(late["outcome"]["state"], AttackRules.EXPIRED, "the lock is over, and with it the attack")
	assert_eq(late["events"], [])


func test_the_floor_holds_for_both_sides() -> void:
	var world := _world()
	world["ann"]["player"]["points"] = 5
	world["bob"]["player"]["points"] = 7
	_commit(world, _begin(world))
	var won := _settle(world)
	assert_eq(_value(won, "player", "ann")["points"], 12)
	assert_eq(_value(won, "player", "bob")["points"], 0)
	var lost := _expire(world, NOW + 70)
	assert_eq(_value(lost, "player", "ann")["points"], 0)
	assert_eq(_value(lost, "player", "bob")["points"], 12)


func test_a_tier_is_reached_and_left_by_points() -> void:
	var world := _world()
	world["ann"]["player"]["points"] = 590
	world["bob"]["player"] = {"user_id": "bob", "name": "BOB", "cc": 1, "points": 610, "tier": 2}
	_commit(world, _begin(world))
	var answer := _settle(world)
	assert_eq(_value(answer, "player", "ann")["tier"], 2)
	assert_eq(_value(answer, "player", "bob")["tier"], 1)
	assert_eq(answer["outcome"]["bonus"]["metal"], 100, "the bonus is the tier's the attack was made from")


func test_a_new_players_guard() -> void:
	assert_eq(AttackRules.new_guard(catalog, "ann", "phone", NOW), {"user_id": "ann", "shield_until": NOW + 1000,
		"last_seen": NOW, "device": "phone", "lock": {}, "attacking": {}})


func test_the_rules_give_the_same_through_json() -> void:
	# Every number comes back from a store as a float. One pass keeps ints throughout; the other
	# puts every input and every stored object through JSON, and the answers go through it too.
	var plain := _world()
	var stored: Dictionary = _json(_world())
	for step: String in ["begin", "settle", "begin again", "expire"]:
		var a: Dictionary
		var b: Dictionary
		match step:
			"begin":
				a = _begin(plain)
				b = _begin(stored)
			"settle":
				a = _settle(plain)
				b = _settle(stored, _json(_verified(stored)))
			"begin again":
				for world: Dictionary in [plain, stored]:
					world["bob"]["guard"]["shield_until"] = 0
				a = _begin(plain, "ann", "bob", "x2", NOW + 100)
				b = _begin(stored, "ann", "bob", "x2", NOW + 100)
			"expire":
				a = _expire(plain, NOW + 900)
				b = _expire(stored, NOW + 900)
		assert_eq(a["error"], "", step)
		assert_eq(JSON.stringify(b), JSON.stringify(a), "%s gives ints, the same ones" % step)
		assert_eq(JSON.stringify(Catalog.ints(_json(a))), JSON.stringify(a), "%s survives the trip" % step)
		_commit(plain, a)
		_commit(stored, _json(b))


# --- Reinforcements --------------------------------------------------------------

func test_reinforcements_fight_in_the_army_and_are_spent_first() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 4, "hunter": 1}
	_commit(world, _begin(world))
	var attacker: Dictionary = world["attacks"]["setup"]["attacker"]
	assert_eq(attacker, {"army": {"hunter": 1, "melee": 16}, "unit_levels": {"melee": 2}, "abilities": {"swarm": 2},
		"ability_levels": {"swarm": 2}, "reinforcements": {"hunter": 1, "melee": 4}}, "at the receiver's levels")
	var answer := _settle(world)
	var event: Dictionary = answer["events"][0]["event"]
	assert_eq([event["deployed"], event["reinforcements"]], [{"melee": 10}, {"melee": 4}])
	var mine := _value(answer, "base", "ann")
	assert_eq([mine["army"], mine["reinforcements"]], [{"melee": 6}, {"hunter": 1}], "the one not deployed is kept")
	# The device's own copy ends the same.
	var client := BaseState.from_dict(catalog, world["ann"]["base"])
	assert_eq(client.apply(event, NOW + 20), "")
	assert_eq(JSON.stringify(client.to_dict()), JSON.stringify(BaseState.from_dict(catalog, mine).to_dict()))


func test_fewer_deployed_than_lent_spends_none_of_the_army() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin(world))
	var answer := _settle(world, _verified(world, [Fixtures.deploy(0, "melee", 19, 19), Fixtures.deploy(0, "melee", 19, 19),
		{"op": "surrender", "tick": 5}]))
	var mine := _value(answer, "base", "ann")
	assert_eq([mine["army"], mine["reinforcements"]], [{"melee": 12}, {"melee": 2}])


func test_an_attack_with_reinforcements_alone() -> void:
	var world := _world()
	world["ann"]["base"]["army"] = {}
	world["ann"]["base"]["reinforcements"] = {"melee": 11}
	assert_eq(AttackRules.check_begin(catalog, world["ann"]["base"], world["ann"]["guard"], world["bob"]["base"],
		world["bob"]["guard"], NOW), "")
	_commit(world, _begin(world))
	assert_eq(_value(_settle(world), "base", "ann")["reinforcements"], {"melee": 1})


## Units given while the battle is on are none of it: the setup was frozen before them.
func test_a_gift_in_mid_battle_is_not_spent() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 1}
	_commit(world, _begin(world))
	var state := BaseState.from_dict(catalog, world["ann"]["base"])
	assert_eq(state.apply({"op": "reinforced", "seq": 1, "from": "cat", "units": {"melee": 6}}, state.now), "")
	world["ann"]["base"] = BaseSnapshot.stored_state(state, 4, "ann's")
	var mine := _value(_settle(world), "base", "ann")
	assert_eq([mine["army"], mine["reinforcements"], mine["seq"]], [{"melee": 3}, {"melee": 6}, 2])


func test_an_attack_never_fought_spends_no_reinforcements() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin(world))
	for closed: Dictionary in [_expire(world, NOW + 70), _settle(world, {"result": {}, "matches": false, "refused": "bad_commands"}),
			_settle(world, {}, NOW + 70), AttackRules.abandon(catalog, world["attacks"], world["ann"]["player"], world["bob"]["player"],
				world["ann"]["guard"], world["bob"]["guard"], NOW + 5)]:
		assert_eq([closed["error"], closed["events"], _value(closed, "base", "ann")], ["", [], {}])


## The sim and the verifier see an army like any other: the same battle, to the tick, as with the units its own,
## under the same stamp, before and after JSON.
func test_a_battle_with_reinforcements_verifies_as_any() -> void:
	var lent := _world()
	lent["ann"]["base"]["army"] = {"melee": 7}
	lent["ann"]["base"]["reinforcements"] = {"melee": 5}
	var ends := []
	for world: Dictionary in [_world(), lent]:
		var setup: Dictionary = _begin(world)["attack"]["setup"]
		setup["commands"] = ScriptedAttack.commands(catalog, setup, "edge", 3)
		var fought := BattleSim.run(catalog, setup)
		setup["commands"] = fought["commands"]
		for sent: Dictionary in [setup, _json(setup)]:
			var verified := BattleVerify.run(catalog, sent, fought)
			assert_eq([verified["refused"], verified["matches"]], ["", true])
		ends.append([fought["hash"], fought["ticks"], fought["deployed"]])
	assert_eq(ends[0], ends[1])


# --- The garrison ----------------------------------------------------------------

func test_a_garrison_is_frozen_and_its_fallen_are_lost() -> void:
	var world := _world()
	world["bob"]["base"]["reinforcements"] = {"melee": 4, "gunner": 2}
	var begun := _begin(world)
	var garrison := {"units": {"gunner": 2, "melee": 4}, "unit_levels": {"gunner": 1, "melee": 2}}
	assert_eq(begun["attack"]["setup"]["defender"]["garrison"], garrison, "at their own levels")
	assert_eq(_value(begun, "guard", "bob")["lock"], {"attacker": "ann", "attack_id": "x1", "until": NOW + 70,
		"reinforcements": {"gunner": 2, "melee": 4}})
	assert_eq(BattleSim.create(catalog, begun["attack"]["setup"]).setup_error, "")
	_commit(world, begun)
	var answer := _settle(world, _fell(world, {"melee": 3}))
	assert_eq(answer["error"], "")
	var event: Dictionary = answer["events"][1]["event"]
	assert_eq([event["op"], event["seq"], event["reinforcements"]], ["defense_loss", 5, {"melee": 3}])
	assert_false((answer["events"][0]["event"] as Dictionary).has("reinforcements"), "the attacker spent none of theirs")
	var theirs := _value(answer, "base", "bob")
	assert_eq([theirs["reinforcements"], theirs["army"]], [{"gunner": 2, "melee": 1}, {"melee": 12}])
	assert_eq(_value(answer, "battle_log", "bob")["reinforcements"], {"melee": 3})
	assert_false(_value(answer, "battle_log", "ann").has("reinforcements"))
	assert_eq(_value(answer, "attacks")["result"]["garrison_lost"], {"melee": 3}, "kept with the battle")
	assert_eq(_value(answer, "guard", "bob")["lock"], {})
	# The device's own copy ends the same.
	var client := BaseState.from_dict(catalog, world["bob"]["base"])
	assert_eq(client.apply(event, NOW + 20), "")
	assert_eq(JSON.stringify(client.to_dict()), JSON.stringify(BaseState.from_dict(catalog, theirs).to_dict()))
	# Asked again, as after an answer that was lost.
	_commit(world, answer)
	var again := _settle(world, _fell(world, {"melee": 4}))
	assert_eq([again["writes"], JSON.stringify(again["events"])], [[], JSON.stringify(answer["events"])])


func test_a_garrison_that_lost_nobody_or_is_gone() -> void:
	var world := _world()
	world["bob"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin(world))
	var answer := _settle(world, _fell(world, {}))
	assert_eq(answer["error"], "")
	assert_false((answer["events"][1]["event"] as Dictionary).has("reinforcements"))
	assert_false(_value(answer, "battle_log", "bob").has("reinforcements"))
	assert_eq(_value(answer, "base", "bob")["reinforcements"], {"melee": 4})
	for closed: Dictionary in [_expire(world, NOW + 70), _settle(world, _fell(world, {"melee": 4}), NOW + 70),
			_settle(world, {"result": {}, "matches": false, "refused": "bad_commands"})]:
		assert_eq([closed["error"], closed["events"], _value(closed, "base", "bob"), _value(closed, "guard", "bob")["lock"]], ["", [], {}, {}])
		assert_false(_value(closed, "battle_log", "bob").has("reinforcements"))
	# Another base has taken the place of the one that was attacked, and been given one since.
	world["bob"]["base"]["reinforcements"] = {"melee": 1}
	answer = _settle(world, _fell(world, {"melee": 4, "gunner": 1}))
	assert_eq([answer["events"][1]["event"]["reinforcements"], _value(answer, "battle_log", "bob")["reinforcements"],
		_value(answer, "base", "bob")["reinforcements"]], [{"melee": 1}, {"melee": 1}, {}], "no more than are held")


## Units given to the defender while the battle is on are none of it, whatever the battle is said to have cost.
func test_no_more_fall_than_were_frozen() -> void:
	var world := _world()
	world["bob"]["base"]["reinforcements"] = {"melee": 2}
	_commit(world, _begin(world))
	var state := BaseState.from_dict(catalog, world["bob"]["base"])
	assert_eq(state.apply({"op": "reinforced", "seq": 5, "from": "cat", "units": {"melee": 4, "gunner": 2}}, state.now), "")
	world["bob"]["base"] = BaseSnapshot.stored_state(state, 4, "bob's")
	var answer := _settle(world, _fell(world, {"melee": 6, "gunner": 2}))
	assert_eq([answer["error"], answer["events"][1]["event"]["reinforcements"]], ["", {"melee": 2}])
	assert_eq(_value(answer, "battle_log", "bob")["reinforcements"], {"melee": 2})
	assert_eq(_value(answer, "base", "bob")["reinforcements"], {"gunner": 2, "melee": 4})


func test_a_malformed_garrison_lost_is_refused() -> void:
	var world := _world()
	world["bob"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin(world))
	for junk: Variant in [null, 3, "x", [], {"melee": -1}, {"melee": 1.5}, {"melee": "1"}, {"melee": 1e300}]:
		var answer := _settle(world, _fell(world, junk))
		assert_eq([answer["error"], answer["writes"], answer["events"]], [AttackRules.ERR_BAD_BATTLE, [], []], "%s" % [junk])


## An attack and its guards stored before reinforcements defended a base.
func test_an_attack_from_before_garrisons_settles_as_it_did() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 4}
	world["bob"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin(world))
	world["attacks"]["setup"]["defender"].erase("garrison")
	world["ann"]["guard"]["attacking"].erase("reinforcements")
	world["bob"]["guard"]["lock"].erase("reinforcements")
	world = _json(world)
	var answer := _settle(world)
	assert_eq([answer["error"], answer["outcome"]["state"]], ["", AttackRules.SETTLED])
	assert_eq(answer["events"][0]["event"]["reinforcements"], {"melee": 4})
	assert_false((answer["events"][1]["event"] as Dictionary).has("reinforcements"))
	assert_eq(_value(answer, "base", "bob")["reinforcements"], {"melee": 4})


func test_units_on_an_attack_do_not_defend() -> void:
	var world := _world()
	world["cat"] = _player("cat", 500)
	world["bob"]["base"]["reinforcements"] = {"melee": 4}
	var out := _begin(world, "bob", "cat", "x1")
	assert_eq(_value(out, "guard", "bob")["attacking"], {"attack_id": "x1", "until": NOW + 70, "reinforcements": {"melee": 4}})
	_commit(world, out)
	var defended := func(at: int) -> Dictionary:
		return _begin(_json(world), "ann", "bob", "x2", at)["attack"]["setup"]["defender"].get("garrison", {})
	assert_eq(defended.call(NOW + 5), {}, "all of them are away")
	world["bob"]["base"]["reinforcements"] = {"melee": 6, "gunner": 1}
	assert_eq(defended.call(NOW + 5)["units"], {"gunner": 1, "melee": 2}, "those given since")
	assert_eq(defended.call(NOW + 69)["units"], {"gunner": 1, "melee": 2})
	assert_eq(defended.call(NOW + 70)["units"], {"gunner": 1, "melee": 6}, "once its time is up nothing can spend them")


func test_units_defending_do_not_attack() -> void:
	var world := _world()
	world["cat"] = _player("cat", 500)
	world["bob"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin(world))
	var attacks := func(at: int) -> Dictionary: return _begin(_json(world), "bob", "cat", "x2", at)
	var setup: Dictionary = attacks.call(NOW + 5)["attack"]["setup"]["attacker"]
	assert_eq([setup["army"], setup.has("reinforcements")], [{"melee": 12}, false])
	assert_false(_value(attacks.call(NOW + 5), "guard", "bob")["attacking"].has("reinforcements"))
	world["bob"]["base"]["reinforcements"] = {"melee": 5}
	assert_eq(attacks.call(NOW + 5)["attack"]["setup"]["attacker"]["reinforcements"], {"melee": 1}, "one given since")
	world["bob"]["base"]["reinforcements"] = {"melee": 4}
	world["bob"]["base"]["army"] = {}
	assert_eq(attacks.call(NOW + 69)["error"], AttackRules.ERR_NO_ARMY)
	assert_eq(AttackRules.check_begin(catalog, world["bob"]["base"], world["bob"]["guard"], world["cat"]["base"],
		world["cat"]["guard"], NOW + 69), AttackRules.ERR_NO_ARMY)
	assert_eq(attacks.call(NOW + 70)["attack"]["setup"]["attacker"]["army"], {"melee": 4}, "once the lock is over")


## Bob's own attack on cat and ann's on bob, begun and ended in every order and every way, a gift and the end of the
## attacks' time falling anywhere among them: no unit is ever in both battles, none is lost twice, and what is held at the
## end is what was given less what each battle took.
func test_every_order_of_two_settles_loses_a_unit_once() -> void:
	var stored := _world()
	stored["cat"] = _player("cat", 500)
	stored["bob"]["base"]["reinforcements"] = {"melee": 3, "gunner": 2}
	var orders: Array[Array] = []
	_orders(["begin out", "end out", "begin in", "end in", "gift", "wait"], [], orders)
	assert_eq(orders.size(), 180)
	var both := 0
	for order: Array in orders:
		for ends: Array in [["settled", "settled"], ["abandoned", "settled"], ["refused", "settled"], ["settled", "refused"]]:
			var what := "%s, %s" % [order, ends]
			var world := stored.duplicate(true)
			var at := NOW
			var held := {"melee": 3, "gunner": 2}
			var open := {}
			var spent := 0
			for step: String in order:
				at += 1
				match step:
					"wait":
						at += 70
					"gift":
						var state := BaseState.from_dict(catalog, world["bob"]["base"])
						assert_eq(state.apply({"op": "reinforced", "seq": state.online_seq + 1, "from": "dan", "units": {"melee": 2}}, at), "")
						world["bob"]["base"] = BaseSnapshot.stored_state(state, 9, "bob's")
						held["melee"] += 2
					"begin out", "begin in":
						var out := step == "begin out"
						var begun := _begin(world, "bob" if out else "ann", "cat" if out else "bob", step, at)
						assert_eq(begun["error"], "", what)
						_commit(world, begun)
						open[step] = begun["attack"]
						var other: Dictionary = open.get("begin in" if out else "begin out", {})
						for unit: String in held:
							var frozen := _frozen(open[step], out, unit)
							var elsewhere := 0
							if not other.is_empty() and at < int(other["expires_at"]):
								elsewhere = _frozen(other, not out, unit)
							assert_true(frozen + elsewhere <= held[unit], "%s: %d and %d of %d %s" % [what, frozen, elsewhere, held[unit], unit])
					"end out", "end in":
						var out := step == "end out"
						var attack: Dictionary = open["begin out" if out else "begin in"]
						var answer := _end(world, attack, ends[0 if out else 1], at)
						assert_eq(answer["error"], "", what)
						var named := {}
						for entry: Dictionary in answer["events"]:
							if entry["user_id"] == "bob":
								named = entry["event"].get("reinforcements", {})
						if answer["outcome"]["state"] == AttackRules.SETTLED:
							for unit: String in held:
								assert_eq(int(named.get(unit, 0)), _frozen(attack, out, unit), "%s: every %s in it, once" % [what, unit])
								held[unit] -= int(named.get(unit, 0))
							spent += 1
						else:
							assert_eq(named, {}, what)
						_commit(world, answer)
						open.erase("begin out" if out else "begin in")
				var left := {}
				for unit: String in held:
					if held[unit] > 0:
						left[unit] = held[unit]
				assert_eq(world["bob"]["base"]["reinforcements"], left, "%s, after %s" % [what, step])
			assert_eq([world["bob"]["guard"]["lock"], world["bob"]["guard"]["attacking"]], [{}, {}], what)
			both += 1 if spent == 2 else 0
	assert_true(both > 60, "%d in which both were fought" % both)


## Every order of `steps` in which nothing ends before it has begun.
func _orders(steps: Array, taken: Array, into: Array[Array]) -> void:
	if steps.is_empty():
		into.append(taken)
	for step: String in steps:
		if step.begins_with("end") and steps.has(step.replace("end", "begin")):
			continue
		_orders(steps.filter(func(other: String) -> bool: return other != step), taken + [step], into)


## How many of `unit` an attack has frozen of bob's reinforcements, who makes it (`out`) or is met with it.
func _frozen(attack: Dictionary, out: bool, unit: String) -> int:
	var setup: Dictionary = attack["setup"]
	return int((setup["attacker"].get("reinforcements", {}) if out else setup["defender"].get("garrison", {}).get("units", {})).get(unit, 0))


## Ends an attack: `settled`, with everybody deployed and every defender fallen, `refused` or `abandoned`.
func _end(world: Dictionary, attack: Dictionary, how: String, at: int) -> Dictionary:
	var mine: Dictionary = world[attack["attacker"]]
	var theirs: Dictionary = world[attack["defender"]]
	if how == "abandoned":
		return AttackRules.abandon(catalog, attack, mine["player"], theirs["player"], mine["guard"], theirs["guard"], at)
	var verified := {"result": {}, "matches": false, "refused": "bad_commands"}
	if how == "settled":
		verified = {"result": {"stars": 0, "destruction": 0, "ticks": 1, "hash": 1, "commands": [], "abilities_used": {}, "loot": {},
			"deployed": attack["setup"]["attacker"]["army"], "garrison_lost": attack["setup"]["defender"].get("garrison", {}).get("units", {})},
			"matches": true, "refused": ""}
	return AttackRules.settle(catalog, attack, verified, mine["player"], theirs["player"], mine["base"], theirs["base"],
		mine["guard"], theirs["guard"], at)


# --- In a war ------------------------------------------------------------------

## bob's base as a war froze it: nothing in its stores, `garrison` melee to defend it.
func _met(world: Dictionary, garrison: int = 0) -> Dictionary:
	var state := BaseState.from_dict(catalog, world["bob"]["base"])
	state.reinforcements["melee"] = garrison
	var met := WarRules.unstocked(catalog, BaseSnapshot.defender_of(state))
	if garrison > 0:
		met["garrison"] = BaseSnapshot.garrison_of(state, {})
	return met


func _begin_war(world: Dictionary, now: int = NOW, garrison: int = 0) -> Dictionary:
	return AttackRules.begin_war(catalog, world["ann"]["base"], world["ann"]["guard"], "bob", _met(world, garrison), "x1", 77, now,
		"rules-1", "w")


func _settle_war(world: Dictionary, verified: Dictionary, now: int = NOW + 20) -> Dictionary:
	return AttackRules.settle_war(catalog, world["attacks"], verified, world["ann"]["base"], world["ann"]["guard"], now)


## bob is shielded, online, under attack and out of ann's range, and holds units: none of it is asked or touched.
func test_a_wars_attack_leaves_the_defender_alone() -> void:
	var world := _world()
	world["bob"]["guard"].merge({"shield_until": NOW + 999, "last_seen": NOW, "lock": {"attacker": "cat", "attack_id": "x0", "until": NOW + 9}}, true)
	world["bob"]["base"]["reinforcements"] = {"melee": 3}
	var before := JSON.stringify(world)
	var answer := _begin_war(world, NOW, 3)
	assert_eq([answer["error"], _keys(answer)], ["", ["attacks/x1/", "guard/ann/ann"]])
	assert_eq(JSON.stringify(world), before, "the stored objects are not changed")
	var plain: Dictionary = _begin(_world())["attack"]
	assert_eq(answer["attack"]["war"], {"war_id": "w"})
	assert_eq(answer["attack"]["setup"]["attacker"], plain["setup"]["attacker"], "ann's side as in any attack")
	assert_eq([answer["attack"]["setup"]["seed"], answer["attack"]["expires_at"]], [77, NOW + 70])
	assert_eq(answer["attack"]["setup"]["defender"]["garrison"]["units"], {"melee": 3})
	_commit(world, answer)
	var settled := _settle_war(world, _verified(world))
	assert_eq([settled["error"], _keys(settled)], ["", ["attacks/x1/", "guard/ann/ann", "base/ann/ann"]], "no card, no log, nothing of bob's")
	assert_eq(settled["events"].size(), 1)


func test_a_wars_attack_moves_no_points_and_no_shield() -> void:
	var world := _world()
	_commit(world, _begin_war(world))
	assert_eq(world["ann"]["guard"]["shield_until"], NOW + 200, "ann's own stands")
	assert_eq(world["ann"]["guard"]["attacking"], {"attack_id": "x1", "until": NOW + 70})
	var answer := _settle_war(world, _verified(world))
	var outcome: Dictionary = answer["outcome"]
	assert_eq([outcome["points"], outcome["loot"], outcome["bonus"], outcome["state"]], [0, {}, {}, "settled"])
	assert_true(outcome["destruction"] > 0, "a battle all the same")
	_commit(world, answer)
	assert_eq([world["ann"]["guard"]["attacking"], world["ann"]["guard"]["shield_until"]], [{}, NOW + 200])


func test_a_wars_attack_spends_the_army_and_the_lent() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 4}
	_commit(world, _begin_war(world))
	assert_eq(world["attacks"]["setup"]["attacker"]["army"]["melee"], 16)
	assert_eq(world["ann"]["guard"]["attacking"]["reinforcements"], {"melee": 4})
	var answer := _settle_war(world, _verified(world))
	assert_eq(answer["events"], [{"user_id": "ann", "event": {"op": "attack_settled", "seq": 1, "attack_id": "x1",
		"deployed": {"melee": 10}, "abilities_used": {"swarm": 1}, "loot": {}, "reinforcements": {"melee": 4}}}])
	_commit(world, answer)
	var base: Dictionary = world["ann"]["base"]
	assert_eq([base["army"]["melee"], base["reinforcements"], base["abilities"]["stock"]["swarm"], base["resources"]["metal"]], [6, {}, 1, 300])


func test_units_defending_do_not_go_to_war() -> void:
	var world := _world()
	world["ann"]["base"]["reinforcements"] = {"melee": 4}
	world["ann"]["guard"]["lock"] = {"attacker": "cat", "attack_id": "x0", "until": NOW + 5, "reinforcements": {"melee": 3}}
	assert_eq(_begin_war(world)["attack"]["setup"]["attacker"]["reinforcements"], {"melee": 1})
	assert_eq(_begin_war(world, NOW + 5)["attack"]["setup"]["attacker"]["reinforcements"], {"melee": 4})


func test_every_refusal_of_a_wars_attack() -> void:
	var cases := {
		"attack_open": func(world: Dictionary) -> void: world["ann"]["guard"]["attacking"] = {"attack_id": "x0", "until": NOW + 1},
		"no_army": func(world: Dictionary) -> void: world["ann"]["base"]["army"] = {},
		"wrong_player": func(world: Dictionary) -> void: world["ann"]["base"]["online"]["account"] = "cat",
		"own_base": func(world: Dictionary) -> void:
			world["ann"]["base"]["online"]["account"] = "bob"
			world["ann"]["guard"]["user_id"] = "bob",
	}
	for code: String in cases:
		var world := _world()
		cases[code].call(world)
		assert_eq(_begin_war(world), {"error": code, "writes": [], "events": [], "attack": {}}, code)


func test_a_wars_attack_settles_once() -> void:
	for how: String in ["settled", "refused", "late", "expired", "abandoned"]:
		var world := _world()
		_commit(world, _begin_war(world))
		var verified := _verified(world)
		assert_eq(AttackRules.expire_war(world["attacks"], world["ann"]["guard"], NOW + 69)["error"], "not_expired")
		assert_eq(_settle_war(world, verified.merged({"result": {}}, true))["error"], "bad_battle")
		var first: Dictionary
		match how:
			"settled": first = _settle_war(world, verified)
			"refused": first = _settle_war(world, {"result": {}, "matches": false, "refused": "bad_commands"})
			"late": first = _settle_war(world, verified, NOW + 70)
			"expired": first = AttackRules.expire_war(world["attacks"], world["ann"]["guard"], NOW + 70)
			"abandoned": first = AttackRules.abandon_war(world["attacks"], world["ann"]["guard"])
		assert_eq(first["error"], "", how)
		assert_eq(first["events"].size(), 1 if how == "settled" else 0, "%s: a battle never fought spends nothing" % how)
		_commit(world, _json(first))
		assert_eq(world["ann"]["guard"]["attacking"], {}, how)
		for again: Dictionary in [_settle_war(world, verified), AttackRules.expire_war(world["attacks"], world["ann"]["guard"], NOW + 999),
				AttackRules.abandon_war(world["attacks"], world["ann"]["guard"])]:
			assert_eq(again, first.merged({"writes": []}, true), "%s, asked again" % how)


# --- Helpers -------------------------------------------------------------------

## The stored objects of two players, ann who attacks and bob who is attacked, both at 500 points:
## {user id: {"base", "player", "guard"}}.
func _world() -> Dictionary:
	var world := {"ann": _player("ann", 500), "bob": _player("bob", 500)}
	world["ann"]["guard"]["shield_until"] = NOW + 200
	world["bob"]["base"]["online"]["seq"] = 4
	world["bob"]["base"]["seq"] = 4
	return world


## A base saved at NOW - 60 with 12 melee at level 2, two swarms at level 2 and 300 metal and 400
## crystal; bob's has 740 metal, and an extractor that is done at NOW - 60 and makes one a second.
func _player(id: String, points: int) -> Dictionary:
	var state := BaseState.create_new(catalog, NOW - 200)
	state.apply({"op": "link", "account": id, "seq": 0}, NOW - 200)
	state.apply({"op": "place", "type": "hangar", "cell": [0, 3]}, NOW - 200)
	if id == "bob":
		state.apply({"op": "place", "type": "extractor", "cell": [8, 8]}, NOW - 120)
	state.advance_to(NOW - 60)
	state.resources = {"metal": 740 if id == "bob" else 300, "crystal": 400, "antimatter": 0}
	state.army["melee"] = 12
	state.unit_levels["melee"] = 2
	state.ability_stock["swarm"] = 2
	state.ability_levels["swarm"] = 2
	return {
		"base": BaseSnapshot.stored_state(state, 3, id + "'s"),
		"player": BaseSnapshot.card_of(state, id, id.to_upper(), points),
		"guard": {"user_id": id, "shield_until": 0, "last_seen": 0, "device": id + "'s", "lock": {}, "attacking": {}},
	}


func _set_cc(player: Dictionary, level: int) -> void:
	player["base"]["buildings"][0]["level"] = level
	player["base"]["buildings"][0]["target_level"] = level


func _begin(world: Dictionary, attacker: String = "ann", defender: String = "bob", id: String = "x1",
		now: int = NOW) -> Dictionary:
	return AttackRules.begin(catalog, world[attacker]["base"], world[attacker]["guard"], world[defender]["base"],
		world[defender]["guard"], id, 77, now, "rules-1")


func _refuses(code: String, change: Callable) -> void:
	var world := _world()
	change.call(world)
	assert_eq(_begin(world), {"error": code, "writes": [], "events": [], "attack": {}}, code)
	assert_eq(AttackRules.check_begin(catalog, world["ann"]["base"], world["ann"]["guard"], world["bob"]["base"],
		world["bob"]["guard"], NOW), code, "check: %s" % code)


## What the server's run of ann's attack gives: ten melee and a swarm, unless `commands` says.
func _verified(world: Dictionary, commands: Array = []) -> Dictionary:
	var setup: Dictionary = (world["attacks"] as Dictionary)["setup"].duplicate(true)
	if commands.is_empty():
		for i: int in 10:
			commands.append(Fixtures.deploy(0, "melee", 6, 6))
		commands.append({"op": "ability", "tick": 20, "ability": "swarm", "cell": [6, 6]})
	setup["commands"] = commands
	var result := BattleSim.run(catalog, setup)
	assert_false(result.is_empty(), "the frozen setup runs")
	return {"result": result, "matches": true, "refused": ""}


## The same with `lost` for the defenders that fell in it, whatever it is.
func _fell(world: Dictionary, lost: Variant) -> Dictionary:
	var verified := _verified(world)
	verified["result"]["garrison_lost"] = lost
	return verified


func _loot(world: Dictionary) -> Dictionary:
	return _verified(world)["result"]["loot"]


func _settle(world: Dictionary, verified: Dictionary = {}, now: int = NOW + 20) -> Dictionary:
	return AttackRules.settle(catalog, world["attacks"], _verified(world) if verified.is_empty() else verified,
		world["ann"]["player"], world["bob"]["player"], world["ann"]["base"], world["bob"]["base"],
		world["ann"]["guard"], world["bob"]["guard"], now)


## Expires the last attack ann began, whoever has begun one since.
func _expire(world: Dictionary, now: int) -> Dictionary:
	return AttackRules.expire(catalog, world["ann's attack"], world["ann"]["player"], world["bob"]["player"],
		world["ann"]["guard"], world["bob"]["guard"], now)


## Stores an answer's writes, as a host does; "attacks" holds the last attack written.
func _commit(world: Dictionary, answer: Dictionary) -> void:
	for write: Dictionary in answer["writes"]:
		var user := str(write["user_id"])
		if write["collection"] == AttackRules.ATTACKS:
			world["attacks"] = write["value"]
			if write["value"]["attacker"] == "ann":
				world["ann's attack"] = write["value"]
		elif write["collection"] != AttackRules.BATTLE_LOG:
			world[user][write["collection"]] = write["value"]


func _keys(answer: Dictionary) -> Array:
	var keys := []
	for write: Dictionary in answer["writes"]:
		keys.append("%s/%s/%s" % [write["collection"], write["key"], write["user_id"]])
	return keys


func _value(answer: Dictionary, collection: String, user: String = "") -> Dictionary:
	for write: Dictionary in answer["writes"]:
		if write["collection"] == collection and write["user_id"] == user:
			return write["value"]
	return {}


func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))
