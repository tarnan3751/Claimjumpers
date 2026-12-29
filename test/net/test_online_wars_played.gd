extends TestCase
## Whole wars as the client carries them (docs/reference/online.md, **Wars, as the client carries them**): a game among the
## fake's simulated players, its requests and answers lost and the game killed in mid-battle, and two games on real sockets.
## What the client does with a state of any kind is test_online_wars.gd's.

const Net := preload("res://test/support/net.gd")
const Loopback := preload("res://test/support/loopback.gd")
const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "color": 2}


## A game: its base, its client and what it has heard.
class Player:
	var client: OnlineClient
	var state: BaseState
	var path: String
	## The server's time, and pumps until told it is enough.
	var clock: Callable
	var settle: Callable
	var catalog: Catalog = World.online_catalog()
	var heard: Array[String] = []
	var tickets: Array[Dictionary] = []
	var outcomes: Array[Dictionary] = []
	var failures: Array[String] = []
	## The bonuses banked, by war.
	var paid: Dictionary[String, int] = {}
	var _starts: int = 0

	func _init(name: String, time: Callable, pump: Callable) -> void:
		clock = time
		settle = pump
		path = OS.get_cache_dir().path_join("space-game-test-war-%s-%d.json" % [name, OS.get_process_id()])
		# Whom an account meets follows from its id, and that from the device's: a drawn one would be another world each run.
		# Of the four wars test_wars_under_heavy_faults has in this one, ann wins stars in one.
		var file := FileAccess.open(path, FileAccess.WRITE)
		file.store_string(JSON.stringify({"device_id": "the-device-of-cat-" + name}))
		file.close()
		state = World.base(catalog, clock.call() - 100_000)


	func start(backend: Backend) -> void:
		var time := TimeSource.new()
		time.override = clock
		client = OnlineClient.new()
		client.setup(backend, time, path)
		# A run's id is in its requests', the one that founds an alliance among them, from which come the alliance's, its
		# wars' and all that simulated players do in them. Another each start, as a game's is, and the same each run.
		_starts += 1
		client._run_id = "start-%d" % _starts
		client.keep_base(func() -> BaseState: return state, BattleSim.rules_stamp(catalog))
		client.base_events.connect(_apply)
		client.attack_ready.connect(func(ticket: Dictionary) -> void: tickets.append(ticket))
		client.attack_settled.connect(func(outcome: Dictionary) -> void: outcomes.append(outcome))
		client.attack_failed.connect(func(reason: String) -> void: failures.append(reason))
		client.wars.changed.connect(func() -> void: heard.append(client.wars.state().get("phase", "")))


	func _apply(events: Array) -> void:
		for event: Dictionary in events:
			if state.apply(event, clock.call()) == "" and event["op"] == "war_reward":
				paid[event["war_id"]] = paid.get(event["war_id"], 0) + 1


	func beat() -> void:
		client.wake()
		client.tick(Time.get_ticks_msec())
		idle()


	func idle() -> void:
		settle.call(func() -> bool: return not client._busy)


	## An attack on a base of the war, begun; its ticket, {} when it did not come to one.
	func begin(target: String) -> Dictionary:
		tickets.clear()
		state.army["melee"] = 10
		client.begin_attack(target, "", client.wars.state()["war"]["war_id"])
		idle()
		return tickets[0] if not tickets.is_empty() else {}


	func fight(ticket: Dictionary) -> Dictionary:
		var setup: Dictionary = ticket["setup"].duplicate(true)
		setup["commands"] = ScriptedAttack.commands(catalog, setup, "edge", 5)
		var result := BattleSim.run(catalog, setup)
		for command: Dictionary in result["commands"]:
			client.note_attack_command(command)
		return result


	func enemies() -> Array:
		return client.wars.state()["war"]["theirs"]["roster"].map(func(base: Dictionary) -> String: return base["user_id"])


var net: Net
var fake: LocalBackend
var ann: Player


## Ann's game on the fake, leading an alliance.
func _play() -> void:
	net = Net.new()
	ann = Player.new("ann", net.clock, func(done: Callable) -> void: Net.settle(fake, done))
	fake = _server()
	ann.start(fake)
	ann.beat()
	# Closed: whoever joined it with more points would fight in her place.
	ann.client.found_alliance("The Foxes", "", false, EMBLEM)
	ann.idle()


func _server() -> LocalBackend:
	var made := LocalBackend.new()
	made.setup("", net.clock, FaultPlan.new(), ann.catalog)
	made._rpcs.is_raider = Callable()
	return made


func _done() -> void:
	ann.client.free()
	DirAccess.remove_absolute(ann.path)


## Beats until the war's phase is `phase`, `seconds` further on each time.
func _until(phase: String, seconds: int) -> void:
	for i: int in 200:
		if ann.client.wars.state().get("phase", "") == phase:
			return
		net.at += seconds
		ann.beat()
		# The server's own work goes on between two beats.
		Net.settle(fake, func() -> bool: return not fake._has_raids() and fake._running == null)
	assert_true(false, "%s never came: %s" % [phase, ann.client.wars.state().get("phase", "")])


## The server's copy and the base here are one.
func _same() -> void:
	ann.beat()
	ann.beat()
	assert_eq(ann.client.stopped, "")
	var copy := BaseState.from_dict(ann.catalog, fake._host.storage.find("base", ann.client.session.user_id, ann.client.session.user_id)["value"])
	copy.advance_to(net.at)
	ann.state.advance_to(net.at)
	assert_eq(JSON.stringify(copy.to_dict()), JSON.stringify(ann.state.to_dict()))


func test_a_war_from_the_client() -> void:
	_play()
	ann.client.wars.start(1)
	ann.idle()
	assert_eq(ann.client.wars.state()["phase"], "searching")
	_until("prep", 45)
	var target: String = ann.enemies()[0]
	ann.client.scout(target, "", ann.client.wars.state()["war"]["war_id"])
	ann.idle()
	assert_eq(ann.client.scouted_base(target)["defender"]["resources"].values().max(), 0)
	_until("battle", 45)
	var ticket := ann.begin(target)
	assert_eq([ticket["war"], ticket["user_id"]], [ann.client.wars.state()["war"]["war_id"], target])
	assert_eq([ann.client.wars.state()["war"]["attacks_left"], ann.client.wars.state()["war"]["theirs"]["roster"][0]["hit"]], [1, true], "read again as it began")
	ann.client.submit_attack(ann.fight(ticket))
	ann.idle()
	assert_eq(ann.outcomes.size(), 1)
	assert_eq([ann.outcomes[0]["war"]["war_id"], ann.outcomes[0]["war"]["gained"]], [ticket["war"], ann.outcomes[0]["stars"]])
	assert_eq(ann.client.wars.state()["war"]["mine"]["stars"], ann.outcomes[0]["stars"], "and as it was settled")
	assert_eq(ann.client.battle_log, [])
	_until("ended", 300)
	_same()
	assert_eq(ann.paid.get(ticket["war"], 0), 1 if ann.outcomes[0]["stars"] > 0 else 0)
	assert_eq(ann.heard.filter(func(phase: String) -> bool: return phase == "searching").size(), 1)
	_done()


func test_the_debug_builds_skip() -> void:
	_play()
	for phase: String in ["prep", "battle", "ended"]:
		if phase == "prep":
			ann.client.wars.start(1)
		if phase == "battle":
			ann.state.apply({"op": "place", "type": "extractor", "cell": [8, 8]}, net.at)
		ann.client.wars.skip()
		ann.idle()
		Net.settle(fake, func() -> bool: return not fake._has_raids() and fake._running == null)
		ann.beat()
		assert_eq(ann.client.wars.state()["phase"], phase)
	var id: String = ann.client.wars.state()["war"]["war_id"]
	for object: Dictionary in fake._host.storage.all("war_base"):
		if object["key"] == "%s:%s" % [id, ann.client.session.user_id]:
			assert_eq(object["value"]["defender"]["buildings"].size(), ann.state.buildings.size(), "with what was built a moment before")
	_done()


## The game closed in mid-battle: the next start submits what was noted, and it counts for the war.
func test_a_game_killed_in_a_wars_battle() -> void:
	_play()
	ann.client.wars.start(1)
	_until("battle", 45)
	var ticket := ann.begin(ann.enemies()[0])
	ann.fight(ticket)
	ann.client._write_device()
	var file := fake._host.to_text()
	ann.client.free()
	fake = _server()
	fake._host = OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
	fake._serve()
	fake._rpcs.is_raider = Callable()
	ann.start(fake)
	ann.beat()
	assert_eq([ann.outcomes.size(), ann.outcomes[0]["cut_short"], ann.outcomes[0]["war"]["war_id"]], [1, true, ticket["war"]])
	assert_eq(ann.client.wars.state()["war"]["mine"]["stars"], ann.outcomes[0]["stars"])
	_same()
	_done()


## Wars one after the other with two in five requests going wrong: the search made once, no attack lost or made twice, each
## bonus banked once and the base in step.
func test_wars_under_heavy_faults() -> void:
	_play()
	var user := ann.client.session.user_id
	var settled := 0
	for i: int in 4:
		fake.faults.fail_per_mille = 200
		fake.faults.lose_per_mille = 200
		for phase: String in ["prep", "battle"]:
			for try: int in 200:
				var now: String = ann.client.wars.state().get("phase", "")
				if now == phase:
					break
				if phase == "prep" and now in ["none", "ended"] and ann.client.is_online():
					ann.client.wars.start(1)
				net.at += 45
				ann.beat()
			assert_eq(ann.client.wars.state()["phase"], phase)
		for try: int in 4:
			if ann.client.is_online() and not ann.client.is_attacking() and ann.client.wars.state()["war"]["attacks_left"] > 0:
				var open: Array = ann.client.wars.state()["war"]["theirs"]["roster"].filter(func(base: Dictionary) -> bool: return not base["hit"])
				if not open.is_empty():
					var ticket := ann.begin(open[0]["user_id"])
					if not ticket.is_empty():
						ann.client.submit_attack(ann.fight(ticket))
			for beat: int in 3:
				ann.beat()
		_until("ended", 300)
		fake.faults.fail_per_mille = 0
		fake.faults.lose_per_mille = 0
		_same()
		settled = ann.outcomes.size()
	assert_true(settled >= 2, "%d attacks settled" % settled)
	var ids := {}
	for outcome: Dictionary in ann.outcomes:
		assert_false(ids.has(outcome["attack_id"]), "each told once")
		ids[outcome["attack_id"]] = true
	# Paid for each war she earned a star in, once, and for no other.
	var owed: Dictionary[String, int] = {}
	for outcome: Dictionary in ann.outcomes:
		if outcome["stars"] > 0:
			owed[outcome["war"]["war_id"]] = 1
	assert_eq(ann.paid, owed)
	assert_true(owed.size() > 0, "and there was one, or this shows nothing of a bonus")
	assert_eq(ann.state.online_seq, 1 + ids.size() + ann.paid.size(), "every event once")
	var record: Dictionary = fake._host.storage.find("alliance_war", ann.client.alliance["alliance_id"], "")["value"]
	assert_eq(record["won"] + record["lost"] + record["drawn"], 4, "and no war but those asked for")
	assert_eq(fake._host.storage.find("war_member", user, user)["value"]["wars"], [])
	_done()


## Two games, each leading an alliance: they meet, both see the one war, each hears at once of what the other does, and both
## are paid.
func test_two_games_at_war() -> void:
	var loop := Loopback.new()
	var players: Array[Player] = []
	for name: String in ["ann", "bob"]:
		var player := Player.new(name, func() -> int: return loop.at, func(done: Callable) -> void: loop.settle(done))
		player.start(loop.client())
		player.beat()
		player.client.found_alliance("The %ss" % name, "", true, EMBLEM)
		player.idle()
		players.append(player)
	ann = players[0]
	var bob := players[1]
	var both := func(done: Callable, what: String) -> void:
		assert_true(loop.settle(func() -> bool:
			for player: Player in players:
				player.client.tick(Time.get_ticks_msec())
			return done.call()), what)
	ann.client.wars.start(1)
	ann.idle()
	bob.client.wars.start(1)
	both.call(func() -> bool: return players.all(func(player: Player) -> bool: return player.client.wars.state()["phase"] == "prep"), "met, with no beat")
	var id: String = ann.client.wars.state()["war"]["war_id"]
	assert_eq(bob.client.wars.state()["war"]["war_id"], id)
	assert_eq(bob.client.wars.state()["war"]["theirs"]["roster"][0]["user_id"], ann.client.session.user_id)
	loop.at += 1000
	for player: Player in players:
		player.beat()
		assert_eq(player.client.wars.state()["phase"], "battle", "by the next sync's mark")
	var ticket := ann.begin(bob.client.session.user_id)
	assert_false(ticket.is_empty())
	ann.client.submit_attack(ann.fight(ticket))
	both.call(func() -> bool: return bob.client.wars.state()["war"]["defenses"].size() == 1, "bob hears of it")
	assert_eq(bob.client.wars.state()["war"]["theirs"]["stars"], ann.outcomes[0]["stars"])
	assert_eq(bob.client.battle_log, [])
	var replays: Array[Dictionary] = []
	bob.client.replay_ready.connect(func(replay: Dictionary) -> void: replays.append(replay))
	bob.client.fetch_replay(ticket["attack_id"])
	bob.idle()
	assert_true(BattleVerify.run(bob.catalog, replays[0]["setup"], replays[0]["result"])["matches"])
	loop.at += 5000
	ann.beat()
	both.call(func() -> bool: return bob.client.wars.state()["phase"] == "ended", "the end, told to the other")
	assert_eq([ann.client.wars.state()["war"]["result"], bob.client.wars.state()["war"]["result"]], ["won", "lost"])
	for player: Player in players:
		player.beat()
	assert_eq([ann.paid, bob.paid], [{id: 1} as Dictionary[String, int], {} as Dictionary[String, int]])
	for player: Player in players:
		loop.clients.erase(player.client.backend())
		player.client.free()
		DirAccess.remove_absolute(player.path)
	loop.stop()
