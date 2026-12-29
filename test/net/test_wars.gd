extends TestCase
## Wars through the host's door (docs/reference/online.md, **Wars**), between two alliances of players; those of simulated
## ones are test_simulated_wars.gd's, and the rules themselves test_war_rules.gd's. The numbers are WarWorld's.

const WarWorld := preload("res://test/support/war_world.gd")
const Between := preload("res://test/support/between.gd")
const EMBLEM := {"shape": 1, "color": 2}
const NOTHING := {"phase": "none", "mark": "none", "record": {"won": 0, "lost": 0, "drawn": 0}, "size": 0, "since": 0, "war": {}}

var world: WarWorld
var ann: String
var bob: String
var cid: String
var dee: String
var foxes: String
var wolves: String


func before_each() -> void:
	_new_world()


## Ann leads the foxes with bob in them, and cid the wolves with dee.
func _new_world() -> void:
	world = WarWorld.new()
	ann = world.player("ann")
	bob = world.player("bob")
	cid = world.player("cid")
	dee = world.player("dee")
	foxes = world.alliance("The Foxes", [ann, bob])
	wolves = world.alliance("The Wolves", [cid, dee])
	for user: String in [ann, bob, cid, dee]:
		assert_eq(world.sync(user)["status"], "ok")
	world.host.take_pushes()


## Both look for a war of `size` and meet: its id.
func _meet(size: int = 2) -> String:
	assert_eq(world.act(ann, "war_start", {"size": size}), "")
	assert_eq(world.act(cid, "war_start", {"size": size}), "")
	assert_eq(world.phase(ann), "prep")
	return world.record(foxes)["war_id"]


func _in_step(user: String, what: String = "") -> void:
	assert_eq(world.sync(user)["status"], "ok", what)
	var copy := BaseState.from_dict(world.catalog, world.stored("base", user, user))
	copy.advance_to(world.at)
	assert_eq(JSON.stringify(copy.to_dict()), JSON.stringify(world.bases[user].to_dict()), "the server's copy: " + what)


## Who has been pushed that a war changed since the last call.
func _told() -> Array:
	var users := world.host.take_pushes().filter(func(push: Dictionary) -> bool:
		return push.get("notice", {}).get("code") == OnlineApi.NOTICE_WAR).map(func(push: Dictionary) -> String: return push["user_id"])
	users.sort()
	return users


static func _sorted(users: Array) -> Array:
	users.sort()
	return users


# --- From a search to a bonus ---------------------------------------------------------

func test_two_alliances_from_search_to_bonus() -> void:
	assert_eq(world.act(ann, "war_start", {"size": 2}), "")
	assert_eq([world.phase(ann), world.phase(bob), world.phase(cid)], ["searching", "searching", "none"])
	assert_eq(world.state(bob)["size"], 2)
	world.at += 500
	assert_eq(world.act(cid, "war_start", {"size": 1}), "", "another size is met by nobody")
	assert_eq(world.phase(cid), "searching")
	assert_eq(world.act(cid, "war_cancel"), "")
	assert_eq(world.act(cid, "war_start", {"size": 2}), "")
	var met := world.at
	var id: String = world.record(foxes)["war_id"]
	for user: String in [ann, bob, cid, dee]:
		var state := world.state(user)
		assert_true(OnlineShapes.is_answer("war_get", state))
		assert_eq([state["phase"], state["war"]["war_id"], state["war"]["battle_at"], state["war"]["in_war"]], ["prep", id, met + 1000, true])
		assert_eq(world.stored("war_member", user, user)["wars"], [id])
		assert_eq(world.sync(user)["war"], state["mark"], "and a sync says the same mark")
	world.at = met + 1000
	assert_eq(world.phase(dee), "battle")
	world.hit(id, ann, cid, 3, 100)
	world.hit(id, ann, dee, 1)
	world.hit(id, cid, bob, 2)
	assert_eq([world.state(ann)["war"]["mine"]["stars"], world.state(dee)["war"]["mine"]["stars"]], [4, 2])
	world.at = met + 5999
	assert_eq(world.phase(ann), "battle")
	world.at = met + 6000
	var over := world.state(ann)
	assert_eq([over["phase"], over["war"]["result"], over["war"]["reward"], over["record"]], ["ended", "won", {"metal": 40, "crystal": 20},
		{"won": 1, "lost": 0, "drawn": 0}])
	assert_eq(world.state(cid)["war"]["reward"], {"metal": 4, "crystal": 2})
	assert_eq(world.ask(dee, "alliance_get", {"alliance_id": wolves}).payload["view"]["wars"], {"won": 0, "lost": 1, "drawn": 0})
	for bonus: Array in [[ann, 40, 20], [bob, 0, 0], [cid, 4, 2], [dee, 0, 0]]:
		var user: String = bonus[0]
		world.bases[user].advance_to(world.at)
		var had := world.bases[user].resources.duplicate()
		var seq := world.bases[user].online_seq
		_in_step(user)
		assert_eq([world.bases[user].resources["metal"] - had["metal"], world.bases[user].resources["crystal"] - had["crystal"],
			world.bases[user].online_seq - seq], [bonus[1], bonus[2], 1 if bonus[1] > 0 else 0])
		assert_eq(world.stored("war_member", user, user)["wars"], [], "and is owed nothing more")
		_in_step(user)
		assert_eq(world.bases[user].online_seq - seq, 1 if bonus[1] > 0 else 0, "once")


func test_every_call_and_its_refusals() -> void:
	var eve := world.player("eve")
	for id: String in ["war_get", "war_start", "war_cancel"]:
		assert_eq(world.act(eve, id, {"size": 1}), "not_in_alliance", id)
		assert_eq(world.act(world.sign_in("the-device-of-nobody"), id, {"size": 1}), "no_base", id)
	assert_eq(world.state(ann), NOTHING.merged({"server_time": world.at}))
	assert_eq(world.act(bob, "war_start", {"size": 1}), "not_allowed")
	assert_eq(world.act(ann, "war_start", {"size": 4}), "bad_war_size")
	assert_eq(world.act(ann, "war_start", {"size": 3}), "not_enough_members")
	assert_eq(world.act(ann, "war_cancel"), "not_searching")
	assert_eq(world.act(ann, "war_start", {"size": 2}), "")
	assert_eq(world.act(ann, "war_start", {"size": 2}), "already_searching")
	assert_eq(world.act(bob, "war_cancel"), "not_allowed")
	assert_eq(world.act(cid, "war_start", {"size": 2}), "")
	assert_eq(world.act(ann, "war_start", {"size": 2}), "war_open")
	assert_eq(world.act(ann, "war_cancel"), "not_searching", "too late, it is met")
	assert_false(world.ask(ann, "alliance_get", {"alliance_id": foxes}).payload["view"].has("wars"), "none has been fought")
	world.catalog.online = {}
	assert_eq(world.act(ann, "war_get"), "no_online_rules")


## A target named with a war is held to the war alone, though the player may well be offered them.
func test_a_wars_base_is_no_player_offered() -> void:
	world.set_guard(cid, {"shield_until": 0, "last_seen": 0})
	world.offer(ann, cid)
	assert_true(world.ask(ann, "target_scout", {"user_id": cid}).ok)
	assert_eq(world.ask(ann, "target_scout", {"user_id": cid, "war": "a war"}).message, "no_war")
	assert_eq(world.act(ann, "attack_begin", {"battle_rules": BattleSim.rules_stamp(world.catalog), "user_id": cid, "war": "a war"}), "no_war")
	assert_eq(world.stored("guard", cid, cid)["lock"], {}, "nothing begun")


func test_junk_arguments_are_invalid() -> void:
	for size: Variant in [null, true, 0, -1, 1.5, "1", [], {}]:
		assert_eq(world.act(ann, "war_start", {"size": size}), BackendResult.INVALID, str(size))
	for request: Variant in [null, 7, "", "a\nb"]:
		assert_eq(world.ask(ann, "war_cancel", {"request_id": request}).code, BackendResult.INVALID, str(request))
	for war: Variant in [null, 7, "", "a\nb", {}]:
		assert_eq(world.ask(ann, "target_scout", {"user_id": "bob", "war": war}).code, BackendResult.INVALID, str(war))
	assert_eq(world.ask(ann, "target_scout", {"user_id": "bob", "war": "a war", "revenge": "a row"}).code, BackendResult.INVALID, "not both")


## A search asked for again, its answer lost, gives the first answer; and a search ends as its alliance falls below its size.
func test_a_search_asked_for_again_and_one_that_lapses() -> void:
	var first := world.tried(ann, "war_start", {"size": 2}, "once").payload
	assert_eq(world.tried(ann, "war_start", {"size": 2}, "once").payload, first)
	world.at += 5
	assert_eq(world.act(bob, "alliance_leave"), "")
	assert_eq(world.act(cid, "war_start", {"size": 2}), "")
	assert_eq(world.phase(cid), "searching", "one too few to meet")
	assert_eq(world.phase(ann), "none")
	assert_eq([world.record(foxes)["search"], world.record(foxes)["idle_at"]], [{}, world.at])


func test_a_disbanded_alliance_loses() -> void:
	var id := _meet()
	world.at += 1000
	world.hit(id, bob, cid, 3)
	assert_eq(world.act(bob, "alliance_leave"), "")
	_told()
	assert_eq(world.act(ann, "alliance_leave"), "")
	assert_eq(_told(), _sorted([cid, dee]))
	assert_eq(world.record(foxes), {}, "its record goes")
	var state := world.state(cid)
	assert_eq([state["phase"], state["war"]["result"], state["record"]["won"]], ["ended", "won", 1])
	_in_step(bob)
	assert_eq(world.bases[bob].online_seq, 1, "who earned a star is paid, wherever they are")
	# And one that is only looking.
	assert_eq(world.act(cid, "war_start", {"size": 2}), "")
	for user: String in [dee, cid]:
		assert_eq(world.act(user, "alliance_leave"), "")
	assert_eq(world.host.storage.all("alliance_war").size(), 0)
	for user: String in [ann, cid, dee]:
		_in_step(user)
	for collection: String in ["war", "war_base"]:
		assert_eq(world.host.storage.all(collection).size(), 0, collection)


func test_nudges_reach_both_alliances() -> void:
	world.act(ann, "war_start", {"size": 2})
	assert_eq(_told(), [bob], "all but who did it")
	world.act(ann, "war_cancel")
	assert_eq(_told(), [bob])
	world.act(ann, "war_start", {"size": 2})
	_told()
	world.act(cid, "war_start", {"size": 2})
	assert_eq(_told(), _sorted([ann, bob, dee]))
	world.at += 6000
	world.sync(dee)
	assert_eq(_told(), _sorted([ann, bob, cid]), "the end")
	world.sync(ann)
	assert_eq(_told(), [], "and nothing new")


# --- Frozen bases ---------------------------------------------------------------------

## A base is frozen as it stood when the battle began, whichever way it is written after that: each way there is, by whom and
## on whom, held to one frozen by hand from what was stored before.
func test_a_base_is_frozen_as_it_stood() -> void:
	var ways := {
		"an upload": [[ann], func() -> void:
			world.bases[ann].army["melee"] = 3
			_in_step(ann)],
		"another base takes over": [[ann], func() -> void:
			world.bases[ann] = WarWorld.base(world.catalog, world.at - 100_001)
			world.sync(ann, {"take_over": true})],
		"an attack settled": [[bob, dee], func() -> void:
			world.set_guard(dee, {"shield_until": 0, "last_seen": 0})
			var ticket := world.begin(bob, dee)
			assert_true(ticket.ok, ticket.message)
			assert_true(world.submit(bob, ticket.payload, world.fight(ticket.payload)).ok)],
		"an attack in the war settled": [[bob], func() -> void:
			world.war_attack(bob, world.record(foxes)["war_id"], cid)],
		"an alliance founded": [[bob], func() -> void:
			assert_eq(world.act(bob, "alliance_leave"), "")
			world.alliance("Another", [bob])],
		"units given": [[ann, bob], func() -> void:
			var asked := world.ask_units(ann)
			assert_eq(world.give(bob, ann, asked, {"melee": 2}), "")],
	}
	for way: String in ways:
		_new_world()
		_lend(ann, 2)
		var id := _meet()
		world.at += 1300
		var before := {}
		for user: String in ways[way][0]:
			before[user] = world.stored("base", user, user).duplicate(true)
			assert_eq(world.frozen(id, user), {}, "%s: nothing before" % way)
		ways[way][1].call()
		_check_frozen(id, before, way)


## Every base of `before` (user id -> as it was stored) has been written since, and is frozen as it was.
func _check_frozen(id: String, before: Dictionary, way: String) -> void:
	var war := world.stored("war", id, "")
	for user: String in before:
		assert_true(world.stored("base", user, user)["rev"] > before[user]["rev"], "%s writes it" % way)
		var by_hand: Dictionary = WarRules.freeze(world.catalog, war, user, before[user], world.at)["writes"][0]["value"]
		assert_eq(JSON.stringify(world.frozen(id, user)), JSON.stringify(by_hand), way)
		assert_eq(by_hand["defender"]["resources"].values().max(), 0)


func _lend(user: String, count: int) -> void:
	var objects := OnlineObjects.new(world.host.storage)
	var base := objects.read("base", user, user)
	var state := BaseState.from_dict(world.catalog, base)
	var event := {"op": "reinforced", "from": "somebody", "units": {"melee": count}, "seq": state.online_seq + 1}
	assert_eq(state.apply(event, state.now), "")
	assert_eq(objects.commit([{"collection": "base", "key": user, "user_id": user,
		"value": BaseSnapshot.stored_state(state, base["rev"] + 1, base["device"])}], [{"user_id": user, "event": event}], world.at), "")
	assert_eq(world.sync(user)["status"], "ok")


## And whatever way is added: a base cannot be written but through OnlineObjects.commit, which has it frozen.
func test_no_write_of_a_base_goes_past_the_freezing() -> void:
	var id := _meet()
	var objects := world.rpcs._objects
	var write := func() -> void:
		objects.begin(world.at)
		var base := objects.read("base", dee, dee)
		base["rev"] += 1
		assert_eq(objects.commit([{"collection": "base", "key": dee, "user_id": dee, "value": base}], [], 0), "")
	world.at += 999
	write.call()
	assert_eq(world.frozen(id, dee), {}, "still a second to go")
	world.at += 1
	write.call()
	var kept := world.frozen(id, dee)
	assert_false(kept.is_empty())
	write.call()
	assert_eq(world.frozen(id, dee), kept, "and once")
	world.at += 5000
	world.state(ann)
	world.host.storage.remove("war_base", "%s:%s" % [id, dee], "")
	write.call()
	assert_eq(world.frozen(id, dee), {}, "none for a war that is over")
	_check_sources()


## No server's code stores a base but through OnlineObjects. A store has two ways in for the server (put, put_all), and a
## client's write, which is shut to every reserved collection; each use of the first has to name a collection that is none of
## the rules'.
func _check_sources() -> void:
	for bad: String in ['storage.put("base", id, id, base, 0, 0, "", at)', "x.put(AttackRules.BASE, id)", "x.put(collection, key)",
			"x.put_all(entries, at)", "var way := storage.put", 'storage.call("put", "base")', "storage._objects[address] = base"]:
		assert_true(_goes_past(bad) != "", bad)
	assert_eq(_goes_past('storage.put(NOTICES, id, id, kept, 0, 0, "", at)'), "")
	assert_true(HostStorage.RESERVED.has(AttackRules.BASE))
	for folder: String in ["res://src/net/", "res://src/net/host/", "res://src/net/local/", "res://src/net/loopback/"]:
		for file: String in DirAccess.get_files_at(folder):
			if file.ends_with(".gd") and not file in ["host_storage.gd", "online_objects.gd"]:
				assert_eq(_goes_past(FileAccess.get_file_as_string(folder + file)), "", file)


## What of a source may store a base past OnlineObjects, "" for nothing.
static func _goes_past(text: String) -> String:
	for pattern: String in ["put_all", "storage\\._", "\\.put\\b(?!\\()", "[\"&']put[\"']", "\\.put\\((?!NOTICES,|WarRules\\.RECORD,)[^\\n]*"]:
		var found := RegEx.create_from_string(pattern).search(text)
		if found != null:
			return found.get_string()
	return ""


## One who has gone to another alliance may be on two rosters at once, and is frozen for each at its own time.
func test_a_base_is_frozen_for_two_wars() -> void:
	var first := _meet()
	assert_eq(world.act(bob, "alliance_leave"), "")
	var bears := world.alliance("The Bears", [bob])
	world.alliance("The Lynxes", [world.player("fay")])
	world.at += 400
	assert_eq(world.act(bob, "war_start", {"size": 1}), "")
	assert_eq(world.act(world.host._devices["the-device-of-fay"], "war_start", {"size": 1}), "")
	var second: String = world.record(bears)["war_id"]
	assert_eq(world.stored("war_member", bob, bob)["wars"], [first, second])
	var stood := {}
	for war_id: String in [first, second]:
		world.at = world.stored("war", war_id, "")["battle_at"] + 5
		world.bases[bob].army["melee"] -= 1
		stood[war_id] = WarRules.freeze(world.catalog, world.stored("war", war_id, ""), bob, world.stored("base", bob, bob), world.at)
		_in_step(bob)
	for war_id: String in stood:
		assert_eq(world.frozen(war_id, bob), stood[war_id]["writes"][0]["value"])
	world.at += 6000
	for war_id: String in stood:
		assert_eq(WarRules.phase(world.stored("war", war_id, ""), world.at), "counting")
	_in_step(bob)
	assert_eq(world.stored("war_member", bob, bob)["wars"], [], "and paid for both")


# --- An attack --------------------------------------------------------------------------

func _errors(user: String, id: String, target: String) -> Array:
	return [world.ask(user, "target_scout", {"user_id": target, "war": id}).message, world.war_begin(user, id, target).message]


func test_who_may_look_and_attack() -> void:
	var id := _meet(1)
	assert_eq(_errors(ann, id, cid), ["", "war_not_begun"])
	assert_eq(_errors(bob, id, cid), ["", "not_in_war"], "a member may look")
	assert_eq(_errors(ann, id, dee), ["no_such_base", "war_not_begun"])
	assert_eq(_errors(ann, "another", cid), ["no_war", "no_war"])
	var eve := world.player("eve")
	assert_eq(_errors(eve, id, cid), ["no_war", "no_war"])
	world.at += 1000
	assert_eq(_errors(ann, id, dee), ["no_such_base", "no_such_base"])
	assert_eq(_errors(ann, id, ann), ["no_such_base", "no_such_base"])
	world.bases[cid].army["melee"] = 0
	world.sync(cid)
	assert_eq(_errors(cid, id, ann), ["", "no_army"])
	world.war_attack(ann, id, cid)
	assert_eq(_errors(ann, id, cid), ["", "already_attacked"])
	world.at += 5000
	assert_eq(_errors(ann, id, cid), ["war_over", "war_over"])


## Before the battle a base is shown as it stands, and from then on as it is fought on: never what is in its stores, nor what
## only the battle shows.
func test_what_a_scout_sees() -> void:
	var id := _meet()
	_lend(cid, 2)
	var see := func() -> Dictionary: return world.ask(ann, "target_scout", {"user_id": cid, "war": id}).payload["defender"]
	var before: Dictionary = see.call()
	assert_eq([before["buildings"].size(), before["resources"].values().max()], [world.bases[cid].buildings.size(), 0])
	assert_eq(world.bases[cid].apply({"op": "place", "type": "extractor", "cell": [8, 8]}, world.at), "")
	world.sync(cid)
	assert_eq(see.call()["buildings"].size(), before["buildings"].size() + 1, "as it stands now")
	world.at += 1000
	var fought: Dictionary = see.call()
	assert_eq(world.bases[cid].apply({"op": "place", "type": "silo", "cell": [12, 8]}, world.at), "")
	world.sync(cid)
	assert_eq(see.call(), fought, "as it stood when the battle began")
	assert_false(fought.has("garrison"))
	assert_true(OnlineShapes.fits(fought, OnlineShapes.DEFENDER))


## Whoever is shielded and playing is attacked all the same, and all it costs anybody is the attacker's units.
func test_shields_and_being_online_keep_nobody_out() -> void:
	var id := _meet()
	world.at += 1000
	for user: String in [ann, cid]:
		_in_step(user)
		world.set_guard(user, {"shield_until": world.at + 9000})
	var before := [world.stored("base", cid, cid), world.stored("guard", cid, cid), world.stored("player", cid, cid)]
	var outcome := world.war_attack(ann, id, cid)
	assert_eq([outcome["loot"], outcome["bonus"], outcome["points"], outcome["war"]["war_id"], outcome["war"]["gained"]], [{}, {}, 0, id, outcome["stars"]])
	assert_true(outcome["stars"] > 0)
	assert_eq([world.stored("base", cid, cid), world.stored("guard", cid, cid), world.stored("player", cid, cid)], before)
	assert_eq(world.stored("guard", ann, ann)["shield_until"], world.at + 9000, "nor is the attacker's shield any shorter")
	assert_eq(world.host.storage.all("battle_log").size(), 0)
	assert_eq(world.stored("offers", ann, ann), {})
	_in_step(ann)
	assert_eq(world.bases[ann].army["melee"], 0, "but the units are spent")
	assert_eq(world.state(cid)["war"]["defenses"][0]["stars"], outcome["stars"])
	for user: String in [ann, cid]:
		var replay := world.ask(user, "replay_get", {"attack_id": outcome["attack_id"]}).payload
		assert_true(BattleVerify.run(world.catalog, replay["setup"], replay["result"])["matches"])
	assert_eq(world.ask(bob, "replay_get", {"attack_id": outcome["attack_id"]}).code, BackendResult.NOT_FOUND)


## Two on one base, one after the other and at once: each meets it whole, and the better result counts.
func test_a_frozen_base_defends_afresh() -> void:
	_lend(cid, 2)
	var id := _meet()
	world.at += 1000
	var first := world.war_begin(ann, id, cid).payload
	var second := world.war_begin(bob, id, cid).payload
	assert_eq(first["setup"]["defender"], second["setup"]["defender"])
	assert_eq(first["setup"]["defender"]["garrison"]["units"], {"melee": 2})
	assert_eq([world.state(cid)["war"]["defenses"], world.state(ann)["war"]["attacks_left"]], [[], 1], "none is in yet, and each is used")
	_told()
	var one: Dictionary = world.submit(ann, first, world.fight(first)).payload["outcome"]
	assert_eq(_told(), _sorted([bob, cid, dee]))
	var other: Dictionary = world.submit(bob, second, world.fight(second)).payload["outcome"]
	assert_eq([one["stars"], other["stars"]], [other["stars"], one["stars"]], "one battle, twice")
	assert_eq([one["war"]["gained"], other["war"]["gained"]], [one["stars"], 0])
	assert_eq(world.state(ann)["war"]["mine"]["stars"], one["stars"])
	assert_eq(world.bases[cid].reinforcements["melee"], 2, "and nobody fell of the base itself")


## An attack counts from its beginning, however it goes on: left unfought, begun in the last second, by one who then leaves
## or whose base goes.
func test_an_attack_that_is_open_as_things_change() -> void:
	var id := _meet()
	world.at += 1000
	var left := world.war_begin(ann, id, cid)
	assert_true(left.ok, left.message)
	world.at += 100
	assert_eq([world.war_begin(ann, id, cid).message, world.stored("guard", ann, ann)["attacking"]], ["already_attacked", {}], "never fought, and closed")
	assert_eq(world.stored("attacks", left.payload["attack_id"], "")["state"], AttackRules.EXPIRED)
	var gone := world.war_begin(bob, id, cid).payload
	assert_eq(world.act(bob, "alliance_leave"), "")
	var outcome: Dictionary = world.submit(bob, gone, world.fight(gone)).payload["outcome"]
	assert_eq(world.state(ann)["war"]["mine"]["stars"], outcome["stars"], "who leaves in mid-battle has fought it")
	assert_eq(world.war_begin(bob, id, dee).message, "no_war")
	var replaced := world.war_begin(ann, id, dee).payload
	world.bases[ann] = WarWorld.base(world.catalog, world.at - 100_001)
	world.sync(ann, {"take_over": true})
	assert_eq(world.stored("attacks", replaced["attack_id"], "")["state"], AttackRules.EXPIRED, "another base ends it")
	assert_eq(world.war_begin(ann, id, dee).message, "already_attacked")
	world.at = world.war(foxes)["ends_at"] - 1
	world.sync(cid)
	var last := world.war_begin(cid, id, ann)
	assert_true(last.ok, last.message)
	world.at += 20
	assert_eq([world.phase(dee), world.war_begin(dee, id, ann).message], ["counting", "war_over"])
	assert_eq(world.submit(cid, last.payload, world.fight(last.payload)).payload["outcome"]["war"]["gained"], outcome["stars"])
	assert_eq([world.phase(dee), world.state(dee)["war"]["result"]], ["ended", "drawn"])


## An attack in a war that its enemies' end cut short is settled all the same, and only then is the war let go.
func test_an_attack_outlives_its_war() -> void:
	var id := _meet(1)
	world.at += 1000
	var ticket := world.war_begin(ann, id, cid).payload
	for user: String in [dee, cid]:
		assert_eq(world.act(user, "alliance_leave"), "")
	for user: String in [bob, ann]:
		assert_eq(world.act(user, "alliance_leave"), "")
	world.sync(ann)
	world.sync(cid)
	assert_eq([world.host.storage.all("alliance_war").size(), world.stored("war", id, "")["winner"]], [0, WarRules.side_of(world.stored("war", id, ""), foxes)])
	var outcome: Dictionary = world.submit(ann, ticket, world.fight(ticket)).payload["outcome"]
	assert_eq([outcome["state"], outcome["war"]["gained"]], [AttackRules.SETTLED, 0], "it adds to no score anymore")
	assert_eq([world.stored("war", id, ""), world.stored("attacks", ticket["attack_id"], ""), world.host.storage.all("war_base").size()], [{}, {}, 0])
	_in_step(ann)


## Both alliances end while a war of theirs is counting, an attack begun in its last second still open. Nothing names the war then
## but those on its rosters, and it is closed by its score all the same, once that attack is in or its time is up, and paid.
func test_a_war_both_alliances_of_are_gone_is_closed_and_paid() -> void:
	for is_submitted: bool in [true, false]:
		_new_world()
		var id := _meet(1)
		world.at = world.war(foxes)["ends_at"] - 1
		world.sync(ann)
		var ticket := world.war_begin(ann, id, cid)
		assert_true(ticket.ok, ticket.message)
		world.at += 2
		for user: String in [bob, ann, dee, cid]:
			assert_eq(world.act(user, "alliance_leave"), "")
		assert_eq([world.host.storage.all("alliance_war").size(), world.host.storage.all("alliance").size()], [0, 0])
		var war := world.stored("war", id, "")
		assert_eq([war["closed_at"], war["sides"].map(func(side: Dictionary) -> int: return side["gone_at"])], [0, [0, 0]], "neither has lost it")
		assert_false(world.frozen(id, cid).is_empty())
		world.restart()
		_in_step(cid)
		assert_eq(world.stored("war_member", cid, cid)["wars"], [id], "nobody is done with it yet")
		var stars := 0
		if is_submitted:
			world.at += 10
			stars = world.submit(ann, ticket.payload, world.fight(ticket.payload)).payload["outcome"]["war"]["gained"]
			assert_true(stars > 0, "it counts")
		else:
			world.at += 100
			world.sync(dee)
		war = world.stored("war", id, "")
		assert_eq([war["closed_at"], war["winner"]], [war["ends_at"], WarRules.side_of(war, foxes) if is_submitted else WarRules.BOTH])
		var seq := world.bases[ann].online_seq
		_in_step(ann)
		assert_eq(world.bases[ann].online_seq - seq, 2 if is_submitted else 0, "the units spent, and the bonus")
		_in_step(cid)
		for collection: String in ["war", "war_base", "attacks"]:
			assert_eq(world.host.storage.all(collection).size(), 0, "%s: owed to nobody anymore" % collection)


# --- Exactly once -----------------------------------------------------------------------

func test_a_repeated_begin_and_submission() -> void:
	var id := _meet()
	world.at += 1000
	var first := world.war_begin(ann, id, cid, "once")
	world.restart()
	assert_eq(JSON.stringify(world.war_begin(ann, id, cid, "once").payload), JSON.stringify(first.payload))
	assert_eq(world.war(foxes)["attacks"].size(), 1)
	assert_eq(world.war_begin(ann, id, dee).message, "attack_open")
	var result := world.fight(first.payload)
	var settled := world.submit(ann, first.payload, result, "twice")
	world.at += 100
	assert_eq(world.submit(ann, first.payload, result, "twice").payload["outcome"], settled.payload["outcome"])
	world.restart()
	assert_eq(world.submit(ann, first.payload, result).payload["outcome"], settled.payload["outcome"], "and from a game killed meanwhile")
	_in_step(ann)
	assert_eq([world.bases[ann].online_seq, world.war(foxes)["attacks"].size()], [2, 1])


## Nothing is paid to a base that another takes the place of: the bonus waits for the one that stays.
func test_nobody_is_paid_into_a_base_that_takes_over() -> void:
	var id := _meet()
	world.at += 1000
	world.hit(id, ann, cid, 3)
	world.at += 5000
	assert_eq(world.phase(ann), "ended")
	world.bases[ann] = WarWorld.base(world.catalog, world.at - 100_001)
	assert_eq(world.ask(ann, "base_sync", world.sync_body(ann)).payload["status"], "conflict")
	assert_eq(world.stored("war_member", ann, ann)["wars"], [id], "nor while the two are not in step")
	var taken := world.ask(ann, "base_sync", world.sync_body(ann, {"take_over": true})).payload
	assert_eq(taken["events"].map(func(event: Dictionary) -> String: return event["op"]), ["link"])
	assert_eq(world.stored("war_member", ann, ann)["wars"], [id])
	assert_eq(world.bases[ann].apply(taken["events"][0], world.at), "")
	var metal := world.bases[ann].resources["metal"]
	_in_step(ann)
	assert_eq([world.bases[ann].resources["metal"] - metal, world.stored("war_member", ann, ann)["wars"]], [30, []])


## A war whose battle or bonus fell in an absence is the same as one looked at all along.
func test_a_war_nobody_looked_at() -> void:
	var id := _meet()
	world.at += 1000
	world.hit(id, cid, ann, 1)
	world.at += 90_000
	_in_step(cid)
	var war := world.stored("war", id, "")
	assert_eq([war["closed_at"], war["winner"], world.record(wolves)["idle_at"]], [war["ends_at"], WarRules.side_of(war, wolves), war["ends_at"]])
	assert_eq(world.bases[cid].online_seq, 2)


## A war lives as long as an alliance has fought none since, and what it owes somebody until it is paid.
func test_a_war_is_let_go_with_the_next() -> void:
	var first := _meet()
	world.at += 1000
	world.hit(first, ann, cid, 1)
	for user: String in [ann, cid]:
		_in_step(user)
	assert_eq(world.host.storage.all("war_base").size(), 2)
	world.at += 5000
	for user: String in [ann, bob, cid]:
		_in_step(user)
	assert_eq(world.host.storage.all("war_base").size(), 2, "until another war both can look back")
	var eve := world.player("eve")
	world.alliance("The Bears", [eve])
	assert_eq(world.act(ann, "war_start", {"size": 1}), "")
	assert_eq(world.act(eve, "war_start", {"size": 1}), "")
	assert_eq([world.phase(ann), world.phase(cid)], ["prep", "ended"])
	assert_eq(world.host.storage.all("war_base").size(), 2, "the wolves were in it last")
	world.act(cid, "war_start", {"size": 1})
	var fay := world.player("fay")
	world.alliance("The Lynxes", [fay])
	world.act(fay, "war_start", {"size": 1})
	assert_eq([world.phase(cid), world.phase(fay)], ["prep", "prep"])
	assert_eq([world.host.storage.all("war_base").size(), world.stored("war", first, "").is_empty()], [0, false], "dee is owed still")
	_in_step(dee)
	assert_eq(world.stored("war", first, ""), {})
	assert_eq(world.host.storage.all("war").size(), 2)


## The host stopped and read from its file between any two steps gives the same war.
func test_a_host_from_its_file_between_any_two_steps() -> void:
	var steps: Array[Callable] = [
		func() -> void: world.act(ann, "war_start", {"size": 2}),
		func() -> void: world.act(cid, "war_start", {"size": 2}),
		func() -> void: world.at += 1000,
		func() -> void: world.sync(ann),
		func() -> void: world.hit(world.record(foxes)["war_id"], ann, dee, 2),
		func() -> void: world.sync(dee),
		func() -> void: world.at += 5000,
		func() -> void: world.sync(ann),
		func() -> void: world.sync(cid),
	]
	var seen := ""
	for stop: int in range(-1, steps.size()):
		_new_world()
		for i: int in steps.size():
			if i == stop:
				world.restart()
			steps[i].call()
		var what := JSON.stringify([world.war(foxes), world.record(foxes), world.record(wolves), world.bases[ann].to_dict(),
			world.host.storage.all("war_base").map(func(object: Dictionary) -> Dictionary: return object["value"])])
		seen = what if stop == -1 else seen
		assert_eq(what, seen, "stopped before step %d" % stop)


# --- Two servers ---------------------------------------------------------------------------

## A call at the door of one of the servers.
func _on(rpcs: OnlineRpcs, user: String, id: String, body: Dictionary = {}) -> Dictionary:
	world._asked += 1
	return rpcs._host.handle(user, {"call": "rpc", "args": {"id": id, "payload": {"request_id": "between-%d" % world._asked}.merged(body)}}, world.at)


## Another server's request behind every read of what a war is stored by: a start of the other alliance's behind a start, so
## that they meet once or both are looking and meet at the next look.
func test_two_starts_on_two_servers() -> void:
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "war_start", {"size": 2}),
		func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, cid, "war_start", {"size": 2}),
		func(_first: Dictionary, second: Dictionary, what: String) -> void:
			assert_true(second["ok"], what)
			assert_eq([world.phase(ann), world.phase(cid)], ["prep", "prep"], what)
			assert_eq([world.host.storage.all("war").size(), world.record(foxes)["war_id"]], [1, world.record(wolves)["war_id"]], what), false)


## A search ended behind every read of another's start that would meet it, by a cancel or with its alliance, and the start behind
## every read of that: they meet, or the one goes on looking and the other does not.
func test_a_start_and_the_end_of_a_search_on_two_servers() -> void:
	assert_eq(world.act(bob, "alliance_leave"), "")
	assert_eq(world.act(ann, "war_start", {"size": 1}), "")
	for way: String in ["war_cancel", "alliance_leave"]:
		var start := func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, cid, "war_start", {"size": 1})
		var end := func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, way)
		var seen := {}
		var check := func(started: Dictionary, ended: Dictionary, what: String) -> void:
			var said := "%s, %s: %s, %s" % [way, what, started.get("message"), ended.get("message")]
			assert_true(started["ok"] and (ended["ok"] or ended["message"] == "not_searching"), said)
			var met: bool = world.host.storage.all("war").size() == 1
			seen[met] = true
			if way == "war_cancel":
				assert_eq(met, not ended["ok"], said)
				assert_eq([world.phase(ann), world.phase(cid)], ["prep", "prep"] if met else ["none", "searching"], said)
			else:
				# Whoever leaves a war they have met loses it.
				assert_eq([world.record(foxes), world.phase(cid)], [{}, "ended" if met else "searching"], said)
		Between.at_every_read(self, world, start, end, check, false)
		Between.at_every_read(self, world, end, start, func(ended: Dictionary, started: Dictionary, what: String) -> void:
			check.call(started, ended, what))
		assert_eq(seen.size(), 2, "it went either way: " + way)


## The end of a war, seen by both at once and paid to one of them: counted once and paid once.
func test_an_end_on_two_servers() -> void:
	var id := _meet()
	world.at += 1000
	world.hit(id, ann, cid, 2)
	world.at += 5000
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "base_sync", world.sync_body(ann)),
		func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, cid, "base_sync", world.sync_body(cid)),
		func(_first: Dictionary, _second: Dictionary, what: String) -> void:
			_in_step(ann, what)
			_in_step(cid, what)
			assert_eq([world.record(foxes)["won"], world.record(wolves)["lost"]], [1, 1], what)
			assert_eq([world.bases[ann].online_seq, world.bases[cid].online_seq], [2, 1], what), false)
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "base_sync", world.sync_body(ann)),
		func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "base_sync", world.sync_body(ann)),
		func(_first: Dictionary, _second: Dictionary, what: String) -> void:
			_in_step(ann, what)
			assert_eq(world.bases[ann].online_seq, 2, what))


## A base written by another server once the battle has begun, behind each read of what freezes it: what is frozen is the
## base from before.
func test_a_freezing_on_two_servers() -> void:
	var id := _meet()
	world.at += 1000
	var by_hand := WarRules.freeze(world.catalog, world.war(foxes), ann, world.stored("base", ann, ann), world.at)
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "base_sync", world.sync_body(ann)),
		func(rpcs: OnlineRpcs) -> Dictionary:
			assert_eq(world.bases[ann].apply({"op": "place", "type": "extractor", "cell": [8, 8]}, world.at), "")
			return _on(rpcs, ann, "base_sync", world.sync_body(ann)),
		func(_first: Dictionary, _second: Dictionary, what: String) -> void:
			assert_eq(world.frozen(id, ann), by_hand["writes"][0]["value"], what))


## Two attacks on one base, and the calls of one attack each behind the other's: the war is one object that all write, and the
## host begins again by itself, so neither is told of it and both count.
func test_two_attack_one_base_at_once() -> void:
	var id := _meet()
	world.at += 1000
	var stamp := BattleSim.rules_stamp(world.catalog)
	var begin := func(user: String) -> Callable:
		return func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, user, "attack_begin", {"battle_rules": stamp, "user_id": cid, "war": id})
	Between.at_every_read(self, world, begin.call(ann), begin.call(bob), func(one: Dictionary, other: Dictionary, what: String) -> void:
		assert_eq([one["ok"], other["ok"]], [true, true], "%s: %s, %s" % [what, one.get("message"), other.get("message")])
		assert_eq(world.war(foxes)["attacks"].size(), 2, what)
		assert_eq(one["payload"]["setup"]["defender"], other["payload"]["setup"]["defender"], what), false)
	var tickets := {}
	for user: String in [ann, bob]:
		tickets[user] = world.war_begin(user, id, cid).payload
	var result := world.fight(tickets[ann])
	var submit := func(user: String) -> Callable:
		return func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, user, "attack_submit", {"attack_id": tickets[user]["attack_id"],
			"commands": result["commands"], "claimed": {}})
	Between.at_every_read(self, world, submit.call(ann), submit.call(bob), func(one: Dictionary, other: Dictionary, what: String) -> void:
		assert_eq([one["ok"], other["ok"]], [true, true], "%s: %s, %s" % [what, one.get("message"), other.get("message")])
		assert_eq(world.war(foxes)["attacks"].map(func(entry: Dictionary) -> Array: return [entry["state"], entry["stars"]]),
			[["done", result["stars"]], ["done", result["stars"]]], what)
		var gained: Array = [one, other].map(func(answer: Dictionary) -> int: return answer["payload"]["outcome"]["war"]["gained"])
		gained.sort()
		assert_eq(gained, [0, result["stars"]], what)
		for user: String in [ann, bob]:
			_in_step(user, what)
			assert_eq(world.bases[user].army["melee"], 0, what), false)


## The end of the war behind every read of a submission that came after it: in or not, the units are spent and it closes once.
func test_a_submission_and_the_end_on_two_servers() -> void:
	var id := _meet()
	world.at = world.war(foxes)["ends_at"] - 1
	world.sync(ann)
	var ticket := world.war_begin(ann, id, cid).payload
	world.at += 60
	var result := world.fight(ticket)
	Between.at_every_read(self, world, func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, ann, "attack_submit", {"attack_id": ticket["attack_id"],
			"commands": result["commands"], "claimed": {}}),
		func(rpcs: OnlineRpcs) -> Dictionary: return _on(rpcs, cid, "war_get"),
		func(one: Dictionary, _other: Dictionary, what: String) -> void:
			assert_true(one["ok"], what)
			assert_eq([world.phase(cid), world.record(foxes)["won"], world.stored("guard", ann, ann)["attacking"]], ["ended", 1, {}], what), false)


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
