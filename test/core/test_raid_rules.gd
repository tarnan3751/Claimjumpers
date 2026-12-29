extends TestCase
## The raids of simulated players on one who is away (docs/reference/online-rules.md, **Raids by simulated
## players**), on the fixture's online rules: a battle of 60 s, a raid 300 s after the player was seen or
## the last raid ended and up to 50 s later, three an absence, a shield of 100 to 300 s by stars.

const World := preload("res://test/support/online_world.gd")
const Fixtures := preload("res://test/support/fixtures.gd")
const FROM := 10_000

var catalog: Catalog


func before_each() -> void:
	catalog = World.online_catalog()


func _guard(change: Dictionary = {}) -> Dictionary:
	return {"user_id": "ann", "shield_until": 0, "last_seen": FROM, "device": "d", "lock": {}, "attacking": {}}.merged(change, true)


func _away(change: Dictionary = {}) -> Dictionary:
	return {"user_id": "ann", "from": FROM, "to": FROM + 100_000, "fought": 0, "ended_at": 0}.merged(change, true)


func test_an_absence_is_one_a_raid_fits_in() -> void:
	assert_eq(RaidRules.absence(catalog, _guard(), FROM + 359), {}, "the wait and a battle are 360 s")
	assert_eq(RaidRules.absence(catalog, _guard(), FROM + 360),
		{"user_id": "ann", "from": FROM, "to": FROM + 360, "fought": 0, "ended_at": 0})
	assert_eq(RaidRules.absence(catalog, _guard(), FROM - 5), {}, "a clock set back")


func test_when_a_raid_falls() -> void:
	var times := {}
	for seed_value: int in 500:
		var first := RaidRules.falls_at(catalog, _away(), _guard(), FROM, seed_value)
		assert_true(first >= FROM + 300 and first <= FROM + 350, "the first")
		times[first] = true
		assert_eq(RaidRules.falls_at(catalog, _away(), _guard({"shield_until": FROM + 5000}), FROM, seed_value), first + 4700,
			"once the shield has run out, as much later")
		assert_eq(RaidRules.falls_at(catalog, _away({"fought": 1, "ended_at": FROM + 1000}), _guard(), FROM, seed_value),
			first + 1000, "the next, after a raid that earned no shield")
		assert_eq(RaidRules.falls_at(catalog, _away(), _guard(), FROM + 700, seed_value), first + 400,
			"not before the time the base is at")
		assert_eq(RaidRules.falls_at(catalog, _away({"to": first + 60}), _guard(), FROM, seed_value), first, "just in time")
		assert_eq(RaidRules.falls_at(catalog, _away({"to": first + 59}), _guard(), FROM, seed_value), RaidRules.NEVER,
			"its battle would not be over")
	assert_eq(times.size(), 51, "every second of the spread")
	assert_true(RaidRules.falls_at(catalog, _away({"fought": 2, "ended_at": FROM + 9}), _guard(), FROM, 1) > 0, "a third")
	assert_eq(RaidRules.falls_at(catalog, _away({"fought": 3, "ended_at": FROM + 9}), _guard(), FROM, 1), RaidRules.NEVER)
	assert_eq(RaidRules.falls_at(catalog, _away(), _guard({"shield_until": FROM + 100_000}), FROM, 1), RaidRules.NEVER, "shielded")
	var lock := {"attacker": "bob", "attack_id": "x", "until": FROM + 100_001}
	assert_eq(RaidRules.falls_at(catalog, _away(), _guard({"lock": lock}), FROM, 1), RaidRules.NEVER, "an attack open")
	lock["until"] = FROM + 100_000
	assert_true(RaidRules.falls_at(catalog, _away(), _guard({"lock": lock}), FROM, 1) > 0, "one that is over")
	var plain := Fixtures.online_catalog(func(online: Dictionary) -> void: online["raids"]["per_absence"] = 0)
	assert_eq(RaidRules.falls_at(plain, _away(), _guard(), FROM, 1), RaidRules.NEVER, "none at all")


func test_json_changes_no_time() -> void:
	for seed_value: int in 20:
		assert_eq(RaidRules.falls_at(catalog, _json(_away()), _json(_guard({"shield_until": FROM + 307})), FROM, seed_value),
			RaidRules.falls_at(catalog, _away(), _guard({"shield_until": FROM + 307}), FROM, seed_value))


static func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))


func test_an_army_fits_its_command_center() -> void:
	var drawn := {}
	for cc: int in range(1, catalog.max_cc_level() + 1):
		# The fixture's housing: one Hangar, two from Command Center 4, 10 more a level from 20.
		var room := (1 if cc < 4 else 2) * (10 + 10 * cc)
		for seed_value: int in 60:
			var made := RaidRules.army_of(catalog, cc, seed_value)
			assert_eq(JSON.stringify(RaidRules.army_of(catalog, cc, seed_value)), JSON.stringify(made), "the same again")
			var housed := 0
			for unit: String in made["army"]:
				housed += made["army"][unit] * catalog.unit_housing(unit)
				drawn[unit] = true
				if cc == 1:
					assert_eq(made["unit_levels"][unit], 1, "no Research Lab")
			assert_eq(made["army"].size(), 2)
			assert_eq(made["unit_levels"].size(), 2)
			assert_true(housed >= room / 2 - 4 and housed <= room, "%d housed of %d" % [housed, room])
			assert_true(cc > 1 or not made["army"].has("walker"), "needs an academy of level 2")
			if made["unit_levels"].has("flyer"):
				assert_eq(made["unit_levels"]["flyer"], 1 if cc < 3 else 2, "the lab's level 2 comes at Command Center 3")
	assert_eq(drawn.size(), catalog.unit_types().size(), "every type is brought by somebody")


## Two bases of Command Center 1, ann's with loot in it.
func _players() -> Array[Dictionary]:
	var players: Array[Dictionary] = []
	for user: String in ["sim", "ann"]:
		var state := World.base(catalog, FROM - 100_000)
		state.army["melee"] = 0 if user == "sim" else 10
		state.apply({"op": "link", "account": user, "seq": 4}, state.now)
		players.append({"base": BaseSnapshot.stored_state(state, 3, "device"), "player": BaseSnapshot.card_of(state, user, user, 500),
			"guard": _guard({"user_id": user, "last_seen": FROM + 50_000})})
	return players


func test_a_raid_is_an_attack_from_beginning_to_settled() -> void:
	for seed_value: int in 12:
		var players := _players()
		var before := JSON.stringify(players)
		var at := FROM + 200
		var answer := RaidRules.raid(catalog, players[0], players[1], _away(), "x1", 77, seed_value, at, "rules-1")
		assert_eq(answer["error"], "")
		assert_eq(JSON.stringify(players), before, "the stored objects are not changed")
		var again := _players()
		assert_eq(JSON.stringify(RaidRules.raid(catalog, _json(again[0]), _json(again[1]), _json(_away()), "x1", 77, seed_value, at,
			"rules-1")), JSON.stringify(answer), "the same after JSON")
		var writes := {}
		for write: Dictionary in answer["writes"]:
			writes["%s/%s" % [write["collection"], write["user_id"]]] = write["value"]
		var attack: Dictionary = writes["attacks/"]
		assert_eq([attack["attacker"], attack["defender"], attack["state"], attack["battle_rules"], attack["begun_at"]],
			["sim", "ann", AttackRules.SETTLED, "rules-1", at])
		assert_eq(attack["setup"]["seed"], 77)
		assert_true(answer["ended_at"] > at and answer["ended_at"] <= at + 60, "over with its battle")
		var setup: Dictionary = attack["setup"].merged({"commands": attack["commands"]}, true)
		assert_true(BattleVerify.run(catalog, setup, attack["result"])["matches"], "the battle kept is the one fought")
		var guard: Dictionary = writes["guard/ann"]
		assert_eq([guard["lock"], guard["last_seen"]], [{}, FROM + 50_000], "nothing left open, and last seen when they were")
		assert_eq(writes["guard/sim"]["attacking"], {})
		assert_eq(guard["shield_until"], 0 if answer["outcome"]["stars"] == 0
			else answer["ended_at"] + ShieldRules.shield_after(catalog, answer["outcome"]["stars"]))
		assert_eq(writes["player/ann"]["points"] + writes["player/sim"]["points"], 1000)
		assert_eq(writes["base/ann"]["online"]["seq"], 5)
		var loss: Dictionary = answer["events"][1]
		assert_eq([loss["user_id"], loss["event"]["op"], loss["event"]["seq"]], ["ann", "defense_loss", 5])
		assert_eq(writes["battle_log/ann"]["side"], "defense")


## The target's reinforcements fight the raid, and those the battle says fell are gone from the base, the same however
## the objects came.
func test_a_raid_meets_the_garrison_and_takes_the_fallen() -> void:
	var fell := 0
	for seed_value: int in 12:
		var players := _players()
		players[1]["base"]["reinforcements"] = {"melee": 6, "gunner": 3}
		var at := FROM + 200
		var answer := RaidRules.raid(catalog, players[0], players[1], _away(), "x1", 77, seed_value, at, "rules-1")
		assert_eq(answer["error"], "")
		assert_eq(JSON.stringify(RaidRules.raid(catalog, _json(players[0]), _json(players[1]), _json(_away()), "x1", 77, seed_value, at,
			"rules-1")), JSON.stringify(answer), "the same after JSON")
		var writes := {}
		for write: Dictionary in answer["writes"]:
			writes["%s/%s" % [write["collection"], write["user_id"]]] = write["value"]
		var attack: Dictionary = writes["attacks/"]
		assert_eq(attack["setup"]["defender"]["garrison"], {"units": {"gunner": 3, "melee": 6}, "unit_levels": {"gunner": 1, "melee": 1}})
		assert_false((attack["setup"]["attacker"] as Dictionary).has("reinforcements"))
		var setup: Dictionary = attack["setup"].merged({"commands": attack["commands"]}, true)
		assert_true(BattleVerify.run(catalog, setup, attack["result"])["matches"], "and its replay is real")
		var lost: Dictionary = attack["result"]["garrison_lost"]
		var left := {}
		for unit: String in ["melee", "gunner"]:
			var count: int = players[1]["base"]["reinforcements"][unit] - lost.get(unit, 0)
			if count > 0:
				left[unit] = count
			fell += lost.get(unit, 0)
		assert_eq(writes["base/ann"]["reinforcements"], left)
		assert_eq(answer["events"][1]["event"].get("reinforcements", {}), lost)
		assert_eq(writes["battle_log/ann"].get("reinforcements", {}), lost)
		assert_eq([writes["base/sim"]["reinforcements"], writes["battle_log/sim"].has("reinforcements")], [{}, false])
		assert_eq(writes["guard/ann"]["lock"], {})
	assert_true(fell > 0, "somebody fell")
	# Those out on an attack of the target's own are not at home.
	var away := _players()
	away[1]["base"]["reinforcements"] = {"melee": 6}
	away[1]["guard"]["attacking"] = {"attack_id": "x0", "until": FROM + 300, "reinforcements": {"melee": 4}}
	var met := RaidRules.raid(catalog, away[0], away[1], _away(), "x1", 77, 1, FROM + 200, "")
	assert_eq(met["writes"][0]["value"]["setup"]["defender"]["garrison"]["units"], {"melee": 2})


func test_a_raid_the_rules_refuse_changes_nothing() -> void:
	var players := _players()
	players[1]["guard"]["shield_until"] = FROM + 300
	var refused := RaidRules.raid(catalog, players[0], players[1], _away(), "x1", 77, 1, FROM + 200, "")
	assert_eq([refused["error"], refused["writes"], refused["events"]], [Matchmaking.ERR_SHIELDED, [], []])


func test_a_raid_at_once_minds_no_shield_and_shortens_none() -> void:
	var players := _players()
	var now := FROM + 50_000
	players[1]["guard"]["shield_until"] = now + 5000
	var answer := RaidRules.raid_now(catalog, players[0], players[1], "x1", 77, 1, now, "")
	assert_eq([answer["error"], answer["ended_at"]], ["", now])
	for write: Dictionary in answer["writes"]:
		if write["collection"] == "guard" and write["user_id"] == "ann":
			assert_eq([write["value"]["shield_until"], write["value"]["last_seen"]], [now + 5000, now])
	players[1]["guard"]["lock"] = {"attacker": "bob", "attack_id": "x", "until": now + 1}
	assert_eq(RaidRules.raid_now(catalog, players[0], players[1], "x1", 77, 1, now, "")["error"], Matchmaking.ERR_LOCKED)
