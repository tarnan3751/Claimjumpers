extends TestCase
## The chat as the client holds it (docs/reference/online.md, **The chat, as the client carries it**): two games
## with real sockets on a loopback server, their connections broken and their requests lost; and what a server
## sends that is no line. The guards are test_chat.gd's.

const Loopback := preload("res://test/support/loopback.gd")
const World := preload("res://test/support/online_world.gd")
const Net := preload("res://test/support/net.gd")
const EMBLEM := {"shape": 1, "colour": 2}
const LOSE := FaultPlan.Outcome.LOSE
const FAIL := FaultPlan.Outcome.FAIL
const NONE := FaultPlan.Outcome.NONE

var net: Loopback
var ann: Player
var bob: Player
var id: String


class Player:
	var net: Loopback
	var client: OnlineClient
	var backend: LoopbackBackend
	var state: BaseState
	var path: String
	## The lines that failed, as "reason", and how often the chat said it had changed.
	var failed: Array[String] = []
	var changes: int = 0

	func _init(on: Loopback, name: String) -> void:
		net = on
		path = OS.get_cache_dir().path_join("space-game-test-chat-%s-%d.json" % [name, OS.get_process_id()])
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
		var reasons := failed
		client.chat.line_failed.connect(func(_key: String, reason: String) -> void: reasons.append(reason))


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


	func texts() -> Array:
		return client.chat.lines().map(func(line: Dictionary) -> String: return line.get("text", line["kind"]))


	func states() -> Array:
		return client.chat.lines().map(func(line: Dictionary) -> String: return line["state"])


	func end() -> void:
		net.clients.erase(backend)
		client.free()


func before_each() -> void:
	net = Loopback.new()
	ann = Player.new(net, "ann")
	bob = Player.new(net, "bob")
	for player: Player in [ann, bob]:
		player.beat()
		assert_true(player.client.is_online())
	ann.client.found_alliance("The Foxes", "", true, EMBLEM)
	ann.idle()
	id = ann.client.alliance["alliance_id"]
	bob.client.join_alliance(id)
	bob.idle()
	_until(func() -> bool: return ann.texts() == ["joined"] and bob.texts() == ["joined"], "both in the room")


func _done() -> void:
	for player: Player in [ann, bob]:
		player.end()
		DirAccess.remove_absolute(player.path)
	net.stop()


func _until(done: Callable, what: String) -> void:
	assert_true(net.settle(done), what)


## The room as the server has it, oldest first.
func _room() -> Array:
	var lines := net.server._host.channels.newest(HostChannels.id_of(ChatRules.room_of(id)), 100).map(
		func(line: Dictionary) -> String: return line["content"].get("text", line["content"]["kind"]))
	lines.reverse()
	return lines


## A line of a third's, straight into the room.
func _other(text: String, sender: String = "third") -> void:
	net.server._host.channels.write(HostChannels.id_of(ChatRules.room_of(id)), sender, "Third", {"kind": "say", "id": text.replace(" ", "-"), "text": text}, net.at)


# --- Talking ---------------------------------------------------------------------------------

func test_lines_go_both_ways_live() -> void:
	var key := ann.client.chat.send("  hi   bob ")
	assert_eq([ann.texts(), ann.states()], [["joined", "hi bob"], ["", "sending"]], "here at once")
	_until(func() -> bool: return ann.states() == ["", ""] and bob.texts() == ["joined", "hi bob"], "heard")
	assert_eq(ann.client.chat.lines()[1]["key"], key, "the same line still")
	bob.client.chat.send("Où ?")
	_until(func() -> bool: return ann.texts() == ["joined", "hi bob", "Où ?"] and bob.states() == ["", "", ""], "and back")
	var line := ann.client.chat.lines()[2]
	assert_eq([line["mine"], line["sender_id"], line["name"], line["at"]], [false, bob.client.session.user_id, "Colonist0002", net.at])
	assert_eq([ann.client.chat.unread(), bob.client.chat.unread()], [1, 1], "the server's do not count, nor one's own")
	ann.client.chat.mark_read()
	assert_eq(ann.client.chat.unread(), 0)
	_done()


func test_what_was_read_is_remembered() -> void:
	bob.client.chat.send("one")
	bob.client.chat.send("two")
	_until(func() -> bool: return ann.client.chat.unread() == 2, "two unread")
	ann.client.tick(1 << 40)
	ann.end()
	ann.start()
	ann.beat()
	assert_eq([ann.texts(), ann.client.chat.unread()], [["joined", "one", "two"], 2], "still, after a start")
	ann.client.chat.mark_read()
	ann.client.tick(1 << 40)
	ann.idle()
	ann.end()
	ann.start()
	ann.beat()
	assert_eq([ann.texts().size(), ann.client.chat.unread()], [3, 0])
	_done()


func test_a_refused_line_can_be_sent_again_or_dropped() -> void:
	for text: String in ["one", "two", "three"]:
		ann.client.chat.send(text)
	ann.client.chat.send("grobnitz")
	_until(func() -> bool: return ann.failed.size() == 2, "two refused")
	assert_eq([ann.failed, ann.texts(), _room()], [["too_fast", "refused_words"] as Array[String], ["joined", "one", "two", "three", "grobnitz"], ["joined", "one", "two"]])
	var lines := ann.client.chat.lines()
	assert_eq([lines[3]["state"], lines[3]["reason"]], ["failed", "too_fast"])
	ann.client.chat.drop(lines[1]["key"])
	ann.client.chat.drop(lines[4]["key"])
	assert_eq(ann.texts(), ["joined", "one", "two", "three"], "only one that failed is dropped")
	net.at += 10
	ann.client.chat.send_again(lines[3]["key"])
	ann.client.chat.send_again(lines[3]["key"])
	_until(func() -> bool: return ann.states() == ["", "", "", ""], "sent now")
	ann.idle()
	assert_eq(_room(), ["joined", "one", "two", "three"])
	_done()


# --- Lost on the way --------------------------------------------------------------------------

func test_a_line_whose_answer_is_lost_is_said_once() -> void:
	for faults: Array in [[LOSE], [FAIL], [LOSE, LOSE], [LOSE, NONE, LOSE], [LOSE, NONE, NONE, LOSE], [FAIL, NONE, NONE, FAIL, LOSE]]:
		net.at += 100
		ann.beat()
		ann.backend.faults.next.assign(faults)
		ann.client.chat.send("line %d" % net.at)
		ann.idle()
		_until(func() -> bool: return ann.texts() == _room() and bob.texts() == _room() and ann.states().max() == "", "%s: %s" % [faults, ann.states()])
		assert_eq(ann.texts().count("line %d" % net.at), 1, str(faults))
		assert_true(ann.client.is_online(), str(faults))
	assert_eq(ann.failed, [] as Array[String])
	_done()


## The room has the line and nobody heard so: it reads as not sent until the room is seen again, and to send it
## again sends nothing twice.
func test_a_line_that_failed_and_was_sent() -> void:
	for again: bool in [false, true]:
		net.at += 100
		var text := "again %s" % again
		ann.backend.faults.next = [LOSE, FAIL, FAIL, FAIL]
		ann.client.chat.send(text)
		_until(func() -> bool: return ann.states().max() == "sending" or ann.states().max() == "failed", "")
		ann.idle()
		assert_eq([ann.client.is_online(), ann.failed.size()], [false, 1 if not again else 2], text)
		assert_eq([ann.states()[-1], _room()[-1]], ["failed", text])
		if again:
			ann.client.chat.send_again(ann.client.chat.lines()[-1]["key"])
			ann.idle()
			assert_eq(ann.states()[-1], "failed", "there is still no server")
		ann.beat()
		assert_eq([ann.texts(), ann.states().max()], [_room(), ""], "there it is")
		if again:
			ann.client.chat.send_again(ann.client.chat.lines()[-1]["key"])
			ann.idle()
	assert_eq(_room().size(), 3)
	_done()


func test_nothing_is_missed_while_away_and_nothing_comes_twice() -> void:
	for missed: int in [0, 3, 24, 25, 26, 60, 99, 100, 130]:
		ann.cut()
		for i: int in missed:
			_other("%d of %d" % [i, missed])
		ann.beat()
		assert_eq(ann.texts(), _room(), "%d missed" % missed)
		_other("live after %d" % missed)
		net.server.pump(Time.get_ticks_msec())
		bob.client.chat.send("hi")
		bob.idle()
		net.at += 100
		_until(func() -> bool: return ann.texts() == _room() and bob.texts() == _room(), "and what comes then, after %d" % missed)
	assert_eq(ann.client.chat.lines().size(), OnlineApi.CHAT_KEPT)
	_done()


func test_the_server_started_again() -> void:
	# Another server, with a file.
	ann.end()
	bob.end()
	net.stop()
	var path := OS.get_cache_dir().path_join("space-game-test-chat-server-%d.json" % OS.get_process_id())
	DirAccess.remove_absolute(path)
	net = Loopback.new(path)
	ann = Player.new(net, "ann")
	bob = Player.new(net, "bob")
	ann.beat()
	bob.beat()
	ann.client.found_alliance("The Foxes", "", true, EMBLEM)
	ann.idle()
	id = ann.client.alliance["alliance_id"]
	bob.client.join_alliance(id)
	bob.idle()
	bob.client.chat.send("before")
	bob.idle()
	net.server.stop()
	net.start()
	_until(func() -> bool: return not ann.client.is_online() and not bob.client.is_online(), "both see it gone")
	bob.beat()
	bob.client.chat.send("after")
	bob.idle()
	assert_false(ann.client.chat.is_open())
	ann.beat()
	assert_eq([ann.texts(), bob.texts()], [["joined", "before", "after"], ["joined", "before", "after"]])
	DirAccess.remove_absolute(path)
	_done()


## A room that can never be come into costs the session, not a loop.
func test_a_join_nobody_answers_ends_the_session() -> void:
	ann.cut()
	var plan: Array[FaultPlan.Outcome] = []
	ann.client.wake()
	ann.client.tick(Time.get_ticks_msec())
	_until(func() -> bool: return ann.client.is_online(), "signed in")
	for i: int in 40:
		plan.append(LOSE if i % 2 == 0 else NONE)
	ann.backend.faults.next = plan
	ann.client.chat.come_in_again()
	ann.client.refresh_log()
	_until(func() -> bool: return not ann.client._busy, "it comes to an end")
	ann.backend.faults.next.clear()
	ann.beat()
	ann.beat()
	assert_eq([ann.client.is_online(), ann.client.chat.is_open(), ann.texts()], [true, true, _room()])
	_done()


# --- Out and in ---------------------------------------------------------------------------------

func test_one_put_out_has_nothing_of_it_left() -> void:
	bob.client.chat.send("here")
	_until(func() -> bool: return ann.texts().size() == 2, "said")
	bob.idle()
	ann.client.kick_member(bob.client.session.user_id)
	ann.idle()
	_until(func() -> bool: return ann.texts() == ["joined", "here", "kicked"], "told")
	assert_eq(bob.texts(), ["joined", "here"], "bob is not, by the room")
	# The notice's push has the next beat come at once.
	_until(func() -> bool: return bob.client._next_at == 0, "but by a notice")
	bob.beat()
	assert_eq([bob.texts(), bob.client.chat.is_open(), bob.client.chat.send("hello?")], [[], false, ""])
	ann.client.chat.send("gone")
	ann.idle()
	bob.beat()
	assert_eq(bob.texts(), [])
	_done()


## What is written after being put out and before hearing of it is refused, and stays with nobody.
func test_a_line_from_one_already_out() -> void:
	ann.client.kick_member(bob.client.session.user_id)
	ann.idle()
	bob.client.chat.send("am I in?")
	bob.idle()
	assert_eq([bob.failed, bob.client._next_at], [["not_in_alliance"] as Array[String], 0])
	bob.beat()
	assert_eq(bob.texts(), [])
	assert_eq(_room(), ["joined", "kicked"])
	_done()


## Out and in again between two beats, the alliance is the same one to the client, and the server has taken it out
## of the room and says so to nobody.
func test_out_and_in_again_unnoticed() -> void:
	ann.client.change_alliance("", false)
	ann.idle()
	var user := bob.client.session.user_id
	ann.client.kick_member(user)
	ann.idle()
	var ask := {"call": "rpc", "args": {"id": "alliance_join", "payload": {"request_id": "elsewhere", "alliance_id": id}}}
	assert_true(net.server._host.handle(user, ask, net.at)["ok"], "from another device")
	ann.beat()
	ann.client.accept_member(user)
	ann.idle()
	assert_eq(net.server._host.channels.present(HostChannels.id_of(ChatRules.room_of(id))).size(), 1)
	bob.beat()
	bob.beat()
	assert_eq(bob.client.alliance["alliance_id"], id)
	ann.client.chat.send("welcome back")
	ann.idle()
	_until(func() -> bool: return bob.texts() == _room() and _room()[-1] == "welcome back", "heard")
	_done()


# --- What a server may send -------------------------------------------------------------------

func _message(sender: String, content: Dictionary, usec: int = 2_000_000_000_000, message_id: String = "") -> Dictionary:
	return {"channel_id": ann.client.chat._channel, "message_id": message_id if message_id != "" else "m%d" % usec, "sender_id": sender,
		"username": "X", "content": content, "create_usec": usec}


func test_a_line_of_the_wrong_sender_is_none() -> void:
	const WRONG := [null, true, 7, 1.5, "", [], {}]
	var me := ann.client.session.user_id
	var say := {"kind": "say", "id": "a", "text": "hi"}
	var told := {"kind": "kicked", "user_id": "u", "name": "U", "by": "v", "by_name": "V"}
	var bad := [["", say], ["x", told], [me, told], ["x", {}], ["", {}], ["x", {"kind": "shout", "id": "a", "text": "hi"}],
		["", {"kind": "exploded", "user_id": "u", "name": "U"}], ["x", say.merged({"text": "x".repeat(401)}, true)],
		["x", say.merged({"id": "a b"}, true)], ["x", say.merged({"id": "x".repeat(41)}, true)]]
	for part: String in say:
		for wrong: Variant in WRONG:
			if part != "text" or typeof(wrong) != TYPE_STRING:
				bad.append(["x", say.merged({part: wrong}, true)])
	for part: String in told:
		for wrong: Variant in WRONG:
			if part == "kind" or typeof(wrong) != TYPE_STRING:
				bad.append(["", told.merged({part: wrong}, true)])
	for each: Array in bad:
		ann.backend.message_received.emit(_message(each[0], each[1]))
		assert_eq(ann.texts(), ["joined"], str(each))
	var elsewhere := _message("x", say)
	elsewhere["channel_id"] = "2...alliance:other"
	ann.backend.message_received.emit(elsewhere)
	assert_eq(ann.texts(), ["joined"], "another room's")
	ann.backend.message_received.emit(_message("", told))
	ann.backend.message_received.emit(_message("x", say, 2_000_000_000_001))
	assert_eq(ann.texts(), ["joined", "kicked", "hi"], "and the good ones are taken")
	assert_eq([ann.client.chat.lines()[1]["name"], ann.client.chat.lines()[1]["by_name"]], ["U", "V"])
	_done()


## A pending line gives way only to one of its own sender's: anybody can see an id once it is said, and send it.
func test_anothers_line_does_not_take_the_place_of_ones_own() -> void:
	ann.backend.faults.next = [FAIL, FAIL, FAIL, FAIL, FAIL, FAIL]
	var key := ann.client.chat.send("mine")
	ann.idle()
	assert_eq(ann.states()[-1], "failed")
	ann.client.chat._channel = "2...x"
	ann.backend.message_received.emit(_message("x", {"kind": "say", "id": key, "text": "not yours"}, 2_000_000_000_000))
	assert_eq([ann.texts(), ann.states()[-1]], [["joined", "not yours", "mine"], "failed"])
	ann.backend.message_received.emit(_message("y", {"kind": "say", "id": key, "text": "nor mine"}, 2_000_000_000_001))
	assert_eq(ann.texts().size(), 4, "and two others' are two")
	ann.backend.message_received.emit(_message(ann.client.session.user_id, {"kind": "say", "id": key, "text": "mine"}, 2_000_000_000_002))
	assert_eq([ann.texts(), ann.states().max()], [["joined", "not yours", "nor mine", "mine"], ""])
	_done()


func test_lines_out_of_order_and_twice() -> void:
	var usec := 2_000_000_000_000
	for step: Array in [[3, "c"], [1, "a"], [2, "b"], [3, "c"], [2, "bb"], [2, "ba"]]:
		ann.backend.message_received.emit(_message("x", {"kind": "say", "id": step[1], "text": step[1]}, usec + int(step[0]), step[1]))
	assert_eq(ann.texts(), ["joined", "a", "b", "ba", "bb", "c"])
	# One line stored twice by a server that keeps whatever it is sent.
	ann.backend.message_received.emit(_message("x", {"kind": "say", "id": "a", "text": "a"}, usec + 9, "another"))
	assert_eq(ann.texts().size(), 6)
	for i: int in 200:
		ann.backend.message_received.emit(_message("x", {"kind": "say", "id": "n%d" % i, "text": "n"}, usec + 10 + i))
	assert_eq(ann.texts().size(), OnlineApi.CHAT_KEPT)
	_done()


## The server tells of a line before it answers its sender, or after.
func test_the_line_before_its_answer() -> void:
	var chat := ann.client.chat
	ann.backend.faults.latency_min = 200
	ann.backend.faults.latency_max = 200
	var key := chat.send("first")
	ann.backend.message_received.emit(_message(ann.client.session.user_id, {"kind": "say", "id": key, "text": "first"}, 2_000_000_000_000))
	assert_eq([ann.texts(), ann.states()], [["joined", "first"], ["", ""]])
	ann.idle()
	assert_eq(ann.texts(), ["joined", "first"])
	_done()


## Channels as they are, but for what a test has them do.
class Odd extends HostChannels:
	## What a list and a send answer in the place of the truth.
	var page: Dictionary = {}
	var ack: Dictionary = {}
	## How many of the next joins and lists break, and how many joins and lists there have been.
	var sick_joins: int = 0
	var sick_lists: int = 0
	var joins: int = 0
	var lists: int = 0
	## What a third says as soon as somebody has joined, before they have asked for the lines.
	var on_join: Array = []
	## Nobody hears anything live.
	var is_mute: bool = false

	func join(user_id: String, session: String, args: Dictionary) -> Dictionary:
		joins += 1
		if sick_joins > 0:
			sick_joins -= 1
			return OnlineHost.failure(BackendResult.INTERNAL, "a hook broke")
		var joined := super(user_id, session, args)
		var said := on_join
		on_join = []
		for text: String in said:
			write(joined["payload"]["channel_id"], "third", "Third", {"kind": "say", "id": text.replace(" ", "-"), "text": text}, 1_000_000)
		return joined

	func list(args: Dictionary) -> Dictionary:
		lists += 1
		if sick_lists > 0:
			sick_lists -= 1
			return OnlineHost.failure(BackendResult.INTERNAL, "a hook broke")
		return super(args) if page.is_empty() else OnlineHost.success(page)

	func send(user_id: String, username: String, session: String, args: Dictionary, at: int) -> Dictionary:
		return super(user_id, username, session, args, at) if ack.is_empty() else OnlineHost.success(ack)

	func take_pushes() -> Array[Dictionary]:
		var taken := super()
		if is_mute:
			taken.clear()
		return taken


## Puts Odd in the place of the server's channels, with all they hold.
func _odd() -> Odd:
	var was := net.server._host.channels
	var odd := Odd.new()
	odd._lines = was._lines
	odd._texts = was._texts
	odd._present = was._present
	odd._last = was._last
	net.server._host.channels = odd
	return odd


# --- Coming into the room ---------------------------------------------------------------------

## A line that is said between the join and the list is in both, and says nothing of what was missed before it.
func test_a_line_said_as_one_joins_hides_no_hole() -> void:
	var odd := _odd()
	for missed: int in [0, 1, 23, 24, 25, 26, 60, 99, 100, 130]:
		ann.cut()
		for i: int in missed:
			_other("%d of %d" % [i, missed])
		odd.on_join = ["a as %d" % missed, "b as %d" % missed]
		ann.beat()
		assert_eq(ann.texts(), _room(), "%d missed" % missed)
		assert_true(ann.client.chat.is_open())
	_done()


## The same between two whole games: bob speaks while ann, slow, has joined and not asked yet.
func test_somebody_speaks_as_one_joins() -> void:
	for missed: int in [24, 26, 110]:
		ann.cut()
		for i: int in missed:
			_other("%d of %d" % [i, missed])
		ann.backend.faults.latency_min = 60
		ann.backend.faults.latency_max = 60
		ann.client.wake()
		ann.client.tick(Time.get_ticks_msec())
		var there := func() -> bool:
			return net.server._host.channels.present(HostChannels.id_of(ChatRules.room_of(id))).values().has(ann.client.session.user_id)
		_until(there, "ann has joined")
		assert_false(ann.client.chat.is_open(), "and has not the lines")
		net.at += 100
		bob.client.chat.send("as ann comes %d" % missed)
		_until(func() -> bool: return not ann.client._busy and not bob.client._busy, "both are done")
		ann.backend.faults.latency_min = 0
		ann.backend.faults.latency_max = 0
		assert_eq([ann.texts(), ann.client.chat.is_open()], [_room(), true], "%d missed" % missed)
	_done()


## Lines heard live after a join whose list never came are no ground to join on to, however many joins later.
func test_what_was_heard_before_a_list_that_failed_hides_no_hole() -> void:
	var odd := _odd()
	ann.cut()
	for i: int in 40:
		_other("first %d" % i)
	odd.sick_lists = 1
	odd.on_join = ["heard"]
	ann.beat()
	assert_eq([ann.client.chat.is_open(), ann.texts()[-1]], [false, "heard"])
	ann.cut()
	_other("then")
	ann.beat()
	assert_eq([ann.texts(), ann.client.chat.is_open()], [_room(), true])
	_done()


## A server that answers a join or a list with something else is asked again, once a beat, and the beats come sooner
## for it, further and further apart.
func test_a_room_not_given_is_asked_for_again() -> void:
	for part: String in ["sick_joins", "sick_lists"]:
		var odd := _odd()
		ann.cut()
		_other("missed by " + part.replace("_", " "))
		odd.set(part, 7)
		var waits: Array[int] = []
		for i: int in 7:
			var before := odd.joins
			ann.beat()
			assert_eq([odd.joins - before, ann.client.chat.is_open(), ann.client.is_online()], [1, false, true], "%s: one try a beat" % part)
			waits.append(roundi((ann.client._next_at - Time.get_ticks_msec()) / 1000.0))
		assert_eq(waits, [2, 4, 8, 16, 32, 45, 45] as Array[int], part)
		var asked := ann.backend._last_id
		for i: int in 50:
			ann.client.tick(Time.get_ticks_msec())
			net.pump()
		assert_eq(ann.backend._last_id, asked, "and nothing between")
		ann.beat()
		assert_eq([ann.texts(), ann.client.chat.is_open()], [_room(), true], "there it is")
		waits = [roundi((ann.client._next_at - Time.get_ticks_msec()) / 1000.0)]
		assert_true(waits[0] > 40, "and no more hurry: %d" % waits[0])
	_done()


## `changed` says when the room shuts and when it opens, whatever did it: a connection gone with nothing under way
## and in the middle of a request, a session lost with the socket still open, and a room to be come into anew.
func test_it_is_told_when_the_room_shuts_and_opens() -> void:
	var told: Array[bool] = []
	var chat := ann.client.chat
	chat.changed.connect(func() -> void: told.append(chat.is_open()))
	ann.cut()
	assert_eq([told, chat.is_open()], [[false] as Array[bool], false], "an idle connection gone")
	ann.beat()
	assert_eq(told, [false, true] as Array[bool], "and back")
	told.clear()
	var online: Array[bool] = []
	chat.changed.connect(func() -> void: online.append(ann.client.is_online()))
	# What has been told as the socket's end is, before it is opened again.
	var at_once: Array = []
	ann.backend.socket_closed.connect(func(_reason: String) -> void: at_once.append(told.duplicate()), CONNECT_ONE_SHOT)
	ann.client.refresh_log()
	ann.backend._link.close(-1)
	ann.idle()
	assert_eq(at_once, [[false]], "gone under a request, and told there and then")
	assert_eq([told, online], [[false, true] as Array[bool], [true, true] as Array[bool]], "the session going on")
	told.clear()
	assert_true(ann.backend._socket_open)
	ann.client._lose_session()
	assert_eq([told, ann.backend._socket_open], [[false] as Array[bool], true], "a session lost with the socket open")
	ann.beat()
	assert_eq(told, [false, true] as Array[bool])
	told.clear()
	chat.come_in_again()
	assert_eq(told, [false] as Array[bool], "to be come into anew")
	ann.beat()
	assert_eq(told, [false, true] as Array[bool])
	var left: Array = []
	bob.client.chat.changed.connect(func() -> void: left.append([bob.client.chat.is_open(), bob.texts().size()]))
	bob.client.leave_alliance()
	bob.idle()
	assert_eq(left, [[false, 0]], "left, and told once")
	_done()


## With the room not given, a line fails for that and no other reason, each line asks for the room once more, and
## the line can be sent again when it is there.
func test_a_line_with_the_room_not_given() -> void:
	for part: String in ["sick_joins", "sick_lists"]:
		var odd := _odd()
		ann.cut()
		odd.set(part, 2)
		ann.beat()
		var key := ann.client.chat.send("by " + part)
		ann.idle()
		assert_eq([ann.states()[-1], ann.failed[-1], _room().has("by " + part)], ["failed", OnlineChat.ERR_NOT_OPEN, false], part)
		assert_eq(odd.get(part), 0, "the second time was the line's")
		ann.client.chat.send_again(key)
		ann.idle()
		assert_eq([ann.states().max(), ann.texts(), ann.client.chat.is_open()], ["", _room(), true], part)
	_done()


## What is no line of the room is passed over, listed as it is live, and those beside it are taken.
func test_a_page_is_worth_its_good_lines() -> void:
	const WRONG := [null, true, 7, 1.5, "a text", [], {}]
	var odd := _odd()
	var good := _message("x", {"kind": "say", "id": "a", "text": "hi"})
	var bad: Array = [null, 3, {}, good.merged({"channel_id": "2...alliance:other", "message_id": "n"}, true),
		good.merged({"create_usec": 0, "message_id": "n"}, true), good.merged({"create_usec": -5, "message_id": "n"}, true),
		_message("", {"kind": "say", "id": "b", "text": "forged"}, 1_999_999_999_999),
		_message("x", {"kind": "not known yet", "id": "b"}, 1_999_999_999_999)]
	for part: String in good:
		for wrong: Variant in WRONG:
			if typeof(wrong) != typeof(good[part]):
				bad.append(good.merged({"message_id": "n"}, true).merged({part: wrong}, true))
	var joined: Dictionary = odd.newest(ann.client.chat._channel, 1)[0]
	for each: Variant in bad:
		ann.client.chat._said.resize(1)
		odd.page = {"messages": [good, each, joined]}
		ann.client.chat.come_in_again()
		ann.beat()
		assert_eq([ann.texts(), ann.client.chat.is_open()], [["joined", "hi"], true], str(each))
		if typeof(each) == TYPE_DICTIONARY:
			ann.client.chat._said.resize(1)
			if each.has("content") and Backend.is_message(each):
				ann.backend.message_received.emit(each)
				assert_eq(ann.texts(), ["joined"], "nor live: %s" % str(each))
	_done()


func test_an_answer_that_is_no_page_is_not_taken() -> void:
	var odd := _odd()
	for page: Dictionary in [{"other": 1}, {"messages": 3}, {"messages": {}}, {"messages": null}, {"messages": [3]}, {"messages": [{}, null]}]:
		odd.page = page
		ann.client.chat.come_in_again()
		ann.beat()
		assert_eq([ann.texts(), ann.client.is_online(), ann.client.chat.is_open()], [["joined"], true, false], str(page))
	odd.page = {}
	ann.beat()
	assert_eq([ann.texts(), ann.client.chat.is_open()], [["joined"], true])
	_done()


## Of a hundred lines one is bad, and none of the rest was held: what was held before them goes, though there is
## room for it, since what lies between is not known.
func test_nothing_held_is_kept_over_a_hole() -> void:
	var odd := _odd()
	bob.client.chat.send("old")
	bob.idle()
	_until(func() -> bool: return ann.texts() == ["joined", "old"], "held")
	ann.cut()
	for i: int in 150:
		_other("new %d" % i)
	var page := odd.newest(HostChannels.id_of(ChatRules.room_of(id)), 100)
	page[50] = null
	odd.page = {"messages": page}
	ann.beat()
	assert_eq([ann.texts().size(), ann.texts()[0]], [99, "new 50"])
	_done()


# --- The answer to a line -----------------------------------------------------------------------

func test_an_ack_that_is_none_is_not_taken() -> void:
	var odd := _odd()
	for ack: Dictionary in [{"other": 1}, {"message_id": 5, "create_usec": 5}, {"message_id": "m", "create_usec": "5"}, {"message_id": "m", "create_usec": 0}]:
		odd.ack = ack
		var key := ann.client.chat.send("hi")
		ann.idle()
		assert_eq([ann.states(), ann.failed[-1]], [["", "failed"], BackendResult.INTERNAL], str(ack))
		ann.client.chat.drop(key)
	odd.ack = {}
	ann.client.chat.send("hi")
	ann.idle()
	assert_eq([ann.texts(), ann.states()], [["joined", "hi"], ["", ""]])
	_done()


## The answer is enough: a line is said with no live copy of it.
func test_a_line_is_said_by_its_answer() -> void:
	_odd().is_mute = true
	ann.client.chat.send("by its answer")
	ann.idle()
	assert_eq([ann.texts(), ann.states()], [["joined", "by its answer"], ["", ""]])
	assert_eq(ann.failed, [] as Array[String])
	_done()


## An answer lost with the socket still open, and no live copy: the server says it has the line, which is as good as
## said, and the room's lines show it in its place.
func test_a_line_the_server_has_already_is_said() -> void:
	var odd := _odd()
	odd.is_mute = true
	var channel := ann.client.chat._channel
	var user := ann.client.session.user_id
	# As a try that got there would have left it.
	var key := "%s-%d" % [ann.client.chat._run_id, ann.client.chat._written + 1]
	odd.write(channel, user, "Colonist0001", {"kind": "say", "id": key, "text": "there"}, net.at)
	assert_eq(ann.client.chat.send("there"), key)
	ann.idle()
	assert_eq([ann.texts(), ann.states(), ann.failed], [["joined", "there"], ["", ""], [] as Array[String]])
	assert_eq(_room().count("there"), 1)
	_done()


## Taken out of the room with nothing said, as the server does it: the next line comes in again and is said.
func test_a_line_from_outside_the_room_comes_in_first() -> void:
	var host := net.server._host
	var channel := ann.client.chat._channel
	for session: String in host.channels.present(channel):
		host.channels.leave(session, channel)
	_other("unheard")
	ann.client.chat.send("still here")
	ann.idle()
	assert_eq([ann.texts(), ann.states().max(), ann.failed], [_room(), "", [] as Array[String]])
	assert_eq(_room(), ["joined", "unheard", "still here"])
	_done()


## Put out after the client last heard how it stands and let in by its own asking, all in one request: the same
## alliance as before, and a room the server has taken it out of.
func test_ones_own_join_comes_into_the_room() -> void:
	var host := net.server._host
	var leader := ann.client.session.user_id
	var user := bob.client.session.user_id
	var at := net.at
	host.add_before("rpc", func(_user: String, args: Dictionary, _at: int) -> Dictionary:
		if args["id"] == "alliance_join":
			host._before.erase("rpc")
			host.handle(leader, {"call": "rpc", "args": {"id": "alliance_kick", "payload": {"request_id": "meanwhile", "user_id": user}}}, at)
		return OnlineHost.success(args))
	bob.client.join_alliance(id)
	bob.idle()
	assert_eq(_room().slice(-2), ["kicked", "joined"])
	assert_eq([bob.client.chat.is_open(), bob.texts()], [true, _room()])
	_other("heard")
	ann.client.chat.send("hello")
	_until(func() -> bool: return bob.texts() == _room() and _room()[-1] == "hello", "live again")
	_done()


func test_with_no_alliance_there_is_no_chat() -> void:
	bob.client.leave_alliance()
	bob.idle()
	assert_eq([bob.client.chat.send("hi"), bob.texts(), bob.client.chat.unread(), bob.client.chat.is_open()], ["", [], 0, false])
	bob.client.chat.mark_read()
	bob.client.chat.send_again("no such")
	bob.client.chat.drop("no such")
	_done()


## A frame costs an idle chat nothing: no request is made and nothing is waited for.
func test_an_idle_chat_asks_for_nothing() -> void:
	var asked := ann.backend._last_id
	for i: int in 100:
		ann.client.tick(Time.get_ticks_msec())
		net.pump()
	assert_eq(ann.backend._last_id, asked)
	_done()


## On the fake a lost request does not close the socket: whichever of joining, listing and sending are lost, the line
## is said once.
func test_lost_requests_with_the_socket_still_open() -> void:
	var world := World.new()
	var on := Net.new()
	var backend := LocalBackend.new()
	backend.setup("", on.clock, FaultPlan.new(), world.catalog)
	backend._host = world.host
	backend._rpcs = world.rpcs
	var time := TimeSource.new()
	time.override = on.clock
	var client := OnlineClient.new()
	client.setup(backend, time, ann.path)
	var state := World.base(world.catalog, on.at - 100_000)
	client.keep_base(func() -> BaseState: return state, BattleSim.rules_stamp(world.catalog))
	client.base_events.connect(func(events: Array) -> void:
		for event: Dictionary in events:
			state.apply(event, on.at))
	var idle := func() -> void: Net.settle(backend, func() -> bool: return not client._busy)
	client.wake()
	client.tick(Time.get_ticks_msec())
	idle.call()
	client.found_alliance("The Foxes", "", true, EMBLEM)
	idle.call()
	var said := 0
	for a: int in 3:
		for b: int in 3:
			for c: int in 3:
				on.at += 100
				client.wake()
				client.tick(Time.get_ticks_msec())
				idle.call()
				client.chat.come_in_again()
				backend.faults.next = [a, b, c]
				var key := client.chat.send("line %d%d%d" % [a, b, c])
				idle.call()
				said += 1
				assert_eq(client.chat.is_open(), client.is_online(), "open with the session and no longer")
				if a > 0 and b > 0 and c > 0:
					# Three joins in a row that nobody answered: the server is gone.
					assert_eq([client.chat.lines()[-1]["state"], client.is_online()], ["failed", false], "%d %d %d" % [a, b, c])
					client.wake()
					client.tick(Time.get_ticks_msec())
					idle.call()
					client.chat.send_again(key)
					idle.call()
				assert_eq([client.chat.lines().size(), client.chat.lines()[-1]["state"], client.is_online()], [said, "", true], "%d %d %d" % [a, b, c])
	assert_eq(world.host.channels.newest(HostChannels.id_of(ChatRules.room_of(client.alliance["alliance_id"])), 100).size(), said)
	client.free()
	_done()
