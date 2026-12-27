extends TestCase
## The fake's simulated players, on the fixture catalog and on the shipped data they are met with.

const World := preload("res://test/support/online_world.gd")
const Net := preload("res://test/support/net.gd")
const AT := 1_000_000


func test_an_account_always_meets_the_same_players() -> void:
	var catalog := World.online_catalog()
	var a := SimulatedWorld.new(catalog).newcomers("ann", AT)
	assert_eq(JSON.stringify(SimulatedWorld.new(catalog).newcomers("ann", AT)), JSON.stringify(a))
	assert_true(JSON.stringify(SimulatedWorld.new(catalog).newcomers("bob", AT)) != JSON.stringify(a), "another account others")
	assert_eq(a.size(), SimulatedWorld.POPULATION)
	var names := {}
	var levels := {}
	for player: Dictionary in a:
		var card: Dictionary = player["player"]
		names[card["name"]] = true
		levels[card["cc"]] = levels.get(card["cc"], 0) + 1
		assert_eq(card["tier"], LeagueRules.tier_of(catalog, card["points"]))
		assert_eq(Matchmaking.check_guard(catalog, player["guard"], AT), "", "can be attacked")
	assert_eq(names.size(), a.size())
	assert_eq(levels.values().min(), 6, "as many at each of ten levels")
	assert_eq(levels.size(), 10)


func test_every_base_is_one_the_server_takes() -> void:
	for catalog: Catalog in [World.online_catalog(), Catalog.load_default()]:
		var world := SimulatedWorld.new(catalog)
		for player: Dictionary in world.newcomers("ann", AT):
			var card: Dictionary = player["player"]
			var state := world.base_of(card, AT)
			var save := state.to_dict()
			assert_eq(BaseSnapshot.check_save(catalog, save), "", card["name"])
			assert_eq(JSON.stringify(world.base_of(card, AT).to_dict()), JSON.stringify(save), "the same each time")
			assert_eq(state.cc_level(), card["cc"])
			assert_eq(state.online_account, card["user_id"])
			for res: String in catalog.resources:
				var capacity := state.capacity(res)
				assert_true(state.resources[res] >= capacity * SimulatedWorld.STORED_MIN / 100 \
					and state.resources[res] <= capacity * SimulatedWorld.STORED_MAX / 100)
			var setup := {"seed": 1, "attacker": {}, "defender": BaseSnapshot.defender_of(state), "commands": []}
			assert_eq(BattleVerify.run(catalog, setup, {})["refused"], "", "and a defender the verifier takes")
	assert_true(SimulatedWorld.new(World.online_catalog()).base_of({"user_id": "ann", "cc": 3}, AT) == null, "nobody else's")


func test_the_simulated_players_are_tidied_and_nobody_else() -> void:
	var catalog := World.online_catalog()
	var host := OnlineHost.new("secret")
	var rpcs := OnlineRpcs.new(host, catalog)
	var world := SimulatedWorld.new(catalog)
	var put := func(collection: String, key: String, user: String, value: Dictionary) -> void:
		host.storage.put(collection, key, user, value, 0, 0, "", AT)
	for i: int in 4:
		put.call("attacks", "a%d" % i, "", {"attack_id": "a%d" % i})
		put.call("battle_log", "a%d" % i, "sim-01-x", {"opponent": "ann"})
		put.call("battle_log", "a%d" % i, "ann", {"opponent": "sim-01-x"})
	# One the attacker has let go of.
	put.call("attacks", "b", "", {"attack_id": "b"})
	put.call("battle_log", "b", "sim-02-x", {"opponent": "ann"})
	for user: String in ["sim-01-x", "ann"]:
		put.call("inbox", user, user, {"user_id": user, "events": []})
	world.tidy(host.storage, rpcs)
	var keys := func(user: String) -> Array: return rpcs.rows_of(user).map(func(row: Dictionary) -> String: return row["key"])
	assert_eq(keys.call("sim-01-x"), ["a0", "a1"], "the newest two")
	assert_eq(keys.call("ann"), ["a0", "a1", "a2", "a3"])
	assert_eq(keys.call("sim-02-x"), [])
	assert_eq(host.storage.all("attacks").size(), 4, "ann still keeps those, and nobody the other")
	assert_eq(host.storage.all("inbox").map(func(object: Dictionary) -> String: return object["user_id"]), ["ann"])


## A new account on the fake, from its first base to a raid on somebody it was offered.
func test_the_fake_serves_a_new_player() -> void:
	var catalog := World.online_catalog()
	var net := Net.new()
	var backend := LocalBackend.new()
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	var user := Net.sign_in(backend)
	var state := World.base(catalog, net.at - 100_000)
	var stamp := BattleSim.rules_stamp(catalog)
	var statuses := []
	for i: int in 2:
		var body := {"request_id": "s%d" % i, "battle_rules": stamp, "device": "a device", "account": state.online_account,
			"seq": 0, "rev": -1, "starting": true, "take_over": false, "base": state.to_dict()}
		var answer := Net.run(backend, backend.call_rpc.bind("base_sync", body)).payload
		statuses.append(answer["status"])
		for event: Dictionary in answer.get("events", []):
			state.apply(event, net.at)
	assert_eq(statuses, [OnlineApi.EVENTS, OnlineApi.OK])
	assert_eq(state.online_account, user)
	assert_eq(backend._host.storage.all("player").size(), SimulatedWorld.POPULATION + 1)
	assert_eq(backend._host.storage.all("base").size(), 1, "no base before somebody looks")
	var found := Net.run(backend, backend.call_rpc.bind("targets_find", {"request_id": "f", "refresh": false})).payload
	var target: String = found["targets"][0]["user_id"]
	var seen := Net.run(backend, backend.call_rpc.bind("target_scout", {"user_id": target})).payload
	assert_true((seen["defender"]["buildings"] as Array).size() > 5)
	assert_eq(backend._host.storage.all("base").size(), 2)
	var begun := Net.run(backend, backend.call_rpc.bind("attack_begin", {"request_id": "b", "battle_rules": stamp, "user_id": target}))
	assert_true(begun.ok, begun.message)
	assert_eq(begun.payload["setup"]["defender"]["resources"], seen["defender"]["resources"])
	backend.free()
