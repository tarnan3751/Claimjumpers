extends TestCase
## Wars through the host's door (docs/reference/online.md, **Wars**), by the players of OnlineWorld: so far there are none,
## in the shape of every answer to come.

const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "color": 2}
const NOTHING := {"phase": "none", "mark": "none", "record": {"won": 0, "lost": 0, "drawn": 0}, "size": 0, "since": 0, "war": {}}

var world: World
var ann: String
var _asked: int = 0


func before_each() -> void:
	world = World.new()
	ann = world.player("ann")


func _do(user: String, id: String, body: Dictionary = {}) -> BackendResult:
	_asked += 1
	return world.ask(user, id, {"request_id": "do-%d" % _asked}.merged(body, true))


func _found() -> void:
	assert_true(_do(ann, "alliance_found", {"name": "The Foxes", "description": "", "open": true, "emblem": EMBLEM,
		"seq": world.stored("base", ann, ann)["seq"]}).ok)


func test_there_is_no_war() -> void:
	assert_eq(world.ask(ann, "war_get", {}).message, "not_in_alliance")
	assert_eq(_do(ann, "war_start", {"size": 1}).message, "not_in_alliance")
	_found()
	var state := world.ask(ann, "war_get", {})
	assert_true(state.ok and OnlineShapes.is_answer("war_get", state.payload))
	assert_eq(state.payload, NOTHING.merged({"server_time": world.at}))
	assert_eq(_do(ann, "war_start", {"size": 1}).message, "not_allowed")
	assert_eq(_do(ann, "war_cancel").message, "not_allowed")
	var unsynced := world.sign_in("the-device-of-nobody")
	assert_eq(world.ask(unsynced, "war_get", {}).message, "no_base")


## A target named with a war is held to the war alone, though the player may well be offered them.
func test_a_wars_base_is_no_player_offered() -> void:
	var bob := world.player("bob")
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	world.offer(ann, bob)
	assert_true(world.ask(ann, "target_scout", {"user_id": bob}).ok)
	assert_eq(world.ask(ann, "target_scout", {"user_id": bob, "war": "a war"}).message, "no_war")
	assert_eq(_do(ann, "attack_begin", {"battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": bob, "war": "a war"}).message, "no_war")
	assert_eq(world.stored("guard", bob, bob)["lock"], {}, "nothing begun")


func test_junk_arguments_are_invalid() -> void:
	_found()
	for size: Variant in [null, true, 0, -1, 1.5, "1", [], {}]:
		assert_eq(_do(ann, "war_start", {"size": size}).code, BackendResult.INVALID, str(size))
	for request: Variant in [null, 7, "", "a\nb"]:
		assert_eq(world.ask(ann, "war_cancel", {"request_id": request}).code, BackendResult.INVALID, str(request))
	for war: Variant in [null, 7, "", "a\nb", {}]:
		assert_eq(world.ask(ann, "target_scout", {"user_id": "bob", "war": war}).code, BackendResult.INVALID, str(war))
	assert_eq(world.ask(ann, "target_scout", {"user_id": "bob", "war": "a war", "revenge": "a row"}).code, BackendResult.INVALID, "not both")


## A whole state, a war on, fits its shape; and one with a part missing does not.
func test_the_shape_of_a_war() -> void:
	var base := {"user_id": "u", "name": "MadViper", "cc": 5, "points": 1200, "stars": 2, "destruction": 71, "attacks": 1, "earned": 3,
		"hit": true}
	var side := {"alliance_id": "a", "name": "Red Foxes", "emblem": EMBLEM, "stars": 2, "destruction": 71, "roster": [base]}
	var war := {"war_id": "w", "size": 1, "battle_at": 1, "ends_at": 2, "mine": side, "theirs": side, "attacks": 2, "attacks_left": 1,
		"in_war": true, "result": "won", "reward": {"metal": 10},
		"defenses": [{"attack_id": "x", "name": "LilRex", "stars": 1, "destruction": 50, "at": 1, "battle_rules": ""}]}
	var state := NOTHING.merged({"phase": "ended", "war": war}, true)
	assert_true(OnlineShapes.is_answer("war_get", state))
	for part: String in war:
		var bent := war.duplicate()
		bent.erase(part)
		assert_false(OnlineShapes.is_answer("war_get", state.merged({"war": bent}, true)), part)
	var crowd := []
	crowd.resize(OnlineApi.WAR_ROSTER_MOST + 1)
	crowd.fill(base)
	assert_false(OnlineShapes.is_answer("war_get", state.merged({"war": war.merged({"mine": side.merged({"roster": crowd}, true)}, true)}, true)))
