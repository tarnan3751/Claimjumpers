extends TestCase
## Somebody else's changes to an alliance, as the game sees them (docs/reference/online.md, **Alliances, as the client
## carries them**): games on real sockets, each with a listener that looks at its alliance again when it is told of a
## change and is showing it, or answers those who ask, as the HUD's does. Whom the server tells is
## test_alliances.gd's.

const Loopback := preload("res://test/support/loopback.gd")
const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "colour": 2}

var net: Loopback
var ann: Player
var bob: Player
var cid: Player
var id: String
## How often each user has looked at an alliance, by user id.
var looks: Dictionary = {}


class Player:
	var net: Loopback
	var client: OnlineClient
	var backend: LoopbackBackend
	var state: BaseState
	var path: String
	var user: String
	## Whether the alliance is on the screen, and how often `alliance_changed` came.
	var is_open: bool = false
	var changes: Array[int] = [0]

	func _init(on: Loopback, name: String) -> void:
		net = on
		path = OS.get_cache_dir().path_join("space-game-test-nudge-%s-%d.json" % [name, OS.get_process_id()])
		DirAccess.remove_absolute(path)
		state = World.base(World.online_catalog(), net.at - 100_000)
		backend = net.client()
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
		client.alliance_changed.connect(_on_changed)
		beat()
		user = client.session.user_id


	func _on_changed() -> void:
		changes[0] += 1
		if not client.alliance.is_empty() and (is_open or int(client.alliance["role"]) <= AllianceRules.OFFICER):
			client.show_alliance(client.alliance["alliance_id"])


	func beat() -> void:
		client.wake()
		client.tick(Time.get_ticks_msec())
		idle()


	func idle() -> void:
		net.settle(func() -> bool: return not client._busy)


	## A frame some time later, with no beat due in it.
	func frame(later: int = 0) -> void:
		client._next_at = 1 << 50
		client.tick(Time.get_ticks_msec() + later)
		idle()


	## The members in the view last seen, each "name role", and those who ask.
	func roster(of: String) -> Array:
		return client.alliance_seen(of)["roster"].map(func(entry: Dictionary) -> Array: return [entry["user_id"], entry["role"]])


	func asking(of: String) -> Array:
		return client.alliance_seen(of)["asking"].map(func(entry: Dictionary) -> String: return entry["user_id"])


	func end() -> void:
		net.clients.erase(backend)
		client.free()
		DirAccess.remove_absolute(path)


func before_each() -> void:
	net = Loopback.new()
	ann = Player.new(net, "ann")
	bob = Player.new(net, "bob")
	cid = Player.new(net, "cid")
	ann.client.found_alliance("The Foxes", "", true, EMBLEM)
	ann.idle()
	id = ann.client.alliance["alliance_id"]
	bob.is_open = true
	bob.client.join_alliance(id)
	bob.idle()
	_settle()
	looks = {}
	var seen := looks
	net.server._host.add_before("rpc", func(user: String, args: Dictionary, _at: int) -> Dictionary:
		if args["id"] == "alliance_get":
			seen[user] = seen.get(user, 0) + 1
		return OnlineHost.success(args))


func _done() -> void:
	for player: Player in [ann, bob, cid]:
		player.end()
	net.stop()


## Lets every push arrive, and everybody look who is told to, whatever the time since they last did.
func _settle() -> void:
	for turn: int in 3:
		for i: int in 20:
			net.pump()
			OS.delay_usec(500)
		for player: Player in [ann, bob, cid]:
			player.frame(OnlineClient.LOOK_MSEC)


func test_an_open_view_follows_what_another_member_does() -> void:
	cid.client.join_alliance(id)
	cid.idle()
	_settle()
	assert_eq(bob.roster(id), [[ann.user, 0], [bob.user, 2], [cid.user, 2]], "one who joined")
	assert_eq(ann.roster(id), bob.roster(id))
	ann.client.set_member_role(cid.user, 1)
	ann.idle()
	_settle()
	assert_eq(bob.roster(id), [[ann.user, 0], [bob.user, 2], [cid.user, 1]], "made an officer")
	ann.client.change_alliance("New words", false)
	ann.idle()
	_settle()
	assert_eq([bob.client.alliance_seen(id)["description"], bob.client.alliance_seen(id)["open"]], ["New words", false])
	ann.client.kick_member(cid.user)
	ann.idle()
	_settle()
	assert_eq(bob.roster(id), [[ann.user, 0], [bob.user, 2]], "put out")
	bob.client.leave_alliance()
	bob.idle()
	_settle()
	assert_eq(ann.roster(id), [[ann.user, 0]], "left, and the leader sees that they are alone")
	_done()


## A request taken back is gone from the list of whoever could answer it, and a plain member hears of neither.
func test_a_request_and_its_end_are_seen() -> void:
	ann.client.change_alliance("", false)
	ann.idle()
	_settle()
	looks.clear()
	bob.changes[0] = 0
	cid.client.join_alliance(id)
	cid.idle()
	_settle()
	assert_eq(ann.asking(id), [cid.user])
	cid.client.cancel_request(id)
	cid.idle()
	_settle()
	assert_eq(ann.asking(id), [])
	assert_eq([bob.changes[0], looks.get(bob.user, 0)], [0, 0])
	_done()


func test_whoever_is_not_looking_asks_for_nothing() -> void:
	bob.is_open = false
	var asked := bob.backend._last_id
	cid.client.join_alliance(id)
	cid.idle()
	ann.client.set_member_role(cid.user, 1)
	ann.idle()
	_settle()
	assert_true(bob.changes[0] > 0, "told")
	assert_eq([bob.backend._last_id, looks.get(bob.user, 0)], [asked, 0])
	_done()


## Twenty changes in a row cost one look at the first and one at the end of the time between two.
func test_a_burst_of_changes_is_two_looks() -> void:
	cid.client.join_alliance(id)
	cid.idle()
	_settle()
	bob.client._nudged_at = -OnlineClient.LOOK_MSEC
	looks.clear()
	bob.changes[0] = 0
	for i: int in 20:
		ann.client.set_member_role(cid.user, 1 + i % 2)
		ann.idle()
		for k: int in 5:
			net.pump()
		bob.frame()
	assert_eq([bob.changes[0], looks.get(bob.user, 0)], [1, 1], "the first at once")
	var due := bob.client._nudge_at - Time.get_ticks_msec()
	assert_true(due > 0 and due <= OnlineClient.LOOK_MSEC, "the rest in %d ms" % due)
	bob.frame(OnlineClient.LOOK_MSEC)
	assert_eq([bob.changes[0], looks.get(bob.user, 0), bob.client._nudge_at], [2, 2, OnlineClient.NEVER])
	assert_eq(bob.roster(id)[2], [cid.user, 2], "as it is after them all")
	bob.frame(1 << 40)
	assert_eq(bob.changes[0], 2, "and no more")
	_done()


## A change that the standing shows as well: told by the nudge, once more by the beat that brings the standing, and no
## third time; and a nudge that comes just after the standing was told waits like one after another nudge.
func test_a_change_that_the_standing_shows_too() -> void:
	bob.changes[0] = 0
	looks.clear()
	bob.client._nudged_at = -OnlineClient.LOOK_MSEC
	ann.client.change_alliance("New words", true)
	ann.idle()
	for i: int in 5:
		net.pump()
	bob.frame()
	assert_eq([bob.changes[0], looks.get(bob.user, 0), bob.client.alliance["description"]], [1, 1, ""], "by the nudge")
	# As if that had been most of the time ago.
	bob.client._nudged_at = Time.get_ticks_msec() - OnlineClient.LOOK_MSEC * 3 / 4
	bob.client._on_notice({"code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": id}})
	assert_true(bob.client._nudge_at - Time.get_ticks_msec() < OnlineClient.LOOK_MSEC / 2)
	bob.beat()
	assert_eq([bob.changes[0], looks.get(bob.user, 0), bob.client.alliance["description"]], [2, 2, "New words"], "and by the standing")
	assert_true(bob.client._nudge_at - Time.get_ticks_msec() > OnlineClient.LOOK_MSEC / 2, "what waits is not lost, and waits on")
	bob.frame(OnlineClient.LOOK_MSEC)
	bob.beat()
	bob.frame(1 << 40)
	assert_eq(bob.changes[0], 3, "told once")
	ann.client.change_alliance("Newer words", true)
	ann.idle()
	bob.client._nudged_at = -OnlineClient.LOOK_MSEC
	bob.client._next_at = 0
	bob.client._nudge_at = OnlineClient.NEVER
	bob.client._run(bob.client._beat)
	bob.idle()
	assert_eq(bob.changes[0], 4)
	bob.client._nudge_at = OnlineClient.NEVER
	bob.client._on_notice({"code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": id}})
	bob.frame()
	assert_eq(bob.changes[0], 4, "not on the heels of the standing")
	_done()


## Out of the alliance with a change still to be told: there is nothing to tell any more.
func test_what_waits_ends_with_the_alliance() -> void:
	bob.changes[0] = 0
	bob.client._on_notice({"code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": id}})
	assert_true(bob.client._nudge_at != OnlineClient.NEVER)
	bob.client.leave_alliance()
	bob.idle()
	assert_eq(bob.changes[0], 1, "that it is left")
	bob.frame(OnlineClient.LOOK_MSEC)
	bob.frame(1 << 40)
	assert_eq([bob.changes[0], bob.client._nudge_at], [1, OnlineClient.NEVER])
	_done()


func test_a_nudge_that_is_none_changes_nothing() -> void:
	const WRONG := [null, true, 7, 1.5, "", "a text", [], {}]
	bob.changes[0] = 0
	var good := {"id": "x", "subject": "alliance_changed", "code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": id}, "sender_id": "",
		"create_time": 5}
	for wrong: Variant in WRONG + [{"alliance_id": "another"}, {"alliance_id": null}, {"alliance_id": [id]}]:
		bob.client._on_notice(good.merged({"content": wrong}, true))
		bob.client._on_notice(good.merged({"content": {"alliance_id": wrong}}, true))
		bob.client._on_notice(good.merged({"code": wrong if typeof(wrong) != TYPE_INT else 99}, true))
	cid.client._on_notice(good)
	for player: Player in [bob, cid]:
		assert_eq(player.client._nudge_at, OnlineClient.NEVER, "one in no alliance has none that changed")
	bob.client._on_notice(good)
	bob.frame(OnlineClient.LOOK_MSEC)
	assert_eq(bob.changes[0], 1, "a good one is taken")
	bob.client.stopped = "conflict"
	bob.client._on_notice(good)
	assert_eq(bob.client._nudge_at, OnlineClient.NEVER, "and none with nothing to be asked for")
	bob.client.stopped = ""
	_done()


## What changed while there was no session is in no push: one look as it comes back, however many tries it took, and
## none is waited for meanwhile.
func test_a_session_that_comes_back_looks_once() -> void:
	bob.client._on_notice({"code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": id}})
	assert_true(bob.client._nudge_at != OnlineClient.NEVER)
	bob.backend.set_down(true)
	net.settle(func() -> bool: return not bob.client.is_online())
	assert_eq(bob.client._nudge_at, OnlineClient.NEVER, "the session's end ends the waiting")
	bob.changes[0] = 0
	looks.clear()
	cid.client.join_alliance(id)
	cid.idle()
	ann.client.set_member_role(cid.user, 1)
	ann.idle()
	ann.client.kick_member(cid.user)
	ann.idle()
	ann.client.set_member_role(bob.user, 1)
	ann.idle()
	ann.client.set_member_role(bob.user, 2)
	ann.idle()
	for i: int in 3:
		bob.beat()
		bob.frame(1 << 40)
	assert_eq([bob.changes[0], bob.client.is_online()], [0, false], "nothing while it tries")
	bob.backend.set_down(false)
	bob.beat()
	bob.frame(OnlineClient.LOOK_MSEC)
	bob.frame(1 << 40)
	assert_eq([bob.changes[0], looks.get(bob.user, 0)], [1, 1])
	_done()


## Back to a standing that is another: that is told, and is the one look there is.
func test_a_session_that_comes_back_to_another_standing_looks_once() -> void:
	bob.backend.set_down(true)
	net.settle(func() -> bool: return not bob.client.is_online())
	cid.client.join_alliance(id)
	cid.idle()
	bob.changes[0] = 0
	looks.clear()
	bob.backend.set_down(false)
	bob.beat()
	bob.frame(OnlineClient.LOOK_MSEC)
	bob.frame(1 << 40)
	assert_eq([bob.changes[0], looks.get(bob.user, 0), bob.client.alliance["members"]], [1, 1, 3])
	_done()


## The socket gone under a session that goes on: what was pushed in between is lost, so there is one look then too.
func test_a_socket_opened_again_looks_once() -> void:
	bob.changes[0] = 0
	bob.client.refresh_log()
	bob.backend._link.close(-1)
	bob.idle()
	assert_true(bob.client.is_online())
	bob.frame(OnlineClient.LOOK_MSEC)
	bob.frame(1 << 40)
	assert_eq(bob.changes[0], 1)
	_done()


func test_with_nothing_changed_nothing_is_told() -> void:
	bob.changes[0] = 0
	var asked := bob.backend._last_id
	for i: int in 100:
		bob.frame(1 << 40)
		net.pump()
	assert_eq([bob.changes[0], bob.backend._last_id], [0, asked])
	_done()
