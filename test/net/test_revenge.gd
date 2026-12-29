extends TestCase
## An attack avenged, at the host's door (docs/reference/online-rules.md, **Revenge**): the rule itself is
## test_revenge_rules.gd's. The fixture's numbers: a revenge is open 6000 s, a shield at most 300.

const World := preload("res://test/support/online_world.gd")

var world: World
var ann: String
var bob: String
var _asked: int = 0


func before_each() -> void:
	_new_world()


## Ann and bob, in step, nobody shielded or about, and bob's attack on ann settled 60 s ago: ann may avenge it.
func _new_world(change: Callable = Callable()) -> void:
	world = World.new(change)
	ann = world.player("ann")
	bob = world.player("bob")
	_open(ann)
	_open(bob)


func _open(user: String) -> void:
	world.set_guard(user, {"shield_until": 0, "last_seen": 0})


## Ten of melee in a player's Hangar, once their base has what the server did to it.
func _arm(user: String) -> void:
	world.sync(user)
	world.bases[user].army["melee"] = 10
	world.sync(user)


## An attack of `raider`'s on `target` from an offer, fought and settled, and 60 s after it: its id.
func _raid(raider: String, target: String) -> String:
	_open(target)
	_arm(raider)
	var ticket := world.begin(raider, target)
	assert_true(ticket.ok, ticket.message)
	assert_true(world.submit(raider, ticket.payload, world.fight(ticket.payload)).ok)
	world.at += 60
	_arm(target)
	return ticket.payload["attack_id"]


func _avenge(user: String, target: String, defense: String, request: String = "") -> BackendResult:
	_asked += 1
	return world.ask(user, "attack_begin", {"request_id": request if request != "" else "revenge-%d" % _asked,
		"battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": target, "revenge": defense})


func _scout(user: String, target: String, defense: String) -> BackendResult:
	return world.ask(user, "target_scout", {"user_id": target, "revenge": defense})


func _rejects(result: BackendResult, code: String, what: String = "") -> void:
	assert_eq([result.code, result.message], [BackendResult.REJECTED, code], what if what != "" else code)


func _is_open(user: String, target: String, defense: String) -> bool:
	return RevengeRules.check(world.catalog, world.stored("battle_log", defense, user), target, world.at) == ""


func test_a_revenge_from_the_log_to_both_sides_settled() -> void:
	var defense := _raid(bob, ann)
	# She has never asked for players: there is no set of hers for it to use up, nor to mark as fought.
	assert_eq(world.stored("offers", ann, ann), {})
	assert_eq(world.ask(ann, "target_scout", {"user_id": bob}).message, Matchmaking.ERR_NOT_OFFERED)
	assert_true(_scout(ann, bob, defense).payload.has("defender"))
	world.set_guard(ann, {"shield_until": world.at + 200})
	var begun := _avenge(ann, bob, defense)
	assert_true(begun.ok, begun.message)
	assert_eq(world.stored("guard", ann, ann)["shield_until"], world.at + 150, "it costs her shield what any attack does")
	assert_eq(world.stored("battle_log", defense, ann)["revenged"], begun.payload["attack_id"])
	var points := [world.stored("player", ann, ann)["points"], world.stored("player", bob, bob)["points"]]
	var settled := world.submit(ann, begun.payload, world.fight(begun.payload))
	assert_true(settled.ok, settled.message)
	var moved: int = settled.payload["outcome"]["points"]
	assert_eq([world.stored("player", ann, ann)["points"], world.stored("player", bob, bob)["points"]], [points[0] + moved, points[1] - moved])
	assert_eq(world.sync(ann)["status"], OnlineApi.OK)
	assert_eq(world.stored("offers", ann, ann), {}, "and it earned her none")
	for user: String in [ann, bob]:
		assert_eq(world.stored("battle_log", begun.payload["attack_id"], user)["revenge"], true)
	world.at += 400
	_rejects(_avenge(bob, ann, begun.payload["attack_id"]), RevengeRules.ERR_ANSWERED)
	_rejects(_scout(bob, ann, begun.payload["attack_id"]), RevengeRules.ERR_ANSWERED)
	_rejects(_avenge(ann, bob, defense), RevengeRules.ERR_TAKEN, "nor twice")


func test_the_offered_set_is_left_as_it_is() -> void:
	var defense := _raid(bob, ann)
	var cat := world.player("cat")
	world.offer(ann, cat)
	var before := world.stored("offers", ann, ann).duplicate(true)
	var begun := _avenge(ann, bob, defense)
	assert_true(world.submit(ann, begun.payload, world.fight(begun.payload)).ok)
	assert_eq(world.stored("offers", ann, ann), before, "neither used up nor fought from")


func test_the_right_is_the_servers_row_alone() -> void:
	var defense := _raid(bob, ann)
	var cat := world.player("cat")
	_open(cat)
	_rejects(_avenge(ann, cat, defense), RevengeRules.ERR_NO_DEFENSE, "somebody else than who did it")
	_rejects(_avenge(cat, bob, defense), RevengeRules.ERR_NO_DEFENSE, "a stranger's defense")
	_rejects(_avenge(bob, ann, defense), RevengeRules.ERR_NO_DEFENSE, "his own attack")
	_rejects(_avenge(ann, bob, "nothing"), RevengeRules.ERR_NO_DEFENSE)
	_rejects(_scout(ann, cat, defense), RevengeRules.ERR_NO_DEFENSE)
	# A set that has him is no right to a revenge that is not there.
	world.offer(ann, bob)
	_rejects(_avenge(ann, bob, "nothing"), RevengeRules.ERR_NO_DEFENSE)
	for junk: Variant in [null, 3, true, [], {}, "x".repeat(129), "a\nb"]:
		for id: String in ["target_scout", "attack_begin"]:
			var body := {"request_id": "junk-%s" % str(junk).left(20).c_escape(), "battle_rules": BattleSim.rules_stamp(world.catalog),
				"user_id": bob, "revenge": junk}
			assert_eq(world.ask(ann, id, body).code, BackendResult.INVALID, "%s %s" % [id, str(junk).left(9)])
	assert_true(_is_open(ann, bob, defense))


func test_a_refused_beginning_leaves_the_revenge() -> void:
	var defense := _raid(bob, ann)
	var cases := {
		Matchmaking.ERR_SHIELDED: {"shield_until": world.at + 50},
		Matchmaking.ERR_LOCKED: {"lock": {"attacker": "cat", "attack_id": "none", "until": world.at + 50}},
		Matchmaking.ERR_SEEN: {"last_seen": world.at},
	}
	for code: String in cases:
		_open(bob)
		world.set_guard(bob, cases[code])
		_rejects(_scout(ann, bob, defense), code, "a scout, " + code)
		_rejects(_avenge(ann, bob, defense), code)
		world.set_guard(bob, {"lock": {}})
		assert_true(_is_open(ann, bob, defense), code)
	_open(bob)
	world.bases[ann].army["melee"] = 0
	world.sync(ann)
	_rejects(_avenge(ann, bob, defense), AttackRules.ERR_NO_ARMY)
	assert_true(_scout(ann, bob, defense).ok, "which a scout does not ask for")
	world.bases[ann].army["melee"] = 10
	world.sync(ann)
	assert_true(_is_open(ann, bob, defense))
	var kept := world.at
	world.at += 6000
	_open(bob)
	_rejects(_avenge(ann, bob, defense), RevengeRules.ERR_OVER)
	world.at = kept
	assert_true(_avenge(ann, bob, defense).ok, "and it is there once nothing is in the way")


## Whoever has moved out of the Command Center range since, up or down, is refused at the scout too.
func test_a_raider_out_of_range_is_refused_at_the_scout() -> void:
	_new_world(func(online: Dictionary) -> void: online["matchmaking"]["cc_window"] = 0)
	var defense := _raid(bob, ann)
	assert_true(_scout(ann, bob, defense).ok)
	for user: String in [ann, bob]:
		var base := world.stored("base", user, user).duplicate(true)
		var kept := base.duplicate(true)
		for building: Dictionary in base["buildings"]:
			if building["type"] == Catalog.HQ_TYPE:
				building["level"] = 2
				building["target_level"] = 2
		world.host.storage.put("base", user, user, base, 1, 0, "", world.at)
		_rejects(_scout(ann, bob, defense), Matchmaking.ERR_LEVELS, "a scout")
		_rejects(_avenge(ann, bob, defense), Matchmaking.ERR_LEVELS, "the attack")
		assert_true(_is_open(ann, bob, defense))
		world.host.storage.put("base", user, user, kept, 1, 0, "", world.at)
	assert_true(_avenge(ann, bob, defense).ok)


func test_a_revenge_asked_for_again_is_the_same_one() -> void:
	var defense := _raid(bob, ann)
	var first := _avenge(ann, bob, defense, "the revenge")
	assert_true(first.ok, first.message)
	for i: int in 2:
		var again := _avenge(ann, bob, defense, "the revenge")
		assert_eq(JSON.stringify(again.payload), JSON.stringify(first.payload), "the answer lost, asked again")
		world.restart()
	_rejects(_avenge(ann, bob, defense), RevengeRules.ERR_TAKEN, "under another request_id it is another revenge")
	assert_eq(world.host.storage.all("attacks").size(), 2)


## The revenge and an attack from an offer, on one target, and two revenges of one defense: whoever is second finds
## what the first has written, one after the other or read at the same time.
func test_one_of_two_at_once_is_stored() -> void:
	var defense := _raid(bob, ann)
	var cat := world.player("cat")
	var begun := world.begin(cat, bob)
	assert_true(begun.ok, begun.message)
	_rejects(_avenge(ann, bob, defense), Matchmaking.ERR_LOCKED)
	assert_true(_is_open(ann, bob, defense))
	world.at += 70
	assert_true(_avenge(ann, bob, defense).ok, "once that attack is over")
	_rejects(world.begin(cat, bob), Matchmaking.ERR_LOCKED)
	# Two servers that have both read the row and the guards.
	_new_world()
	defense = _raid(bob, ann)
	var answers := []
	var objects := []
	for server: int in 2:
		var read := OnlineObjects.new(world.host.storage)
		read.begin(world.at)
		answers.append(AttackRules.begin(world.catalog, read.read("base", ann, ann), read.read("guard", ann, ann), read.read("base", bob, bob),
			read.read("guard", bob, bob), "at-once-%d" % server, 1, world.at, "", read.read("battle_log", defense, ann)))
		assert_eq(answers[server]["error"], "")
		objects.append(read)
	assert_eq(objects[0].commit(answers[0]["writes"], [], world.at), "")
	assert_eq(objects[1].commit(answers[1]["writes"], [], world.at), BackendResult.CONFLICT)
	assert_eq(world.stored("battle_log", defense, ann)["revenged"], "at-once-0")
	assert_true(world.stored("attacks", "at-once-1", "").is_empty())


## Whatever becomes of the guards, the row's own version lets one be written.
func test_the_row_alone_keeps_a_revenge_to_one() -> void:
	var defense := _raid(bob, ann)
	var writes := []
	var objects := []
	for server: int in 2:
		var read := OnlineObjects.new(world.host.storage)
		read.begin(world.at)
		writes.append({"collection": "battle_log", "key": defense, "user_id": ann,
			"value": RevengeRules.taken(read.read("battle_log", defense, ann), "r%d" % server)})
		objects.append(read)
	assert_eq([objects[0].commit([writes[0]], [], world.at), objects[1].commit([writes[1]], [], world.at)], ["", BackendResult.CONFLICT])


## The defense is the oldest row of a full log, and closing the target's late attack on her puts it out.
func test_a_row_put_out_of_the_log_is_no_right_any_more() -> void:
	var defense := _raid(bob, ann)
	for i: int in OnlineApi.LOG_KEPT - 1:
		var row := world.stored("battle_log", defense, ann).merged({"attack_id": "0-%02d" % i}, true)
		world.host.storage.put("battle_log", row["attack_id"], ann, row, 1, 0, "", world.at)
	assert_true(_is_open(ann, bob, defense))
	_arm(bob)
	_open(bob)
	_open(ann)
	assert_true(world.begin(bob, ann).ok)
	world.at += 70
	_rejects(_avenge(ann, bob, defense), RevengeRules.ERR_NO_DEFENSE)
	assert_eq(world.rpcs.rows_of(ann).size(), OnlineApi.LOG_KEPT)
	assert_eq(world.stored("guard", bob, bob)["lock"], {})


## Closing somebody else's late attack on the target moves nothing of hers, and an attack of hers that is open and
## late goes first.
func test_late_attacks_go_before_a_revenge() -> void:
	var defense := _raid(bob, ann)
	var cat := world.player("cat")
	_open(cat)
	assert_true(world.begin(cat, bob).ok)
	assert_true(world.begin(ann, cat).ok)
	_rejects(_avenge(ann, bob, defense), AttackRules.ERR_ATTACKING)
	world.at += 10
	_rejects(_scout(ann, bob, defense), AttackRules.ERR_ATTACKING)
	world.at += 60
	var begun := _avenge(ann, bob, defense)
	assert_true(begun.ok, begun.message)
	var states := world.host.storage.all("attacks").map(func(object: Dictionary) -> String: return object["value"]["state"])
	states.sort()
	assert_eq(states, ["expired", "expired", "open", "settled"])


## A revenge begun and never fought costs a defeat and is spent, and a base that takes over ends one like any attack.
func test_a_revenge_never_fought_is_spent() -> void:
	var defense := _raid(bob, ann)
	var begun := _avenge(ann, bob, defense)
	world.at += 70
	world.sync(ann)
	assert_eq(world.stored("attacks", begun.payload["attack_id"], "")["state"], AttackRules.EXPIRED)
	_rejects(_avenge(ann, bob, defense), RevengeRules.ERR_TAKEN)
	_new_world()
	defense = _raid(bob, ann)
	assert_true(_avenge(ann, bob, defense).ok)
	world.bases[ann] = World.base(world.catalog, world.at - 100_000)
	world.sync(ann, {"take_over": true})
	assert_eq(world.stored("guard", bob, bob)["lock"], {})
	assert_false(_is_open(ann, bob, defense))


## Raided while away by simulated players, she avenges each: the raids that are due come first, the raider's base is
## one the server would take, before and after, and a raider avenged raids again.
func test_a_simulated_raider_is_avenged_and_raids_again() -> void:
	world = World.new()
	world.fill()
	ann = world.player("ann")
	var avenged := 0
	for day: int in 6:
		_open(ann)
		world.set_guard(ann, {"last_seen": world.at})
		world.at += 5000
		var known := world.rpcs.rows_of(ann).map(func(row: Dictionary) -> String: return row["key"])
		if not known.is_empty():
			var raider: String = world.stored("battle_log", known[0], ann)["opponent"]
			_rejects(_avenge(ann, raider, known[0]), OnlineApi.ERR_RAIDED)
			_rejects(_scout(ann, raider, known[0]), OnlineApi.ERR_RAIDED)
		for i: int in 12:
			if world.sync(ann)["status"] == OnlineApi.OK:
				break
			world.work()
		for row: Dictionary in world.rpcs.rows_of(ann):
			var raider: String = row["value"]["opponent"]
			if known.has(row["key"]) or row["value"]["side"] != "defense":
				continue
			_arm(ann)
			_check_base(raider)
			var begun := _avenge(ann, raider, row["key"])
			if begun.message == Matchmaking.ERR_SHIELDED:
				# Avenged for his other raid a moment ago.
				assert_true(_is_open(ann, raider, row["key"]))
				continue
			assert_true(begun.ok, begun.message)
			assert_true(world.submit(ann, begun.payload, world.fight(begun.payload)).ok)
			_check_base(raider)
			avenged += 1
			world.at += 20
	assert_true(avenged > 10, "%d raids avenged" % avenged)
	var raiders := {}
	for object: Dictionary in world.host.storage.all("guard"):
		assert_eq([object["value"]["lock"], object["value"]["attacking"]], [{}, {}])
	for row: Dictionary in world.rpcs.rows_of(ann):
		raiders[row["value"]["opponent"]] = true
	assert_true(raiders.size() > 1)


func _check_base(user: String) -> void:
	assert_eq(BaseSnapshot.check_save(world.catalog, BaseState.from_dict(world.catalog, world.stored("base", user, user)).to_dict()), "")
