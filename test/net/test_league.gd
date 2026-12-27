extends TestCase
## The league's board at the host's door (docs/reference/online.md, **The league's board**). The rule is
## test_league_rules.gd's.

const World := preload("res://test/support/online_world.gd")

var world: World
var ann: String
var bob: String


func before_each() -> void:
	world = World.new()


func _board(user: String) -> Dictionary:
	var answer := world.ask(user, "league_board", {})
	assert_true(answer.ok, answer.message)
	return answer.payload


func _points(user: String) -> int:
	return world.stored("player", user, user)["points"]


func test_a_settlement_shows_at_once() -> void:
	ann = world.player("ann")
	bob = world.player("bob")
	var before := _board(ann)
	assert_eq([before["top"].size(), before["around"].size(), before["me"]["points"]], [2, 2, 500])
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	var ticket := world.begin(ann, bob).payload
	var moved: int = world.submit(ann, ticket, world.fight(ticket)).payload["outcome"]["points"]
	assert_true(moved != 0)
	var after := _board(ann)
	assert_eq(after["me"]["points"], 500 + moved)
	assert_eq(after["me"]["rank"], 1 if moved > 0 else 2)
	assert_eq(after["top"].map(func(row: Dictionary) -> int: return row["points"]), [500 + absi(moved), 500 - absi(moved)])
	assert_eq(after["top"][after["me"]["rank"] - 1], after["me"])
	assert_eq(_board(bob)["me"]["points"], 500 - moved)


func test_an_attack_past_its_time_is_closed_first() -> void:
	ann = world.player("ann")
	bob = world.player("bob")
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	assert_true(world.begin(ann, bob).ok)
	assert_eq(_board(ann)["me"]["points"], 500)
	world.at += 70
	assert_eq(_board(ann)["me"]["points"], 480)


func test_raids_that_are_due_come_first() -> void:
	world.fill()
	ann = world.player("ann")
	world.set_guard(ann, {"shield_until": 0})
	world.at += 5000
	for i: int in 2:
		var refused := world.ask(ann, "league_board", {})
		assert_eq([refused.code, refused.message], [BackendResult.REJECTED, OnlineApi.ERR_RAIDED])
	assert_eq(world.work(), 3, "and are up for fighting, each once")
	assert_eq(_board(ann)["me"]["points"], _points(ann))


func test_who_has_no_place() -> void:
	world = World.new(func(online: Dictionary) -> void: online["matchmaking"]["min_cc"] = 2)
	world.fill()
	ann = world.player("ann")
	var board := _board(ann)
	assert_eq([board["top"].size(), board["around"], board["me"]], [50, [], {}], "she sees the others")
	var cat := world.sign_in("the-device-of-cat")
	assert_eq(world.ask(cat, "league_board", {}).message, OnlineApi.ERR_NO_BASE)
	world.catalog.online = {}
	assert_eq(world.ask(ann, "league_board", {}).message, AttackRules.ERR_NO_RULES)


## Accounts with sixty simulated players each on one server share one board, no longer for it.
func test_an_answer_is_bounded() -> void:
	world.fill()
	for name: String in ["ann", "bob", "cat"]:
		ann = world.player(name)
	var answer := world.ask(ann, "league_board", {"top": 1e9, "cursor": "x"})
	assert_eq([answer.payload["top"].size(), answer.payload["around"].size()], [OnlineApi.BOARD_TOP, 2 * OnlineApi.BOARD_AROUND + 1])
	assert_eq(answer.payload["around"][OnlineApi.BOARD_AROUND], answer.payload["me"])
	assert_true(JSON.stringify(answer.payload).length() < 9000)


# --- The simulated players' own battles --------------------------------------------------

## Each simulated player's points by id.
func _crowd() -> Dictionary:
	var points := {}
	for object: Dictionary in world.host.storage.all("player"):
		if SimulatedWorld.is_simulated(object["value"]):
			points[object["user_id"]] = object["value"]["points"]
	return points


func _sum(points: Dictionary) -> int:
	return points.values().reduce(func(sum: int, each: int) -> int: return sum + each, 0)


func _among_simulated() -> void:
	world = World.new()
	world.fill()
	ann = world.player("ann")
	# About all along, so nobody raids her.
	world.set_guard(ann, {"shield_until": 1 << 40})


func test_the_simulated_players_fight_each_other() -> void:
	_among_simulated()
	var start := _crowd()
	_board(ann)
	assert_eq(_crowd(), start, "nothing at the first look")
	world.at += 71 * SimulatedLeague.HOUR
	world.sync(ann)
	assert_eq(_crowd(), start, "nor at a sync")
	_board(ann)
	var at_once := _crowd()
	assert_true(at_once != start)
	assert_eq(_sum(at_once), _sum(start), "points only move")
	var written := world.host.storage.writes
	_board(ann)
	assert_eq([_crowd(), world.host.storage.writes], [at_once, written], "once an hour")
	for object: Dictionary in world.host.storage.all("player"):
		assert_eq(object["value"]["tier"], LeagueRules.tier_of(world.catalog, object["value"]["points"]))
		assert_true(object["value"]["points"] >= 0)
	assert_eq(_points(ann), 500, "and none of the player's")
	# Hour by hour, a host stopped now and then.
	_among_simulated()
	_board(ann)
	for hour: int in 71:
		world.at += SimulatedLeague.HOUR
		if hour % 20 == 0:
			world.restart()
		_board(ann)
	assert_eq(_crowd(), at_once, "the same hour by hour")


func test_a_long_absence_is_caught_up_with_in_part() -> void:
	_among_simulated()
	_board(ann)
	var start := _crowd()
	world.at += 5000 * SimulatedLeague.HOUR
	var written := world.host.storage.writes
	_board(ann)
	assert_eq(world.host.storage.writes, written + 1, "one batch")
	assert_eq(_sum(_crowd()), _sum(start))
	assert_true(_crowd().values().max() < 1000)
	world.at -= 100 * SimulatedLeague.HOUR
	var kept := _crowd()
	_board(ann)
	assert_eq(_crowd(), kept, "a clock set back draws nothing again")


func test_the_alliances_keep_their_totals() -> void:
	_among_simulated()
	assert_true(world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).ok)
	_board(ann)
	for i: int in 3:
		world.at += 40 * SimulatedLeague.HOUR
		_board(ann)
		for object: Dictionary in world.host.storage.all("alliance"):
			var total := 0
			for member: Dictionary in object["value"]["members"]:
				assert_eq(member["points"], _points(member["user_id"]))
				total += member["points"]
			assert_eq(object["value"]["points"], total, object["value"]["name"])


## Two accounts share one board, and each moves its own simulated players alone.
func test_two_accounts_on_one_server() -> void:
	_among_simulated()
	bob = world.player("bob")
	world.set_guard(bob, {"shield_until": 1 << 40})
	_board(ann)
	_board(bob)
	world.at += 30 * SimulatedLeague.HOUR
	var before := _crowd()
	_board(ann)
	var after := _crowd()
	var moved := after.keys().filter(func(id: String) -> bool: return after[id] != before[id])
	var hers := range(SimulatedWorld.POPULATION).map(func(i: int) -> String: return SimulatedWorld.id_of(ann, i))
	assert_true(not moved.is_empty() and moved.all(func(id: String) -> bool: return hers.has(id)))
	_board(bob)
	assert_eq(_board(ann)["top"], _board(bob)["top"], "one board")
	assert_eq(_sum(_crowd()), _sum(before))
