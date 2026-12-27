extends TestCase
## Units given between members through the host's door (docs/reference/online.md, **Units given**), by the players
## of OnlineWorld: what a base says it was given is held to what it was, and never stops a player who says the
## truth.

const World := preload("res://test/support/online_world.gd")

var world: World
var ann: String
var bob: String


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
	for event: Dictionary in [{"op": "defence_loss", "attack_id": "x", "loot": {"metal": 10}},
			{"op": "reinforced", "from": "x", "units": {"melee": 3}},
			{"op": "attack_settled", "attack_id": "x", "deployed": {"melee": 2}, "abilities_used": {}, "loot": {}, "reinforcements": {"melee": 2}}]:
		_event(ann, event)
		assert_eq(_status(ann), "events", event["op"])
		_in_step(ann, event["op"])
	assert_eq(world.bases[ann].reinforcements["melee"], 1)
	_lend(ann, {"melee": 1})
	_event(ann, {"op": "defence_loss", "attack_id": "y", "loot": {"metal": 10}})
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
	# The answer was lost, and with it the word that nothing is held any more: told again, not refused as a claim.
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
