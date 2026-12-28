extends TestCase
## Verifying a battle by running it again: the run's result standing over the claim, the refusals,
## a JSON round trip, a list of commands cut short, and a run on a worker thread.

const Fixtures := preload("res://test/support/fixtures.gd")

var _catalog: Catalog


func before_each() -> void:
	_catalog = Fixtures.battle_catalog()


func test_an_honest_claim_matches() -> void:
	var setup := _setup()
	var result := BattleSim.run(_catalog, setup)
	assert_true(result["destruction"] > 0 and result["loot"]["metal"] > 0, "the battle did something")
	assert_eq(BattleVerify.run(_catalog, setup, result), {"result": result, "matches": true, "refused": ""})


func test_a_differing_claim_is_reported_and_the_run_stands() -> void:
	var setup := _setup()
	var result := BattleSim.run(_catalog, setup)
	var lies := {"hash": 7, "loot": {"antimatter": 0, "crystal": 9999, "metal": 9999}, "stars": 1,
		"destruction": 10, "ticks": 1, "deployed": {"melee": 1}}
	assert_eq(lies.keys(), BattleVerify.CLAIMED)
	for key: String in lies:
		var claimed := result.duplicate(true)
		claimed[key] = lies[key]
		assert_eq(BattleVerify.run(_catalog, setup, claimed), {"result": result, "matches": false, "refused": ""}, key)
		claimed.erase(key)
		assert_false(BattleVerify.run(_catalog, setup, claimed)["matches"], key + " left out")
	assert_eq(BattleVerify.run(_catalog, setup, {"stars": "three", "loot": 5})["result"], result, "a claim of nonsense")


func test_a_json_round_trip_gives_the_same_answer() -> void:
	var setup := _setup()
	var result := BattleSim.run(_catalog, setup)
	var sent: Dictionary = JSON.parse_string(JSON.stringify(setup))
	var claimed: Dictionary = JSON.parse_string(JSON.stringify(result))
	assert_eq(typeof(sent["commands"][0]["tick"]), TYPE_FLOAT)
	var before := sent.duplicate(true)
	var answer := BattleVerify.run(_catalog, sent, claimed)
	assert_eq(answer, {"result": result, "matches": true, "refused": ""})
	assert_eq(JSON.stringify(answer["result"]), JSON.stringify(result), "the same text")
	assert_eq(sent, before, "the setup is left as it was")
	# A refusal is the same too.
	setup["commands"][0]["cell"] = [9, 9]
	sent = JSON.parse_string(JSON.stringify(setup))
	assert_eq(BattleVerify.run(_catalog, sent, claimed), BattleVerify.run(_catalog, setup, result))


func test_commands_cut_short_run_to_the_timer() -> void:
	# The game was closed after the first command: the melee fights on alone until the timer, since
	# units are left to deploy.
	var setup := _setup()
	var whole := BattleSim.run(_catalog, setup)
	setup["commands"] = setup["commands"].slice(0, 1)
	var answer := BattleVerify.run(_catalog, setup, whole)
	assert_eq(answer["refused"], "")
	assert_eq(answer["result"]["ticks"], 1200)
	assert_eq(answer["result"]["deployed"], {"melee": 1})
	assert_false(answer["matches"])
	setup["commands"] = []
	assert_eq(BattleVerify.run(_catalog, setup, {})["result"]["ticks"], 1200, "none at all")


func test_malformed_commands_are_refused() -> void:
	for commands: Variant in [null, {}, "none", [5], [{"op": "surrender"}], [{"op": "surrender", "tick": -1}],
			[{"op": "surrender", "tick": 1.5}], [{"op": "surrender", "tick": "1"}],
			[Fixtures.deploy(5, "melee", 0, 0), Fixtures.deploy(4, "melee", 0, 0)]]:
		_check_refused(commands, BattleVerify.ERR_BAD_COMMANDS)


func test_a_setup_the_sim_refuses_is_refused() -> void:
	var changes := {
		"an unknown unit": func(setup: Dictionary) -> void: setup["attacker"]["army"]["ghost"] = 1,
		"too many units": func(setup: Dictionary) -> void:
			setup["attacker"]["army"]["melee"] = BattleSim.MAX_UNITS + 1,
		"too many abilities": func(setup: Dictionary) -> void:
			setup["attacker"]["abilities"]["burst"] = BattleSim.MAX_ABILITIES + 1,
		"half a unit": func(setup: Dictionary) -> void: setup["attacker"]["army"]["melee"] = 1.5,
		"no attacker": func(setup: Dictionary) -> void: setup["attacker"] = 3,
		"a building off the field": func(setup: Dictionary) -> void:
			setup["defender"]["buildings"][0]["cell"] = [19, 19],
	}
	for name: String in changes:
		var setup := _setup()
		changes[name].call(setup)
		assert_eq(BattleVerify.run(_catalog, setup, {}), _refusal(BattleVerify.ERR_BAD_SETUP), name)


func test_deep_nesting_is_handled_on_a_worker_thread() -> void:
	# Converted recursively, 350 levels overflow a worker's stack and end the process.
	var result := BattleSim.run(_catalog, _setup())
	for depth: int in [350, 600, 1000]:
		var deep: Variant = JSON.parse_string("[".repeat(depth) + "]".repeat(depth))
		assert_eq(typeof(deep), TYPE_ARRAY, "%d deep parses" % depth)
		var setup := _setup()
		setup["junk"] = deep
		assert_eq(_verify_on_a_worker(setup, result), _refusal(BattleVerify.ERR_BAD_SETUP), "%d in the setup" % depth)
		var claimed := result.duplicate(true)
		claimed["loot"] = deep
		assert_eq(_verify_on_a_worker(_setup(), claimed), {"result": result, "matches": false, "refused": ""},
			"%d in the claim" % depth)
		claimed = result.duplicate(true)
		claimed["junk"] = deep
		assert_eq(_verify_on_a_worker(_setup(), claimed), {"result": result, "matches": true, "refused": ""},
			"%d in a part of the claim that is not read" % depth)


func test_the_depth_allowed() -> void:
	# The setup is one level, the junk under it the rest.
	var result := BattleSim.run(_catalog, _setup())
	var setup := _setup()
	var room := BattleVerify.MAX_DEPTH - 1
	setup["junk"] = JSON.parse_string("[".repeat(room) + "]".repeat(room))
	assert_true(BattleVerify.run(_catalog, setup, result)["matches"])
	setup["junk"] = [setup["junk"]]
	assert_eq(BattleVerify.run(_catalog, setup, result), _refusal(BattleVerify.ERR_BAD_SETUP))


func test_numbers_out_of_range_are_refused() -> void:
	var result := BattleSim.run(_catalog, _setup())
	var setup := _setup()
	for number: Variant in [BattleVerify.MAX_NUMBER, -BattleVerify.MAX_NUMBER, float(BattleVerify.MAX_NUMBER)]:
		setup["junk"] = {"n": number}
		assert_true(BattleVerify.run(_catalog, setup, result)["matches"], "%s is in range" % number)
	for number: Variant in [INF, -INF, NAN, 1e300, -1e300, BattleVerify.MAX_NUMBER + 1, -BattleVerify.MAX_NUMBER - 1,
			9223372036854775807, -9223372036854775807 - 1]:
		setup = _setup()
		setup["attacker"]["unit_levels"] = {"melee": number}
		assert_eq(BattleVerify.run(_catalog, setup, result), _refusal(BattleVerify.ERR_BAD_SETUP), str(number))
		var claimed := result.duplicate(true)
		claimed["ticks"] = number
		assert_eq(BattleVerify.run(_catalog, _setup(), claimed), {"result": result, "matches": false, "refused": ""},
			"%s claimed" % number)


func test_the_largest_number_gets_one_answer_in_ints_and_in_json() -> void:
	# 2^53 + 1 comes back from JSON as 2^53, so the limit is below both.
	for over: int in 4:
		var setup := _setup()
		setup["seed"] = BattleVerify.MAX_NUMBER + over
		var sent: Dictionary = JSON.parse_string(JSON.stringify(setup))
		var answer := BattleVerify.run(_catalog, setup, {})
		assert_eq(answer["refused"], "" if over == 0 else BattleVerify.ERR_BAD_SETUP, "%d over" % over)
		assert_eq(BattleVerify.run(_catalog, sent, {}), answer, "%d over, from JSON" % over)


func test_stored_amounts_are_bounded() -> void:
	# All of the metal's loot, 50%, is taken with the Command Center and the silo.
	var setup := _setup()
	setup["defender"]["resources"]["metal"] = BattleVerify.MAX_STORED
	var answer := BattleVerify.run(_catalog, setup, {})
	assert_eq(answer["refused"], "")
	assert_eq(answer["result"]["destruction"], 100)
	assert_eq(answer["result"]["loot"]["metal"], BattleVerify.MAX_STORED / 2)
	for amount: Variant in [BattleVerify.MAX_STORED + 1, 200000000000000000, 250000000000000000, -1, 0.5, "lots"]:
		setup["defender"]["resources"]["metal"] = amount
		assert_eq(BattleVerify.run(_catalog, setup, {}), _refusal(BattleVerify.ERR_BAD_SETUP), str(amount))


func test_a_building_that_would_wrap_is_refused() -> void:
	# 4294967305 is 9 in 32 bits, and an id of 4294967296 is 0, an empty cell of the grid.
	for cell: Variant in [[4294967305, 9], [9, 4294967305], [20, 9], [9, 20], [-1, 9], [9.5, 9], [9], "here", null]:
		var setup := _setup()
		setup["defender"]["buildings"][0]["cell"] = cell
		assert_eq(BattleVerify.run(_catalog, setup, {}), _refusal(BattleVerify.ERR_BAD_SETUP), str(cell))
	var numbered := _setup()
	numbered["defender"]["buildings"][0]["id"] = BattleVerify.MAX_ID
	assert_eq(BattleVerify.run(_catalog, numbered, {})["refused"], "")
	for id: int in [BattleVerify.MAX_ID + 1, 4294967296]:
		numbered["defender"]["buildings"][0]["id"] = id
		assert_eq(BattleVerify.run(_catalog, numbered, {}), _refusal(BattleVerify.ERR_BAD_SETUP), "id %d" % id)


func test_more_commands_than_were_brought_are_refused() -> void:
	# Three melee, two drones, a strike and a surrender: seven commands at most.
	var commands := []
	for i: int in 7:
		commands.append(Fixtures.deploy(0, "melee", 0, 0))
	_check_refused(commands, BattleVerify.ERR_COMMAND_REJECTED)
	commands.append(Fixtures.deploy(0, "melee", 0, 0))
	_check_refused(commands, BattleVerify.ERR_TOO_MANY_COMMANDS)


func test_a_list_longer_than_any_battle_s_is_refused_unread() -> void:
	# Its entries are not commands at all, which reading it would find.
	var commands := []
	commands.resize(BattleSim.MAX_UNITS + BattleSim.MAX_ABILITIES + 1)
	_check_refused(commands, BattleVerify.ERR_BAD_COMMANDS, "as long as a battle's may be")
	commands.append(null)
	_check_refused(commands, BattleVerify.ERR_TOO_MANY_COMMANDS, "one longer")


func test_a_command_the_battle_rejects_is_refused() -> void:
	var deploy := Fixtures.deploy(0, "melee", 0, 0)
	var surrender := {"op": "surrender", "tick": 5}
	var lists := {
		"in the deploy zone": [Fixtures.deploy(0, "melee", 9, 9)],
		"off the field": [Fixtures.deploy(0, "melee", 20, 0)],
		"a unit not brought": [Fixtures.deploy(0, "gunner", 0, 0)],
		"an ability off the field": [{"op": "ability", "tick": 0, "ability": "strike", "cell": [0, 20]}],
		"an unknown op": [deploy, {"op": "dance", "tick": 3}],
		"after the surrender": [deploy, surrender, Fixtures.deploy(5, "melee", 0, 0)],
		"after the timer": [deploy, Fixtures.deploy(1200, "melee", 0, 0)],
		# A cell is 32 bits a side: this one wraps to (5, 0), which is not what was sent.
		"a cell that wraps": [Fixtures.deploy(0, "melee", 4294967301, 0)],
	}
	for name: String in lists:
		_check_refused(lists[name], BattleVerify.ERR_COMMAND_REJECTED, name)


func test_a_surrender_is_verified() -> void:
	var setup := _setup()
	setup["commands"] = [Fixtures.deploy(0, "melee", 0, 0), {"op": "surrender", "tick": 40}]
	var answer := BattleVerify.run(_catalog, setup, BattleSim.run(_catalog, setup))
	assert_true(answer["matches"])
	assert_eq(answer["result"]["ticks"], 40)


func test_battles_on_worker_threads_give_the_same_answers() -> void:
	# Two setups verified over and over on the pool, on one catalog, while this thread runs a battle.
	var setups := [_setup(), _setup()]
	setups[1]["commands"] = ScriptedAttack.commands(_catalog, setups[1], "edge", 2)
	var alone := []
	for setup: Dictionary in setups:
		alone.append(BattleVerify.run(_catalog, setup, {}))
	assert_true(alone[0]["result"]["hash"] != alone[1]["result"]["hash"], "two different battles")
	var answers := []
	answers.resize(8)
	var catalog := _catalog
	var lock := Mutex.new()
	var verify := func(i: int) -> void:
		var answer := BattleVerify.run(catalog, setups[i % 2], {})
		lock.lock()
		answers[i] = answer
		lock.unlock()
	var group := WorkerThreadPool.add_group_task(verify, answers.size())
	var beside := BattleVerify.run(_catalog, setups[0], {})
	WorkerThreadPool.wait_for_group_task_completion(group)
	assert_eq(beside, alone[0], "beside the workers")
	for i: int in answers.size():
		assert_eq(answers[i], alone[i % 2], "worker task %d" % i)


func _verify_on_a_worker(setup: Dictionary, claimed: Dictionary) -> Dictionary:
	var answers := []
	var catalog := _catalog
	var task := WorkerThreadPool.add_task(func() -> void:
		answers.append(BattleVerify.run(catalog, setup, claimed)))
	WorkerThreadPool.wait_for_task_completion(task)
	return answers[0]


func _check_refused(commands: Variant, code: String, message: String = "") -> void:
	var setup := _setup()
	setup["commands"] = commands
	assert_eq(BattleVerify.run(_catalog, setup, {}), _refusal(code), message if message != "" else str(commands))


func _refusal(code: String) -> Dictionary:
	return {"result": {}, "matches": false, "refused": code}


## A Command Center, a silo and defenses against three melee, two drones and a strike.
func _setup() -> Dictionary:
	var setup := Fixtures.battle_setup([["command_center", 9, 9], ["silo", 4, 4], ["turret", 12, 12],
		["tower", 7, 12]], {"melee": 3, "drone": 2}, [Fixtures.deploy(0, "melee", 0, 0),
		Fixtures.deploy(2, "melee", 0, 1), Fixtures.deploy(2, "drone", 0, 5), Fixtures.deploy(10, "drone", 1, 5),
		{"op": "ability", "tick": 20, "ability": "strike", "cell": [5, 5]}, Fixtures.deploy(30, "melee", 1, 0)],
		{"metal": 800, "crystal": 600, "antimatter": 0})
	setup["attacker"]["abilities"] = {"strike": 1}
	return setup
