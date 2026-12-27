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
