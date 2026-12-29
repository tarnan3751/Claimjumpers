extends TestCase
## Wars with simulated players in them (docs/reference/online.md, **The simulated world**): who answers a search, a leader who
## begins one, and what the members on either side do. The numbers are WarWorld's; of the fixture's five to an alliance the
## simulated ones have 5, 2, 1 and 1.

const WarWorld := preload("res://test/support/war_world.gd")
const Net := preload("res://test/support/net.gd")
const Between := preload("res://test/support/between.gd")

var world: WarWorld
var ann: String
var foxes: String


func before_each() -> void:
	_new_world()


## Ann leads the foxes, closed and with as many of the simulated players nobody has as fit in the rest of the alliance, among
## simulated alliances. None raids or gives anything.
func _new_world(change: Callable = Callable()) -> void:
	world = WarWorld.new(change)
	world.fill()
	world.rpcs.is_raider = Callable()
	world.rpcs.donations.bots = null
	ann = world.player("ann")
	foxes = world.alliance("The Foxes", [ann])
	# Those who ask to join come one after the other, a few minutes each.
	for i: int in 20:
		world.at += 900
		assert_eq(world.sync(ann)["status"], "ok")
	assert_eq(world.stored("alliance", foxes, "")["members"].size(), 5)
	assert_eq(world.act(ann, "alliance_settings", {"description": "", "open": false}), "")


## Ann's alliance looks for a war of `size` and finds one: its id.
func _meet(size: int = 2) -> String:
	assert_eq(world.act(ann, "war_start", {"size": size}), "")
	world.at += 120
	assert_eq(world.phase(ann), "prep")
	return world.record(foxes)["war_id"]


## The host stopped and started again from its file, its simulated players as they were set up.
func _restart() -> void:
	world.rpcs.is_raider = SimulatedWorld.is_simulated
	world.restart()
	world.rpcs.is_raider = Callable()
	world.rpcs.donations.bots = null


## Everything that a war is: itself, its frozen bases, and its battles.
func _whole(war_id: String) -> String:
	var war := world.stored("war", war_id, "").duplicate(true)
	war["attacks"].sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["attack_id"] < b["attack_id"])
	var kept := []
	for collection: String in ["war_base", "attacks"]:
		var values := world.host.storage.all(collection).map(func(object: Dictionary) -> Dictionary: return object["value"])
		values.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return JSON.stringify(a) < JSON.stringify(b))
		kept.append(values)
	return JSON.stringify([war, kept])


func _is_simulated(user: String) -> bool:
	return SimulatedWorld.is_simulated({"user_id": user})


func test_a_search_finds_a_simulated_alliance() -> void:
	assert_eq(world.act(ann, "war_start", {"size": 2}), "")
	var began := world.at
	assert_eq(world.phase(ann), "searching")
	world.at += 19
	assert_eq(world.phase(ann), "searching", "not sooner than they answer")
	world.at += 5000
	var war: Dictionary = world.state(ann)["war"]
	assert_eq([war["size"], war["theirs"]["roster"].size()], [2, 2])
	assert_true(war["battle_at"] >= began + 1020 and war["battle_at"] <= began + 1120, "met at the time they answered, not at the look")
	assert_true(war["theirs"]["roster"].all(func(base: Dictionary) -> bool: return _is_simulated(base["user_id"])))
	for object: Dictionary in world.host.storage.all("war_member"):
		assert_eq(object["key"], ann, "a simulated player is owed nothing")
	# Too large for any of them but one, which is in this war already.
	_new_world()
	world.at += 5
	assert_eq(world.act(ann, "war_start", {"size": 3}), "")
	world.at += 200
	assert_eq(world.phase(ann), "prep")
	assert_eq(world.state(ann)["war"]["theirs"]["roster"].size(), 3)


## A player whose alliance a simulated leader has sees a war begin without them, and the next after it.
func test_a_simulated_leader_starts_one() -> void:
	world = WarWorld.new()
	world.fill()
	world.rpcs.is_raider = Callable()
	ann = world.player("ann")
	var found: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"]
	var small: Dictionary = found.filter(func(alliance: Dictionary) -> bool: return alliance["members"] == 2)[0]
	assert_eq(world.act(ann, "alliance_join", {"alliance_id": small["alliance_id"]}), "")
	var joined := world.at
	assert_eq(world.act(ann, "war_start", {"size": 1}), "not_allowed")
	world.at = joined + 1799
	assert_eq(world.phase(ann), "none")
	world.at = joined + 14400 + 120
	var state := world.state(ann)
	assert_eq([state["phase"], state["war"]["size"], state["war"]["in_war"]] if state["phase"] == "prep" else state["war"]["size"],
		["prep", 3, true] if state["phase"] == "prep" else 3, "the largest there is somebody for")
	var first: String = state["war"]["war_id"]
	for i: int in 40:
		world.at += 1000
		world.state(ann)
		world.work()
	assert_true(world.record(small["alliance_id"])["war_id"] != first, "and another")
	var record := world.record(small["alliance_id"])
	assert_true(record["won"] + record["lost"] + record["drawn"] >= 1)


## Looked at every minute, once at the end, and with the host stopped between any two looks: one war.
func test_the_same_war_however_often_it_is_asked() -> void:
	var seen := ""
	for way: String in ["often", "once", "stopped"]:
		_new_world()
		var id := _meet()
		var over: int = world.war(foxes)["ends_at"] + 5
		while world.at < over:
			world.at = over if way == "once" else mini(over, world.at + 97)
			world.state(ann)
			if way == "stopped":
				_restart()
				world.state(ann)
			world.work()
		assert_eq(world.phase(ann), "ended", way)
		assert_true(world.stored("war", id, "")["attacks"].size() > 2)
		var whole := _whole(id)
		seen = whole if way == "often" else seen
		assert_eq(whole, seen, way)


func test_no_member_attacks_one_base_twice() -> void:
	var counts := [0, 0, 0]
	var stars := {}
	for i: int in 200:
		var people := range(6).map(func(k: int) -> Dictionary: return {"user_id": "sim-%d" % k, "name": "x", "cc": 1 + k % 3, "points": 0})
		var war := {"war_id": "war-%d" % i, "matched_at": 0, "battle_at": 1000, "ends_at": 6000, "closed_at": 0, "attacks": [],
			"sides": [{"alliance_id": "a", "roster": people.slice(0, 3)}, {"alliance_id": "b", "roster": people.slice(3)}]}
		var sides := ["a", "b"].map(func(id: String) -> Dictionary: return {"alliance_id": id, "members": people.map(
			func(person: Dictionary) -> Dictionary: return {"user_id": person["user_id"], "joined_at": 0})})
		var made := world.rpcs.wars.bots.attacks(war, sides, 6000)
		var done := {}
		for entry: Dictionary in made:
			assert_true(entry["at"] >= 1100 and entry["at"] < 5851, "in the battle")
			assert_false(done.has([entry["user_id"], entry["target"]]))
			done[[entry["user_id"], entry["target"]]] = true
			assert_eq(entry["side"], 0 if entry["user_id"] in ["sim-0", "sim-1", "sim-2"] else 1)
			assert_true(entry["target"] in (["sim-3", "sim-4", "sim-5"] if entry["side"] == 0 else ["sim-0", "sim-1", "sim-2"]))
			stars[entry["stars"]] = stars.get(entry["stars"], 0) + 1
			var bounds: Array = SimulatedWars.DESTRUCTION[entry["stars"]]
			assert_true(entry["destruction"] >= bounds[0] and entry["destruction"] <= bounds[1])
		for person: Dictionary in people:
			counts[made.filter(func(entry: Dictionary) -> bool: return entry["user_id"] == person["user_id"]).size()] += 1
		assert_eq(world.rpcs.wars.bots.attacks(war, sides, 3000), made.filter(func(entry: Dictionary) -> bool: return entry["at"] <= 3000))
	assert_true(counts[0] > 80 and counts[0] < 160 and counts[2] > 720 and counts[2] < 900, "none, one and two: %s" % [counts])
	assert_true(range(4).all(func(count: int) -> bool: return stars[count] > 150), "%s" % [stars])


## Against a player a battle is fought, on the base as it was frozen, and can be seen again; it takes nothing from anybody.
func test_attacks_on_a_player_are_fought_and_replayed() -> void:
	var fought := 0
	for i: int in 3:
		var id := _meet(3)
		world.at += 1000
		var before := [world.stored("guard", ann, ann)["shield_until"], world.stored("player", ann, ann)["points"], world.bases[ann].resources.duplicate()]
		world.state(ann)
		world.at += 5000
		assert_eq(world.state(ann)["phase"], "counting" if world.rpcs.has_raids() else "ended")
		var due: int = world.war(foxes)["attacks"].filter(func(entry: Dictionary) -> bool: return entry["state"] == "due").size()
		assert_eq(world.work(), due)
		var state := world.state(ann)
		assert_eq([state["phase"], state["war"]["defenses"].size()], ["ended", due], "over as the last is in")
		for defense: Dictionary in state["war"]["defenses"]:
			var replay := world.ask(ann, "replay_get", {"attack_id": defense["attack_id"]}).payload
			assert_eq([replay["defender"], replay["battle_rules"], replay["result"]["stars"]], [ann, defense["battle_rules"], defense["stars"]])
			assert_eq(replay["setup"]["defender"], world.frozen(id, ann)["defender"])
			assert_true(BattleVerify.run(world.catalog, replay["setup"], replay["result"])["matches"])
		assert_eq(world.sync(ann)["status"], "ok")
		assert_eq([world.stored("guard", ann, ann)["shield_until"], world.stored("player", ann, ann)["points"], world.bases[ann].online_seq], [before[0], before[1], 1])
		assert_eq(world.host.storage.all("battle_log"), [] as Array[Dictionary])
		fought += due
	assert_true(fought > 0)


## A whole war at the door, with the player's own part in it: scouted, attacked twice, attacked, and paid once.
func test_a_whole_war() -> void:
	var id := _meet()
	var war := world.war(foxes)
	var enemy := 1 - WarRules.side_of(war, foxes)
	var targets: Array = war["sides"][enemy]["roster"].map(func(person: Dictionary) -> String: return person["user_id"])
	assert_true(world.ask(ann, "target_scout", {"user_id": targets[0], "war": id}).ok)
	world.at = war["battle_at"]
	var is_in: bool = world.state(ann)["war"]["in_war"]
	assert_true(is_in, "she has the most points of the five")
	var stars := 0
	for target: String in targets:
		var ticket := world.war_begin(ann, id, target)
		assert_true(ticket.ok, ticket.message)
		assert_eq(ticket.payload["setup"]["defender"]["resources"].values().max(), 0)
		stars += world.submit(ann, ticket.payload, world.fight(ticket.payload)).payload["outcome"]["stars"]
		world.sync(ann)
		world.bases[ann].army["melee"] = 10
		world.sync(ann)
	assert_eq(world.war_begin(ann, id, targets[0]).message, "already_attacked")
	world.at = war["ends_at"]
	world.state(ann)
	world.work()
	var state := world.state(ann)
	assert_eq(state["phase"], "ended")
	assert_true(OnlineShapes.is_answer("war_get", state))
	var metal := world.bases[ann].resources["metal"]
	var seq := world.bases[ann].online_seq
	world.bases[ann].advance_to(world.at)
	assert_eq(world.sync(ann)["status"], "ok")
	assert_eq(world.bases[ann].resources["metal"] - metal, state["war"]["reward"].get("metal", 0))
	assert_eq(world.bases[ann].online_seq - seq, 1 if stars > 0 else 0)
	assert_eq(world.sync(ann)["status"], "ok")
	assert_eq(world.bases[ann].online_seq - seq, 1 if stars > 0 else 0)
	assert_eq(world.host.storage.all("war_member")[0]["value"]["wars"], [])


func test_a_kicked_member_attacks_no_more() -> void:
	var id := _meet(3)
	var war := world.war(foxes)
	world.at = war["battle_at"] + 2500
	world.state(ann)
	var mine: int = WarRules.side_of(war, foxes)
	var bots: Array = war["sides"][mine]["roster"].filter(func(person: Dictionary) -> bool: return _is_simulated(person["user_id"]))
	var of := func() -> Array: return world.stored("war", id, "")["attacks"].filter(func(entry: Dictionary) -> bool:
		return bots.any(func(person: Dictionary) -> bool: return person["user_id"] == entry["user_id"]))
	var so_far: Array = of.call()
	world.at += 200
	for person: Dictionary in bots:
		assert_eq(world.act(ann, "alliance_kick", {"user_id": person["user_id"]}), "")
	var at_the_kick: Array = of.call()
	assert_true(at_the_kick.size() >= so_far.size())
	world.at = war["ends_at"]
	world.state(ann)
	assert_eq(of.call(), at_the_kick, "what they did before stands, and nothing comes after")
	assert_true(world.state(ann)["war"]["theirs"]["roster"].size() == 3)


## A war of 3 in which somebody comes for ann: how often.
func _meet_whoever_comes() -> int:
	var due := 0
	while due == 0:
		world.at += 1
		_meet(3)
		var war := world.war(foxes)
		due = world.rpcs.wars.bots.attacks(war, war["sides"].map(func(side: Dictionary) -> Dictionary:
			return world.stored("alliance", side["alliance_id"], "")), war["ends_at"]).filter(
			func(entry: Dictionary) -> bool: return entry["target"] == ann).size()
		if due == 0:
			world.at = war["ends_at"]
			world.state(ann)
	return due


## Raids of a time away and the attacks of a war are fought one after the other, each on what it is on: the raids on the
## stored base, the war's on the frozen one, which no raid touches.
func test_raids_go_on_beside_a_war() -> void:
	var due := _meet_whoever_comes()
	var id: String = world.record(foxes)["war_id"]
	world.rpcs.is_raider = SimulatedWorld.is_simulated
	world.sync(ann)
	world.set_guard(ann, {"shield_until": 0})
	var before := world.stored("base", ann, ann).duplicate(true)
	world.at = world.war(foxes)["ends_at"] - 1
	var first := world.ask(ann, "base_sync", world.sync_body(ann)).payload
	assert_eq([first["status"], first["more"]], ["events", true])
	assert_eq([world.rpcs.wars._battles.size(), world.rpcs._raided], [due, [ann]])
	assert_eq(world.work(), 3 + due)
	assert_eq(world.stored("base", ann, ann)["seq"] - before["seq"], 3, "three raids")
	assert_eq(world.frozen(id, ann), WarRules.freeze(world.catalog, world.war(foxes), ann, before, world.at)["writes"][0]["value"])
	assert_eq(world.sync(ann)["status"], "ok")
	world.at += 1
	assert_eq(world.phase(ann), "ended")
	# One asked for is on a base that is frozen first as well.
	_new_world()
	world.rpcs.is_raider = SimulatedWorld.is_simulated
	id = _meet(3)
	before = world.stored("base", ann, ann).duplicate(true)
	world.at += 1000
	assert_true(world.own(func(now: int) -> Dictionary: return world.rpcs.raid_now(ann, now)).ok)
	assert_eq(world.frozen(id, ann), WarRules.freeze(world.catalog, world.war(foxes), ann, before, world.at)["writes"][0]["value"])


## Simulated members' gifts write a player's base too, as anybody looks at the room.
func test_a_gift_of_a_simulated_member_comes_after_the_freezing() -> void:
	world.rpcs.donations.bots = SimulatedDonations.new(world.catalog)
	var id := _meet(3)
	world.at += 990
	assert_eq(world.sync(ann)["status"], "ok")
	var before := world.stored("base", ann, ann).duplicate(true)
	world.ask_units(ann)
	world.at += 480
	var room := HostChannels.id_of(ChatRules.room_of(foxes))
	world.host.answer(JSON.stringify({"token": world.tokens[ann], "call": "channel_messages_list", "args": {"channel_id": room, "limit": 5}}), world.at)
	assert_true(world.stored("base", ann, ann)["rev"] > before["rev"], "given")
	assert_eq(world.frozen(id, ann), WarRules.freeze(world.catalog, world.war(foxes), ann, before, world.at)["writes"][0]["value"])


## Frozen late or at once, and whatever has become of its player's place in the alliance, a simulated base is the same, its
## reinforcements included.
func test_a_simulated_base_is_frozen_the_same_whenever() -> void:
	_new_world()
	var id := _meet(3)
	var war := world.war(foxes)
	var file := world.host.to_text()
	var seen := {}
	for later: int in [0, 4000]:
		world.host = OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
		_restart()
		world.at = war["battle_at"] + later
		for person: Dictionary in war["sides"][0]["roster"] + war["sides"][1]["roster"]:
			if later > 0 and _is_simulated(person["user_id"]):
				var card := world.stored("player", person["user_id"], person["user_id"]).duplicate(true)
				card.erase("alliance")
				world.host.storage.put("player", person["user_id"], person["user_id"], card, 2, 0, "", world.at)
			world.rpcs._objects.begin(world.at)
			var frozen: Dictionary = world.rpcs.wars._frozen(war, person["user_id"], world.at)
			assert_eq(seen.get_or_add(person["user_id"], frozen), frozen)
	assert_true(seen.values().any(func(frozen: Dictionary) -> bool: return frozen["defender"].has("garrison")))
	assert_eq(id, war["war_id"])


## A war goes when the player's alliance has another, and one that no player is in anymore goes altogether.
func test_simulated_wars_are_tidied() -> void:
	var tidy := func() -> void: world._simulated.tidy(world.host.storage, world.rpcs)
	_meet()
	world.at += 2000
	world.state(ann)
	world.work()
	tidy.call()
	assert_eq(world.host.storage.all("war").size(), 1, "while it is on")
	world.at += 4000
	world.state(ann)
	world.work()
	world.sync(ann)
	var first: String = world.record(foxes)["war_id"]
	_meet()
	assert_eq([world.stored("war", first, ""), world.host.storage.all("war").size()], [{}, 1])
	for object: Dictionary in world.host.storage.all("war_base") + world.host.storage.all("attacks"):
		assert_true(false, "%s of the last is left" % object["key"])
	for entry: Dictionary in world.stored("alliance", foxes, "")["members"].duplicate():
		if entry["user_id"] != ann:
			assert_eq(world.act(ann, "alliance_kick", {"user_id": entry["user_id"]}), "")
	assert_eq(world.act(ann, "alliance_leave"), "")
	world.sync(ann)
	tidy.call()
	for collection: String in ["war", "war_base", "attacks"]:
		assert_eq(world.host.storage.all(collection).size(), 0, collection)
	# And whoever fought in it is free for the next: a record names no war that is gone (WarRules.matched).
	var records := world.host.storage.all("alliance_war")
	assert_true(records.size() > 0)
	for object: Dictionary in records:
		assert_eq(object["value"]["war_id"], "")


## Ann's alliance ends while the war is counting and an attack on her base is still to be fought: it is fought, the war is closed
## by its score, and only then is it let go.
func test_a_war_outlives_its_alliance_until_it_is_fought_out() -> void:
	var due := _meet_whoever_comes()
	var id: String = world.record(foxes)["war_id"]
	world.at = world.war(foxes)["ends_at"]
	for entry: Dictionary in world.stored("alliance", foxes, "")["members"].duplicate():
		if entry["user_id"] != ann:
			assert_eq(world.act(ann, "alliance_kick", {"user_id": entry["user_id"]}), "")
	assert_eq(world.act(ann, "alliance_leave"), "")
	world._simulated.tidy(world.host.storage, world.rpcs)
	assert_eq([world.stored("war", id, "")["closed_at"], world.record(foxes)], [0, {}])
	assert_eq(world.sync(ann)["status"], "ok")
	assert_eq(world.stored("war_member", ann, ann)["wars"], [id], "she is not done with it")
	assert_eq(world.work(), due)
	var war := world.stored("war", id, "")
	assert_eq([war["closed_at"], war["sides"][0]["gone_at"], war["sides"][1]["gone_at"]], [war["ends_at"], 0, 0])
	assert_true(war["attacks"].all(func(entry: Dictionary) -> bool: return entry["state"] == WarRules.DONE))
	assert_eq(world.sync(ann)["status"], "ok")
	assert_eq(world.stored("war_member", ann, ann)["wars"], [])
	world._simulated.tidy(world.host.storage, world.rpcs)
	for collection: String in ["war", "war_base", "attacks"]:
		assert_eq(world.host.storage.all(collection).size(), 0, collection)


# --- Whoever calls first -------------------------------------------------------------------

## Ann leads the open foxes with fay and two simulated members in them, and has asked for units; bob, eve and hal are in no
## alliance, eve with more points than anybody. They look for a war of 2. With `asked` the foxes are closed and eve has asked to join.
func _searching(asked: bool = false) -> Dictionary:
	world = WarWorld.new()
	world.fill()
	world.rpcs.is_raider = Callable()
	var users := {}
	for name: String in ["ann", "fay", "bob", "eve", "hal"]:
		users[name] = world.player(name)
	ann = users["ann"]
	foxes = world.alliance("The Foxes", [ann, users["fay"]])
	world.lend(ann, 2)
	while world.stored("alliance", foxes, "")["members"].size() < 4:
		world.at += 300
		assert_eq(world.sync(ann)["status"], "ok")
	# Room is left for one.
	for entry: Dictionary in (world.stored("alliance", foxes, "")["members"] as Array).slice(4):
		assert_eq(world.act(ann, "alliance_kick", {"user_id": entry["user_id"]}), "")
	if asked:
		assert_eq(world.act(ann, "alliance_settings", {"description": "", "open": false}), "")
	for user: String in [users["bob"], users["eve"], users["hal"], users["fay"]]:
		assert_eq(world.sync(user)["status"], "ok")
	var card := world.stored("player", users["eve"], users["eve"]).duplicate(true)
	card["points"] = 5000
	world.host.storage.put("player", users["eve"], users["eve"], card, 2, 0, "", world.at)
	if asked:
		assert_eq(world.act(users["eve"], "alliance_join", {"alliance_id": foxes}), "")
	assert_true(world.ask(ann, "league_board", {}).ok, "the hour is noted")
	users["asked_at"] = world.ask_units(ann)
	assert_eq(world.act(ann, "war_start", {"size": 2}), "")
	return users


## When the search now begun is answered, by asking a copy of the world much later.
func _due() -> int:
	var whole := world.kept()
	world.at += 200
	world.look()
	var due: int = world.war(foxes).get("matched_at", 0)
	world.put_back(whole)
	assert_true(due > world.at)
	return due


## Someone who comes after a search was answered is on no roster of its war, and those who are can attack.
func test_nobody_joins_a_war_that_was_met_before() -> void:
	var users := _searching()
	var due := _due()
	world.at = due + 3000
	assert_eq(world.act(users["eve"], "alliance_join", {"alliance_id": foxes}), "")
	var war: Dictionary = world.state(users["eve"])["war"]
	assert_eq([world.war(foxes)["matched_at"], war["in_war"]], [due, false])
	assert_false(war["mine"]["roster"].any(func(base: Dictionary) -> bool: return base["user_id"] == users["eve"]))
	assert_true(world.state(ann)["war"]["in_war"])
	assert_true(world.war_begin(ann, world.war(foxes)["war_id"], war["theirs"]["roster"][0]["user_id"]).ok)


## An outsider's attack on a live base that a war nobody has looked at has long begun its battle on: the war's is from before.
func test_a_base_is_frozen_for_a_war_nobody_looked_at() -> void:
	var users := _searching()
	world.at = _due() + 1500
	world.set_guard(ann, {"shield_until": 0, "last_seen": 0})
	var ticket := world.begin(users["bob"], ann)
	assert_true(ticket.ok, ticket.message)
	assert_true(world.submit(users["bob"], ticket.payload, world.fight(ticket.payload)).ok)
	assert_eq(world.frozen(world.war(foxes)["war_id"], ann)["defender"]["garrison"]["units"], {"melee": 2})


## A search that was answered before another began is not there for the other to meet.
func test_an_answered_search_is_met_by_nobody_else() -> void:
	var users := _searching()
	var due := _due()
	var bears := world.alliance("The Bears", [users["bob"], users["hal"]])
	world.at = due + 500
	assert_eq(world.act(users["bob"], "war_start", {"size": 2}), "")
	assert_eq([world.phase(users["bob"]), world.record(bears)["war_id"], world.war(foxes)["matched_at"]], ["searching", "", due])
	assert_true(world.state(ann)["war"]["theirs"]["roster"].all(func(base: Dictionary) -> bool: return _is_simulated(base["user_id"])))
	# Before it is answered they meet, at once.
	_searching()
	world.at += 5
	bears = world.alliance("The Bears", [users["bob"], users["hal"]])
	assert_eq(world.act(users["bob"], "war_start", {"size": 2}), "")
	assert_eq([world.record(bears)["war_id"], world.war(foxes)["matched_at"]], [world.record(foxes)["war_id"], world.at])


## Another server changes the alliance's record behind each read of the pass that ends a call: what the call has made possible is
## done in that pass all the same, and dated then. Left to a later one it would be dated before the call.
func test_a_conflict_after_a_call_is_made_good_in_the_same_pass() -> void:
	_searching()
	world.at = _due() + 500
	var whole := world.kept()
	var reads := 0
	for k: int in range(1, 400):
		world.put_back(whole)
		var store: HostStorage = Between.new(world.host.storage)
		store.left = k
		store.then = func() -> void:
			var object := world.host.storage.find("alliance_war", foxes, "")
			if not object["value"]["search"].is_empty():
				world.host.storage.put("alliance_war", foxes, "", object["value"].merged({"drawn": 7}, true), 0, 0, "", world.at)
		world.rpcs._objects._storage = store
		world.rpcs.wars.around("", world.at, true)
		world.rpcs._objects._storage = world.host.storage
		assert_eq(world.war(foxes).get("matched_at"), world.at, "behind read %d" % k)
		if store.left > 0:
			break
		reads = k
	assert_true(reads > 20, "%d reads" % reads)


## What each of the server's functions is asked, by its id: whom it is asked by and what of, or a Callable that asks it. One that
## is not here fails the test below.
func _calls(users: Dictionary) -> Dictionary:
	var attack := func() -> BackendResult:
		world.set_guard(ann, {"shield_until": 0, "last_seen": 0})
		return world.begin(users["bob"], ann)
	var fought := func() -> BackendResult:
		var ticket: Dictionary = attack.call().payload
		return world.submit(users["bob"], ticket, world.fight(ticket))
	return {
		"ping": [ann, {}],
		"base_sync": func() -> BackendResult:
			world.bases[ann].army["melee"] = 1
			return world.ask(ann, "base_sync", world.sync_body(ann)),
		"targets_find": [users["bob"], {"refresh": true}],
		"target_scout": func() -> BackendResult:
			world.offer(users["bob"], ann)
			return world.ask(users["bob"], "target_scout", {"user_id": ann}),
		"attack_begin": attack,
		"attack_submit": fought,
		"replay_get": func() -> BackendResult:
			return world.ask(users["bob"], "replay_get", {"attack_id": fought.call().payload["outcome"]["attack_id"]}),
		"league_board": [ann, {}],
		"alliance_found": [users["bob"], {"name": "The Bears", "description": "", "open": true, "emblem": {"shape": 1, "color": 2},
			"seq": world.stored("base", users["bob"], users["bob"])["seq"]}],
		"alliance_search": [ann, {"name": "", "cursor": ""}],
		"alliance_get": [users["bob"], {"alliance_id": foxes}],
		"alliance_join": [users["eve"], {"alliance_id": foxes}],
		"alliance_cancel": [users["eve"], {"alliance_id": foxes}, true],
		"alliance_leave": [users["fay"], {}],
		"alliance_accept": [ann, {"user_id": users["eve"]}, true],
		"alliance_decline": [ann, {"user_id": users["eve"]}, true],
		"alliance_kick": [ann, {"user_id": users["fay"]}],
		"alliance_set_role": [ann, {"user_id": users["fay"], "role": AllianceRules.OFFICER}],
		"alliance_settings": [ann, {"description": "", "open": false}],
		"units_ask": [users["fay"], {}],
		"units_give": func() -> BackendResult:
			return world.tried(users["fay"], "units_give", {"user_id": ann, "asked_at": users["asked_at"], "units": {"melee": 3},
				"rev": world.stored("base", users["fay"], users["fay"])["rev"]}),
		"units_requests": [ann, {}],
		"war_get": [users["fay"], {}],
		"war_start": [ann, {"size": 2}],
		"war_cancel": [ann, {}],
	}


## And whatever else changes what is stored.
func _others(users: Dictionary) -> Dictionary:
	return {
		"a raid that falls due": func() -> BackendResult:
			world.rpcs.is_raider = SimulatedWorld.is_simulated
			world.set_guard(ann, {"shield_until": 0})
			world.ask(ann, "base_sync", world.sync_body(ann))
			# None can fall within minutes.
			return BackendResult.parse(JSON.stringify(OnlineHost.success() if world.work() > 0 else OnlineHost.failure("", ""))),
		"a raid asked for": func() -> BackendResult:
			world.rpcs.is_raider = SimulatedWorld.is_simulated
			return world.own(func(now: int) -> Dictionary: return world.rpcs.raid_now(ann, now)),
		"simulated members' gifts": func() -> BackendResult:
			return BackendResult.parse(world.host.answer(JSON.stringify({"token": world.tokens[ann], "call": "channel_messages_list",
				"args": {"channel_id": HostChannels.id_of(ChatRules.room_of(foxes)), "limit": 5}}), world.at)),
		"upkeep": func() -> BackendResult:
			return world.own(func(_now: int) -> Dictionary:
				world._simulated.tidy(world.host.storage, world.rpcs)
				return OnlineHost.success()),
		"the debug skip": func() -> BackendResult: return world.own(func(now: int) -> Dictionary: return world.rpcs.wars.skip_now(ann, now)),
		"a client's own object": func() -> BackendResult:
			return BackendResult.parse(world.host.answer(JSON.stringify({"token": world.tokens[ann], "call": "write_objects",
				"args": {"objects": [{"collection": "mine", "key": "x", "value": {}}]}}), world.at)),
		"the last one leaving": func() -> BackendResult:
			for entry: Dictionary in world.stored("alliance", foxes, "")["members"].duplicate():
				if entry["user_id"] != ann:
					world.act(ann, "alliance_kick", {"user_id": entry["user_id"]})
			return world.tried(ann, "alliance_leave"),
		"another alliance's search": func() -> BackendResult:
			world.alliance("The Bears", [users["bob"], users["hal"]])
			return world.tried(users["bob"], "war_start", {"size": 2}),
	}


## All there is of the war that came of the search, its bases frozen if they are to be.
func _came_of(due: int) -> String:
	world.look()
	var ids := world.host.storage.all("war").map(func(object: Dictionary) -> String: return object["key"])
	ids.sort()
	for id: String in ids:
		var war := world.stored("war", id, "")
		if WarRules.phase(war, world.at) == WarRules.BATTLE:
			for side: Dictionary in war["sides"]:
				for person: Dictionary in side["roster"]:
					world.rpcs._objects.begin(world.at)
					world.rpcs.wars._frozen(war, person["user_id"], world.at)
	var wars: Array = ids.map(func(id: String) -> String: return _whole(id))
	assert_true(ids.any(func(id: String) -> bool: return world.stored("war", id, "")["matched_at"] == due) or ids.is_empty(), "as of then")
	return JSON.stringify([wars, world.record(foxes)])


## A search was answered and nobody looks. Whatever comes first, be it any call of any player's or something of the server's own,
## soon after, in the middle of the battle or days later, the war is the one there would be had somebody looked as it was
## answered: its time, its sides, their rosters, its frozen bases with their garrisons and all that was done in it.
func test_the_same_war_whatever_comes_first() -> void:
	var setups := {}
	for asked: bool in [false, true]:
		var users := _searching(asked)
		setups[asked] = {"users": users, "due": _due(), "whole": world.kept()}
	var drives := _calls(setups[false]["users"])
	for id: String in world.host._rpcs:
		assert_true(drives.has(id), "%s is asked of nobody: add it to _calls" % id)
	assert_eq(drives.size(), world.host._rpcs.size())
	drives.merge(_others(setups[false]["users"]))
	var done := {}
	for what: String in drives:
		var drive: Variant = drives[what]
		var setup: Dictionary = setups[typeof(drive) == TYPE_ARRAY and drive.size() > 2]
		for later: int in [150, 1700, 360_000]:
			var came: Array[String] = []
			for looks: bool in [true, false]:
				world.put_back(setup["whole"])
				if looks:
					world.at = setup["due"]
					world.look()
					assert_eq(world.war(foxes)["matched_at"], setup["due"])
				world.at = setup["due"] + later
				var result: BackendResult = drive.call() if typeof(drive) == TYPE_CALLABLE else world.tried(drive[0], what, drive[1])
				done[what] = done.get(what, false) or result.ok
				came.append(_came_of(setup["due"]))
			assert_eq(came[1], came[0], "%s, %d s after" % [what, later])
	for what: String in done:
		assert_true(done[what] or what in ["war_start", "war_cancel"], "%s was never done" % what)


# --- A long time away -----------------------------------------------------------------------

## Ann in the smallest simulated alliance there is room in, a plain member.
func _plain_member() -> String:
	world = WarWorld.new()
	world.fill()
	world.rpcs.is_raider = Callable()
	ann = world.player("ann")
	var found: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"]
	var small: Dictionary = found.filter(func(alliance: Dictionary) -> bool: return alliance["members"] == 2)[0]
	assert_eq(world.act(ann, "alliance_join", {"alliance_id": small["alliance_id"]}), "")
	return small["alliance_id"]


## A year away brings no more than a few days would, whether nobody else is on the server or somebody is every day; and the war she
## comes back to is hers from its beginning.
func test_a_year_away_is_bounded() -> void:
	const DAY := 86400
	for is_alone: bool in [true, false]:
		var pack := _plain_member()
		var bob := world.player("bob")
		var left := world.at
		var most := 0
		for day: int in 365:
			world.at += DAY
			if not is_alone:
				world.sync(bob)
				world.work()
				most = maxi(most, world.host.storage.all("war").size())
		if is_alone:
			assert_eq(world.host.storage.all("war").size(), 0)
			world.look()
			assert_eq([world.host.storage.all("war").size(), world.host.storage.all("war_base").size(), world.host.storage.all("attacks").size(),
				world.record(pack)], [0, 0, 0, {}], "nothing of so long ago is made")
		else:
			assert_true(most > 0 and most <= SimulatedWars.HOURS_AT_MOST * 3600 / (WarWorld.PREP + WarWorld.BATTLE + SimulatedWars.START_SECONDS[0]), "%d" % most)
			for object: Dictionary in world.host.storage.all("war"):
				assert_true(object["value"]["matched_at"] <= left + SimulatedWars.HOURS_AT_MOST * 3600 + 120)
		assert_eq(world.sync(ann)["status"], "ok")
		assert_eq(world.stored("war_member", ann, ann).get("wars", []), [], "and she is owed nothing")
		var state := world.state(ann)
		assert_eq([state["phase"], state["since"]], ["searching", world.at], "a search begins as she comes back")
		var back := world.at
		world.at += 120
		state = world.state(ann)
		assert_eq([state["phase"], state["war"]["in_war"]], ["prep", true])
		assert_true(world.war(pack)["matched_at"] > back)
		world.at = world.war(pack)["ends_at"]
		world.look()
		world.work()
		assert_eq(world.phase(ann), "ended")


# --- Asked for ----------------------------------------------------------------------------

func test_a_war_is_skipped_through() -> void:
	assert_eq(world.skip(ann), "no_war")
	assert_eq(world.act(ann, "war_start", {"size": 2}), "")
	assert_eq(world.skip(ann), "")
	assert_eq(world.phase(ann), "prep", "met at once")
	var id: String = world.record(foxes)["war_id"]
	assert_eq(world.skip(ann), "")
	assert_eq(world.phase(ann), "battle")
	var target: String = world.state(ann)["war"]["theirs"]["roster"][0]["user_id"]
	var stars: int = world.war_attack(ann, id, target)["stars"]
	assert_eq(world.skip(ann), "")
	world.work()
	var state := world.state(ann)
	assert_eq(state["phase"], "ended", "in one second")
	assert_true(state["war"]["mine"]["roster"].size() + state["war"]["theirs"]["roster"].size() == 4 and state["war"]["mine"]["stars"] >= stars)
	assert_true(world.stored("war", id, "")["attacks"].size() > 2, "with all that would have been done in it")
	assert_eq(world.skip(ann), "no_war")
	assert_eq(world.act(ann, "war_start", {"size": 2}), "")
	assert_eq(world.skip(ann), "")
	assert_true(world.record(foxes)["war_id"] != id, "and the next, another within the same second")
	assert_eq(world.ask(ann, "skip_war", {}).code, BackendResult.NOT_FOUND, "no client can ask for it")
	assert_eq(world.skip("nobody"), "not_in_alliance")


## The fake's own way to it, in its turn among the requests.
func test_the_fake_skips() -> void:
	var net := Net.new()
	var fake := net.backend()
	assert_eq(Net.run(fake, fake.skip_war).code, BackendResult.OFFLINE, "with no players")
	fake.free()
	fake = LocalBackend.new()
	fake.setup("", net.clock, FaultPlan.new(), WarWorld.online_catalog())
	Net.sign_in(fake)
	assert_eq(Net.run(fake, fake.skip_war).message, "not_in_alliance")
	fake.free()
