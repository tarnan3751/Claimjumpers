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


## What defends them follows from who they are and the slot of time alone, whatever form it is asked in, and is what a
## player of theirs could hold.
func test_a_garrison_is_the_same_whenever_asked() -> void:
	for catalog: Catalog in [World.online_catalog(), Catalog.load_default()]:
		var world := SimulatedWorld.new(catalog)
		var held := 0
		var asked := 0
		for player: Dictionary in world.newcomers("ann", AT):
			var card: Dictionary = player["player"]
			var state := world.base_of(card, AT)
			var base := BaseSnapshot.stored_state(state, 1, "none")
			assert_eq(world._garrisons.garrison_of(card, base, AT), {}, "who is in no alliance")
			card["alliance"] = {"id": "a", "name": "A", "emblem": {}}
			var seen := {}
			for slot: int in 8:
				var from := slot * SimulatedGarrisons.SLOT_SECONDS
				var given := world._garrisons.garrison_of(card, base, from)
				var text := JSON.stringify(given)
				for later: int in [1, SimulatedGarrisons.SLOT_SECONDS - 1]:
					assert_eq(JSON.stringify(SimulatedGarrisons.new(catalog).garrison_of(JSON.parse_string(JSON.stringify(card)),
						JSON.parse_string(JSON.stringify(base)), from + later)), text, "the same all through the slot")
				seen[text] = true
				asked += 1
				if given.is_empty():
					continue
				held += 1
				var housed := DonationRules.housing_of(catalog, given["reinforcements"])
				assert_true(housed > 0 and housed <= DonationRules.capacity(state), "%d housed" % housed)
				for unit: String in given["reinforcements"]:
					assert_false(catalog.unit_self_destructs(unit), "%s stays in the Beacon" % unit)
				var defended := BaseState.from_dict(catalog, base.merged(given, true))
				var garrison := BaseSnapshot.garrison_of(defended, {})
				# The fixture's Hangar, its Beacon, has room for more than a battle takes.
				assert_eq((garrison["units"] as Dictionary).values().reduce(func(sum: int, count: int) -> int: return sum + count, 0),
					mini(BattleSim.MAX_GARRISON, given["reinforcements"].values().reduce(func(sum: int, count: int) -> int: return sum + count, 0)))
				var setup := {"seed": 1, "attacker": {}, "defender": BaseSnapshot.defender_of(state).merged({"garrison": garrison}), "commands": []}
				assert_eq(BattleVerify.run(catalog, setup, {})["refused"], "")
			assert_true(seen.size() > 1, "%s: another in another slot" % card["name"])
		assert_true(held * 100 > asked * 35 and held * 100 < asked * 60, "about half the time: %d of %d" % [held, asked])
		var mine := {"user_id": "ann", "cc": 3, "alliance": {}}
		for slot: int in 8:
			assert_eq(world._garrisons.garrison_of(mine, {}, slot * SimulatedGarrisons.SLOT_SECONDS), {}, "nobody else's")


## Through the host: met in the battle, told to nobody before, and nowhere in what is stored of them.
func test_a_simulated_garrison_is_met_and_not_stored() -> void:
	var world := World.new(func(online: Dictionary) -> void: online["matchmaking"]["cc_window"] = 9)
	world.fill()
	var ann := world.player("ann")
	assert_true(world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).ok, "which makes the alliances")
	var met := 0
	var fell := 0
	for object: Dictionary in world.host.storage.all("player"):
		var card: Dictionary = object["value"]
		if not card.has("alliance"):
			continue
		var target: String = card["user_id"]
		assert_eq(world.sync(ann)["status"], "ok")
		world.bases[ann].army["melee"] = 0
		world.bases[ann].army["hunter"] = 20
		assert_eq(world.sync(ann)["status"], "ok")
		world.offer(ann, target)
		var seen := world.ask(ann, "target_scout", {"user_id": target})
		assert_false((seen.payload["defender"] as Dictionary).has("garrison"))
		var ticket := world.begin(ann, target)
		assert_true(ticket.ok, ticket.message)
		var garrison: Dictionary = ticket.payload["setup"]["defender"].get("garrison", {})
		assert_true(world.submit(ann, ticket.payload, world.fight(ticket.payload)).ok)
		fell += 0 if (world.stored("attacks", ticket.payload["attack_id"], "")["result"].get("garrison_lost", {}) as Dictionary).is_empty() else 1
		assert_eq(world.stored("base", target, target)["reinforcements"], {})
		var log := world.stored("battle_log", ticket.payload["attack_id"], target)
		assert_eq([log["side"], log.has("reinforcements")], ["defense", false])
		met += 0 if garrison.is_empty() else 1
	assert_true(met > 1 and fell > 0, "%d had one, %d lost some of it" % [met, fell])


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
