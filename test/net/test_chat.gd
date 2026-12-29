extends TestCase
## An alliance's room through the host's door (docs/reference/online.md, **The chat's guards**), by the players of
## OnlineWorld: who gets in and with which guard gone, and what the server says there. The rules themselves are
## test_chat_rules.gd's, the channels behind the guards test_channels.gd's.

const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "color": 2}
const WRONG := [null, true, 7, 1.5, "", "a text", [], [1], {}, {"a": 1}]
const NOT_IN := "not_in_alliance"

var world: World
## In the alliance `id` from the start, ann its leader; and one in no alliance.
var ann: String
var bob: String
var eve: String
var id: String
var _asked: int = 0


func before_each() -> void:
	world = World.new()
	ann = world.player("ann")
	bob = world.player("bob")
	eve = world.player("eve")
	for user: String in [ann, bob, eve]:
		world.sync(user)
		_call(user, user, "open_socket", {})
	id = _found(ann, "The Foxes")
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	world.host.take_pushes()


# --- Asking ---------------------------------------------------------------------------

## A call through the door on the connection `session`: "" or what it was refused as.
func _call(user: String, session: String, call_name: String, args: Dictionary) -> String:
	var result := _result(user, session, call_name, args)
	return "" if result.ok else result.message if result.code == BackendResult.REJECTED else result.code


func _result(user: String, session: String, call_name: String, args: Dictionary) -> BackendResult:
	return BackendResult.parse(world.host.answer(JSON.stringify({"token": world.tokens[user], "call": call_name, "args": args}),
		world.at, session))


func _do(user: String, action: String, body: Dictionary = {}) -> String:
	_asked += 1
	var result := world.ask(user, "alliance_" + action, {"request_id": "chat-%d" % _asked}.merged(body))
	return "" if result.ok else result.message


func _found(user: String, name: String) -> String:
	assert_eq(_do(user, "found", {"name": name, "description": "", "open": true, "emblem": EMBLEM,
		"seq": world.stored("base", user, user)["seq"]}), "")
	return world.stored("member", user, user)["alliance_id"]


func _join(user: String, alliance: String = "", more: Dictionary = {}) -> String:
	return _call(user, user, "channel_join", {"target": ChatRules.room_of(alliance if alliance != "" else id)}.merged(more))


func _channel(alliance: String = "") -> String:
	return HostChannels.id_of(ChatRules.room_of(alliance if alliance != "" else id))


func _say(user: String, text: String = "hello", line: String = "", alliance: String = "") -> String:
	_asked += 1
	return _call(user, user, "channel_message_send", {"channel_id": _channel(alliance),
		"content": {"kind": "say", "id": line if line != "" else "line-%d" % _asked, "text": text}})


func _list(user: String, alliance: String = "") -> String:
	return _call(user, user, "channel_messages_list", {"channel_id": _channel(alliance), "limit": 100})


## What a room holds, oldest first: "name: text", or the server's "kind name by".
func _lines(alliance: String = "") -> Array:
	var lines := world.host.channels.newest(_channel(alliance), 100).map(func(line: Dictionary) -> String:
		var content: Dictionary = line["content"]
		return "%s: %s" % [line["username"], content["text"]] if content["kind"] == "say" \
			else ("%s %s %s" % [content["kind"], content["name"], content.get("by_name", "")]).strip_edges())
	lines.reverse()
	return lines


## Who the lines pushed since the last look went to.
func _heard() -> Array:
	return world.host.take_pushes().filter(func(push: Dictionary) -> bool: return push.has("session")).map(
		func(push: Dictionary) -> String: return push["session"])


func _name(user: String) -> String:
	return world.host.username_of(user)


# --- Members ------------------------------------------------------------------------------

func test_members_talk() -> void:
	assert_eq([_join(ann), _join(bob)], ["", ""])
	assert_eq(_say(ann, "  hi   all "), "")
	assert_eq(_heard(), [ann, bob])
	assert_eq(_say(bob, "Où ça ?"), "")
	assert_eq([_lines(), _list(bob)], [["joined " + _name(bob), _name(ann) + ": hi all", _name(bob) + ": Où ça ?"], ""])
	assert_eq(_say(ann, "grobnitz"), "refused_words")
	assert_eq(_say(ann, "x".repeat(21)), "bad_line")
	assert_eq(_say(ann), "")
	assert_eq(_say(ann), "too_fast")
	world.at += 10
	assert_eq(_say(ann), "")


func test_a_repeat_is_kept_once_and_anothers_id_is_no_repeat() -> void:
	_join(ann)
	_join(bob)
	assert_eq(_say(ann, "once", "same"), "")
	assert_eq(_say(ann, "once", "same"), "already_sent")
	assert_eq(_say(bob, "mine", "same"), "", "bob's is another line")
	world.at += 1000
	assert_eq(_say(ann, "once", "same"), "already_sent")
	assert_eq(_lines().slice(1), [_name(ann) + ": once", _name(bob) + ": mine"])


# --- Guards, and each one taken away --------------------------------------------------------

func test_nobody_else_gets_in() -> void:
	var other := _found(eve, "The Owls")
	_join(eve, other)
	_join(ann)
	_say(ann, "between us")
	world.host.take_pushes()
	assert_eq([_join(eve), _say(eve), _list(eve)], [NOT_IN, NOT_IN, NOT_IN], "a member of another alliance")
	assert_eq([_join(ann, other), _say(ann, "hi", "", other), _list(ann, other)], [NOT_IN, NOT_IN, NOT_IN], "either way")
	assert_eq(_do(eve, "leave"), "")
	assert_eq([_join(eve, other), _join(eve)], [NOT_IN, NOT_IN], "one in none")
	assert_eq(world.host.channels.present(_channel()), {ann: ann})
	_say(ann)
	assert_eq(_heard(), [ann])


func test_no_form_of_a_name_leads_to_another_room() -> void:
	_say(ann)
	var other := _found(eve, "The Owls")
	for target: Variant in WRONG + [id, "alliance:", "alliance:" + id + " ", "Alliance:" + id, _channel(), "world"]:
		for type: Variant in [0, 1, 2, 3]:
			assert_eq(_call(eve, eve, "channel_join", {"target": target, "type": type}), NOT_IN, "%s as %s" % [str(target), type])
	for channel: Variant in WRONG + [_channel(), "2...", id, "2.x..alliance:" + id, "2..x.alliance:" + id, "3." + id + "..", "4.a.b.",
			"2...alliance:" + other + ".", "02...alliance:" + other, "2...2...alliance:" + other]:
		assert_eq(_call(eve, eve, "channel_messages_list", {"channel_id": channel, "limit": 5}), NOT_IN, str(channel))
		assert_eq(_call(eve, eve, "channel_message_send", {"channel_id": channel, "content": {"kind": "say", "id": "a", "text": "hi"}}), NOT_IN, str(channel))
	for call_name: String in ["channel_join", "channel_message_send", "channel_messages_list"]:
		assert_eq(_call(eve, eve, call_name, {}), NOT_IN, call_name)
	assert_eq(_join(eve, other, {"type": 0}), "", "a type of 0 is a room, and theirs")


func test_without_the_guard_of_a_join_anybody_listens() -> void:
	world.host._before.erase("channel_join")
	world.host._after.erase("channel_join")
	assert_eq(_join(eve), "")
	_join(ann)
	_say(ann)
	assert_eq(_heard(), [eve, ann], "so the guard is what keeps them out")


## A member may come in, but neither unseen nor to say what is not kept.
func test_the_guard_of_a_join_says_how() -> void:
	var how := {"hidden": true, "persistence": false}
	assert_eq(_join(bob, "", how), "")
	assert_eq(_say(bob, "kept"), "")
	assert_eq(world.host.channels._present[_channel()][bob], {"user_id": bob, "persistence": true, "hidden": false})
	assert_eq(_lines()[-1], _name(bob) + ": kept")
	world.host.end_session(bob)
	_call(bob, bob, "open_socket", {})
	world.host._before.erase("channel_join")
	_join(bob, "", how)
	_say(bob, "not kept")
	assert_eq([_lines()[-1], world.host.channels._present[_channel()][bob]["hidden"]], [_name(bob) + ": kept", true], "and without it, both")


func test_without_the_guard_of_a_list_anybody_reads() -> void:
	_join(ann)
	_say(ann)
	assert_eq(_list(eve), NOT_IN)
	world.host._before.erase("channel_messages_list")
	assert_eq(_list(eve), "")


## A presence outlives a membership when nobody takes it out: then the guard of a line is all there is.
func test_without_the_guard_of_a_line_one_put_out_still_talks() -> void:
	_join(bob)
	world.rpcs.alliances.changed = Callable()
	assert_eq(_do(ann, "kick", {"user_id": bob}), "")
	assert_true(world.host.channels.present(_channel()).has(bob))
	assert_eq(_say(bob), NOT_IN)
	world.host._before.erase("channel_message_send")
	assert_eq(_say(bob), "")
	assert_eq(_call(bob, bob, "channel_message_send", {"channel_id": _channel(), "content": {"kind": "kicked", "anything": [1]}}), "",
		"and says what they like")


# --- Out of an alliance ---------------------------------------------------------------------

func test_one_put_out_hears_nothing_more() -> void:
	_call(bob, "bob's phone", "open_socket", {})
	assert_eq(_call(bob, "bob's phone", "channel_join", {"target": ChatRules.room_of(id)}), "")
	_join(bob)
	_join(ann)
	assert_eq(_do(ann, "kick", {"user_id": bob}), "")
	assert_eq(_heard(), [ann], "not even that they were")
	_say(ann, "gone?")
	assert_eq(_heard(), [ann])
	assert_eq([_join(bob), _say(bob), _list(bob)], [NOT_IN, NOT_IN, NOT_IN])
	assert_eq(_call(bob, "bob's phone", "channel_messages_list", {"channel_id": _channel(), "limit": 1}), NOT_IN)
	assert_eq(_lines(), ["joined " + _name(bob), "kicked %s %s" % [_name(bob), _name(ann)], _name(ann) + ": gone?"])
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	_say(ann, "back")
	assert_eq(_heard(), [ann, ann], "back in the alliance, they hear nothing until they join")
	assert_eq(_join(bob), "")


func test_whoever_leaves_is_out() -> void:
	_join(bob)
	_join(ann)
	assert_eq(_do(bob, "leave"), "")
	assert_eq([_heard(), _say(bob), _lines()[-1]], [[ann], NOT_IN, "left " + _name(bob)])
	assert_eq(_do(ann, "leave"), "")
	assert_eq([_list(ann), _join(ann), world.host.channels.rooms(), world.host.channels._present.size()], [NOT_IN, NOT_IN, [], 0],
		"dissolved, its room is gone")


## Dissolved with somebody still asking to come in: the news of it is taken back, whoever asked is told, and
## nothing is said to a room that is gone.
func test_dissolved_with_somebody_asking() -> void:
	assert_eq(_do(ann, "settings", {"description": "", "open": false}), "")
	_join(ann)
	assert_eq(_do(bob, "leave"), "")
	assert_eq(_do(eve, "join", {"alliance_id": id}), "")
	var told := func(user: String) -> Array: return world.stored("notices", user, user)["notices"].map(
		func(notice: Dictionary) -> String: return notice["subject"])
	assert_eq(told.call(ann), ["asked"])
	world.host.take_pushes()
	assert_eq(_do(ann, "leave"), "")
	assert_eq([told.call(ann), told.call(eve)], [[], ["dissolved"]])
	assert_eq(world.host.take_pushes().map(func(push: Dictionary) -> Array: return [push.get("user_id"), push["notice"]["subject"]]),
		[[eve, "dissolved"]], "and no line")
	assert_eq([world.host.channels.rooms().size(), world.host.channels._present.size()], [0, 0])
	assert_eq([_list(ann), _join(ann), _join(eve)], [NOT_IN, NOT_IN, NOT_IN])


## A join and a kick at once, on a server that runs both: whichever is stored first, nobody stays who is no member.
## The kick here falls between the hook that lets the join in and the join.
func test_a_kick_and_a_join_at_once() -> void:
	var guard: Callable = world.host._before["channel_join"]
	var there := world
	var kick := {"token": world.tokens[ann], "call": "rpc", "args": {"id": "alliance_kick", "payload": {"request_id": "race", "user_id": bob}}}
	world.host.add_before("channel_join", func(user: String, args: Dictionary, at: int) -> Dictionary:
		var given: Dictionary = guard.call(user, args, at)
		there.host.handle(there.host.user_of(kick["token"], at), kick, at)
		return given)
	assert_eq(_join(bob), "", "let in, being a member as it was asked")
	assert_eq(world.stored("member", bob, bob)["alliance_id"], "", "and put out meanwhile")
	assert_eq(world.host.channels.present(_channel()), {}, "so out of the room again")
	# The same with nothing behind the join: the guard before it alone is not enough.
	world.host.add_before("channel_join", guard)
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	kick["args"]["payload"]["request_id"] = "race again"
	world.host._after.erase("channel_join")
	world.host.add_before("channel_join", func(user: String, args: Dictionary, at: int) -> Dictionary:
		var given: Dictionary = guard.call(user, args, at)
		there.host.handle(there.host.user_of(kick["token"], at), kick, at)
		return given)
	_join(bob)
	assert_eq(world.host.channels.present(_channel()), {bob: bob})
	# The hooks hold the world, which holds them.
	world.host._before.clear()


# --- The server's lines ---------------------------------------------------------------------

func test_the_server_tells_of_what_happens() -> void:
	assert_eq(_do(ann, "settings", {"description": "", "open": false}), "")
	assert_eq(_do(eve, "join", {"alliance_id": id}), "")
	assert_eq(_do(ann, "accept", {"user_id": eve}), "")
	for step: Array in [[ann, bob, 1], [ann, bob, 1], [ann, bob, 2], [ann, eve, 1], [ann, eve, 0]]:
		assert_eq(_do(step[0], "set_role", {"user_id": step[1], "role": step[2]}), "")
	assert_eq(_do(ann, "leave"), "")
	assert_eq(_lines(), ["joined " + _name(bob), "joined %s %s" % [_name(eve), _name(ann)], "promoted %s %s" % [_name(bob), _name(ann)],
		"promoted %s %s" % [_name(eve), _name(ann)], "leader %s %s" % [_name(eve), _name(ann)], "left " + _name(ann)],
		"asking, a demotion, the settings and what changed nothing are not told")
	for line: Dictionary in world.host.channels.newest(_channel(), 100):
		assert_eq([line["sender_id"], line["username"]], ["", ""])


func test_a_deed_asked_for_twice_is_told_once() -> void:
	var body := {"request_id": "once", "user_id": bob, "role": 1}
	for i: int in 2:
		assert_true(world.ask(ann, "alliance_set_role", body).ok)
	assert_eq(_lines().size(), 2)


## Whatever a player sends, the line is theirs: no way in gives them the server's sender or one of its kinds.
func test_no_player_speaks_as_the_server() -> void:
	_join(bob)
	var before := _lines().size()
	for more: Dictionary in [{"sender_id": ""}, {"username": ""}, {"user_id": ""}, {"channel_id": _channel(), "message": {"sender_id": ""}}]:
		_asked += 1
		world.at += 10
		var args := {"channel_id": _channel(), "content": {"kind": "say", "id": "f-%d" % _asked, "text": "hi"}.merged(more)}.merged(more)
		assert_eq(_call(bob, bob, "channel_message_send", args), "")
	for line: Dictionary in world.host.channels.newest(_channel(), 4):
		assert_eq([line["sender_id"], line["username"], (line["content"] as Dictionary).keys()], [bob, _name(bob), ["kind", "id", "text"]])
	for kind: String in ChatRules.SERVER_KINDS:
		assert_eq(_call(bob, bob, "channel_message_send", {"channel_id": _channel(), "content": {"kind": kind, "id": "a", "text": "a",
			"user_id": ann, "name": "Ann"}}), "bad_line")
	for session: String in ["", "no such", ann + " "]:
		assert_eq(_call(bob, session, "channel_message_send", {"channel_id": _channel(), "content": {}}), BackendResult.OFFLINE)
	assert_eq(_lines().size(), before + 4)


func test_nothing_malformed_gets_through() -> void:
	_join(bob)
	var before := _lines().size()
	for wrong: Variant in WRONG:
		assert_eq(_call(bob, bob, "channel_message_send", {"channel_id": _channel(), "content": wrong}), "bad_line", str(wrong))
		for part: String in ["kind", "id", "text"]:
			var content := {"kind": "say", "id": "a", "text": "hi"}
			if typeof(wrong) != TYPE_STRING or part == "kind":
				content[part] = wrong
				assert_eq(_call(bob, bob, "channel_message_send", {"channel_id": _channel(), "content": content}), "bad_line", part)
		if typeof(wrong) != TYPE_INT:
			assert_eq(_call(bob, bob, "channel_messages_list", {"channel_id": _channel(), "limit": wrong}), BackendResult.INVALID, str(wrong))
	assert_eq(_lines().size(), before)


## A server with no online rules has no alliances, and no way into a room.
func test_without_rules_there_is_no_room() -> void:
	world.catalog.online.clear()
	for call_name: String in ["channel_join", "channel_message_send", "channel_messages_list"]:
		assert_eq(_call(ann, ann, call_name, {"target": ChatRules.room_of(id), "channel_id": _channel()}), AttackRules.ERR_NO_RULES)


# --- Simulated members ------------------------------------------------------------------------

## Another world, with simulated players, and ann in the first of her simulated alliances that is open and has
## room; its id.
func _join_simulated(at: int = World.START) -> String:
	world = World.new()
	world.at = at
	world.fill()
	ann = world.player("ann")
	world.sync(ann)
	_call(ann, ann, "open_socket", {})
	var found: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"].filter(
		func(alliance: Dictionary) -> bool: return alliance["open"] and int(alliance["members"]) < int(alliance["max_members"]))
	assert_eq(_do(ann, "join", {"alliance_id": found[0]["alliance_id"]}), "")
	return found[0]["alliance_id"]


## What simulated members have said in a room, oldest first, as "time text".
func _talk(alliance: String) -> Array:
	var lines := world.host.channels.newest(_channel(alliance), 100).filter(func(line: Dictionary) -> bool:
		return SimulatedWorld.is_simulated({"user_id": line["sender_id"]}))
	lines.reverse()
	return lines.map(func(line: Dictionary) -> String: return "%d %s" % [line["create_usec"], line["content"]["text"]])


func _tidy() -> void:
	world._simulated.tidy(world.host.storage, world.rpcs)


func test_simulated_members_talk_and_the_same_however_often_asked() -> void:
	var alliance := _join_simulated(1_200_000)
	var before := _talk(alliance)
	assert_true(before.size() > 2, "%d lines before ann came" % before.size())
	assert_eq(_lines(alliance)[-1], "joined " + _name(ann), "and she came after them")
	var file := world.host.to_text()
	world.at += 3600
	world.sync(ann)
	var once := _talk(alliance)
	assert_true(once.size() > before.size())
	var again := OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
	var tokens := world.host._tokens
	world.host = again
	world.rpcs = OnlineRpcs.new(again, world.catalog)
	world.fill()
	again._tokens = tokens
	world.at -= 3600
	for i: int in 12:
		world.at += 300
		world.sync(ann)
	assert_eq(_talk(alliance), once, "asked twelve times as when asked once")
	for i: int in range(1, once.size()):
		assert_true((once[i - 1] as String).to_int() < (once[i] as String).to_int())
		assert_true((once[i - 1] as String).get_slice(" ", 1) != "", "in order")


func test_simulated_talk_after_a_long_absence_is_short() -> void:
	var alliance := _join_simulated()
	var before := _talk(alliance).size()
	world.at += 30 * 86400
	world.sync(ann)
	var after := _talk(alliance)
	assert_true(after.size() - before <= SimulatedChat.SLOTS_BACK and after.size() > before, "%d lines" % (after.size() - before))
	for line: String in after.slice(before):
		assert_true(line.to_int() > (world.at - (SimulatedChat.SLOTS_BACK + 1) * SimulatedChat.SLOT_SECONDS) * 1_000_000)


## Live, and to the player in the room alone.
func test_simulated_talk_arrives_live() -> void:
	var alliance := _join_simulated()
	assert_eq(_join(ann, alliance), "")
	world.host.take_pushes()
	world.at += 7200
	world.sync(ann)
	var heard := _heard()
	assert_true(heard.size() > 0 and heard.all(func(session: String) -> bool: return session == ann))


## However many alliances an account goes through, the file has the room of the one it is in and no other, and a
## room of an alliance it only asked to join is never made.
func test_one_account_keeps_one_room() -> void:
	var first := _join_simulated()
	_tidy()
	assert_eq(world.host.channels.rooms(), [_channel(first)] as Array[String])
	assert_eq(_do(ann, "leave"), "")
	_tidy()
	assert_eq(world.host.channels.rooms(), [] as Array[String], "left to simulated players, it is let go of")
	for object: Dictionary in world.host.storage.all("alliance"):
		if not object["value"]["open"]:
			_do(ann, "join", {"alliance_id": object["key"]})
	assert_eq(world.host.channels.rooms(), [] as Array[String], "asked, and not in it")
	var led_on := 0
	for i: int in 3:
		for res: String in world.catalog.resources:
			world.bases[ann].resources[res] = world.bases[ann].capacity(res)
		world.sync(ann)
		var led := _found(ann, "Owls %d" % i)
		var member := AllianceRules.new_member(SimulatedWorld.id_of(ann, 59 - i))
		if world.stored("member", member["user_id"], member["user_id"]).get("alliance_id", "") != "":
			_do(ann, "leave")
			continue
		world.rpcs._objects.begin(world.at)
		world.rpcs.alliances.store(AllianceRules.enter(world.catalog, world.rpcs.alliances.alliance_of(led), member,
			world.rpcs.alliances.card_of(member["user_id"]), [], world.at), world.at, member["user_id"])
		assert_eq([_do(ann, "set_role", {"user_id": member["user_id"], "role": 1}), _do(ann, "set_role", {"user_id": member["user_id"], "role": 0}),
			_do(ann, "leave")], ["", "", ""])
		_tidy()
		assert_eq(world.host.channels.rooms(), [] as Array[String], "led, passed on and left")
		led_on += 1
	assert_true(led_on > 0, "at least once")


func test_what_simulated_players_say() -> void:
	var shipped := Catalog.load_default()
	for text: String in SimulatedChat.LINES:
		assert_eq(ChatRules.check_text(shipped, text), "", text)
		assert_false(text.contains("%"), text)
	assert_true(SimulatedChat.LINES.size() % SimulatedChat.STEP != 0)


# --- Bounds ---------------------------------------------------------------------------------

## The longest line there can be crosses a socket's limit whatever is in it, and a full room of them stays small.
func test_the_longest_lines() -> void:
	var shipped := Catalog.load_default()
	for character: String in ["€", "\\", "\"", "é"]:
		var text := character.repeat(int(shipped.online["chat"]["line_max"]))
		var said := ChatRules.said(shipped, {"kind": "say", "id": "x".repeat(ChatRules.ID_MAX), "text": text})
		assert_eq(said["error"], "", character)
		# As the real server's client sends it: the content a text inside the message.
		var message := JSON.stringify({"cid": "x".repeat(10), "channel_message_send": {"channel_id": _channel(),
			"content": JSON.stringify(said["content"])}})
		assert_true(message.to_utf8_buffer().size() < Backend.MAX_SOCKET_BYTES, "%d bytes" % message.to_utf8_buffer().size())
		for i: int in OnlineApi.CHAT_KEPT + 1:
			world.host.channels.write("2..." + character, ann, "😀".repeat(Backend.TEXT_MAX), said["content"], world.at)
	# What the server says of two players with the longest names there can be.
	var told := ChatRules.server_line({"kind": "promoted", "user_id": ann, "by": bob}, "😀".repeat(Backend.TEXT_MAX), "😀".repeat(Backend.TEXT_MAX))
	for i: int in OnlineApi.CHAT_KEPT:
		world.host.channels.write("2...told", "", "", told, world.at)
	# And of a gift with one of every unit.
	var units := {}
	for unit: String in shipped.unit_types():
		units[unit] = 25
	var gave := told.merged({"kind": ChatRules.GAVE, "asked_at": 2_000_000_000, "units": units}, true)
	world.host.channels.write("2...gave", "", "", gave, world.at)
	assert_true(JSON.stringify(world.host.channels.newest("2...gave", 1)).to_utf8_buffer().size() < Backend.MAX_SOCKET_BYTES)
	for room: String in world.host.channels.rooms():
		var bytes := JSON.stringify(world.host.channels.newest(room, 100)).to_utf8_buffer().size()
		assert_true(bytes < 150_000, "%d bytes" % bytes)
