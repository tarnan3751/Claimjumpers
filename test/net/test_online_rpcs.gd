extends TestCase
## The online game's server functions, each asked through the host's door by two or three players.

const World := preload("res://test/support/online_world.gd")
const Between := preload("res://test/support/between.gd")
const Fixtures := preload("res://test/support/fixtures.gd")

var world: World
var ann: String
var bob: String


func before_each() -> void:
	_new_world()


## Ann and bob, in step, bob's shield gone and nobody about.
func _new_world(change: Callable = Callable()) -> void:
	world = World.new(change)
	ann = world.player("ann")
	bob = world.player("bob")
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})


func _rejects(result: BackendResult, code: String, what: String = "") -> void:
	assert_eq([result.code, result.message], [BackendResult.REJECTED, code], what if what != "" else code)


# --- base_sync -------------------------------------------------------------------

func test_a_first_base_is_linked_and_stored() -> void:
	var cat := world.sign_in("the-device-of-cat")
	world.bases[cat] = World.base(world.catalog, world.at - 100_000)
	assert_eq(world.ask(cat, "base_sync", world.sync_body(cat, {"base": {}})).message, OnlineApi.ERR_NO_BASE)
	var first := world.ask(cat, "base_sync", world.sync_body(cat))
	assert_eq(first.payload["status"], OnlineApi.EVENTS)
	assert_eq(first.payload["events"], [{"op": "link", "account": cat, "seq": 0}])
	assert_eq(world.stored("base", cat, cat)["online"], {"account": cat, "seq": 0})
	# The answer lost: the base as it was, sent again, is told the same.
	var again := world.ask(cat, "base_sync", world.sync_body(cat))
	assert_eq(again.payload["events"], first.payload["events"])
	var synced := world.sync(cat)
	assert_eq(synced["status"], OnlineApi.OK)
	assert_eq(synced["player"], {"user_id": cat, "name": "Colonist0003", "cc": 1, "points": 500, "tier": 1,
		"seed": OnlineRpcs.planet_seed(cat)})
	assert_eq(synced["shield_until"], world.at + 1000)
	assert_eq(world.stored("guard", cat, cat)["last_seen"], world.at)
	_same_base(cat)


## The client's base and the server's copy are one.
func _same_base(user: String) -> void:
	var stored := BaseState.from_dict(world.catalog, world.stored("base", user, user))
	stored.advance_to(world.at)
	var mine := world.bases[user]
	mine.advance_to(world.at)
	var a := stored.to_dict()
	var b := mine.to_dict()
	b["raids"] = []
	assert_eq(JSON.stringify(a), JSON.stringify(b), "the two bases of %s" % user)


func test_a_beat_without_a_base_keeps_a_player_present() -> void:
	world.at += 500
	var body := world.sync_body(ann)
	body.erase("base")
	var result := world.ask(ann, "base_sync", body)
	assert_eq(result.payload["status"], OnlineApi.OK)
	assert_eq(world.stored("guard", ann, ann)["last_seen"], world.at)


func test_an_upload_is_refused_for_each_reason() -> void:
	var rev: int = world.stored("base", ann, ann)["rev"]
	var changes := {
		"more than it can hold": func(save: Dictionary) -> void: save["resources"]["metal"] = 10_000_000,
		"another version": func(save: Dictionary) -> void: save["version"] = 6,
		"junk": func(save: Dictionary) -> void: save["buildings"] = "none",
		"another account inside": func(save: Dictionary) -> void: save["online"]["account"] = bob,
		"another seq inside": func(save: Dictionary) -> void: save["online"]["seq"] = 3,
	}
	for what: String in changes:
		var body := world.sync_body(ann)
		changes[what].call(body["base"])
		_rejects(world.ask(ann, "base_sync", body), OnlineApi.ERR_BAD_BASE, what)
	for ahead: int in [TimeSource.HOLD_SECONDS, TimeSource.HOLD_SECONDS + 1]:
		var body := world.sync_body(ann)
		body["base"]["now"] = world.at + ahead
		var result := world.ask(ann, "base_sync", body)
		if ahead > TimeSource.HOLD_SECONDS:
			_rejects(result, BaseState.ERR_BAD_CLOCK, "a base from the future")
		else:
			assert_eq(result.payload["status"], OnlineApi.OK, "as far ahead as a clock is held")
	assert_eq(world.stored("base", ann, ann)["rev"], rev + 1, "only the last was stored")


func test_a_base_that_does_not_follow_is_a_conflict() -> void:
	var rev: int = world.stored("base", ann, ann)["rev"]
	var other := World.base(world.catalog, world.at - 100_001)
	var fresh := other.to_dict()
	for case: Array in [["another account's", {"account": bob, "base": fresh}], ["a new base", {"account": "", "base": fresh}],
			["this base unlinked, from another device", {"account": "", "device": "another", "starting": true}],
			["one ahead of the server, from another device", {"seq": 5, "device": "another", "starting": true}],
			["another device's, not up to date", {"device": "another", "rev": rev - 1, "starting": true}]]:
		var result := world.ask(ann, "base_sync", world.sync_body(ann, case[1]))
		assert_eq(result.payload.get("status"), OnlineApi.CONFLICT, case[0])
	assert_eq(world.stored("base", ann, ann)["rev"], rev, "nothing was stored")
	assert_eq(world.ask(ann, "base_sync", world.sync_body(ann, {"device": "another", "rev": rev, "starting": true})).payload["status"],
		OnlineApi.OK, "another device that has the last base goes on from it")


func test_one_device_is_the_active_one() -> void:
	var rev: int = world.stored("base", ann, ann)["rev"]
	assert_eq(world.ask(ann, "base_sync", world.sync_body(ann, {"device": "another", "rev": rev})).payload["status"],
		OnlineApi.SUPERSEDED)
	world.ask(ann, "base_sync", world.sync_body(ann, {"device": "another", "rev": rev, "starting": true}))
	assert_eq(world.ask(ann, "base_sync", world.sync_body(ann)).payload["status"], OnlineApi.SUPERSEDED,
		"the one it was taken from")


func test_other_rules_are_told_to_update() -> void:
	_rejects(world.ask(ann, "base_sync", world.sync_body(ann, {"battle_rules": "1-other"})), OnlineApi.ERR_UPDATE)
	_rejects(world.ask(ann, "attack_begin", {"request_id": "r", "battle_rules": "1-other", "user_id": bob}), OnlineApi.ERR_UPDATE)


# --- Targets ---------------------------------------------------------------------

func test_targets_are_offered_and_kept_until_a_new_set_is_due() -> void:
	for name: String in ["cat", "dan", "eve", "fay"]:
		world.set_guard(world.player(name), {"shield_until": 0, "last_seen": 0})
	var find := func(refresh: bool) -> Dictionary:
		world._asked += 1
		return world.ask(ann, "targets_find", {"request_id": "find-%d" % world._asked, "refresh": refresh}).payload
	var ids := func(found: Dictionary) -> Array: return found["targets"].map(func(card: Dictionary) -> String: return card["user_id"])
	var first: Dictionary = find.call(false)
	assert_eq(first["targets"].size(), 2)
	assert_eq(first["refresh_at"], world.at + 100)
	assert_eq(first["targets"][0]["seed"], OnlineRpcs.planet_seed(first["targets"][0]["user_id"]))
	world.at += 99
	assert_eq(ids.call(find.call(true)), ids.call(first), "not due yet")
	world.at += 1
	assert_eq(ids.call(find.call(false)), ids.call(first), "due, and not asked for")
	var second: Dictionary = find.call(true)
	for id: String in ids.call(second):
		assert_false(ids.call(first).has(id), "the last ones are passed over")
	var target: String = ids.call(second)[0]
	assert_true(world.begin(ann, target).ok)
	assert_eq(world.stored("offers", ann, ann)["targets"].size(), 2, "as offered, not by the test's hand")
	var third: Dictionary = find.call(false)
	assert_false(ids.call(third).has(target), "an attack uses a set up")


func test_nobody_new_to_offer_offers_the_last_again() -> void:
	var first := world.ask(ann, "targets_find", {"request_id": "a", "refresh": true}).payload
	assert_eq(first["targets"].map(func(card: Dictionary) -> String: return card["user_id"]), [bob])
	world.at += 100
	var again := world.ask(ann, "targets_find", {"request_id": "b", "refresh": true}).payload
	assert_eq(again["targets"][0]["user_id"], bob)


## Raids on the offered until nobody is left to raid, never asking for another set.
func test_a_set_kept_for_good_is_worth_one_attack() -> void:
	var cat := world.player("cat")
	world.set_guard(cat, {"shield_until": 0, "last_seen": 0})
	var found := world.ask(ann, "targets_find", {"request_id": "f", "refresh": true}).payload
	var ids: Array = found["targets"].map(func(card: Dictionary) -> String: return card["user_id"])
	assert_eq(ids.size(), 2)
	var ask := func(id: String, target: String) -> BackendResult:
		world._asked += 1
		return world.ask(ann, id, {"request_id": "q%d" % world._asked, "battle_rules": BattleSim.rules_stamp(world.catalog),
			"user_id": target})
	world.at += 300
	assert_true(ask.call("target_scout", ids[1]).ok, "a free set is due, this one still stands")
	var ticket: Dictionary = ask.call("attack_begin", ids[0]).payload
	for target: String in ids:
		_rejects(ask.call("target_scout", target), Matchmaking.ERR_NOT_OFFERED, "used up as the attack begins")
	assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
	for later: int in [1, 100_000, 1000]:
		world.at += later
		for target: String in ids:
			world.set_guard(target, {"shield_until": 0, "last_seen": 0})
			_rejects(ask.call("target_scout", target), Matchmaking.ERR_NOT_OFFERED, "%d s later" % later)
			_rejects(ask.call("attack_begin", target), Matchmaking.ERR_NOT_OFFERED, "%d s later" % later)
	# A new set, in the second its attack began too, and one that lapses.
	found = world.ask(ann, "targets_find", {"request_id": "g", "refresh": false}).payload
	assert_true(ask.call("target_scout", found["targets"][0]["user_id"]).ok)
	world.at += 400
	_rejects(ask.call("target_scout", found["targets"][0]["user_id"]), Matchmaking.ERR_NOT_OFFERED, "lapsed")
	found = world.ask(ann, "targets_find", {"request_id": "h", "refresh": false}).payload
	assert_true(ask.call("target_scout", found["targets"][0]["user_id"]).ok, "and only asking brings another")


func test_an_empty_offer_uses_nothing_up() -> void:
	_new_world(func(online: Dictionary) -> void: online["matchmaking"]["min_cc"] = 2)
	assert_eq(world.ask(ann, "targets_find", {"request_id": "a", "refresh": true}).payload["targets"], [])
	for user: String in [ann, bob]:
		var card := world.stored("player", user, user).merged({"cc": 2}, true)
		world.host.storage.put("player", user, user, card, 2, 0, "", world.at)
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	assert_eq(world.ask(ann, "targets_find", {"request_id": "b", "refresh": false}).payload["targets"].size(), 1,
		"the moment there is somebody")


func test_a_scout_sees_a_base_as_it_is_now_and_nothing_hidden() -> void:
	_rejects(world.ask(ann, "target_scout", {"user_id": bob}), Matchmaking.ERR_NOT_OFFERED, "nobody he was not offered")
	world.offer(ann, bob)
	var state := world.bases[bob]
	state.apply({"op": "place", "type": "extractor", "cell": [30, 30]}, world.at)
	world.sync(bob)
	world.at += 360
	var seen := world.ask(ann, "target_scout", {"user_id": bob}).payload
	assert_eq(seen["card"]["user_id"], bob)
	state.advance_to(world.at)
	assert_eq(seen["defender"], BaseSnapshot.scouted(world.catalog, BaseSnapshot.defender_of(state)))
	world.offer(ann, "nobody")
	assert_eq(world.ask(ann, "target_scout", {"user_id": "nobody"}).code, BackendResult.NOT_FOUND)


# --- An attack -------------------------------------------------------------------

func test_an_attack_from_beginning_to_both_sides_settled() -> void:
	var begun := world.begin(ann, bob)
	assert_true(begun.ok, begun.message)
	var ticket := begun.payload
	assert_eq(ticket["expires_at"], world.at + 70)
	assert_eq(ticket["setup"]["seed"], OnlineRpcs.planet_seed(bob))
	assert_eq(ticket["battle_rules"], BattleSim.rules_stamp(world.catalog))
	world.at += 30
	var result := world.fight(ticket)
	assert_true(result["stars"] > 0 and result["loot"]["metal"] > 0, "a raid worth the name: %d stars" % result["stars"])
	var before: Dictionary = world.bases[bob].resources.duplicate()
	var settled := world.submit(ann, ticket, result)
	assert_true(settled.ok, settled.message)
	assert_eq(settled.payload["corrected"], false)
	assert_eq(settled.payload["outcome"]["loot"], result["loot"])
	assert_eq(settled.payload["events"].size(), 1)
	assert_eq(world.sync(ann)["status"], OnlineApi.OK)
	assert_eq(world.bases[ann].online_seq, 1)
	assert_eq(world.bases[ann].army["melee"], 10 - int(result["deployed"]["melee"]))
	_same_base(ann)
	# Bob hears of it as he next syncs.
	assert_eq(world.host.take_pushes().map(func(push: Dictionary) -> String: return push["user_id"]), [bob])
	assert_eq(world.sync(bob)["status"], OnlineApi.OK)
	assert_eq(world.bases[bob].resources["metal"], before["metal"] - result["loot"]["metal"])
	_same_base(bob)
	for user: String in [ann, bob]:
		assert_eq(world.stored("battle_log", ticket["attack_id"], user)["side"], "attack" if user == ann else "defence")
		assert_eq(world.stored("battle_log", ticket["attack_id"], user)["battle_rules"], ticket["battle_rules"])
		assert_eq(world.stored("inbox", user, user)["events"], [], "shown, and let go")
		var replay := world.ask(user, "replay_get", {"attack_id": ticket["attack_id"]}).payload
		var run := BattleVerify.run(world.catalog, replay["setup"], replay["result"])
		assert_eq([run["refused"], run["matches"]], ["", true], "the replay gives the same battle")
	var cat := world.player("cat")
	assert_eq(world.ask(cat, "replay_get", {"attack_id": ticket["attack_id"]}).code, BackendResult.NOT_FOUND, "not hers")
	var rows := BackendResult.parse(world.host.answer(JSON.stringify({"token": world.tokens[bob], "call": "list_objects",
		"args": {"collection": "battle_log", "user_id": bob, "limit": 10, "cursor": ""}}), world.at)).payload["objects"] as Array
	assert_eq(rows.size(), 1, "his own log is his to read")


func test_every_refusal_of_the_rules_arrives_with_its_code() -> void:
	var cases := {
		Matchmaking.ERR_SHIELDED: func() -> void: world.set_guard(bob, {"shield_until": world.at + 1}),
		Matchmaking.ERR_SEEN: func() -> void: world.set_guard(bob, {"last_seen": world.at}),
		Matchmaking.ERR_LEVELS: func() -> void: _set_cc(bob, 3),
		AttackRules.ERR_NO_ARMY: func() -> void:
			world.bases[ann].army["melee"] = 0
			world.sync(ann),
		AttackRules.ERR_ATTACKING: func() -> void:
			var cat := world.player("cat")
			world.set_guard(cat, {"shield_until": 0, "last_seen": 0})
			assert_true(world.begin(ann, cat).ok),
		Matchmaking.ERR_LOCKED: func() -> void: assert_true(world.begin(world.player("cat"), bob).ok),
		AttackRules.ERR_WRONG_PLAYER: func() -> void:
			var base := world.stored("base", bob, bob).duplicate(true)
			base["online"]["account"] = "somebody"
			world.host.storage.put("base", bob, bob, base, 1, 0, "", world.at),
	}
	for code: String in cases:
		_new_world()
		cases[code].call()
		_rejects(world.begin(ann, bob), code)
	_new_world()
	_rejects(world.ask(ann, "attack_begin", {"request_id": "r", "battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": bob}),
		Matchmaking.ERR_NOT_OFFERED)
	_rejects(world.begin(ann, ann), AttackRules.ERR_SELF)
	assert_eq(world.begin(ann, "nobody").code, BackendResult.NOT_FOUND)
	_new_world(func(online: Dictionary) -> void: online["matchmaking"]["min_cc"] = 2)
	_rejects(world.begin(ann, bob), BaseState.ERR_CC_LEVEL)
	var bare := OnlineHost.new("secret")
	var rpcs := OnlineRpcs.new(bare, Fixtures.expedition_catalog())
	assert_eq(bare.handle(ann, {"call": "rpc", "args": {"id": "target_scout", "payload": {"user_id": bob}}}, 5)["message"],
		AttackRules.ERR_NO_RULES)
	assert_true(rpcs != null)


func _set_cc(user: String, level: int) -> void:
	var base := world.stored("base", user, user).duplicate(true)
	base["buildings"][0]["level"] = level
	base["buildings"][0]["target_level"] = level
	world.host.storage.put("base", user, user, base, 1, 0, "", world.at)


func test_two_raiders_and_one_lock() -> void:
	var cat := world.player("cat")
	var ticket := world.begin(ann, bob).payload
	_rejects(world.begin(cat, bob), Matchmaking.ERR_LOCKED)
	assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
	_rejects(world.begin(cat, bob), Matchmaking.ERR_SHIELDED, "and then his shield")


## Two hosts' worth of raiders cannot both take a lock read free: the batch checks what it read.
func test_a_batch_whose_objects_moved_is_not_stored() -> void:
	world.rpcs._objects._versions.clear()
	var guard := world.rpcs._read("guard", bob, bob)
	world.set_guard(bob, {"lock": {"attacker": ann, "attack_id": "x", "until": world.at + 9}})
	var before := world.host.to_text()
	assert_eq(world.rpcs._commit([OnlineRpcs._own("offers", {"user_id": bob}), OnlineRpcs._own("guard", guard)],
		[{"user_id": bob, "event": {"seq": 1}}], world.at), BackendResult.CONFLICT)
	assert_eq(world.host.to_text(), before, "all or none")


func test_a_repeated_request_settles_once() -> void:
	var ticket := world.begin(ann, bob, "the begin").payload
	assert_eq(world.begin(ann, bob, "the begin").payload["attack_id"], ticket["attack_id"], "the answer lost, asked again")
	var result := world.fight(ticket)
	var first := world.submit(ann, ticket, result, "the submit").payload
	var again := world.submit(ann, ticket, result, "the submit").payload
	first.erase("server_time")
	again.erase("server_time")
	assert_eq(JSON.stringify(again), JSON.stringify(first))
	var another := world.submit(ann, ticket, result).payload
	assert_eq(another["outcome"], first["outcome"], "under another request_id too")
	assert_eq(world.stored("base", ann, ann)["seq"], 1)
	assert_eq(world.stored("base", bob, bob)["seq"], 1)


func test_a_claim_is_corrected() -> void:
	var ticket := world.begin(ann, bob).payload
	var result := world.fight(ticket)
	var claim := result.duplicate(true)
	claim["stars"] = 3
	claim["loot"]["metal"] = 1_000_000
	var settled := world.submit(ann, ticket, claim).payload
	assert_eq(settled["corrected"], true)
	assert_eq(settled["outcome"]["loot"], result["loot"], "the server's own run stands")


func test_a_battle_cut_short_runs_on_and_a_false_one_is_a_defeat() -> void:
	var ticket := world.begin(ann, bob).payload
	var result := world.fight(ticket)
	result["commands"] = (result["commands"] as Array).slice(0, 3)
	var settled := world.submit(ann, ticket, result).payload
	assert_eq(settled["outcome"]["state"], AttackRules.SETTLED)
	assert_eq(settled["events"][0]["deployed"], {"melee": 3})
	world.sync(ann)
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	ticket = world.begin(ann, bob).payload
	result = world.fight(ticket)
	result["commands"].append({"op": "deploy", "tick": 100_000, "unit": "melee", "cell": [0, 0]})
	settled = world.submit(ann, ticket, result).payload
	assert_eq([settled["outcome"]["state"], settled["outcome"]["refused"]], [AttackRules.EXPIRED, BattleVerify.ERR_COMMAND_REJECTED])
	_rejects(world.ask(ann, "replay_get", {"attack_id": ticket["attack_id"]}), OnlineApi.ERR_NO_BATTLE)


func test_an_attack_expires_when_either_player_is_next_touched() -> void:
	var touches := {
		"the attacker's beat": func() -> void: world.sync(ann),
		"the defender's beat": func() -> void: world.sync(bob),
		"another raider's scout": func() -> void:
			world.offer(world.tokens.keys()[2], bob)
			assert_true(world.ask(world.tokens.keys()[2], "target_scout", {"user_id": bob}).ok),
		"another raider looking for players": func() -> void:
			world.ask(world.tokens.keys()[2], "targets_find", {"request_id": "f", "refresh": true}),
		"another raider's attack": func() -> void: assert_true(world.begin(world.tokens.keys()[2], bob).ok),
		"the late submission": func() -> void: pass,
	}
	for touch: String in touches:
		_new_world()
		world.player("cat")
		var ticket := world.begin(ann, bob).payload
		var result := world.fight(ticket)
		world.at += 69
		world.ask(ann, "target_scout", {"user_id": bob})
		assert_eq(world.stored("attacks", ticket["attack_id"], "")["state"], AttackRules.OPEN, "not before its time")
		world.at += 1
		touches[touch].call()
		if touch != "the late submission":
			assert_eq(world.stored("attacks", ticket["attack_id"], "")["state"], AttackRules.EXPIRED, touch)
		var late := world.submit(ann, ticket, result).payload
		assert_eq([late["outcome"]["state"], late["outcome"]["points"], late["events"]], [AttackRules.EXPIRED, -20, []], touch)
		assert_eq(world.stored("player", ann, ann)["points"], 480)
		assert_eq(world.stored("player", bob, bob)["points"], 520)
		assert_eq(world.stored("guard", ann, ann)["attacking"], {})


func test_events_are_delivered_in_order_and_applied_once() -> void:
	# Three raids on bob while he is away, and one of his own between them.
	var raiders: Array[String] = [ann, world.player("cat"), world.player("dan")]
	for i: int in 3:
		world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
		var ticket := world.begin(raiders[i], bob).payload
		assert_true(world.submit(raiders[i], ticket, world.fight(ticket)).ok)
		world.at += 40
	var behind := world.ask(bob, "base_sync", world.sync_body(bob)).payload
	assert_eq(behind["status"], OnlineApi.EVENTS)
	assert_eq(behind["events"].map(func(event: Dictionary) -> int: return event["seq"]), [1, 2, 3])
	# He takes one, and the answer to that sync is lost: the rest come again, without it.
	world.bases[bob].apply(behind["events"][0], world.at)
	var rest := world.ask(bob, "base_sync", world.sync_body(bob)).payload
	assert_eq(rest["events"].map(func(event: Dictionary) -> int: return event["seq"]), [2, 3])
	# What he did meanwhile, on a base the server has not seen, is kept.
	assert_eq(world.bases[bob].apply({"op": "place", "type": "extractor", "cell": [30, 30]}, world.at), "")
	assert_eq(world.sync(bob)["status"], OnlineApi.OK)
	assert_eq(world.bases[bob].online_seq, 3)
	_same_base(bob)
	assert_eq(world.sync(bob)["status"], OnlineApi.OK, "and no event comes twice")
	assert_eq(world.bases[bob].online_seq, 3)


func test_old_battles_are_let_go() -> void:
	var first := ""
	for i: int in OnlineApi.LOG_KEPT + 2:
		world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
		var begun := world.begin(ann, bob)
		assert_true(begun.ok, begun.message)
		first = begun.payload["attack_id"] if first == "" else first
		world.at += 70
		world.sync(ann)
	assert_eq(world.host.storage.all("battle_log", ann).size(), OnlineApi.LOG_KEPT)
	assert_eq(world.host.storage.all("battle_log", bob).size(), OnlineApi.LOG_KEPT)
	assert_eq(world.host.storage.all("attacks").size(), OnlineApi.LOG_KEPT)
	assert_true(world.stored("attacks", first, "").is_empty(), "the oldest first")


## Bob lets an attack on cat run out, and before anybody touches either of them ann settles hers on bob:
## his goes first, as its time was up first, and so do his points.
func test_a_late_attack_goes_before_whatever_touches_its_players() -> void:
	var cat := world.player("cat")
	world.set_guard(cat, {"shield_until": 0, "last_seen": 0})
	var his := world.begin(bob, cat).payload
	world.at += 50
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	var hers := world.begin(ann, bob).payload
	var result := world.fight(hers)
	world.at += 30
	var settled := world.submit(ann, hers, result).payload
	assert_eq(world.stored("attacks", his["attack_id"], "")["state"], AttackRules.EXPIRED)
	assert_eq(settled["outcome"]["points"], LeagueRules.points_for(world.catalog, 500, 480, result["stars"]), "on the points he had left")
	assert_eq(world.stored("player", cat, cat)["points"], 520)


func test_a_base_takes_over_whatever_the_server_holds() -> void:
	var ticket := world.begin(ann, bob).payload
	assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
	# Bob's base is behind; another, new to the account, takes its place.
	var fresh := World.base(world.catalog, world.at - 100_001)
	world.bases[bob] = fresh
	var refused := world.ask(bob, "base_sync", world.sync_body(bob)).payload
	assert_eq(refused["status"], OnlineApi.CONFLICT)
	_rejects(world.ask(bob, "base_sync", world.sync_body(bob, {"take_over": true, "base": {}})), OnlineApi.ERR_NO_BASE)
	for what: String in ["taken", "the answer lost, asked again"]:
		var taken := world.ask(bob, "base_sync", world.sync_body(bob, {"take_over": true, "device": "another"})).payload
		assert_eq(taken["events"], [{"op": "link", "account": bob, "seq": 1}], what)
	fresh.apply({"op": "link", "account": bob, "seq": 1}, world.at)
	var metal := fresh.resources["metal"]
	assert_eq(world.sync(bob, {"device": "another"})["status"], OnlineApi.OK)
	assert_eq([fresh.resources["metal"], fresh.online_seq], [metal, 1], "the loss stays with the base that had it")
	assert_eq(world.stored("inbox", bob, bob)["events"], [])
	_same_base(bob)
	assert_eq(world.sync(bob)["status"], OnlineApi.SUPERSEDED, "the device it was taken from")
	# Killed before it saved the link, whatever its base said of itself: told again, and what came since after.
	var raider := world.player("cat")
	for unheard: Dictionary in [{"account": "", "seq": 0}, {"account": ann, "seq": 7}, {"account": bob, "seq": 0}, {"account": bob, "seq": 9}]:
		fresh.online_account = unheard["account"]
		fresh.online_seq = unheard["seq"]
		var number: int = world.stored("base", bob, bob)["seq"]
		assert_eq(world.ask(bob, "base_sync", world.sync_body(bob, {"take_over": true, "device": "another"})).payload["status"], OnlineApi.EVENTS)
		world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
		world.at += 200
		# What the last raid spent, and then ten again.
		world.sync(raider)
		world.bases[raider].army["melee"] = 10
		assert_eq(world.sync(raider)["status"], OnlineApi.OK)
		var begun := world.begin(raider, bob)
		assert_true(begun.ok, begun.message)
		assert_true(world.submit(raider, begun.payload, world.fight(begun.payload)).ok)
		for time: int in 2:
			var told := world.ask(bob, "base_sync", world.sync_body(bob, {"device": "another"})).payload
			assert_eq(told["events"], [{"op": "link", "account": bob, "seq": number}], "%s, asked %d times" % [unheard, time + 1])
		assert_eq(world.sync(bob, {"device": "another"})["status"], OnlineApi.OK)
		assert_eq(fresh.online_seq, number + 1, "and the raid since")
		_same_base(bob)
		# Heard once, those numbers are an old base's.
		if unheard["account"] != bob or unheard["seq"] > number + 1:
			assert_eq(world.ask(bob, "base_sync", world.sync_body(bob, unheard.merged({"device": "another"}))).payload["status"],
				OnlineApi.CONFLICT, str(unheard))
	# One of another account's, or ahead of the server, may be taken over with as well.
	fresh.apply({"op": "link", "account": ann, "seq": 9}, world.at)
	assert_eq(world.ask(bob, "base_sync", world.sync_body(bob, {"take_over": true})).payload["status"], OnlineApi.EVENTS)
	var body := world.sync_body(bob, {"take_over": true})
	body["base"]["resources"]["metal"] = 10_000_000
	_rejects(world.ask(bob, "base_sync", body), OnlineApi.ERR_BAD_BASE, "but never one that cannot be")


## A copy of the base from before a raid, put back after it, as a phone's backup may be: nothing the server
## did is undone.
func test_an_old_save_put_back_is_a_conflict() -> void:
	for side: String in ["attacker", "defender"]:
		_new_world()
		var user := ann if side == "attacker" else bob
		var old := world.bases[user].to_dict()
		var ticket := world.begin(ann, bob).payload
		assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
		assert_eq(world.sync(user)["status"], OnlineApi.OK, "the raid is in the base")
		var after := JSON.stringify(world.stored("base", user, user))
		world.bases[user] = BaseState.from_dict(world.catalog, old)
		for starting: bool in [true, false]:
			assert_eq(world.ask(user, "base_sync", world.sync_body(user, {"starting": starting})).payload.get("status"), OnlineApi.CONFLICT, side)
		assert_eq(JSON.stringify(world.stored("base", user, user)), after, "%s: nothing undone" % side)


## A server's file put back from before what the base has had: no event is paid a second time.
func test_a_base_ahead_of_its_server_is_a_conflict() -> void:
	var ticket := world.begin(ann, bob).payload
	assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
	world.sync(ann)
	var stored := world.stored("base", ann, ann).duplicate(true)
	stored["seq"] = 1
	stored["online"]["seq"] = 1
	world.host.storage.put("base", ann, ann, stored, 1, 0, "", world.at)
	world.host.storage.put("inbox", ann, ann, {"user_id": ann, "events": [
		{"op": "defence_loss", "seq": 1, "attack_id": "x", "loot": {"metal": 1}}]}, 0, 0, "", world.at)
	world.bases[ann].online_seq = 2
	var metal := world.bases[ann].resources["metal"]
	assert_eq(world.sync(ann)["status"], OnlineApi.CONFLICT)
	assert_eq(world.bases[ann].resources["metal"], metal)


func test_a_take_over_ends_the_attack_that_is_open() -> void:
	var ticket := world.begin(ann, bob).payload
	var result := world.fight(ticket)
	world.bases[ann] = World.base(world.catalog, world.at - 100_001)
	var refused := world.sync_body(ann, {"take_over": true})
	refused["base"]["resources"]["metal"] = 10_000_000
	world.ask(ann, "base_sync", refused)
	assert_eq(world.stored("attacks", ticket["attack_id"], "")["state"], AttackRules.OPEN, "not for a base that is refused")
	assert_eq(world.ask(ann, "base_sync", world.sync_body(ann, {"take_over": true})).payload["status"], OnlineApi.EVENTS)
	assert_eq(world.stored("attacks", ticket["attack_id"], "")["state"], AttackRules.EXPIRED)
	assert_eq([world.stored("guard", ann, ann)["attacking"], world.stored("guard", bob, bob)["lock"]], [{}, {}])
	assert_eq(world.stored("player", ann, ann)["points"], 480)
	var late := world.submit(ann, ticket, result).payload
	assert_eq([late["outcome"]["state"], late["events"]], [AttackRules.EXPIRED, []], "nothing comes to the new base")
	assert_eq(world.sync(ann)["status"], OnlineApi.OK)
	assert_eq(world.bases[ann].online_seq, 0)
	_same_base(ann)


## A guard may name an attack that is there no more: it is over like one that is closed, and the next takes its place.
func test_a_guard_of_an_attack_that_is_gone_keeps_nobody_from_attacking() -> void:
	for whose: String in ["the attacker's", "the defender's", "both"]:
		_new_world()
		if whose != "the defender's":
			world.set_guard(ann, {"attacking": {"attack_id": "gone", "until": world.at - 5}})
		if whose != "the attacker's":
			world.set_guard(bob, {"lock": {"attacker": ann, "attack_id": "gone", "until": world.at - 5}})
		var begun := world.begin(ann, bob)
		assert_true(begun.ok, "%s: %s %s" % [whose, begun.code, begun.message])
		assert_eq([world.stored("guard", ann, ann)["attacking"]["attack_id"], world.stored("guard", bob, bob)["lock"]["attack_id"]],
			[begun.payload["attack_id"], begun.payload["attack_id"]], whose)
		assert_true(world.submit(ann, begun.payload, world.fight(begun.payload)).ok, whose)
		assert_eq([world.stored("guard", ann, ann)["attacking"], world.stored("guard", bob, bob)["lock"]], [{}, {}], whose)


## A take-over that an earlier run of the game asked for goes through while no device has put a base here since it was
## last in step, whatever the server did to the one that is; and is a conflict once one has.
func test_a_take_over_of_an_earlier_run_is_held_to_what_was_known() -> void:
	var known := OnlineRpcs._puts(world.stored("base", bob, bob))
	var hers := OnlineRpcs._puts(world.stored("base", ann, ann))
	var ticket := world.begin(ann, bob).payload
	assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
	assert_eq([world.stored("base", bob, bob)["seq"], OnlineRpcs._puts(world.stored("base", bob, bob)),
		world.stored("base", ann, ann)["seq"], OnlineRpcs._puts(world.stored("base", ann, ann))], [1, known, 1, hers], "no event counts")
	var there := world.host.to_text()
	var fresh := World.base(world.catalog, world.at - 100_001)
	var take := func(more: Dictionary) -> BackendResult:
		world.bases[bob] = fresh
		return world.ask(bob, "base_sync", world.sync_body(bob, {"take_over": true, "starting": true}.merged(more)))
	for bad: Variant in [-1.5, 1.5, 9007199254740992.0, -9007199254740992.0, "3", null, [], {}]:
		assert_eq(take.call({"known": bad}).code, BackendResult.INVALID, "%s" % [bad])
	assert_eq(OnlineRpcs._puts(world.stored("base", bob, bob)), known, "and nothing of it stored")
	var left := []
	for more: Dictionary in [{"known": known}, {"known": 9007199254740991}, {}]:
		_back_to(there)
		assert_eq(take.call(more).payload["events"], [{"op": "link", "account": bob, "seq": 1}], str(more))
		left.append(JSON.stringify(world.stored("base", bob, bob)))
	assert_eq([left[1], left[2]], [left[0], left[0]], "one that claims more gets what one asked for now does")
	# The account goes on from another device, which may do no more than take over.
	_back_to(there)
	world.bases[bob] = World.base(world.catalog, world.at - 100_002)
	assert_eq(world.ask(bob, "base_sync", world.sync_body(bob, {"take_over": true, "device": "another"})).payload["status"], OnlineApi.EVENTS)
	var newer := JSON.stringify(world.stored("base", bob, bob))
	for less: int in [known, 0, -1, -9007199254740991]:
		assert_eq(take.call({"known": less}).payload["status"], OnlineApi.CONFLICT, str(less))
	assert_eq([JSON.stringify(world.stored("base", bob, bob)), world.stored("guard", bob, bob)["device"]], [newer, "another"])
	assert_eq(take.call({}).payload["status"], OnlineApi.EVENTS, "asked for now it is taken")


func _back_to(text: String) -> void:
	world.host = OnlineHost.from_dict(Backend.read_json(text, Backend.MAX_HOST_DEPTH))
	for user: String in world.tokens:
		world.host._tokens[world.tokens[user]] = {"user_id": user, "expires_at": 1 << 50}
	world.rpcs = OnlineRpcs.new(world.host, world.catalog)


## Its answer lost, a take-over is asked for again: it is done already, and what came in between is neither undone nor
## done twice, whatever the base says of itself and whichever run asks.
func test_a_take_over_asked_again_is_not_done_again() -> void:
	for said: Dictionary in [{"account": "", "seq": 0}, {"account": bob, "seq": 0}, {"account": bob, "seq": 9}, {"account": "another", "seq": 0}]:
		for is_later_run: bool in [false, true]:
			_new_world()
			var more := {"known": OnlineRpcs._puts(world.stored("base", bob, bob))} if is_later_run else {}
			var fresh := World.base(world.catalog, world.at - 100_001)
			fresh.online_account = said["account"]
			fresh.online_seq = said["seq"]
			world.bases[bob] = fresh
			var metal := fresh.resources["metal"]
			var what := "%s, %s" % [said, more]
			var ask := {"take_over": true, "starting": true}.merged(more)
			assert_eq(world.ask(bob, "base_sync", world.sync_body(bob, ask)).payload["events"], [{"op": "link", "account": bob, "seq": 0}], what)
			world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
			var ticket := world.begin(ann, bob).payload
			var settled := world.submit(ann, ticket, world.fight(ticket)).payload
			var loot: int = settled["outcome"]["loot"]["metal"]
			assert_true(loot > 0)
			var stored := JSON.stringify(world.stored("base", bob, bob))
			for time: int in 2:
				assert_eq(world.ask(bob, "base_sync", world.sync_body(bob, ask)).payload["events"], [{"op": "link", "account": bob, "seq": 0}], what)
				assert_eq(JSON.stringify(world.stored("base", bob, bob)), stored, what)
			fresh.apply({"op": "link", "account": bob, "seq": 0}, world.at)
			assert_eq(world.sync(bob)["status"], OnlineApi.OK, what)
			assert_eq([fresh.online_seq, fresh.resources["metal"]], [1, metal - loot], what)
			_same_base(bob)
			assert_false(world.stored("inbox", bob, bob).has("tied"), what)


## Another server writes something the ending of that attack goes by, behind each read of the take-over: it is told of a
## conflict and stores nothing, rather than leave the last base's attack to end on the new one.
func test_a_take_over_that_cannot_end_the_attack_takes_nothing() -> void:
	var ticket := world.begin(ann, bob).payload
	var last: int = world.stored("base", ann, ann)["sector"]["seed"]
	var fresh := World.base(world.catalog, world.at - 100_001)
	world.at += 5
	var take := world.sync_body(ann, {"take_over": true, "base": fresh.to_dict(), "account": "", "seq": 0})
	take["base"].erase("raids")
	Between.at_every_read(self, world,
		func(rpcs: OnlineRpcs) -> Dictionary:
			var answer := rpcs._call(ann, take, world.at, "base_sync")
			if not answer["ok"]:
				assert_eq([answer["code"], world.stored("base", ann, ann)["sector"]["seed"]], [BackendResult.CONFLICT, last])
			return answer,
		func(others: OnlineRpcs) -> Dictionary: return others._call(bob, world.sync_body(bob, {"starting": true}), world.at, "base_sync"),
		func(taken: Dictionary, _theirs: Dictionary, where: String) -> void:
			assert_eq([taken["payload"]["status"], world.stored("base", ann, ann)["sector"]["seed"]], ["events", fresh.sector.sector_seed], where)
			assert_eq([world.stored("attacks", ticket["attack_id"], "")["state"], world.stored("guard", ann, ann)["attacking"],
				world.stored("guard", bob, bob)["lock"]], [AttackRules.EXPIRED, {}, {}], where))


## A sync that stores no base still makes its device the active one: that not stored, it is a conflict and no answer
## that says so.
func test_a_device_is_the_active_one_once_told_so() -> void:
	var known := world.stored("base", ann, ann)["rev"] as int
	world.set_guard(ann, {"shield_until": 0, "last_seen": 0})
	world.at += 5
	var body := world.sync_body(ann, {"starting": true, "device": "another", "rev": known})
	body.erase("base")
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return rpcs._call(ann, body, world.at, "base_sync"),
		func(others: OnlineRpcs) -> Dictionary:
			world.offer(bob, ann)
			return others._call(bob, {"request_id": "b", "battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": ann}, world.at, "attack_begin"),
		func(told: Dictionary, _theirs: Dictionary, where: String) -> void:
			assert_eq([told["payload"]["status"], world.stored("guard", ann, ann)["device"]], ["ok", "another"], where))


## An attack past its time whose closing another server's change was in the way of: no other takes its place in the
## guards, from where alone it is found and closed.
func test_an_attack_left_open_is_not_written_over() -> void:
	world.begin(ann, bob)
	world.at += 100_000
	for user: String in [ann, bob]:
		world.sync_body(user)
		world.set_guard(user, {"shield_until": 0, "last_seen": world.at})
	world.set_guard(bob, {"last_seen": 0})
	world.offer(ann, bob)
	var again := {"request_id": "a", "battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": bob}
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return rpcs._call(ann, again, world.at, "attack_begin"),
		func(others: OnlineRpcs) -> Dictionary:
			var card := others._read(AttackRules.PLAYER, bob, bob)
			card["points"] += 1
			return {"error": others._commit([OnlineRpcs._own(AttackRules.PLAYER, card)], [], world.at)},
		func(_begun: Dictionary, _theirs: Dictionary, where: String) -> void:
			for object: Dictionary in world.host.storage.all(AttackRules.ATTACKS):
				if object["value"]["state"] == AttackRules.OPEN:
					assert_eq([world.stored("guard", ann, ann)["attacking"]["attack_id"], world.stored("guard", bob, bob)["lock"]["attack_id"]],
						[object["key"], object["key"]], where))


## A server whose clock is set back a day between a set and the attack from it, as the fake's is with the
## device's: the attack uses the set up all the same, and the set after a fought one is whole.
func test_a_clock_set_back_does_not_keep_a_set() -> void:
	for name: String in ["cat", "dan", "eve"]:
		world.set_guard(world.player(name), {"shield_until": 0, "last_seen": 0})
	var ask := func(id: String, body: Dictionary) -> BackendResult:
		world._asked += 1
		return world.ask(ann, id, body.merged({"request_id": "c%d" % world._asked, "battle_rules": BattleSim.rules_stamp(world.catalog)}))
	var ids := func(found: BackendResult) -> Array:
		return found.payload["targets"].map(func(card: Dictionary) -> String: return card["user_id"])
	var first: Array = ids.call(ask.call("targets_find", {"refresh": true}))
	assert_eq(first.size(), 2)
	world.at -= 86_400
	for user: String in world.bases:
		world.set_guard(user, {"shield_until": 0, "last_seen": 0})
	var ticket: Dictionary = ask.call("attack_begin", {"user_id": first[0]}).payload
	assert_true(world.stored("offers", ann, ann)["attacked_at"] < world.stored("offers", ann, ann)["offered_at"], "as the clocks have it")
	for target: String in first:
		_rejects(ask.call("target_scout", {"user_id": target}), Matchmaking.ERR_NOT_OFFERED, "used up")
	assert_eq(ids.call(ask.call("targets_find", {"refresh": false})), [])
	assert_true(world.submit(ann, ticket, world.fight(ticket)).ok)
	var second: Array = ids.call(ask.call("targets_find", {"refresh": false}))
	assert_eq(second.size(), 2, "a new one, for a fight")
	var offers := world.stored("offers", ann, ann)
	assert_eq([offers["attacked_at"], offers["fought"], offers["offered_at"]], [0, false, world.at])
	for target: String in second:
		assert_true(ask.call("target_scout", {"user_id": target}).ok, "and all of it good")


## Only an attack that was fought brings another set before it is due.
func test_a_new_set_is_earned_by_fighting() -> void:
	for name: String in ["cat", "dan", "eve", "fay"]:
		world.set_guard(world.player(name), {"shield_until": 0, "last_seen": 0})
	var find := func(refresh: bool = true) -> Dictionary:
		world._asked += 1
		return world.ask(ann, "targets_find", {"request_id": "find-%d" % world._asked, "refresh": refresh}).payload
	for how: String in ["fought", "surrendered", "refused", "expired"]:
		world.at += 1000
		world.bases[ann].army["melee"] = 10
		world.sync(ann)
		var found: Dictionary = find.call()
		var offered := world.at
		var target: String = found["targets"][0]["user_id"]
		world._asked += 1
		var ticket := world.ask(ann, "attack_begin", {"request_id": "b%d" % world._asked, "battle_rules": BattleSim.rules_stamp(world.catalog),
			"user_id": target}).payload
		assert_eq([find.call()["targets"], find.call()["refresh_at"]], [[], offered + 100], "%s: nobody meanwhile" % how)
		var result := world.fight(ticket)
		match how:
			"surrendered":
				result["commands"] = [{"op": "surrender", "tick": 0}]
			"refused":
				result["commands"] = [{"op": "nonsense", "tick": 0}]
			"expired":
				world.at += 70
		if how != "expired":
			assert_true(world.submit(ann, ticket, result).ok)
		world.sync(ann)
		found = find.call(false)
		if how == "fought":
			assert_true(found["targets"].size() > 0, "another set at once")
			continue
		assert_eq([found["targets"], found["refresh_at"]], [[], offered + 100], how)
		world.at = offered + 100
		assert_true(find.call(false)["targets"].size() > 0, "%s: when one is due" % how)


func test_a_refused_upload_is_logged_once() -> void:
	var logged := Warnings.new()
	var send := func(metal: int) -> void:
		var body := world.sync_body(ann)
		body["base"]["resources"]["metal"] = metal
		world.ask(ann, "base_sync", body)
	OS.add_logger(logged)
	for i: int in 20:
		send.call(10_000_000)
	assert_eq(logged.count, 1)
	send.call(5)
	send.call(10_000_000)
	OS.remove_logger(logged)
	assert_eq(logged.count, 2, "and again once one was taken in between")


class Warnings extends Logger:
	var count: int = 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String,
			_editor_notify: bool, _error_type: int, _backtraces: Array[ScriptBacktrace]) -> void:
		count += 1


func test_junk_arguments_are_invalid() -> void:
	var good := {
		"base_sync": world.sync_body(ann),
		"targets_find": {"request_id": "r", "refresh": true},
		"target_scout": {"user_id": bob},
		"attack_begin": {"request_id": "r", "battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": bob},
		"attack_submit": {"request_id": "r", "attack_id": "x", "commands": [], "claimed": {}},
		"replay_get": {"attack_id": "x"},
	}
	var before := world.host.storage.to_text()
	for id: String in good:
		assert_eq(world.ask(ann, id, {}).code, BackendResult.INVALID, id)
		for part: String in good[id]:
			for junk: Variant in [null, 3.5, [], "two\nlines", "x".repeat(200), {"a": [1]}, -7]:
				var body: Dictionary = good[id].duplicate(true)
				body[part] = junk
				# An object is junk for all but these, and what is in them is the rules' to refuse.
				if part in ["base", "claimed"] and typeof(junk) == TYPE_DICTIONARY or part == "commands" and typeof(junk) == TYPE_ARRAY \
						or part == "rev" and typeof(junk) == TYPE_INT or part == "account" and typeof(junk) == TYPE_STRING and junk.length() < 100:
					continue
				assert_eq(world.ask(ann, id, body).code, BackendResult.INVALID, "%s.%s: %s" % [id, part, str(junk).left(12)])
	assert_eq(world.host.storage.to_text(), before)
	# What a call does not take is not read, whatever it is.
	var ask := func(id: String, extra: Dictionary) -> Array:
		world._asked += 1
		var body: Dictionary = good[id].duplicate(true).merged(extra)
		if body.has("request_id"):
			body["request_id"] = "junk-%d" % world._asked
		var result := world.ask(ann, id, body)
		return [result.code, result.message]
	for id: String in good:
		ask.call(id, {})
		var plain: Array = ask.call(id, {})
		for other: String in ["battle_rules", "device", "account", "seq", "rev", "starting", "take_over", "base", "refresh", "user_id",
				"request_id", "attack_id", "commands", "claimed", "nonsense"]:
			if not good[id].has(other) and other != "request_id":
				for junk: Variant in [null, 5, [1], {"a": []}, "text", true]:
					assert_eq(ask.call(id, {other: junk}), plain, "%s with %s %s" % [id, other, junk])
	# Nor is what an upload holds read before it is checked.
	for part: String in ["sector", "online", "now", "resources", "buildings"]:
		for junk: Variant in [null, 5, "text", [1], {"seed": "text"}, {"seed": [1]}, {"seed": {"a": 1}}, {"seed": true}, {"seed": 1.5}, {}]:
			if part == "now" and typeof(junk) == TYPE_INT:
				continue
			for change: Dictionary in [{}, {"account": ""}, {"take_over": true}, {"seq": 3}]:
				var body := world.sync_body(ann, change)
				body["base"][part] = junk
				var answer := world.ask(ann, "base_sync", body)
				assert_true(answer.message == OnlineApi.ERR_BAD_BASE or answer.payload.get("status") == OnlineApi.CONFLICT,
					"base.%s: %s with %s: %s %s" % [part, junk, change, answer.message, answer.payload])
	# The one part looked at first, while a base's link has not been heard: which base it is.
	var cat := world.sign_in("the-device-of-cat")
	world.bases[cat] = World.base(world.catalog, world.at - 100_000)
	assert_eq(world.ask(cat, "base_sync", world.sync_body(cat)).payload["status"], OnlineApi.EVENTS)
	for sector: Variant in [null, 5, "text", [1], {}, {"seed": "text"}, {"seed": [1]}, {"seed": {"a": 1}}, {"seed": true}, {"seed": null}, {"seed": 1.5}]:
		var body := world.sync_body(cat)
		body["base"]["sector"] = sector
		assert_eq(world.ask(cat, "base_sync", body).payload.get("status"), OnlineApi.CONFLICT, str(sector))
	assert_eq(world.sync(cat)["status"], OnlineApi.OK, "and the base itself is known again")
	# Junk inside a battle that is open: never an error of the engine's, and the attack closes or stands.
	for commands: Array in [[null], [[]], [{"tick": "x"}], [{"op": 3, "tick": 0}], [{"op": "deploy", "tick": 0, "unit": [], "cell": {}}]]:
		_new_world()
		var ticket := world.begin(ann, bob).payload
		var settled := world.ask(ann, "attack_submit", {"request_id": "r", "attack_id": ticket["attack_id"], "commands": commands,
			"claimed": {"hash": [], "loot": 3}})
		assert_true(settled.ok and settled.payload["outcome"]["refused"] != "", str(commands))
