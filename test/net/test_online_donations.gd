extends TestCase
## Units given between members as the client carries them (docs/reference/online.md, **Units given, as the client
## carries them**): two games with real sockets on a loopback server, their requests and answers lost and one of
## them killed. The rules are test_donation_rules.gd's, the server's side test_donations.gd's.

const Loopback := preload("res://test/support/loopback.gd")
const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "colour": 2}
const LOSE := FaultPlan.Outcome.LOSE
const FAIL := FaultPlan.Outcome.FAIL
const NONE := FaultPlan.Outcome.NONE

var net: Loopback
var ann: Player
var bob: Player


class Player:
	var net: Loopback
	var client: OnlineClient
	var backend: LoopbackBackend
	var state: BaseState
	var path: String
	## What was done and what was refused, as "action" and "action: reason".
	var heard: Array[String] = []

	func _init(on: Loopback, name: String) -> void:
		net = on
		path = OS.get_cache_dir().path_join("space-game-test-units-%s-%d.json" % [name, OS.get_process_id()])
		DirAccess.remove_absolute(path)
		state = World.base(World.online_catalog(), net.at - 100_000)
		start()


	func start() -> void:
		backend = net.client()
		var on := net
		var clock := func() -> int: return on.at
		var time := TimeSource.new()
		time.override = clock
		client = OnlineClient.new()
		client.setup(backend, time, path)
		var base := state
		client.keep_base(func() -> BaseState: return base, BattleSim.rules_stamp(World.online_catalog()))
		client.base_events.connect(func(events: Array) -> void:
			for event: Dictionary in events:
				base.apply(event, clock.call()))
		var told := heard
		client.donations.done.connect(func(action: String) -> void: told.append(action))
		client.donations.failed.connect(func(action: String, reason: String) -> void: told.append("%s: %s" % [action, reason]))


	func beat() -> void:
		client.wake()
		client.tick(Time.get_ticks_msec())
		idle()


	func idle() -> void:
		net.settle(func() -> bool: return not client._busy)


	## The connection gone with nothing said, as when a phone loses its network.
	func cut() -> void:
		if backend._link != null:
			backend._link.close(-1)
		net.settle(func() -> bool: return not client.is_online())


	func end() -> void:
		net.clients.erase(backend)
		client.free()


	func user() -> String:
		return client.session.user_id


	func out() -> Dictionary:
		return client.committed()["units"]


func before_each() -> void:
	net = Loopback.new()
	ann = Player.new(net, "ann")
	bob = Player.new(net, "bob")
	for player: Player in [ann, bob]:
		player.beat()
		assert_true(player.client.is_online())
	ann.client.found_alliance("The Foxes", "", true, EMBLEM)
	ann.idle()
	bob.client.join_alliance(ann.client.alliance["alliance_id"])
	bob.idle()
	_until(func() -> bool: return ann.client.chat.is_open() and bob.client.chat.is_open(), "both in the room")


func _done() -> void:
	for player: Player in [ann, bob]:
		player.end()
		DirAccess.remove_absolute(player.path)
	net.stop()


## Pumps, both clients ticking as they do in a game, until `done` says so.
func _until(done: Callable, what: String) -> void:
	assert_true(net.settle(func() -> bool:
		for player: Player in [ann, bob]:
			player.client.tick(Time.get_ticks_msec())
		return done.call()), what)


func _asked() -> Dictionary:
	ann.client.donations.ask()
	_until(func() -> bool: return bob.client.donations.requests().size() == 1, "bob hears of it in the room")
	return bob.client.donations.requests()[0]


func _stored(player: Player) -> Dictionary:
	return net.server._host.storage.find("base", player.user(), player.user())["value"]


func _same(player: Player) -> void:
	var copy := BaseState.from_dict(player.state.catalog, _stored(player))
	copy.advance_to(player.state.now)
	assert_eq(JSON.stringify(copy.to_dict()), JSON.stringify(player.state.to_dict()), "the server's copy")


func test_a_request_and_a_gift_are_heard_live() -> void:
	var request := _asked()
	assert_eq([ann.heard, request["user_id"], request["room"], request["given"]], [["ask"] as Array[String], ann.user(), 20, 0])
	assert_eq(ann.client.donations.ask_at(), net.at + 100)
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	assert_eq(bob.out(), {"melee": 4}, "on their way from the moment it is asked for")
	_until(func() -> bool: return ann.state.reinforcements["melee"] == 4 and bob.heard.has("give"), "given, and heard of with no beat")
	assert_eq([bob.state.army["melee"], bob.out()], [6, {}])
	_until(func() -> bool: return not ann.client._busy and not bob.client._busy and not ann.client.donations.is_behind(), "quiet")
	var mine: Array = ann.client.donations.requests()
	assert_eq([mine[0]["given"], mine[0]["gifts"][0]["user_id"], mine[0]["gifts"][0]["units"]], [4, bob.user(), {"melee": 4}])
	assert_eq(bob.client.donations.requests()[0]["mine"], {"melee": 4})
	var lines: Array = ann.client.chat.lines().slice(-2).map(func(line: Dictionary) -> Array: return [line["kind"], line["by"], line.get("room"), line.get("units")])
	assert_eq(lines, [["asks", "", 20, null], ["gave", bob.user(), null, {"melee": 4}]])
	assert_eq(ann.client.chat.unread(), 0, "the server's lines are no news of anybody's")
	for player: Player in [ann, bob]:
		player.client.mark_changed()
		player.beat()
		_same(player)
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 1})
	bob.idle()
	assert_eq([bob.heard[-1], bob.out()], ["give: already_gave", {}])
	net.at += 500
	assert_eq(ann.client.donations.requests(), [], "one whose time is up is shown no more")
	_done()


func test_refusals_are_told() -> void:
	bob.client.donations.give(ann.user(), 5, {"melee": 1})
	bob.client.donations.give(ann.user(), 5, {"melee": 2})
	bob.idle()
	assert_eq(bob.heard, ["give: gift_on_its_way", "give: no_such_request"] as Array[String])
	ann.client.donations.ask()
	ann.client.donations.ask()
	ann.idle()
	assert_eq(ann.heard, ["ask", "ask: asked_lately"] as Array[String])
	bob.cut()
	bob.client.donations.give(ann.user(), 5, {"melee": 1})
	bob.client.donations.ask()
	assert_eq(bob.heard.slice(2), ["give: offline", "ask: offline"] as Array[String])
	assert_eq(bob.out(), {}, "never sent")
	_done()


## Every answer to a gift that was taken is lost: the units are neither here nor to be used until the base has heard.
func test_a_gift_taken_with_every_answer_lost() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	bob.backend.faults.next = [NONE, LOSE, LOSE, LOSE]
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.idle()
	assert_eq([bob.client.is_online(), bob.heard[-1].begins_with("give: "), bob.out(), bob.state.army["melee"]], [false, true, {"melee": 4}, 10])
	assert_eq(int(_stored(bob)["army"]["melee"]), 6, "the server has it")
	bob.backend.faults.next = []
	bob.beat()
	assert_true(bob.client.is_online())
	assert_eq([bob.out(), bob.state.army["melee"]], [{}, 6], "heard, and out no more")
	assert_eq(bob.heard.size(), 1)
	_same(bob)
	_done()


## One the server never had: the same until the base is in step, and then the units are home.
func test_a_gift_that_never_arrived() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	bob.backend.faults.next = [NONE, FAIL, FAIL, FAIL]
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.idle()
	assert_eq([bob.out(), int(_stored(bob)["army"]["melee"])], [{"melee": 4}, 10])
	bob.backend.faults.next = []
	bob.beat()
	assert_eq([bob.out(), bob.state.army["melee"]], [{}, 10])
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.idle()
	assert_eq([bob.heard[-1], bob.state.army["melee"]], ["give", 6], "and can be given")
	_same(bob)
	_done()


## The game killed with a gift on its way, taken by the server or not: the next run keeps the units out until its
## base is in step.
func test_a_game_killed_with_a_gift_on_its_way() -> void:
	for taken: bool in [true, false]:
		if not taken:
			before_each()
		var request := _asked()
		_until(func() -> bool: return not bob.client._busy, "quiet")
		var lost := LOSE if taken else FAIL
		bob.backend.faults.next = [NONE, lost, lost, lost]
		bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
		bob.idle()
		bob.end()
		bob.start()
		assert_eq([bob.out(), bob.state.army["melee"]], [{"melee": 4}, 10], "before there is any server")
		bob.beat()
		assert_true(bob.client.is_online())
		assert_eq([bob.out(), bob.state.army["melee"]], [{}, 6 if taken else 10], "taken: %s" % taken)
		_same(bob)
		bob.end()
		bob.start()
		assert_eq(bob.out(), {}, "nor in the run after")
		_done()


## A receiver who is away, their game closed with the request open, finds the units as they come back.
func test_a_receiver_who_was_away() -> void:
	var request := _asked()
	var user := ann.user()
	_until(func() -> bool: return not ann.client._busy, "quiet")
	ann.end()
	bob.client.donations.give(user, request["asked_at"], {"melee": 4})
	bob.idle()
	assert_eq(ann.state.reinforcements["melee"], 0)
	ann.start()
	ann.beat()
	assert_true(ann.client.is_online() and ann.client.stopped == "")
	assert_eq(ann.state.reinforcements["melee"], 4)
	_same(ann)
	_done()


## A gift that reaches the server late, after its device has given up on it, come in step and gone on with the units:
## it is of a base that has moved on.
func test_a_gift_that_arrives_late() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	bob.client.mark_changed()
	bob.beat()
	bob.backend.faults.next = [NONE, FAIL, FAIL, FAIL]
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.idle()
	# What was held back somewhere, with the revision the last sync brought.
	var held_back := {"id": "units_give", "payload": {"request_id": "held-back", "user_id": ann.user(), "asked_at": request["asked_at"],
		"units": {"melee": 4}, "rev": bob.client._rev}}
	bob.backend.faults.next = []
	bob.beat()
	assert_eq([bob.client.is_online(), bob.out()], [true, {}], "the units are free again")
	var late := net.server._host.handle(bob.user(), {"call": "rpc", "args": held_back}, net.at)
	assert_eq([late["ok"], late.get("message")], [false, "base_moved_on"])
	_same(bob)
	assert_eq(int(_stored(bob)["army"]["melee"]), 10)
	_done()


## Something reaches the giver's stored base between the sync and the gift: refused, brought in step, and given.
func test_a_gift_as_the_base_moves_on() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	var host := net.server._host
	var handler: Callable = host._rpcs["units_give"]
	var user := bob.user()
	var tries := [0]
	host._rpcs["units_give"] = func(by: String, body: Dictionary, at: int) -> Dictionary:
		tries[0] += 1
		if tries[0] == 1:
			var objects := OnlineObjects.new(host.storage)
			var base := objects.read("base", user, user)
			var state := BaseState.from_dict(bob.state.catalog, base)
			var event := {"op": "defence_loss", "seq": state.online_seq + 1, "attack_id": "x", "loot": {"metal": 5}}
			state.apply(event, state.now)
			objects.commit([{"collection": "base", "key": user, "user_id": user, "value": BaseSnapshot.stored_state(state, base["rev"] + 1, base["device"])}],
				[{"user_id": user, "event": event}], at)
		return handler.call(by, body, at)
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.idle()
	assert_eq([bob.heard, tries[0], bob.state.army["melee"], bob.state.online_seq], [["give"] as Array[String], 2, 6, 2])
	bob.client.mark_changed()
	bob.beat()
	_same(bob)
	_done()


## Each gift asked for sends its own units or none, whatever is asked for while it waits.
func test_a_gift_never_goes_out_with_anothers_units() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.client.take_over()
	bob.client.donations.give("somebody else", 5, {"melee": 1})
	assert_eq(bob.out(), {"melee": 1})
	bob.idle()
	bob.beat()
	assert_eq(bob.heard, ["give: taken_over", "give: no_such_request"] as Array[String])
	assert_eq(net.server._host.storage.find("unit_request", ann.user(), ann.user())["value"]["gifts"], [])
	assert_eq([bob.out(), bob.state.army["melee"]], [{}, 10])
	# Taken back while it is on its way: whatever the server made of it is the last base's.
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	_until(func() -> bool: return bob.client.donations._gift.get("sent", false), "sent")
	bob.client.take_over()
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 2})
	bob.idle()
	assert_eq(bob.heard.slice(2), ["give: taken_over", "give: already_gave"] as Array[String])
	assert_eq(int(_stored(ann)["reinforcements"]["melee"]), 4)
	_same(bob)
	_done()


## Units in a battle fought here may be spent as it ends, so they are not given, and those past them are.
func test_units_in_a_battle_here_are_not_given() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	bob.client.donations.in_battle = func() -> Dictionary: return {"melee": 8}
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 3})
	assert_eq([bob.heard, bob.out()], [["give: units_in_battle"] as Array[String], {}], "at once, and nothing is out")
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 2})
	bob.idle()
	assert_eq([bob.heard[-1], bob.state.army["melee"]], ["give", 8])
	_done()


# --- A base in the place of one that held some ---------------------------------------------------

## As the game puts another base in this one's place: tied where the last one was, saved, the server not asked.
func _replace(player: Player) -> void:
	var fresh := World.base(player.state.catalog, net.at - 100_000 + 7)
	assert_eq(fresh.apply({"op": "link", "account": player.state.online_account, "seq": player.state.online_seq}, net.at), "")
	player.state = fresh
	var base := fresh
	player.client.keep_base(func() -> BaseState: return base, BattleSim.rules_stamp(player.state.catalog))
	for link: Dictionary in player.client.base_events.get_connections():
		player.client.base_events.disconnect(link["callable"])
	var on := net
	player.client.base_events.connect(func(events: Array) -> void:
		for event: Dictionary in events:
			base.apply(event, on.at))


## A server's event for a player's base, stored with it, as every rule's is.
func _event(user: String, event: Dictionary) -> void:
	var objects := OnlineObjects.new(net.server._host.storage)
	var base := objects.read("base", user, user)
	var copy := BaseState.from_dict(ann.state.catalog, base)
	event["seq"] = copy.online_seq + 1
	assert_eq(copy.apply(event, copy.now), "")
	assert_eq(objects.commit([{"collection": "base", "key": user, "user_id": user,
		"value": BaseSnapshot.stored_state(copy, base["rev"] + 1, base["device"])}], [{"user_id": user, "event": event}], net.at), "")


## A take-over stored, its answer lost, and then a gift to the new base and a loss of its: asked again, in this run or
## the next, both come to it once.
func test_a_gift_between_two_askings_of_a_take_over() -> void:
	for how: String in ["in this run", "in the next"]:
		if how != "in this run":
			before_each()
		var request := _asked()
		_until(func() -> bool: return not ann.client._busy and not bob.client._busy, "quiet")
		var user := ann.user()
		if how == "in the next":
			ann.cut()
		_replace(ann)
		ann.client.take_over()
		ann.backend.faults.next = [NONE, NONE, NONE, LOSE, LOSE, LOSE]
		if how == "in this run":
			ann.backend.faults.next = [LOSE, LOSE, LOSE]
		ann.beat()
		assert_eq([ann.client.is_online(), net.server._host.storage.find("base", user, user)["value"]["sector"]["seed"]],
			[false, ann.state.sector.sector_seed], "%s: stored, and not heard" % how)
		bob.client.donations.give(user, request["asked_at"], {"melee": 4})
		bob.idle()
		assert_eq(bob.heard, ["give"] as Array[String], how)
		_event(user, {"op": "defence_loss", "attack_id": "x", "loot": {"metal": 30}})
		var metal := ann.state.resources["metal"]
		if how == "in the next":
			ann.end()
			ann.start()
		ann.backend.faults.next = []
		ann.beat()
		assert_eq([ann.client.stopped, ann.client._claim, ann.state.reinforcements["melee"], ann.state.resources["metal"]],
			["", {}, 4, metal - 30], how)
		_same(ann)
		assert_eq(bob.state.army["melee"], 6)
		_done()


## The game closed before the server heard of the take-over: with units held, with more on their way to the last base,
## with an attack of its open; started again a few times with no server, and with answers lost. The new base is the
## account's, with none of what the last one held, and what that one had begun is over.
func test_a_take_over_the_game_was_closed_on() -> void:
	for how: String in ["held", "a gift pending", "an attack open", "answers lost"]:
		if how != "held":
			before_each()
		var request := _asked()
		bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
		_until(func() -> bool: return ann.state.reinforcements["melee"] == 4 and bob.heard.has("give"), "given")
		_until(func() -> bool: return not ann.client._busy and not bob.client._busy, "quiet")
		var user := ann.user()
		var host := net.server._host
		if how == "an attack open":
			net.at += 1000
			ann.beat()
			var guard: Dictionary = host.storage.find("guard", bob.user(), bob.user())["value"].merged({"shield_until": 0, "last_seen": 0}, true)
			host.storage.put("guard", bob.user(), bob.user(), guard, 0, 0, "", net.at)
			host.storage.put("offers", user, user, {"user_id": user, "offered_at": net.at, "attacked_at": 0, "fought": false,
				"targets": [bob.user()]}, 0, 0, "", net.at)
			ann.client.begin_attack(bob.user())
			ann.idle()
			assert_true(ann.client.is_attacking())
		ann.cut()
		_replace(ann)
		ann.client.take_over()
		ann.end()
		if how == "a gift pending":
			_event(user, {"op": "reinforced", "from": "third", "units": {"gunner": 2}})
		for i: int in 2:
			ann.start()
			assert_true(ann.client._taking_over, "%s: start %d still has it to ask for" % [how, i])
			ann.end()
		ann.start()
		if how == "answers lost":
			ann.backend.faults.next = [NONE, NONE, NONE, LOSE, LOSE, LOSE]
			ann.beat()
			assert_false(ann.client.is_online())
			ann.end()
			ann.start()
		ann.beat()
		assert_eq([ann.client.is_online(), ann.client.stopped, ann.client._taking_over], [true, "", false], how)
		_same(ann)
		assert_eq([ann.state.reinforcements_used(), _stored(ann)["reinforcements"]], [0, {}], how)
		assert_eq([_stored(ann)["sector"]["seed"], host.storage.find("guard", user, user)["value"]["attacking"]],
			[ann.state.sector.sector_seed, {}], how)
		ann.end()
		ann.start()
		assert_false(ann.client._taking_over, "%s: done once" % how)
		ann.beat()
		assert_eq(ann.client.stopped, "")
		# Claims are refused as ever.
		ann.state.reinforcements["melee"] = 4
		ann.client.mark_changed()
		ann.beat()
		assert_eq(ann.client.stopped, "bad_base", how)
		_done()


## The same where the server had lost its copy and the base was stored again with the number it had, so that the count of
## what devices put there is below 0: the note is kept, and the new base claims nothing.
func test_a_take_over_the_game_was_closed_on_after_a_lost_copy() -> void:
	var user := ann.user()
	for i: int in 5:
		_event(user, {"op": "defence_loss", "attack_id": "x%d" % i, "loot": {"metal": 1}})
	ann.beat()
	for collection: String in ["base", "inbox"]:
		net.server._host.storage.remove(collection, user, user)
	ann.client.mark_changed()
	ann.beat()
	assert_eq([_stored(ann)["rev"], _stored(ann)["seq"], ann.client._known], [1, 6, -5], "one for the founding")
	var request := _asked()
	bob.client.donations.give(user, request["asked_at"], {"melee": 4})
	_until(func() -> bool: return ann.state.reinforcements["melee"] == 4 and bob.heard.has("give"), "given")
	_until(func() -> bool: return not ann.client._busy and not bob.client._busy, "quiet")
	ann.cut()
	_replace(ann)
	ann.client.take_over()
	ann.end()
	ann.start()
	assert_true(ann.client._taking_over)
	ann.beat()
	assert_eq([ann.client.stopped, ann.client._claim, _stored(ann)["sector"]["seed"]], ["", {}, ann.state.sector.sector_seed])
	_same(ann)
	_done()


## A game too old for the server asks in vain, with units held, and is then updated: the next start asks again.
func test_a_take_over_with_units_held_waits_for_an_update() -> void:
	var request := _asked()
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	_until(func() -> bool: return ann.state.reinforcements["melee"] == 4 and bob.heard.has("give"), "given")
	_until(func() -> bool: return not ann.client._busy and not bob.client._busy, "quiet")
	_replace(ann)
	ann.client._stamp = "0-older"
	ann.client.take_over()
	ann.beat()
	assert_eq(ann.client.stopped, OnlineApi.ERR_UPDATE)
	ann.end()
	ann.start()
	ann.beat()
	assert_eq([ann.client.stopped, _stored(ann)["sector"]["seed"]], ["", ann.state.sector.sector_seed])
	_same(ann)
	_done()


## Noted for a base that was never saved, the game closed in between: the last one is here still, and goes on.
func test_a_take_over_by_a_base_that_was_never_saved() -> void:
	var request := _asked()
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	_until(func() -> bool: return ann.state.reinforcements["melee"] == 4 and bob.heard.has("give"), "given")
	_until(func() -> bool: return not ann.client._busy, "quiet")
	var last := ann.state
	ann.cut()
	_replace(ann)
	ann.client.take_over()
	ann.end()
	ann.state = last
	ann.start()
	ann.beat()
	assert_eq([ann.client.stopped, ann.client._taking_over, last.reinforcements["melee"]], ["", false, 4])
	_same(ann)
	ann.end()
	ann.start()
	assert_false(ann.client._taking_over)
	_done()


func test_another_base_ends_what_is_on_its_way() -> void:
	var request := _asked()
	_until(func() -> bool: return not bob.client._busy, "quiet")
	bob.backend.faults.next = [NONE, LOSE, LOSE, LOSE]
	bob.client.donations.give(ann.user(), request["asked_at"], {"melee": 4})
	bob.idle()
	bob.client.take_over()
	assert_eq(bob.out(), {})
	bob.backend.faults.next = []
	bob.beat()
	assert_eq([bob.client.stopped, bob.out()], ["", {}])
	_same(bob)
	_done()


## Of the units an attack deployed the reinforcements were the first, and they were never in the army: only the rest
## is out of it. What an attack without any counts is as it was.
func test_only_the_players_own_units_are_out_on_an_attack() -> void:
	var deploy := func(unit: String) -> Dictionary: return {"op": "deploy", "tick": 0, "unit": unit, "cell": [0, 0]}
	var commands := [deploy.call("melee"), deploy.call("melee"), deploy.call("melee"), deploy.call("gunner"),
		{"op": "ability", "tick": 1, "ability": "swarm", "cell": [0, 0]}, null, {"op": 3}]
	bob.client._attack = {"attack_id": "x", "commands": commands, "claimed": {}}
	assert_eq(bob.client.committed(), {"units": {"melee": 3, "gunner": 1}, "abilities": {"swarm": 1}})
	bob.client._attack["reinforcements"] = {"melee": 2, "gunner": 4}
	assert_eq(bob.client.committed(), {"units": {"melee": 1}, "abilities": {"swarm": 1}})
	bob.client._attack["reinforcements"] = {"melee": 2.0}
	assert_eq(bob.out(), {"melee": 1, "gunner": 1}, "as from the device's file")
	for junk: Variant in [null, 3, [], {"melee": -1}, {"melee": "x"}]:
		bob.client._attack["reinforcements"] = junk
		assert_eq(bob.out(), {"melee": 3, "gunner": 1}, "%s" % [junk])
	bob.client.donations.load_gift({"units": {"melee": 2}})
	assert_eq(bob.out(), {"melee": 5, "gunner": 1}, "with a gift beside it")
	bob.client.donations.let_go()
	for junk: Variant in [null, 3, {}, {"units": 3}, {"units": {"melee": -1}}]:
		bob.client.donations.load_gift(junk)
		assert_eq(bob.client.donations.on_their_way(), {}, "%s" % [junk])
	bob.client.donations.give(ann.user(), 5, {"melee": 1})
	bob.idle()
	assert_eq(bob.heard[-1], "give: attack_open")
	bob.client._attack = {}
	_done()


## A line of units from a player, or one that is not whole, is none; and what a server answers is of its shape or is
## nothing.
func test_nothing_bent_is_believed() -> void:
	var room := HostChannels.id_of(ChatRules.room_of(ann.client.alliance["alliance_id"]))
	var good := {"kind": "gave", "user_id": "u", "name": "U", "by": "v", "by_name": "V", "asked_at": 5, "units": {"melee": 1}}
	var before := ann.client.chat.lines().size()
	var write := func(sender: String, content: Dictionary) -> void:
		net.server._host.channels.write(room, sender, "x", content, net.at)
	write.call(bob.user(), good.merged({"id": "a", "text": "x"}))
	for part: String in ["by", "by_name", "asked_at", "units", "name", "user_id"]:
		for wrong: Variant in [null, -1, "x" if part in ["asked_at", "units"] else 5, [], {"melee": -1}, {"melee": "x"}]:
			write.call("", good.merged({part: wrong}, true))
		var without := good.duplicate()
		without.erase(part)
		write.call("", without)
	write.call("", {"kind": "asks", "user_id": "u", "name": "U", "asked_at": 5, "room": "x"})
	write.call("", {"kind": "asks", "user_id": "u", "name": "U", "asked_at": 5, "room": 7})
	bob.beat()
	_until(func() -> bool: return ann.client.chat.lines().size() > before, "the one whole line comes")
	assert_eq([ann.client.chat.lines().size() - before, ann.client.chat.lines()[-1]["room"]], [1, 7])
	var request := {"user_id": "u", "name": "U", "asked_at": 5, "until": 9, "room": 20, "given": 4, "mine": {"melee": 1},
		"gifts": [{"user_id": "v", "name": "V", "at": 6, "units": {"melee": 1}}]}
	var answers := {"units_ask": {"request": request, "ask_at": 9},
		"units_give": {"request": request, "events": [{"op": "units_given", "seq": 1, "to": "u", "units": {"melee": 1}}]},
		"units_requests": {"requests": [request], "ask_at": 9}}
	for call_name: String in answers:
		assert_true(OnlineShapes.is_answer(call_name, answers[call_name]), call_name)
		var paths: Array[Array] = []
		_paths(answers[call_name], [], paths)
		assert_true(paths.size() > 10)
		for path: Array in paths:
			if path[-1] is String and path[-1] == "melee":
				continue
			var bent: Dictionary = answers[call_name].duplicate(true)
			var inside: Variant = bent
			for key: Variant in path.slice(0, -1):
				inside = inside[key]
			inside[path[-1]] = true
			assert_false(OnlineShapes.is_answer(call_name, bent), "%s: %s" % [call_name, path])
	var many: Dictionary = {"requests": [], "ask_at": 0}
	for i: int in OnlineApi.REQUESTS_MOST + 1:
		many["requests"].append(request)
	assert_false(OnlineShapes.is_answer("units_requests", many))
	_done()


static func _paths(value: Variant, path: Array, found: Array[Array]) -> void:
	if not path.is_empty():
		found.append(path)
	if typeof(value) == TYPE_DICTIONARY:
		for key: Variant in value:
			_paths(value[key], path + [key], found)
	elif typeof(value) == TYPE_ARRAY:
		for i: int in (value as Array).size():
			_paths(value[i], path + [i], found)
