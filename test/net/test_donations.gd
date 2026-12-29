extends TestCase
## Units given between members through the host's door (docs/reference/online.md, **Units given**), by the players
## of OnlineWorld: what a base says it was given is held to what it was, and never stops a player who says the
## truth.

const World := preload("res://test/support/online_world.gd")
const Between := preload("res://test/support/between.gd")
const Loopback := preload("res://test/support/loopback.gd")
const EMBLEM := {"shape": 1, "color": 2}

var world: World
var ann: String
var bob: String
var _asked: int = 0


func before_each() -> void:
	world = World.new()
	ann = world.player("ann")
	bob = world.player("bob")
	for user: String in [ann, bob]:
		world.set_guard(user, {"shield_until": 0})
		assert_eq(world.sync(user)["status"], "ok")


## A server's event for a player's base, stored with it, as every rule's is.
func _event(user: String, event: Dictionary) -> void:
	var objects := OnlineObjects.new(world.host.storage)
	var base := objects.read("base", user, user)
	var state := BaseState.from_dict(world.catalog, base)
	event["seq"] = state.online_seq + 1
	assert_eq(state.apply(event, state.now), "")
	assert_eq(objects.commit([{"collection": "base", "key": user, "user_id": user,
		"value": BaseSnapshot.stored_state(state, base["rev"] + 1, base["device"])}], [{"user_id": user, "event": event}], world.at), "")


func _lend(user: String, units: Dictionary) -> void:
	_event(user, {"op": "reinforced", "from": "somebody", "units": units})


func _status(user: String, change: Dictionary = {}) -> String:
	var result := world.ask(user, "base_sync", world.sync_body(user, change))
	return result.payload["status"] if result.ok else result.message


func _in_step(user: String, what: String = "") -> void:
	assert_eq(world.sync(user)["status"], "ok", what)
	var copy := BaseState.from_dict(world.catalog, world.stored("base", user, user))
	copy.advance_to(world.at)
	assert_eq(JSON.stringify(copy.to_dict()), JSON.stringify(world.bases[user].to_dict()), "the server's copy: " + what)


# --- What a base says it was given -----------------------------------------------------------

## A device that has not heard of a gift is behind by one event, as after a raid: told so, never refused.
func test_an_upload_from_before_a_gift_is_behind() -> void:
	for event: Dictionary in [{"op": "defense_loss", "attack_id": "x", "loot": {"metal": 10}},
			{"op": "reinforced", "from": "x", "units": {"melee": 3}},
			{"op": "attack_settled", "attack_id": "x", "deployed": {"melee": 2}, "abilities_used": {}, "loot": {}, "reinforcements": {"melee": 2}}]:
		_event(ann, event)
		assert_eq(_status(ann), "events", event["op"])
		_in_step(ann, event["op"])
	assert_eq(world.bases[ann].reinforcements["melee"], 1)
	_lend(ann, {"melee": 1})
	_event(ann, {"op": "defense_loss", "attack_id": "y", "loot": {"metal": 10}})
	_lend(ann, {"gunner": 2})
	assert_eq(_status(ann), "events")
	_in_step(ann, "three at once")


func test_no_other_reinforcements_are_taken() -> void:
	_lend(ann, {"melee": 3})
	_in_step(ann)
	var before := JSON.stringify(world.stored("base", ann, ann))
	for claim: Variant in [{"melee": 4}, {"melee": 2}, {}, {"melee": 3, "gunner": 1}, {"gunner": 3}, {"melee": -3}, {"melee": 9007199254740991},
			{"melee": 3.5}, null, [], 3, "x", {"ghost": 1}, {"melee": {}}]:
		var body := world.sync_body(ann)
		body["base"]["reinforcements"] = claim
		var result := world.ask(ann, "base_sync", body)
		assert_eq([result.ok, result.message], [false, "bad_base"], "%s" % [claim])
	assert_eq(JSON.stringify(world.stored("base", ann, ann)), before)
	# Spending them outside an attack the server settled, or saying at a number of one's own that they came.
	world.bases[ann].reinforcements["melee"] = 1
	world.bases[ann].army["melee"] += 2
	assert_eq(_status(ann), "bad_base")
	world.bases[ann].online_seq += 1
	assert_eq(_status(ann), "conflict")


func test_a_first_base_brings_none() -> void:
	var cid := world.sign_in("cid's device")
	world.bases[cid] = World.base(world.catalog, world.at - 100_000)
	world.bases[cid].reinforcements["melee"] = 50
	assert_eq(world.sync(cid)["status"], "ok")
	_in_step(cid)
	assert_eq([world.bases[cid].reinforcements_used(), world.stored("base", cid, cid)["reinforcements"]], [0, {}])


## A server that has lost what it had: the base goes up, and what it was given stays behind.
func test_a_base_of_an_account_the_server_has_no_base_of() -> void:
	_lend(ann, {"melee": 3})
	_in_step(ann)
	for collection: String in ["base", "inbox"]:
		world.host.storage.remove(collection, ann, ann)
	_in_step(ann)
	assert_eq(world.bases[ann].reinforcements_used(), 0)
	# One that held none is stored as it always was.
	for collection: String in ["base", "inbox"]:
		world.host.storage.remove(collection, bob, bob)
	assert_eq(_status(bob), "ok")


## The first sync after the update: the device's save and the server's copy are both of version 7.
func test_bases_of_version_7_go_on() -> void:
	var stored := world.stored("base", ann, ann)
	stored["version"] = 7
	stored.erase("reinforcements")
	world.host.storage.put("base", ann, ann, stored, 0, 0, "", world.at)
	var save := world.bases[ann].to_dict()
	save["version"] = 7
	save.erase("reinforcements")
	world.bases[ann] = BaseState.from_dict(world.catalog, JSON.parse_string(JSON.stringify(save)))
	_in_step(ann)
	stored = world.stored("base", ann, ann)
	assert_eq([stored["version"], stored["reinforcements"]], [8, {}])
	# And a gift reaches one that is still of version 7 at the server.
	stored["version"] = 7
	stored.erase("reinforcements")
	world.host.storage.put("base", ann, ann, stored, 0, 0, "", world.at)
	_lend(ann, {"melee": 2})
	_in_step(ann)
	assert_eq(world.bases[ann].reinforcements["melee"], 2)


## A base that takes the place of another holds nothing, whichever of the two was given units, and is in step.
func test_a_take_over_leaves_none() -> void:
	_lend(ann, {"melee": 3})
	_in_step(ann)
	var held := world.bases[ann]
	world.bases[ann] = World.base(world.catalog, world.at - 100_000)
	assert_eq(_status(ann, {"take_over": true, "account": ann, "seq": 0, "device": "another"}), "bad_base", "it says it is no account's")
	assert_eq(_status(ann, {"take_over": true, "device": "another"}), "events")
	assert_eq(world.sync(ann, {"device": "another"})["status"], "ok")
	assert_eq([world.bases[ann].reinforcements_used(), world.stored("base", ann, ann)["reinforcements"]], [0, {}], "a new one")
	world.bases[ann] = held
	assert_eq(_status(ann, {"take_over": true}), "events")
	assert_eq([held.reinforcements["melee"], world.stored("base", ann, ann)["reinforcements"]], [3, {}])
	# The answer was lost, and with it the word that nothing is held anymore: told again, not refused as a claim.
	_lend(ann, {"gunner": 1})
	assert_eq(_status(ann), "events")
	_in_step(ann, "the one that held some")
	assert_eq(held.to_dict()["reinforcements"], {"gunner": 1})
	held.reinforcements["melee"] = 3
	assert_eq(_status(ann), "bad_base", "once it has heard, a claim is one")
	held.reinforcements["melee"] = 0
	_lend(ann, {"melee": 1})
	_in_step(ann, "and can be given to again")


## A gift while an attack of the receiver's is open, and however that one ends.
func test_a_gift_during_an_attack() -> void:
	for ending: String in ["settled", "expired", "abandoned", "refused"]:
		before_each()
		_lend(ann, {"melee": 2})
		_in_step(ann)
		world.at += 1000
		_in_step(ann)
		var ticket := world.begin(ann, bob)
		assert_true(ticket.ok, ticket.message)
		assert_eq(ticket.payload["setup"]["attacker"]["reinforcements"], {"melee": 2})
		_lend(ann, {"gunner": 1, "melee": 1})
		assert_eq(_status(ann), "events", ending)
		_in_step(ann, ending)
		match ending:
			"settled":
				assert_true(world.submit(ann, ticket.payload, world.fight(ticket.payload)).ok)
			"expired":
				world.at += 100_000
			"abandoned":
				assert_eq(_status(ann, {"take_over": true}), "events")
			"refused":
				assert_true(world.submit(ann, ticket.payload, {"commands": [{"op": "deploy", "tick": 0, "unit": "bomber", "cell": [0, 0]}]}).ok)
		_in_step(ann, ending)
		var left: Dictionary = {"settled": {"gunner": 1, "melee": 1}, "abandoned": {}}.get(ending, {"gunner": 1, "melee": 3})
		assert_eq(world.bases[ann].to_dict()["reinforcements"], left, ending)


## A unit type that is in the data no more: the device drops it as it loads, and so does what the server compares.
func test_a_unit_that_is_no_more() -> void:
	_lend(ann, {"melee": 2, "gunner": 1})
	_in_step(ann)
	var stored := world.stored("base", ann, ann)
	stored["reinforcements"]["ghost"] = 4
	stored["army"]["ghost"] = 4
	world.host.storage.put("base", ann, ann, stored, 0, 0, "", world.at)
	_in_step(ann)
	assert_eq(world.stored("base", ann, ann)["reinforcements"], {"melee": 2, "gunner": 1})


# --- Asking and giving ------------------------------------------------------------------------

func _do(user: String, id: String, body: Dictionary = {}, request: String = "") -> BackendResult:
	_asked += 1
	var whole := {"request_id": request if request != "" else "units-%d" % _asked}.merged(body)
	if id == "units_give" and not whole.has("rev"):
		whole["rev"] = world.stored("base", user, user).get("rev", 0)
	return world.ask(user, id, whole)


## Ann leads an open alliance that bob is in, and whoever else is named, whose ids it gives.
func _together(names: Array = []) -> Array[String]:
	var found := _do(ann, "alliance_found", {"name": "The Foxes", "description": "", "open": true, "emblem": EMBLEM,
		"seq": world.stored("base", ann, ann)["seq"]})
	assert_true(found.ok, found.message)
	var others: Array[String] = []
	for name: String in names:
		others.append(world.player(name))
	for user: String in [bob] + others:
		assert_true(_do(user, "alliance_join", {"alliance_id": found.payload["alliance"]["alliance_id"]}).ok)
	_in_step(ann)
	return others


func _ask(user: String) -> int:
	var result := _do(user, "units_ask")
	assert_true(result.ok, result.message)
	return result.payload["request"]["asked_at"] if result.ok else -1


func _give(by: String, to: String, asked_at: int, units: Variant, request: String = "") -> String:
	var result := _do(by, "units_give", {"user_id": to, "asked_at": asked_at, "units": units}, request)
	return "" if result.ok else result.message if result.code == BackendResult.REJECTED else result.code


func _held(user: String) -> Dictionary:
	return world.stored("base", user, user)["reinforcements"]


## The reinforcements a player holds and those that fell defending their base, by their log.
func _held_or_fallen(user: String) -> Dictionary:
	var units := _held(user).duplicate()
	for row: Dictionary in world.rpcs.rows_of(user):
		var fallen: Dictionary = row["value"].get("reinforcements", {})
		for unit: String in fallen:
			units[unit] = int(units.get(unit, 0)) + int(fallen[unit])
	return units


func _army(user: String) -> int:
	return int((world.stored("base", user, user)["army"] as Dictionary).get("melee", 0))


## What the server said of units in the alliance's room, oldest first.
func _lines() -> Array:
	var id: String = world.stored("member", ann, ann)["alliance_id"]
	var lines := world.host.channels.newest(HostChannels.id_of(ChatRules.room_of(id)), 100).filter(func(line: Dictionary) -> bool:
		return line["content"]["kind"] in [ChatRules.ASKS, ChatRules.GAVE])
	lines.reverse()
	return lines.map(func(line: Dictionary) -> Dictionary: return line["content"])


func test_one_asks_and_another_gives() -> void:
	_together()
	world.host.take_pushes()
	var asked := _do(ann, "units_ask")
	assert_eq(asked.payload["request"], {"user_id": ann, "name": "", "asked_at": world.at, "until": world.at + 500, "room": 20, "given": 0,
		"mine": {}, "gifts": []}.merged({"name": world.host.username_of(ann)}, true))
	assert_eq(asked.payload["ask_at"], world.at + 100)
	var seen: Array = world.ask(bob, "units_requests", {}).payload["requests"]
	assert_eq([seen.size(), seen[0]["user_id"], seen[0]["room"], seen[0].has("gifts")], [1, ann, 20, false], "bob sees it, and not who gives")
	var given := _do(bob, "units_give", {"user_id": ann, "asked_at": world.at, "units": {"melee": 4}})
	assert_true(given.ok, given.message)
	assert_eq([given.payload["request"]["given"], given.payload["request"]["mine"]], [4, {"melee": 4}])
	assert_eq(given.payload["events"], [{"op": "units_given", "to": ann, "units": {"melee": 4}, "seq": world.bases[bob].online_seq + 1}])
	_in_step(bob, "the giver")
	_in_step(ann, "the receiver")
	assert_eq([world.bases[bob].army["melee"], world.bases[ann].army["melee"], world.bases[ann].reinforcements["melee"]], [6, 10, 4])
	var mine := world.ask(ann, "units_requests", {})
	assert_eq(mine.payload["requests"][0]["gifts"], [{"user_id": bob, "name": world.host.username_of(bob), "at": world.at, "units": {"melee": 4}}])
	# Neither changes the alliance, so nobody is told to look at it again.
	assert_eq(world.host.take_pushes().filter(func(push: Dictionary) -> bool: return push.has("notice")), [])
	assert_eq(_lines(), [
		{"kind": "asks", "user_id": ann, "name": world.host.username_of(ann), "asked_at": world.at, "room": 20},
		{"kind": "gave", "user_id": ann, "name": world.host.username_of(ann), "by": bob, "by_name": world.host.username_of(bob),
			"asked_at": world.at, "units": {"melee": 4}}])


## What was given fights, is spent, and the server's own run of the battle says so.
func test_what_was_given_is_fought_with() -> void:
	_together()
	var at := _ask(ann)
	assert_eq(_give(bob, ann, at, {"melee": 5}), "")
	_in_step(ann)
	var cid := world.player("cid")
	world.set_guard(cid, {"shield_until": 0})
	world.at += 1000
	_in_step(ann)
	var ticket := world.begin(ann, cid)
	assert_true(ticket.ok, ticket.message)
	assert_eq(ticket.payload["setup"]["attacker"]["army"], {"melee": 15})
	var result := world.fight(ticket.payload)
	assert_eq(result["deployed"], {"melee": 15})
	var settled := world.submit(ann, ticket.payload, result)
	assert_eq([settled.ok, settled.payload["corrected"]], [true, false])
	_in_step(ann)
	assert_eq([world.bases[ann].army["melee"], world.bases[ann].reinforcements["melee"]], [0, 0])
	var replay := world.ask(ann, "replay_get", {"attack_id": ticket.payload["attack_id"]}).payload
	assert_true(BattleVerify.run(world.catalog, replay["setup"], replay["result"])["matches"], "and it plays again to the same end")


# --- Defending with them --------------------------------------------------------------------------

## What was given stands in the battle of whoever attacks its holder, who is not told of it before.
func test_what_was_given_defends() -> void:
	_together()
	var at := _ask(ann)
	assert_eq(_give(bob, ann, at, {"melee": 5}), "")
	_in_step(ann)
	var cid := world.player("cid")
	world.at += 1000
	_in_step(cid)
	world.set_guard(ann, {"shield_until": 0})
	world.offer(cid, ann)
	var seen := world.ask(cid, "target_scout", {"user_id": ann})
	assert_true(seen.ok, seen.message)
	assert_eq((seen.payload["defender"] as Dictionary).keys(), ["buildings", "resources"], "a scout is told nothing")
	var ticket := world.begin(cid, ann)
	assert_true(ticket.ok, ticket.message)
	assert_eq(ticket.payload["setup"]["defender"]["garrison"], {"units": {"melee": 5}, "unit_levels": {"melee": 1}})
	assert_true(OnlineShapes.is_answer("attack_begin", ticket.payload))
	# Hers to attack with once it is over, and not before.
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	var hers := world.begin(ann, bob)
	assert_true(hers.ok, hers.message)
	assert_eq([hers.payload["setup"]["attacker"]["army"], hers.payload["setup"]["attacker"].has("reinforcements")], [{"melee": 10}, false])
	var fought := world.fight(ticket.payload)
	var settled := world.submit(cid, ticket.payload, fought)
	assert_eq([settled.ok, settled.payload["corrected"]], [true, false])
	var lost: Dictionary = fought["garrison_lost"]
	assert_true(lost.get("melee", 0) > 0, "some fell")
	_in_step(ann)
	assert_eq(world.bases[ann].reinforcements["melee"], 5 - int(lost["melee"]))
	assert_eq(world.stored("battle_log", ticket.payload["attack_id"], ann)["reinforcements"], lost)
	assert_true(world.submit(ann, hers.payload, world.fight(hers.payload)).ok)
	_in_step(ann)
	assert_eq(world.bases[ann].reinforcements["melee"], 5 - int(lost["melee"]), "her own attack had none of them")
	var replay := world.ask(ann, "replay_get", {"attack_id": ticket.payload["attack_id"]}).payload
	assert_true(OnlineShapes.is_answer("replay_get", replay))
	assert_true(BattleVerify.run(world.catalog, replay["setup"], replay["result"])["matches"], "and it plays again to the same end")


## Two servers, an attack of bob's own and one on him that take the same units: whichever comes behind whichever read of
## the other, each unit is in one battle.
func test_an_attack_and_a_defense_on_two_servers() -> void:
	_lend(bob, {"melee": 4})
	_in_step(bob)
	var cid := world.player("cid")
	world.at += 1000
	for user: String in [ann, bob]:
		_in_step(user)
	for user: String in [bob, cid]:
		world.set_guard(user, {"shield_until": 0, "last_seen": 0})
	world.offer(bob, cid)
	world.offer(ann, bob)
	var stamp := BattleSim.rules_stamp(world.catalog)
	var out := func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, bob, "attack_begin", {"battle_rules": stamp, "user_id": cid})
	var into := func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "attack_begin", {"battle_rules": stamp, "user_id": bob})
	var lent := func(began: Dictionary) -> int:
		return began["payload"]["setup"]["attacker"].get("reinforcements", {}).get("melee", 0)
	var garrison := func(began: Dictionary) -> int:
		return began["payload"]["setup"]["defender"].get("garrison", {}).get("units", {}).get("melee", 0)
	Between.at_every_read(self, world, out, into, func(began: Dictionary, met: Dictionary, what: String) -> void:
		assert_eq([began["ok"], met["ok"]], [true, true], what)
		assert_eq([lent.call(began) + garrison.call(met), _held(bob)], [4, {"melee": 4}], what))
	Between.at_every_read(self, world, into, out, func(met: Dictionary, began: Dictionary, what: String) -> void:
		assert_eq([began["ok"], met["ok"]], [true, true], what)
		assert_eq([lent.call(began) + garrison.call(met), _held(bob)], [4, {"melee": 4}], what))
	# And one on him begun as his own is settled, which spends them all.
	var ticket := world.begin(bob, cid)
	assert_true(ticket.ok, ticket.message)
	var result := world.fight(ticket.payload)
	assert_eq(result["deployed"], {"melee": 14})
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary:
			return _on(rpcs, bob, "attack_submit", {"attack_id": ticket.payload["attack_id"], "commands": result["commands"], "claimed": {}}), into,
		func(settled: Dictionary, met: Dictionary, what: String) -> void:
			assert_eq([settled["ok"], met["ok"]], [true, true], what)
			assert_eq([garrison.call(met), _held(bob)], [0, {}], what))
	Between.at_every_read(self, world, into, func(rpcs: OnlineRpcs) -> Dictionary:
			return _on(rpcs, bob, "attack_submit", {"attack_id": ticket.payload["attack_id"], "commands": result["commands"], "claimed": {}}),
		func(met: Dictionary, settled: Dictionary, what: String) -> void:
			assert_eq([settled["ok"], met["ok"]], [true, true], what)
			assert_eq([garrison.call(met), _held(bob)], [0, {}], what))


## And the attack on him settled as his own begins, either within the other: he goes with those that are left, or with none
## while they are still defending.
func test_a_defense_settled_and_an_attack_begun_on_two_servers() -> void:
	_lend(bob, {"melee": 6})
	_in_step(bob)
	var cid := world.player("cid")
	world.at += 1000
	for user: String in [ann, bob]:
		_in_step(user)
	for user: String in [bob, cid]:
		world.set_guard(user, {"shield_until": 0, "last_seen": 0})
	world.offer(bob, cid)
	var ticket := world.begin(ann, bob)
	assert_true(ticket.ok, ticket.message)
	var result := world.fight(ticket.payload)
	var fell: int = result["garrison_lost"].get("melee", 0)
	assert_true(fell > 0, "some fall")
	var out := func(rpcs: OnlineRpcs) -> Dictionary:
		return _on(rpcs, bob, "attack_begin", {"battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": cid})
	var settle := func(rpcs: OnlineRpcs) -> Dictionary:
		return _on(rpcs, ann, "attack_submit", {"attack_id": ticket.payload["attack_id"], "commands": result["commands"], "claimed": {}})
	var seen := {}
	var check := func(began: Dictionary, settled: Dictionary, what: String) -> void:
		assert_eq([began["ok"], settled["ok"]], [true, true], what)
		assert_eq(int(_held(bob).get("melee", 0)), 6 - fell, what)
		var lent: int = began["payload"]["setup"]["attacker"].get("reinforcements", {}).get("melee", 0)
		assert_true(lent == 0 or lent == 6 - fell, "%s: %d go" % [what, lent])
		seen[lent] = true
	Between.at_every_read(self, world, out, settle, check)
	Between.at_every_read(self, world, settle, out, func(settled: Dictionary, began: Dictionary, what: String) -> void: check.call(began, settled, what))
	assert_eq(seen.size(), 1 if fell == 6 else 2, "both came about")


# --- Exactly once -------------------------------------------------------------------------------

## The same call again, as after an answer that was lost, and as a new one, as from a game killed meanwhile.
func test_each_is_done_once() -> void:
	_together()
	var first := _do(ann, "units_ask", {}, "ask").payload
	assert_eq(JSON.stringify(_do(ann, "units_ask", {}, "ask").payload), JSON.stringify(first))
	assert_eq(_do(ann, "units_ask").message, "asked_lately")
	var gift := {"user_id": ann, "asked_at": first["request"]["asked_at"], "units": {"melee": 3}}
	var given := _do(bob, "units_give", gift, "give").payload
	world.restart()
	assert_eq(JSON.stringify(_do(bob, "units_give", gift, "give").payload), JSON.stringify(given), "over a restart too")
	assert_eq(_do(bob, "units_give", gift).message, "already_gave")
	world.at += 500
	assert_eq(_do(bob, "units_give", gift).message, "no_such_request", "and long after")
	assert_eq([_army(bob), _held(ann), _lines().size()], [7, {"melee": 3}, 2])
	_in_step(bob)
	_in_step(ann)


## Two rules read the same objects and both would store: the second is a conflict, whichever it is.
func test_a_gift_and_an_attack_at_once() -> void:
	_together()
	var at := _ask(ann)
	var cid := world.player("cid")
	world.set_guard(cid, {"shield_until": 0, "last_seen": 0})
	_in_step(bob)
	var write := func(objects: OnlineObjects, answer: Dictionary) -> String:
		assert_eq(answer["error"], "")
		return objects.commit(answer["writes"], answer["events"], world.at)
	var gift := func(objects: OnlineObjects) -> Dictionary:
		return DonationRules.give(world.catalog, {"melee": 4}, at, {"user_id": bob, "base": objects.read("base", bob, bob), "guard": objects.read("guard", bob, bob),
				"rev": world.stored("base", bob, bob)["rev"]},
			{"user_id": ann, "base": objects.read("base", ann, ann)}, objects.read("alliance", world.stored("member", bob, bob)["alliance_id"], ""),
			objects.read("unit_request", ann, ann), world.at)
	var attack := func(objects: OnlineObjects) -> Dictionary:
		return AttackRules.begin(world.catalog, objects.read("base", bob, bob), objects.read("guard", bob, bob), objects.read("base", cid, cid),
			objects.read("guard", cid, cid), "x1", 5, world.at)
	var file := world.host.to_text()
	for order: Array in [[gift, attack], [attack, gift]]:
		world.host.storage = OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH)).storage
		# The giver was seen this very second, so a guard that said only when would be written as it was.
		assert_eq(world.stored("guard", bob, bob)["last_seen"], world.at)
		var one := OnlineObjects.new(world.host.storage)
		var other := OnlineObjects.new(world.host.storage)
		var first: Dictionary = order[0].call(one)
		var second: Dictionary = order[1].call(other)
		assert_eq([write.call(one, first), write.call(other, second)], ["", BackendResult.CONFLICT])
		# Begun again, as the real server's function is, it meets what the first left.
		var again: Dictionary = order[1].call(OnlineObjects.new(world.host.storage))
		if order[1] == gift:
			assert_eq(again["error"], "attack_open")
		else:
			assert_eq(again["attack"]["setup"]["attacker"]["army"], {"melee": 6}, "without the units given")


## Calls a function on one of the servers, as a request of its own.
func _on(rpcs: OnlineRpcs, user: String, id: String, body: Dictionary) -> Dictionary:
	_asked += 1
	var whole := {"request_id": "between-%d" % _asked}.merged(body)
	return rpcs.donations._call(user, whole, world.at, id) if id.begins_with("units") else rpcs._call(user, whole, world.at, id)


func _gift_of(user: String, to: String, asked_at: int, units: Dictionary) -> Callable:
	return func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, user, "units_give", {"user_id": to, "asked_at": asked_at, "units": units,
		"rev": world.stored("base", user, user)["rev"]})


## Two servers, a gift out of the army that an attack freezes: whichever comes behind whichever read of the other, no
## unit is both given and in the battle.
func test_a_gift_and_an_attack_on_two_servers() -> void:
	_together()
	var cid := world.player("cid")
	world.set_guard(cid, {"shield_until": 0})
	world.at += 1000
	_in_step(bob)
	var at := _ask(ann)
	world.offer(bob, cid)
	var give := _gift_of(bob, ann, at, {"melee": 4})
	var begin := func(rpcs: OnlineRpcs) -> Dictionary:
		return _on(rpcs, bob, "attack_begin", {"battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": cid})
	var check := func(gave: Dictionary, began: Dictionary, what: String) -> void:
		var given := 4 if gave["ok"] else 0
		assert_true(gave["ok"] or began["ok"], "%s: neither, for %s and %s" % [what, gave.get("message"), began.get("message")])
		assert_eq([_army(bob), _held(ann)], [10 - given, {"melee": 4} if given > 0 else {}], what)
		if began["ok"]:
			assert_eq(began["payload"]["setup"]["attacker"]["army"], {"melee": 10 - given}, "%s: gave %s" % [what, gave["ok"]])
	Between.at_every_read(self, world, begin, give, func(began: Dictionary, gave: Dictionary, what: String) -> void: check.call(gave, began, what))
	Between.at_every_read(self, world, give, begin, check)


## A gift behind each read of what else writes a base: the giver's and the receiver's upload, and a battle of the
## receiver's settled. Both bases come in step with every unit there once.
func test_a_gift_and_what_else_writes_a_base_on_two_servers() -> void:
	_together()
	var cid := world.player("cid")
	world.set_guard(cid, {"shield_until": 0})
	world.at += 1000
	_in_step(bob)
	_in_step(ann)
	var at := _ask(ann)
	var give := _gift_of(bob, ann, at, {"melee": 4})
	var both := func(ann_has: int, what: String) -> void:
		_in_step(ann, what)
		_in_step(bob, what)
		assert_eq([_army(bob), _army(ann), _held(ann)], [6, ann_has, {"melee": 4}], what)
	for user: String in [ann, bob]:
		Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, user, "base_sync", world.sync_body(user)), give,
			func(_synced: Dictionary, gave: Dictionary, what: String) -> void:
				assert_true(gave["ok"], "%s's upload, %s: %s" % ["ann" if user == ann else "bob", what, gave.get("message")])
				both.call(10, what))
	var ticket := world.begin(ann, cid)
	assert_true(ticket.ok, ticket.message)
	var result := world.fight(ticket.payload)
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary:
			return _on(rpcs, ann, "attack_submit", {"attack_id": ticket.payload["attack_id"], "commands": result["commands"], "claimed": {}}), give,
		func(settled: Dictionary, gave: Dictionary, what: String) -> void:
			assert_true(settled["ok"] and gave["ok"], "%s: %s, %s" % [what, settled.get("message"), gave.get("message")])
			both.call(0, what))


## And a raid on the receiver as it is stored: it is, or is worked out again, and the gift is there either way.
func test_a_gift_and_a_raid_on_two_servers() -> void:
	world = World.new()
	world.fill()
	world.rpcs.donations.bots = null
	ann = world.player("ann")
	bob = world.player("bob")
	for user: String in [ann, bob]:
		world.set_guard(user, {"shield_until": 0})
	_together()
	var at := _ask(ann)
	var left := world.at
	world.at = left + 480
	_status(bob)
	world.work()
	_in_step(bob)
	world.set_guard(ann, {"last_seen": left})
	assert_eq(_status(ann), "events")
	var file := world.host.to_text()
	var fought := 0
	for k: int in range(1, 60, 3):
		world.host = OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
		world.rpcs = OnlineRpcs.new(world.host, world.catalog)
		world.fill()
		world.rpcs.donations.bots = null
		var second := OnlineHost.new("another server")
		second.storage = world.host.storage
		var others := OnlineRpcs.new(second, world.catalog)
		world.rpcs._call(ann, world.sync_body(ann), world.at, "base_sync")
		var said := {}
		var store := Between.new(world.host.storage)
		store.left = k
		store.then = func() -> void: said["gave"] = _on(others, bob, "units_give", {"user_id": ann, "asked_at": at, "units": {"melee": 3},
			"rev": world.stored("base", bob, bob)["rev"]})
		world.rpcs._objects._storage = store
		var raid := world.rpcs.work_raid(world.at)
		world.rpcs._objects._storage = world.host.storage
		if store.left > 0:
			break
		assert_true(said["gave"]["ok"], "behind read %d" % k)
		fought += 1
		if not raid["ok"]:
			assert_eq(raid["code"], BackendResult.CONFLICT)
		for i: int in 6:
			var again := world.rpcs._call(ann, world.sync_body(ann), world.at, "base_sync")
			if again["payload"]["status"] == "ok" or not again["payload"]["more"]:
				break
			var next := world.rpcs.work_raid(world.at)
			assert_true(next["ok"], "behind read %d: %s" % [k, next.get("message")])
		assert_eq(_held_or_fallen(ann), {"melee": 3}, "behind read %d" % k)
		var seqs := (world.stored("inbox", ann, ann)["events"] as Array).map(func(event: Dictionary) -> int: return event["seq"])
		assert_eq(int(world.stored("base", ann, ann)["seq"]), seqs[-1], "every event of the base is there to be heard")
		assert_eq(seqs, range(seqs[0], seqs[0] + seqs.size()), "in order, each once")
	assert_true(fought > 3, "%d" % fought)


func test_no_unit_is_given_and_fights() -> void:
	_together()
	var cid := world.player("cid")
	world.set_guard(cid, {"shield_until": 0})
	world.at += 1000
	_in_step(bob)
	var at := _ask(ann)
	var ticket := world.begin(bob, cid)
	assert_true(ticket.ok, ticket.message)
	assert_eq(_give(bob, ann, at, {"melee": 4}), "attack_open")
	assert_true(world.submit(bob, ticket.payload, world.fight(ticket.payload)).ok)
	assert_eq(_give(bob, ann, at, {"melee": 4}), "not_enough_units", "they were all in it")
	# One whose time is up is closed on the way, and spent nothing.
	world.bases[ann].army["melee"] = 10
	world.set_guard(cid, {"shield_until": 0, "last_seen": 0})
	world.at += 200
	_in_step(ann)
	at = _ask(ann)
	_in_step(bob)
	world.bases[bob].army["melee"] = 10
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	assert_eq(world.sync(bob)["status"], "ok")
	assert_true(world.begin(bob, cid).ok)
	world.at += 80
	assert_eq(_give(bob, ann, at, {"melee": 4}), "")


func test_the_last_place_is_one_members() -> void:
	var others := _together(["cid", "dan"])
	world.bases[ann].advance_to(world.at)
	_lend(ann, {"walker": 2, "melee": 2})
	var at := _ask(ann)
	assert_eq(world.stored("unit_request", ann, ann)["room"], 8)
	assert_eq(_give(bob, ann, at, {"melee": 6}), "")
	assert_eq(_give(others[0], ann, at, {"melee": 3}), "gift_too_large")
	assert_eq(_give(others[0], ann, at, {"melee": 2}), "")
	assert_eq(_give(others[1], ann, at, {"melee": 1}), "request_full")
	assert_eq(world.ask(bob, "units_requests", {}).payload["requests"], [], "a full one is nobody's to see")


# --- Who is in, who is away ---------------------------------------------------------------------

func test_a_member_who_goes_ends_the_request_and_keeps_the_units() -> void:
	var cid := _together(["cid"])[0]
	var at := _ask(bob)
	assert_eq(_give(ann, bob, at, {"melee": 2}), "")
	assert_true(_do(ann, "alliance_kick", {"user_id": bob}).ok)
	assert_eq(_give(cid, bob, at, {"melee": 2}), "no_such_request")
	assert_eq(_give(bob, cid, at, {"melee": 2}), "not_in_alliance")
	assert_eq(world.ask(bob, "units_requests", {}).payload["requests"], [])
	assert_eq(world.ask(cid, "units_requests", {}).payload["requests"], [])
	world.at += 1
	assert_true(_do(bob, "alliance_join", {"alliance_id": world.stored("member", ann, ann)["alliance_id"]}).ok)
	assert_eq(_give(cid, bob, at, {"melee": 2}), "no_such_request", "nor when they are back")
	assert_eq(_do(bob, "units_ask").message, "asked_lately", "and the wait goes on")
	assert_eq(_held(bob), {"melee": 2})
	assert_true(_do(cid, "alliance_leave").ok)
	assert_eq(_do(cid, "units_ask").message, "not_in_alliance")


## The giver's raids come first, as for whatever moves a stored base on; the receiver's are left as they are.
func test_raids_due() -> void:
	var fought := []
	for gives: bool in [false, true]:
		world = World.new()
		world.fill()
		world.rpcs.donations.bots = null
		ann = world.player("ann")
		bob = world.player("bob")
		for user: String in [ann, bob]:
			world.set_guard(user, {"shield_until": 0})
			assert_eq(world.sync(user)["status"], "ok")
		_together()
		var at := _ask(ann)
		var left := world.at
		world.at = left + 480
		if gives:
			assert_eq(_give(bob, ann, at, {"melee": 3}), "base_under_attack", "bob has been away too")
			world.work()
			assert_eq(_give(bob, ann, at, {"melee": 3}), "")
			assert_eq(int(world.stored("base", ann, ann)["now"]), left, "the receiver's base stands where it stood")
		world.at = left + 5000
		for i: int in 12:
			if _status(ann) == "ok":
				break
			world.work(1)
			world.sync(ann)
		_in_step(ann)
		assert_eq(_held_or_fallen(ann), {"melee": 3} if gives else {})
		var attacks := world.host.storage.all("attacks").map(func(object: Dictionary) -> Dictionary: return object["value"]).filter(
			func(attack: Dictionary) -> bool: return attack["defender"] == ann)
		assert_eq(attacks.size(), 3)
		fought.append(attacks.map(func(attack: Dictionary) -> Array:
			return [attack["attack_id"].get_slice("-", 0), attack["begun_at"] - left, attack["setup"]["defender"]["resources"]]))
	assert_eq(fought[0].map(func(raid: Array) -> int: return raid[1]), fought[1].map(func(raid: Array) -> int: return raid[1]),
		"the same raids at the same times")
	# What a raid leaves for the next one depends on who defended.
	assert_eq(JSON.stringify(fought[0][0][2]), JSON.stringify(fought[1][0][2]), "the first on the same stores")


## The gap on the giving side while uploads are trusted (docs/reference/online.md, **The base in step**): an older
## base that takes over has the units again, and the receiver keeps them. An honest game's sync never does it.
func test_a_take_over_with_an_older_base_undoes_a_gift() -> void:
	_together()
	_in_step(bob)
	var older := BaseState.from_dict(world.catalog, world.bases[bob].to_dict())
	var at := _ask(ann)
	assert_eq(_give(bob, ann, at, {"melee": 6}), "")
	_in_step(bob)
	assert_eq(_army(bob), 4)
	world.bases[bob] = older
	assert_eq(_status(bob), "conflict", "as it is, it is refused: it had shown the gift already")
	assert_eq(world.sync(bob, {"take_over": true, "starting": true})["status"], "never in step")
	assert_eq([_army(bob), _held(ann)], [10, {"melee": 6}], "the recorded gap")
	assert_eq(_give(bob, ann, at, {"melee": 6}), "already_gave", "once a request")


## A receiver whose base another took the place of is given to by what the new one has.
func test_a_gift_to_a_base_that_took_over() -> void:
	_together()
	_in_step(ann)
	var at := _ask(ann)
	var bare := BaseState.create_new(world.catalog, world.at)
	assert_eq(bare.apply({"op": "link", "account": ann, "seq": world.bases[ann].online_seq}, world.at), "")
	world.bases[ann] = bare
	assert_eq(_status(ann, {"take_over": true}), "events")
	assert_eq(_give(bob, ann, at, {"melee": 1}), "request_full", "it has no Beacon")
	assert_eq(_do(ann, "units_ask").message, "asked_lately")
	world.at += 100
	assert_eq(_do(ann, "units_ask").message, "needs_beacon")


# --- What may be sent -----------------------------------------------------------------------------

func test_every_collection_is_the_servers_own() -> void:
	for collection: String in OnlineObjects.READ:
		assert_true(HostStorage.RESERVED.has(collection), collection)


const WRONG := [null, true, 7, -1, 1.5, "", "a text", "a\nb", [], [1], {}, {"a": 1}, 9007199254740992, 1e18]


## Hostile arguments through a real socket: every part of every wrong type or missing, and requests and units that
## are not there to be given. Nothing changes, and the game goes on.
func test_hostile_arguments_through_the_socket() -> void:
	var net := Loopback.new("", true)
	var catalog := World.online_catalog()
	var ids: Array[String] = []
	var states: Array[BaseState] = []
	var clients: Array[LoopbackBackend] = []
	for i: int in 3:
		var backend := net.client()
		clients.append(backend)
		var signed := net.run(backend.authenticate.bind("the device number %d" % i))
		backend.token = signed.payload["token"]
		ids.append(signed.payload["user_id"])
		assert_true(net.run(backend.open_socket).ok)
		states.append(World.base(catalog, net.at - 100_000))
	var call := func(i: int, id: String, body: Dictionary) -> BackendResult:
		_asked += 1
		return net.run(clients[i].call_rpc.bind(id, {"request_id": "h-%d" % _asked}.merged(body, true)))
	var sync := func(i: int) -> void:
		for k: int in 3:
			var save := states[i].to_dict()
			save.erase("raids")
			var synced: BackendResult = call.call(i, "base_sync", {"battle_rules": BattleSim.rules_stamp(catalog), "device": "d",
				"account": states[i].online_account, "seq": states[i].online_seq, "rev": -1, "starting": true, "take_over": false, "base": save})
			assert_true(synced.ok, synced.message)
			for event: Dictionary in synced.payload.get("events", []):
				assert_eq(states[i].apply(event, net.at), "")
	assert_eq(call.call(0, "units_ask", {}).message, "no_base")
	for i: int in 3:
		sync.call(i)
	assert_eq(call.call(0, "units_ask", {}).message, "not_in_alliance")
	var found: BackendResult = call.call(0, "alliance_found", {"name": "Mine", "description": "", "open": true, "emblem": EMBLEM, "seq": 0})
	assert_true(found.ok, found.message)
	assert_true(call.call(1, "alliance_join", {"alliance_id": found.payload["alliance"]["alliance_id"]}).ok)
	assert_true(call.call(2, "alliance_found", {"name": "Theirs", "description": "", "open": true, "emblem": EMBLEM, "seq": 0}).ok)
	# One unit in training beside the ten that stand.
	assert_true(states[1].apply({"op": "place", "type": "academy", "cell": [6, 2]}, net.at) == "", "an academy")
	states[1].advance_to(net.at + 1)
	var at: int = call.call(0, "units_ask", {}).payload["request"]["asked_at"]
	assert_true(call.call(2, "units_ask", {}).ok)
	assert_true(call.call(1, "units_ask", {}).ok)
	# Each is asked with the revision there is, but where that is what is wrong.
	var revs := func(i: int) -> int: return net.server._host.storage.find("base", ids[i], ids[i])["value"]["rev"]
	var good := {"user_id": ids[0], "asked_at": at, "units": {"melee": 1}, "rev": revs.call(1)}
	var text := func() -> String:
		var parts := [net.server._host.storage.all("base"), net.server._host.storage.all("unit_request"), net.server._host.storage.all("inbox")]
		return JSON.stringify(parts)
	var before: String = text.call()
	for part: String in ["request_id", "user_id", "asked_at", "units", "rev"]:
		for wrong: Variant in WRONG:
			if typeof(wrong) == TYPE_STRING and wrong == "a text" and part == "request_id" or typeof(wrong) == TYPE_INT and part == "asked_at" and wrong == 7 or part == "rev" and typeof(wrong) == TYPE_INT and wrong == revs.call(1):
				continue
			var body := good.duplicate(true)
			body[part] = wrong
			var result: BackendResult = call.call(1, "units_give", body)
			assert_true(not result.ok and result.code in [BackendResult.INVALID, BackendResult.REJECTED], "%s as %s: %s" % [part, wrong, result.code])
			if part == "request_id":
				assert_false(call.call(1, "units_ask", body).ok, "ask, %s as %s" % [part, wrong])
		if part != "request_id":
			var without := good.duplicate(true)
			without.erase(part)
			assert_eq((call.call(1, "units_give", without) as BackendResult).code, BackendResult.INVALID, "no " + part)
	assert_eq(net.run(clients[1].call_rpc.bind("units_give", good)).code, BackendResult.INVALID, "no request_id")
	assert_eq(net.run(clients[1].call_rpc.bind("units_ask", {})).code, BackendResult.INVALID)
	var cases := [[1, {"user_id": ids[1]}, "own_request"], [1, {"user_id": ids[2]}, "no_such_request"], [2, {}, "no_such_request"],
		[1, {"asked_at": at - 1}, "no_such_request"], [1, {"asked_at": at + 1}, "no_such_request"], [1, {"user_id": "nobody"}, "no_such_request"],
		[1, {"user_id": "sim-00-nobody"}, "no_such_request"], [1, {"units": {"hunter": 1}}, "not_enough_units"], [1, {"units": {"grunt": 1}}, "not_enough_units"],
		[1, {"units": {"ghost": 1}}, "bad_gift"], [1, {"units": {"melee": 0}}, "bad_gift"], [1, {"units": {"melee": -2}}, "bad_gift"],
		[1, {"units": {"melee": 1.5}}, "bad_gift"], [1, {"units": {"melee": 9007199254740991}}, "gift_too_large"],
		[1, {"units": {"melee": 7}}, "gift_too_large"], [1, {"units": {"melee": {}}}, "bad_gift"], [1, {"units": {"melee": "1"}}, "bad_gift"],
		[1, {"units": {"melee": 1, "ghost": 0}}, "bad_gift"], [1, {"units": {"": 1}}, "bad_gift"]]
	for case: Array in cases:
		var result: BackendResult = call.call(case[0], "units_give", good.merged(case[1], true))
		assert_eq([result.code, result.message], [BackendResult.REJECTED, case[2]], "%s" % [case[1]])
	assert_eq((call.call(1, "units_give", good.merged({"units": {"melee": 9007199254740992}}, true)) as BackendResult).code, BackendResult.INVALID,
		"no number JSON holds, so no request")
	assert_eq(text.call(), before, "nothing of it changed anything")
	# Forged lines of the server's kinds.
	var room: String = "alliance:" + found.payload["alliance"]["alliance_id"]
	var channel: String = net.run(clients[1].join_channel.bind(room)).payload["channel_id"]
	for kind: String in [ChatRules.ASKS, ChatRules.GAVE]:
		assert_eq(net.run(clients[1].send_message.bind(channel, {"kind": kind, "id": "a", "text": "x", "user_id": ids[0], "name": "x", "asked_at": at,
			"room": 20, "by": ids[1], "by_name": "y", "units": {"melee": 9}})).message, "bad_line", kind)
	assert_true(call.call(1, "units_give", good).ok, "and a good one is taken")
	assert_eq(call.call(1, "units_give", good).message, "already_gave")
	sync.call(0)
	assert_eq(states[0].reinforcements["melee"], 1)
	# One that another request took the place of.
	net.at += 100
	for i: int in 3:
		clients[i].token = net.run(clients[i].authenticate.bind("the device number %d" % i)).payload["token"]
	assert_true(call.call(0, "units_ask", {}).ok)
	assert_eq(call.call(1, "units_give", good).message, "no_such_request")
	net.stop()


## The most there can be in an answer and in the store: every member of a full alliance asking, every other having
## given, the longest names.
func test_the_largest_answer() -> void:
	var shipped := Catalog.load_default()
	var host := OnlineHost.new("secret")
	var rpcs := OnlineRpcs.new(host, shipped)
	var objects := OnlineObjects.new(host.storage)
	var people: Array[String] = []
	var members := []
	for i: int in int(shipped.online["alliance"]["members"]):
		var id := "%036d" % i
		people.append(id)
		members.append({"card": {"user_id": id, "name": "é".repeat(Backend.TEXT_MAX), "cc": 10, "points": 5000, "tier": 6}, "role": 2 if i > 0 else 0})
	assert_eq(objects.commit(AllianceRules.made({"name": "All", "description": "", "open": true, "emblem": EMBLEM}, "a".repeat(32), members, 10)["writes"], [], 10), "")
	objects.commit([{"collection": "base", "key": people[0], "user_id": people[0], "value": {"a": 1}}], [], 10)
	var largest := 0
	for id: String in people:
		var request := {"user_id": id, "alliance_id": "a".repeat(32), "asked_at": 2_000_000_000, "room": 40, "gifts": people.filter(func(other: String) -> bool:
			return other != id).map(func(other: String) -> Dictionary: return {"user_id": other, "at": 2_000_000_000, "units": {"ranger": 1}})}
		largest = maxi(largest, JSON.stringify(request).length())
		objects.commit([{"collection": "unit_request", "key": id, "user_id": id, "value": request}], [], 10)
	var result := rpcs.donations._call(people[0], {}, 2_000_000_100, "units_requests")
	assert_true(result["ok"])
	assert_eq((result["payload"]["requests"] as Array).size(), people.size())
	var bytes := JSON.stringify(result).to_utf8_buffer().size()
	assert_true(largest < 4000 and bytes < 24_000 and bytes < Backend.MAX_ANSWER_BYTES, "%d and %d bytes" % [largest, bytes])


# --- Whatever is played ------------------------------------------------------------------------------

## Four players over random asking, giving, attacking, training, leaving and coming back, with answers lost, devices
## put back to their last save as a killed game's are, and the server started again. No sync of theirs is ever
## refused, and no unit is made or lost: what the givers gave is what the receivers got, and what those hold, have
## spent and have lost defending.
func test_random_play_keeps_every_unit_and_refuses_nobody() -> void:
	_play_at_random(41, 700)


## The same among simulated players, who raid, join, ask and give: what they give and what they are given is counted
## as it comes and goes.
func test_random_play_among_simulated_players() -> void:
	world = World.new()
	world.fill()
	ann = world.player("ann")
	bob = world.player("bob")
	for user: String in [ann, bob]:
		world.set_guard(user, {"shield_until": 0})
	var sums := _play_at_random(17, 1000)
	assert_true(sums.get("to simulated", 0) > 0 and sums.get("from simulated", 0) > 0, "%s" % sums)


## Syncs a player until they are in step, whatever raids are fought meanwhile, `after` called behind each request,
## before what it brought is shown to have been heard: the last status.
func _come_back(user: String, after: Callable) -> String:
	var status := ""
	for i: int in 30:
		var result := world.ask(user, "base_sync", world.sync_body(user))
		after.call()
		status = result.payload["status"] if result.ok else result.message
		if status != "events":
			return status
		for event: Dictionary in result.payload["events"]:
			if event["op"] == "link" or event["seq"] > world.bases[user].online_seq:
				assert_eq(world.bases[user].apply(event, world.at), "")
		world.work()
		after.call()
	return status


func _play_at_random(seed_value: int, steps: int) -> Dictionary:
	var others := _together(["cid", "dan"])
	var users: Array[String] = [ann, bob, others[0], others[1]]
	var id: String = world.stored("member", ann, ann)["alliance_id"]
	var rng := SeededRng.new(seed_value)
	var done := {}
	# Counted from the events the server made, each player's own.
	var sums := {"units_given": 0, "reinforced": 0, "attack_settled": 0, "defense_loss": 0, "to simulated": 0, "from simulated": 0}
	var seen_seq := {}
	for user: String in users:
		seen_seq[user] = int(world.stored("base", user, user)["seq"])
	var tally := func() -> void:
		for user: String in users:
			for event: Dictionary in world.stored("inbox", user, user).get("events", []):
				if event["seq"] > seen_seq[user]:
					assert_eq(event["seq"], seen_seq[user] + 1, "none missed")
					seen_seq[user] = event["seq"]
					if sums.has(event["op"]):
						var units: Dictionary = event["units"] if event.has("units") else event.get("reinforcements", {})
						sums[event["op"]] += DonationRules.housing_of(world.catalog, units)
						for end: String in ["to", "from"]:
							if event.has(end) and SimulatedWorld.is_simulated({"user_id": event[end]}):
								sums[end + " simulated"] += DonationRules.housing_of(world.catalog, units)
	for step: int in steps:
		world.at += rng.range_int(0, 30)
		var who := users[rng.range_int(0, 3)]
		var other := users[rng.range_int(0, 3)]
		match rng.range_int(0, 9):
			0, 1:
				if _do(who, "units_ask").ok:
					done["ask"] = done.get("ask", 0) + 1
			2, 3, 4:
				if rng.chance(1, 3):
					var asking := world.host.storage.all("unit_request").filter(func(object: Dictionary) -> bool:
						return SimulatedWorld.is_simulated(object["value"]) and int(object["value"]["asked_at"]) > world.at - 500)
					other = asking[rng.range_int(0, asking.size() - 1)]["user_id"] if not asking.is_empty() else other
				var request := world.stored("unit_request", other, other)
				var units := {"melee": rng.range_int(1, 6)} if rng.chance(3, 4) else {"gunner": rng.range_int(1, 3)}
				var body := {"user_id": other, "asked_at": request.get("asked_at", 0), "units": units}
				var name := "r%d" % step
				var first := _do(who, "units_give", body, name)
				# The answer lost, and asked for again.
				if rng.chance(1, 2):
					assert_eq(_do(who, "units_give", body, name).ok, first.ok)
				if first.ok:
					done["give"] = done.get("give", 0) + 1
			5:
				tally.call()
				world.set_guard(other, {"shield_until": 0, "last_seen": 0})
				if _come_back(who, tally) == "ok":
					var ticket := world.begin(who, other)
					if ticket.ok:
						done["attack"] = done.get("attack", 0) + 1
						if rng.chance(3, 4):
							world.submit(who, ticket.payload, world.fight(ticket.payload))
						else:
							world.at += 100
			6:
				world.bases[who].army["melee"] = maxi(world.bases[who].army["melee"], 10)
				world.bases[who].army["gunner"] = maxi(world.bases[who].army["gunner"], 4)
				done["train"] = done.get("train", 0) + 1
			7:
				var member := world.stored("member", who, who)
				if member["alliance_id"] == "":
					_do(who, "alliance_join", {"alliance_id": id})
				elif who != ann and rng.chance(1, 3):
					_do(who, "alliance_leave")
					done["leave"] = done.get("leave", 0) + 1
			8:
				if rng.chance(1, 3):
					world.restart()
					done["restart"] = done.get("restart", 0) + 1
		tally.call()
		if rng.chance(1, 5):
			# The game was killed before it saved what it had just heard. What it had shown to have heard it had saved.
			var kept := world.bases[who].to_dict()
			world.ask(who, "base_sync", world.sync_body(who))
			tally.call()
			world.bases[who] = BaseState.from_dict(world.catalog, kept)
			done["killed"] = done.get("killed", 0) + 1
		# A sync of whoever it is, whatever they have missed, is never refused.
		tally.call()
		var status := _come_back(who, tally)
		assert_eq(status, "ok", "step %d" % step)
		if status != "ok":
			return sums
		var held := 0
		for user: String in users:
			held += DonationRules.housing_of(world.catalog, _held(user))
			assert_eq(int(world.stored("base", user, user)["seq"]), seen_seq[user], "every event is counted")
		if sums["units_given"] - sums["to simulated"] != sums["reinforced"] - sums["from simulated"] or sums["reinforced"] != held + sums["attack_settled"] + sums["defense_loss"]:
			assert_true(false, "step %d: %s, %d held" % [step, sums, held])
			return sums
	for what: String in ["ask", "give", "attack", "train", "leave", "restart", "killed"]:
		assert_true(int(done.get(what, 0)) > 3, "%s: %s" % [what, done])
	assert_true(sums["attack_settled"] > 5, "%s" % sums)
	assert_true(sums["defense_loss"] > 0, "defenders really fall: %s" % sums)
	return sums


# --- Simulated members -------------------------------------------------------------------------------------

## Ann in the first of her simulated alliances that is open and has room; its id.
func _among_simulated(at: int = 1_200_000) -> String:
	world = World.new()
	world.at = at
	world.fill()
	ann = world.player("ann")
	assert_eq(world.sync(ann)["status"], "ok")
	var found: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"].filter(
		func(alliance: Dictionary) -> bool: return alliance["open"] and int(alliance["members"]) < int(alliance["max_members"]))
	var id: String = found[0]["alliance_id"]
	assert_true(_do(ann, "alliance_join", {"alliance_id": id}).ok)
	return id


## A world made again from its file, ann's device as it was too.
func _again(file: String, save: Dictionary, at: int) -> void:
	world.host = OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
	world.rpcs = OnlineRpcs.new(world.host, world.catalog)
	world.fill()
	world.sign_in("the-device-of-ann")
	world.bases[ann] = BaseState.from_dict(world.catalog, save)
	world.at = at


func _units_state() -> String:
	return JSON.stringify([world.host.storage.all("unit_request").map(func(object: Dictionary) -> Dictionary: return object["value"]), _held(ann), _lines()])


func test_simulated_members_give_the_same_however_often_asked() -> void:
	var got := 0
	for at: int in [1_200_000, 1_300_000, 1_400_000]:
		_among_simulated(at)
		var asked_at := _ask(ann)
		var file := world.host.to_text()
		var save := world.bases[ann].to_dict()
		world.at += 480
		_in_step(ann)
		var once := _units_state()
		got += DonationRules.housing_of(world.catalog, _held(ann))
		_again(file, save, asked_at)
		for i: int in 16:
			world.at += 30
			_in_step(ann)
		assert_eq(_units_state(), once, "asked sixteen times as when asked once")
	assert_true(got > 0, "and something was given")


func test_a_player_comes_back_to_what_was_given() -> void:
	# The fixture's request is open 500 s, and simulated members give up to 2,400 s later: some of it.
	var given := 0
	for i: int in 6:
		_among_simulated(1_200_000 + i * 50_000)
		_ask(ann)
		world.at += 100_000
		for k: int in 12:
			if _status(ann) == "ok":
				break
			world.work(1)
			world.sync(ann)
		_in_step(ann)
		given += DonationRules.housing_of(world.catalog, _held(ann))
		var request := world.stored("unit_request", ann, ann)
		for gift: Dictionary in request["gifts"]:
			assert_true(int(gift["at"]) < int(request["asked_at"]) + 500, "while it was open")
			assert_true(SimulatedWorld.is_simulated(gift))
			assert_true(DonationRules.housing_of(world.catalog, gift["units"]) <= 6)
	assert_true(given > 0)


func test_simulated_members_ask_and_are_given_to() -> void:
	_among_simulated()
	var asked := 0
	for i: int in 40:
		world.at += 300
		_in_step(ann)
		for request: Dictionary in world.ask(ann, "units_requests", {}).payload["requests"]:
			if request["user_id"] == ann or not (request["mine"] as Dictionary).is_empty():
				continue
			asked += 1
			var before := _army(ann)
			if before > 0 and _give(ann, request["user_id"], request["asked_at"], {"melee": 1}) == "":
				_in_step(ann)
				assert_eq(_army(ann), before - 1)
				assert_eq(world.stored("base", request["user_id"], request["user_id"]).get("reinforcements", {}), {}, "a source and a sink, no base")
	assert_true(asked > 2, "%d requests" % asked)
	assert_true(_army(ann) < 10)


## A long absence brings the few requests of its last two hours, and the room's order rises whatever came when.
func test_a_long_absence_is_bounded() -> void:
	_among_simulated()
	world.at += 30 * 86400
	var before := world.host.to_text().length()
	world.sync(ann)
	var id: String = world.stored("member", ann, ann)["alliance_id"]
	var lines := world.host.channels.newest(HostChannels.id_of(ChatRules.room_of(id)), 100)
	for i: int in range(1, lines.size()):
		assert_true(int(lines[i - 1]["create_usec"]) > int(lines[i]["create_usec"]))
	assert_true(_lines().size() <= 16, "%d lines of units" % _lines().size())
	assert_true(world.host.to_text().length() - before < 40_000)


## What only simulated members asked for goes with the last player who left.
func test_an_alliance_that_was_left_keeps_no_requests() -> void:
	_among_simulated()
	for i: int in 20:
		world.at += 300
		_in_step(ann)
	world._simulated.tidy(world.host.storage, world.rpcs)
	assert_true(not world.host.storage.all("unit_request").is_empty() and world.host.storage.all("unit_bots").size() == 1)
	assert_true(_do(ann, "alliance_leave").ok)
	world._simulated.tidy(world.host.storage, world.rpcs)
	assert_eq([world.host.storage.all("unit_request"), world.host.storage.all("unit_bots")], [[], []])
