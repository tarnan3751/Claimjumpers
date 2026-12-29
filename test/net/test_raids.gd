extends TestCase
## Raids by simulated players on one who is away, at the host's door (docs/reference/online.md, **Raids while
## a player is away**): the raids themselves are test_raid_rules.gd's. The fixture's numbers: a raid falls 300 to
## 350 s after the player was seen or the last one ended, once a shield of up to 300 s is over, three at most.

const World := preload("res://test/support/online_world.gd")
const DAY := 5000

var world: World
var ann: String


func before_each() -> void:
	_new_world()


## Ann, in step, her new player's shield gone, among simulated players.
func _new_world(change: Callable = Callable()) -> void:
	world = World.new(change)
	world.fill()
	ann = world.player("ann")
	world.set_guard(ann, {"shield_until": 0})


## One sync of ann's as a client makes it, what events it brings applied: the answer.
func _sync_once(change: Dictionary = {}) -> Dictionary:
	var answer := world.ask(ann, "base_sync", world.sync_body(ann, change))
	assert_true(answer.ok, answer.message)
	for event: Dictionary in answer.payload.get("events", []):
		if event["op"] == "link" or event["seq"] > world.bases[ann].online_seq:
			assert_eq(world.bases[ann].apply(event, world.at), "")
	return answer.payload


## Syncs until ann is in step, every raid due fought in between: how many defenses there were.
func _come_back() -> int:
	var before := world.bases[ann].online_seq
	for i: int in 12:
		if _sync_once()["status"] == OnlineApi.OK:
			return world.bases[ann].online_seq - before
		world.work(1)
	assert_true(false, "never in step")
	return -1


## Ann's attacks, oldest first.
func _attacks() -> Array:
	var attacks := world.host.storage.all("attacks").map(func(object: Dictionary) -> Dictionary: return object["value"])
	attacks.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["begun_at"] < b["begun_at"])
	return attacks


## The client's base and the server's copy are one, and no points were made or lost.
func _check_world() -> void:
	var stored := BaseState.from_dict(world.catalog, world.stored("base", ann, ann))
	stored.advance_to(world.at)
	world.bases[ann].advance_to(world.at)
	var mine := world.bases[ann].to_dict()
	mine["raids"] = []
	assert_eq(JSON.stringify(stored.to_dict()), JSON.stringify(mine), "one base")
	for object: Dictionary in world.host.storage.all("guard"):
		assert_eq([object["value"]["lock"], object["value"]["attacking"]], [{}, {}], "no lock left")


func _points() -> int:
	var sum := 0
	for object: Dictionary in world.host.storage.all("player"):
		sum += object["value"]["points"]
	return sum


func test_a_day_away_brings_raids() -> void:
	var left := world.at
	var points := _points()
	var rev: int = world.stored("base", ann, ann)["rev"]
	world.at += DAY
	var first := _sync_once()
	assert_eq([first["status"], first["events"], first["more"]], [OnlineApi.EVENTS, [], true], "at once, with none fought yet")
	assert_eq(world.stored("base", ann, ann)["rev"], rev, "and no base taken")
	assert_eq(world.stored("away", ann, ann)["from"], left)
	assert_eq(world.stored("guard", ann, ann)["last_seen"], world.at)
	assert_eq(world.work(1), 1)
	var second := _sync_once()
	assert_eq([second["events"].size(), second["more"]], [1, true], "the first, and more")
	assert_eq(world.work(), 2, "the others, one after the other")
	var third := _sync_once()
	assert_eq([third["events"].size(), third["more"]], [2, false])
	assert_eq(_sync_once()["status"], OnlineApi.OK)
	var attacks := _attacks()
	assert_eq(attacks.size(), 3)
	var after := left
	for attack: Dictionary in attacks:
		assert_eq([attack["defender"], attack["state"], attack["battle_rules"]], [ann, AttackRules.SETTLED, BattleSim.rules_stamp(world.catalog)])
		assert_true(attack["begun_at"] >= after + 300 and attack["begun_at"] <= after + 350, "%d, %d s after" % [
			attack["begun_at"], attack["begun_at"] - after])
		var row := world.stored("battle_log", attack["attack_id"], ann)
		assert_eq([row["side"], row["opponent"]], ["defense", attack["attacker"]])
		assert_true(row["at"] >= attack["begun_at"] and row["at"] <= attack["begun_at"] + 60)
		after = row["at"]
		var replay := world.ask(ann, "replay_get", {"attack_id": attack["attack_id"]}).payload
		assert_true(BattleVerify.run(world.catalog, replay["setup"], replay["result"])["matches"], "and its replay is real")
	assert_eq(_points(), points, "points only moved")
	_check_world()
	assert_true(world.stored("away", ann, ann).is_empty())
	assert_eq(_sync_once()["status"], OnlineApi.OK, "and that was all")
	world.at += DAY
	assert_eq(_come_back(), 3, "another absence, another three")
	_check_world()


## Units given to a player who goes away fight the raids of it, one after the other with those that are left, and the
## device hears of the same losses.
func test_reinforcements_defend_while_a_player_is_away() -> void:
	var fell := 0
	for turn: int in 4:
		_new_world()
		world.at += turn
		assert_eq(_come_back(), 0)
		var objects := OnlineObjects.new(world.host.storage)
		var base := objects.read("base", ann, ann)
		var state := BaseState.from_dict(world.catalog, base)
		var gift := {"op": "reinforced", "seq": state.online_seq + 1, "from": "somebody", "units": {"melee": 8}}
		assert_eq(state.apply(gift, state.now), "")
		assert_eq(objects.commit([{"collection": "base", "key": ann, "user_id": ann, "value": BaseSnapshot.stored_state(state, base["rev"] + 1,
			base["device"])}], [{"user_id": ann, "event": gift}], world.at), "")
		world.at += DAY
		assert_eq(_come_back(), 4, "the gift and three raids")
		var held := 8
		for attack: Dictionary in _attacks():
			var garrison: Dictionary = attack["setup"]["defender"].get("garrison", {}).get("units", {})
			assert_eq(garrison, {"melee": held} if held > 0 else {}, "those that were left")
			var lost: Dictionary = attack["result"].get("garrison_lost", {})
			assert_eq(world.stored("battle_log", attack["attack_id"], ann).get("reinforcements", {}), lost)
			held -= lost.get("melee", 0)
		assert_eq(world.bases[ann].reinforcements["melee"], held)
		_check_world()
		fell += 8 - held
	assert_true(fell > 0, "somebody fell")


func test_who_is_not_raided() -> void:
	for i: int in 100:
		world.at += 299
		assert_eq(_sync_once()["status"], OnlineApi.OK, "who is about")
	world.set_guard(ann, {"shield_until": world.at + DAY})
	world.at += DAY
	assert_eq(_come_back(), 0, "who is shielded")
	world.set_guard(ann, {"lock": {"attacker": "bob", "attack_id": "none", "until": world.at + DAY + 1}})
	world.at += DAY
	assert_eq(_come_back(), 0, "who is under attack")
	_new_world(func(online: Dictionary) -> void: online["matchmaking"]["min_cc"] = 2)
	world.at += DAY
	assert_eq(_come_back(), 0, "whose Command Center is below the least")
	world = World.new()
	ann = world.player("ann")
	world.set_guard(ann, {"shield_until": 0})
	world.at += DAY
	assert_eq(_sync_once()["status"], OnlineApi.OK, "whose server has no simulated players")


func test_a_shield_stops_the_next_raid() -> void:
	_new_world(func(online: Dictionary) -> void: online["shield"]["stars_seconds"] = [0, 1000, 1000, 1000])
	world.at += 2300
	assert_eq(_come_back(), 2, "a third would come after she is back")
	assert_true(_attacks()[1]["begun_at"] >= world.stored("battle_log", _attacks()[0]["attack_id"], ann)["at"] + 1000)
	_new_world(func(online: Dictionary) -> void: online["shield"]["stars_seconds"] = [0, 5000, 5000, 5000])
	world.at += DAY
	assert_eq(_come_back(), 1, "a long one holds until she is back")
	assert_true(world.stored("guard", ann, ann)["shield_until"] > world.at, "and stands")


func test_a_raid_is_the_same_wherever_the_host_stops() -> void:
	world.at += DAY
	_come_back()
	var expected := JSON.stringify([_attacks(), world.stored("guard", ann, ann), world.bases[ann].to_dict()["resources"]])
	# Stopped before each step in turn, and (-1) before every sync.
	for stop: int in range(-1, 8):
		_new_world()
		world.at += DAY
		var step := 0
		var status := ""
		while status != OnlineApi.OK and step < 20:
			if stop == -1 and step % 2 == 0 or step == stop:
				world.restart()
			if step % 2 == 0:
				status = _sync_once()["status"]
			else:
				world.work(1)
			step += 1
		assert_eq(JSON.stringify([_attacks(), world.stored("guard", ann, ann), world.bases[ann].to_dict()["resources"]]), expected,
			"stopped before step %d" % stop)
		_check_world()


func test_a_lost_answer_is_given_again() -> void:
	world.at += DAY
	var body := world.sync_body(ann)
	var first := world.ask(ann, "base_sync", body)
	assert_eq(world.ask(ann, "base_sync", body).payload["more"], first.payload["more"])
	world.work()
	# The events lost on the way come again; those shown do not.
	assert_eq(world.ask(ann, "base_sync", world.sync_body(ann)).payload["events"].size(), 3)
	assert_eq(_sync_once()["events"].size(), 3)
	assert_eq(_sync_once()["status"], OnlineApi.OK)
	assert_eq(_attacks().size(), 3)
	_check_world()


func test_nothing_else_happens_to_a_base_with_raids_due() -> void:
	var bob := world.player("bob")
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	world.at += DAY
	world.set_guard(bob, {"last_seen": world.at})
	_sync_once()
	world.offer(ann, bob)
	assert_eq(world.begin(ann, bob).message, OnlineApi.ERR_RAIDED, "no attack of hers")
	assert_eq(world.begin(bob, ann).message, Matchmaking.ERR_SEEN, "nor on her")
	var fresh := World.base(world.catalog, world.at - 100_000)
	world.bases[ann] = fresh
	var first := _sync_once({"take_over": true})
	assert_eq([first["events"], first["more"]], [[], true], "another base takes this one's place once they are fought")
	world.work()
	var taken := _sync_once({"take_over": true})
	assert_eq([taken["events"][0]["op"], taken["events"][0]["seq"], taken["more"]], ["link", 3, false])
	assert_eq(_sync_once()["status"], OnlineApi.OK)
	assert_eq(_attacks().filter(func(attack: Dictionary) -> bool: return attack["defender"] == ann).size(), 3)
	assert_eq(world.bases[ann].resources["metal"], fresh.resources["metal"], "and has lost nothing")
	_check_world()


## Whoever comes back by another call than a sync is told the same: the raids of the time away come first, and
## as many as a sync would have found.
func test_no_call_goes_past_raids_that_are_due() -> void:
	for first: String in ["targets_find", "target_scout", "attack_begin"]:
		_new_world()
		var bob := world.player("bob")
		world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
		world.at += DAY
		world.offer(ann, bob)
		var calls := {
			"targets_find": func() -> BackendResult: return world.ask(ann, "targets_find", {"request_id": "f%d" % world.at, "refresh": true}),
			"target_scout": func() -> BackendResult: return world.ask(ann, "target_scout", {"user_id": bob}),
			"attack_begin": func() -> BackendResult: return world.begin(ann, bob),
		}
		assert_eq(calls[first].call().message, OnlineApi.ERR_RAIDED, first)
		for id: String in calls:
			assert_eq(calls[id].call().message, OnlineApi.ERR_RAIDED, "%s after %s" % [id, first])
		world.work()
		var ticket := world.begin(ann, bob)
		assert_true(ticket.ok, ticket.message)
		assert_true(world.submit(ann, ticket.payload, world.fight(ticket.payload)).ok)
		assert_eq(_come_back(), 4, "three defenses and the attack")
		assert_eq(_attacks().size(), 4)
		assert_eq(world.stored("guard", ann, ann)["last_seen"], world.at)
		_check_world()


## An attack begun before any raid was due and submitted after one is: the raid goes first, and the attack is still
## there to be settled.
func test_a_submission_waits_for_a_raid() -> void:
	_new_world(func(online: Dictionary) -> void: online["attack"]["grace_seconds"] = 500)
	var bob := world.player("bob")
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	world.at += 359
	var ticket := world.begin(ann, bob)
	assert_true(ticket.ok, ticket.message)
	world.at += 60
	var result := world.fight(ticket.payload)
	assert_eq(world.submit(ann, ticket.payload, result).message, OnlineApi.ERR_RAIDED)
	assert_eq(world.work(), 1)
	assert_true(world.submit(ann, ticket.payload, result).ok)
	assert_eq(_come_back(), 2)
	_check_world()


## A battle that closes as one never fought is no raid, and nobody waits for it.
func test_a_raid_that_cannot_be_settled_does_not_count() -> void:
	# Below what a catalog may hold: a battle that lasts its time ends with the attack's.
	world.catalog.online["attack"]["grace_seconds"] = 0
	world.catalog.battle_seconds = 5
	world.rpcs._stamp = BattleSim.rules_stamp(world.catalog)
	var points := _points()
	world.at += DAY
	assert_true(_sync_once()["more"])
	world.work()
	assert_eq(_sync_once()["status"], OnlineApi.OK, "and she goes on")
	assert_eq([_attacks(), _points()], [[], points])
	assert_eq(world.rpcs.raid_now(ann, world.at)["ok"], true, "one over in the same second is fought")
	assert_eq(_come_back(), 1)
	_check_world()


## The base tied to the account a moment before the game was killed: told so again after the time away, with
## the raids behind it.
func test_raids_on_a_base_that_never_heard_its_link() -> void:
	var cat := world.sign_in("the-device-of-cat")
	world.bases[cat] = World.base(world.catalog, world.at - 100_000)
	world.ask(cat, "base_sync", world.sync_body(cat))
	world.set_guard(cat, {"shield_until": 0})
	ann = cat
	world.at += DAY
	var told := _sync_once()
	assert_eq([told["events"][0]["op"], told["more"]], ["link", true])
	assert_eq(_come_back(), 3)
	_check_world()


func test_a_raid_when_asked_for() -> void:
	world.set_guard(ann, {"shield_until": world.at + 900})
	assert_eq(world.rpcs.raid_now(ann, world.at), OnlineHost.success(), "whatever the shield, and she is about")
	assert_eq(_come_back(), 1)
	assert_true(world.stored("guard", ann, ann)["shield_until"] >= world.at + 900, "which is no shorter for it")
	assert_eq(world.stored("guard", ann, ann)["last_seen"], world.at)
	_check_world()
	assert_eq(world.rpcs.raid_now("nobody", world.at)["message"], OnlineApi.ERR_NO_BASE)
	for id: String in ["raid_now", "work_raid"]:
		assert_eq(world.ask(ann, id, {}).code, BackendResult.NOT_FOUND, "no client can ask for it")


## Two players and the simulated ones through many absences, attacks of their own between them, the host
## stopped now and then.
func test_a_long_mixed_run() -> void:
	var rng := SeededRng.new(5)
	var bob := world.player("bob")
	var users: Array[String] = [ann, bob]
	var points := _points()
	var defenses := 0
	for turn: int in 60:
		world.at += rng.range_int(5, 900)
		ann = users[rng.range_int(0, 1)]
		if rng.chance(1, 5):
			world.restart()
		defenses += _come_back()
		if rng.chance(1, 2):
			world.bases[ann].army["melee"] = 10
			_sync_once()
			var found := world.ask(ann, "targets_find", {"request_id": "find-%d" % turn, "refresh": true})
			var targets: Array = found.payload["targets"]
			if not targets.is_empty():
				var ticket := world.ask(ann, "attack_begin", {"request_id": "attack-%d" % turn,
					"battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": targets[0]["user_id"]})
				if ticket.ok and rng.chance(3, 4):
					world.at += 20
					assert_true(world.submit(ann, ticket.payload, world.fight(ticket.payload)).ok)
				elif ticket.ok:
					world.at += 80
			_come_back()
	for user: String in users:
		world.at += 100
		ann = user
		_come_back()
		_come_back()
		_check_world()
	assert_eq(_points(), points)
	assert_true(defenses > 20, "%d defenses" % defenses)
	for object: Dictionary in world.host.storage.all("attacks"):
		assert_true(object["value"]["state"] != AttackRules.OPEN)
