extends TestCase
## The wars of the player's alliance as the client carries them (OnlineWars): a game with a real socket on a loopback
## server, whose answers a test makes up where there is no war yet.

const Loopback := preload("res://test/support/loopback.gd")
const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "color": 2}
const NOTHING := {"phase": "none", "mark": "none", "record": {"won": 0, "lost": 0, "drawn": 0}, "size": 0, "since": 0, "war": {}}

var net: Loopback
var client: OnlineClient
var path: String
var heard: Array[String]
## How often war_get was asked.
var reads: Array[int]


func before_each() -> void:
	net = Loopback.new()
	path = OS.get_cache_dir().path_join("space-game-test-wars-%d.json" % OS.get_process_id())
	DirAccess.remove_absolute(path)
	var state := World.base(World.online_catalog(), net.at - 100_000)
	var on := net
	var clock := func() -> int: return on.at
	var time := TimeSource.new()
	time.override = clock
	client = OnlineClient.new()
	client.setup(net.client(), time, path)
	client.keep_base(func() -> BaseState: return state, BattleSim.rules_stamp(World.online_catalog()))
	client.base_events.connect(func(events: Array) -> void:
		for event: Dictionary in events:
			state.apply(event, clock.call()))
	heard = []
	var told := heard
	client.wars.changed.connect(func() -> void: told.append("changed"))
	client.wars.done.connect(func(action: String) -> void: told.append(action))
	client.wars.failed.connect(func(action: String, reason: String) -> void: told.append("%s: %s" % [action, reason]))
	_beat()
	reads = [0]
	_answers(NOTHING)


func _beat() -> void:
	client.wake()
	client.tick(Time.get_ticks_msec())
	_idle()


func _idle() -> void:
	net.settle(func() -> bool: return not client._busy)


## Has the server answer the state it is asked for with `state`, and a search asked for with the same.
func _answers(state: Dictionary) -> void:
	var count := reads
	net.server._host._rpcs["war_get"] = func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		count[0] += 1
		return OnlineHost.success(state.duplicate(true))
	net.server._host._rpcs["war_start"] = func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		return OnlineHost.success(state.duplicate(true))


func _done() -> void:
	net.clients.erase(client.backend())
	client.free()
	DirAccess.remove_absolute(path)
	net.stop()


func test_the_state_follows_the_alliance() -> void:
	assert_eq(client.wars.state(), {}, "in none there is nothing to ask")
	assert_eq(reads[0], 0)
	client.found_alliance("The Foxes", "", true, EMBLEM)
	_idle()
	assert_eq(client.wars.state(), NOTHING)
	assert_eq(heard, ["changed"])
	_beat()
	assert_eq(reads[0], 1, "a beat with nothing new reads nothing")
	net.at += 60
	client.wars.refresh()
	_idle()
	assert_eq([reads[0], heard], [2, ["changed"]], "read again, the same is no change")
	client.leave_alliance()
	_idle()
	assert_eq(client.wars.state(), {})
	_done()


func test_a_mark_a_push_and_a_search() -> void:
	client.found_alliance("The Foxes", "", true, EMBLEM)
	_idle()
	var searching := NOTHING.merged({"phase": "searching", "mark": "searching", "size": 1, "since": 5}, true)
	_answers(searching)
	client.wars.follows("none")
	_beat()
	assert_eq(client.wars.state(), NOTHING, "the mark held says nothing new")
	client.wars.follows("searching")
	_beat()
	assert_eq(client.wars.state(), searching, "another is read for")
	_answers(NOTHING)
	client.wars.heard("another alliance")
	_idle()
	assert_eq(client.wars.state(), searching)
	client.wars.heard(client.alliance["alliance_id"])
	_idle()
	assert_eq(client.wars.state(), NOTHING, "told by a push")
	_answers(searching)
	heard.clear()
	client.wars.start(1)
	_idle()
	assert_eq(heard, ["changed", "start"])
	assert_eq(client.wars.state(), searching)
	_done()


func test_refusals_are_told() -> void:
	client.found_alliance("The Foxes", "", true, EMBLEM)
	_idle()
	heard.clear()
	client.wars.cancel()
	_idle()
	assert_eq(heard, ["cancel: not_searching"])
	assert_eq(reads[0], 2, "and the state is read again")
	client.wars.skip()
	_idle()
	assert_eq(heard[-1], "skip: not_found", "only the fake skips")
	_answers({"phase": 1})
	client.wars.refresh()
	_idle()
	assert_eq(heard[-1], "get: internal")
	assert_eq(client.wars.state(), NOTHING, "nothing of a bent answer is taken")
	_done()


func test_a_wars_base_is_asked_for_with_its_war() -> void:
	client.found_alliance("The Foxes", "", true, EMBLEM)
	_idle()
	var refused: Array[String] = []
	client.scout_failed.connect(func(user_id: String, reason: String) -> void: refused.append("%s: %s" % [user_id, reason]))
	client.attack_failed.connect(func(reason: String) -> void: refused.append(reason))
	client.scout("somebody", "", "a war")
	_idle()
	client.begin_attack("somebody", "", "a war")
	_idle()
	assert_eq(refused, ["somebody: no_war", "no_war"])
	assert_eq(reads[0], 3, "each refusal has the war read again")
	_done()
