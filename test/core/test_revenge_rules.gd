extends TestCase
## When an attack may be avenged (docs/reference/online-rules.md, **Revenge**), on the fixture's online rules: for
## 6000 s. Bob attacked ann, and she takes her revenge.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 10000

var catalog: Catalog


func before_each() -> void:
	catalog = Fixtures.online_catalog()


func test_a_defense_can_be_avenged_until_its_time_is_up() -> void:
	assert_eq(RevengeRules.check(catalog, _defense(), "bob", NOW), "")
	assert_eq(RevengeRules.check(catalog, _defense(), "bob", NOW + 5999), "")
	assert_eq(RevengeRules.check(catalog, _defense(), "bob", NOW + 6000), RevengeRules.ERR_OVER)
	assert_eq(RevengeRules.check(catalog, _defense(), "bob", NOW - 50), "", "a clock set back since")
	for stars: int in 4:
		assert_eq(RevengeRules.check(catalog, _defense({"stars": stars}), "bob", NOW), "", "whatever it cost")


func test_what_is_no_right_to_a_revenge() -> void:
	assert_eq(RevengeRules.check(catalog, {}, "bob", NOW), RevengeRules.ERR_NO_DEFENSE)
	assert_eq(RevengeRules.check(catalog, _defense(), "cat", NOW), RevengeRules.ERR_NO_DEFENSE)
	assert_eq(RevengeRules.check(catalog, _defense({"opponent": ""}), "", NOW), RevengeRules.ERR_NO_DEFENSE)
	assert_eq(RevengeRules.check(catalog, _defense({"side": "attack"}), "bob", NOW), RevengeRules.ERR_NO_DEFENSE)
	assert_eq(RevengeRules.check(catalog, _defense({"revenge": true}), "bob", NOW), RevengeRules.ERR_ANSWERED)
	assert_eq(RevengeRules.check(catalog, _defense({"revenged": "x9"}), "bob", NOW), RevengeRules.ERR_TAKEN)
	for part: String in ["attack_id", "side", "opponent", "at"]:
		var without := _defense()
		without.erase(part)
		assert_eq(RevengeRules.check(catalog, without, "bob", NOW), RevengeRules.ERR_NO_DEFENSE, "no " + part)
		for junk: Variant in [null, 1.5, -1, 1e300, true, [], {}]:
			assert_eq(RevengeRules.check(catalog, _defense({part: junk}), "bob", NOW), RevengeRules.ERR_NO_DEFENSE, "%s %s" % [part, junk])


func test_a_revenge_is_used_up_as_it_begins() -> void:
	var world := _world()
	var row := _defense()
	var before := JSON.stringify([world, row])
	var plain := _begin(world, {})
	var answer := _begin(world, row)
	assert_eq(answer["error"], "")
	assert_eq(JSON.stringify([world, row]), before, "nothing given is changed")
	assert_eq(answer["attack"]["revenge_of"], "x1")
	assert_eq((answer["writes"] as Array).size(), 4)
	assert_eq(answer["writes"][3], {"collection": "battle_log", "key": "x1", "user_id": "ann",
		"value": _defense({"revenged": "x2"})})
	assert_eq(RevengeRules.check(catalog, answer["writes"][3]["value"], "bob", NOW), RevengeRules.ERR_TAKEN)
	# But for that it is the attack it would have been.
	assert_eq(JSON.stringify(answer["writes"].slice(1, 3)), JSON.stringify(plain["writes"].slice(1)))
	assert_eq(answer["attack"]["setup"], plain["attack"]["setup"])
	assert_false(plain["attack"].has("revenge_of"))
	assert_eq(JSON.stringify(_begin(JSON.parse_string(JSON.stringify(world)), JSON.parse_string(JSON.stringify(row)))),
		JSON.stringify(answer), "the same from JSON")


func test_a_refused_beginning_leaves_the_revenge() -> void:
	var cases := {
		Matchmaking.ERR_SHIELDED: func(world: Dictionary) -> void: world["bob"]["guard"]["shield_until"] = NOW + 1,
		Matchmaking.ERR_LOCKED: func(world: Dictionary) -> void:
			world["bob"]["guard"]["lock"] = {"attacker": "cat", "attack_id": "x0", "until": NOW + 1},
		Matchmaking.ERR_SEEN: func(world: Dictionary) -> void: world["bob"]["guard"]["last_seen"] = NOW,
		AttackRules.ERR_ATTACKING: func(world: Dictionary) -> void:
			world["ann"]["guard"]["attacking"] = {"attack_id": "x0", "until": NOW + 1},
		AttackRules.ERR_NO_ARMY: func(world: Dictionary) -> void: world["ann"]["base"]["army"] = {},
	}
	for code: String in cases:
		var world := _world()
		cases[code].call(world)
		assert_eq(_begin(world, _defense()), {"error": code, "writes": [], "events": [], "attack": {}}, code)
	for row: Dictionary in [_defense({"revenged": "x9"}), _defense({"revenge": true}), _defense({"at": NOW - 6000}), _defense({"opponent": "cat"})]:
		var answer := _begin(_world(), row)
		assert_eq([answer["error"], answer["writes"]], [RevengeRules.check(catalog, row, "bob", NOW), []])
		assert_true(answer["error"] != "")


func test_a_revenge_cannot_be_avenged() -> void:
	var world := _world()
	var answer := _begin(world, _defense())
	var guards := {}
	for write: Dictionary in answer["writes"]:
		if write["collection"] == "guard":
			guards[write["user_id"]] = write["value"]
	var closed := AttackRules.expire(catalog, answer["attack"], world["ann"]["player"], world["bob"]["player"], guards["ann"],
		guards["bob"], NOW + 70)
	var rows: Array = closed["writes"].filter(func(write: Dictionary) -> bool: return write["collection"] == "battle_log")
	assert_eq(rows.map(func(write: Dictionary) -> Variant: return write["value"].get("revenge")), [true, true])
	assert_eq(RevengeRules.check(catalog, rows[1]["value"], "ann", NOW + 80), RevengeRules.ERR_ANSWERED)


# --- Helpers ---------------------------------------------------------------------

## Ann's row of bob's attack on her.
func _defense(change: Dictionary = {}) -> Dictionary:
	return {"attack_id": "x1", "side": "defense", "opponent": "bob", "opponent_name": "BOB", "stars": 1, "destruction": 50,
		"loot": {"metal": 5}, "bonus": {}, "points": -12, "battle_rules": "rules-1", "at": NOW}.merged(change, true)


func _world() -> Dictionary:
	var world := {}
	for id: String in ["ann", "bob"]:
		var state := BaseState.create_new(catalog, NOW - 200)
		state.apply({"op": "link", "account": id, "seq": 0}, NOW - 200)
		state.apply({"op": "place", "type": "hangar", "cell": [0, 3]}, NOW - 200)
		state.advance_to(NOW)
		state.army["melee"] = 5
		world[id] = {"base": BaseSnapshot.stored_state(state, 1, id), "player": BaseSnapshot.card_of(state, id, id.to_upper(), 500),
			"guard": AttackRules.new_guard(catalog, id, id, NOW - 5000)}
		world[id]["guard"]["shield_until"] = 0
	return world


func _begin(world: Dictionary, row: Dictionary) -> Dictionary:
	return AttackRules.begin(catalog, world["ann"]["base"], world["ann"]["guard"], world["bob"]["base"], world["bob"]["guard"],
		"x2", 7, NOW, "rules-1", row)
