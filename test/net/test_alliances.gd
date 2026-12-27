extends TestCase
## The alliances' functions through the host's door (docs/reference/online.md, **The RPCs**), by the players of
## OnlineWorld and, where it says so, among simulated ones. The rules themselves are
## test_alliance_rules.gd's.

const World := preload("res://test/support/online_world.gd")
const EMBLEM := {"shape": 1, "colour": 2}

var world: World
var _asked: int = 0


func before_each() -> void:
	world = World.new()


## A changing call of a user's: "" or the refusal's code.
func _do(user: String, action: String, body: Dictionary = {}, request: String = "") -> String:
	var result := _ask(user, action, body, request)
	return "" if result.ok else result.message if result.code == BackendResult.REJECTED else result.code


func _ask(user: String, action: String, body: Dictionary = {}, request: String = "") -> BackendResult:
	_asked += 1
	var whole := {"request_id": request if request != "" else "alliance-%d" % _asked}.merged(body)
	return world.ask(user, "alliance_" + action, whole)


func _found(user: String, name: String = "The Foxes", open: bool = false) -> String:
	var result := _ask(user, "found", _wanted(user, name, open))
	return result.payload["alliance"]["alliance_id"] if result.ok else result.message


## What founding takes, of the base as the server has it.
func _wanted(user: String, name: String = "The Foxes", open: bool = false) -> Dictionary:
	return {"name": name, "description": "", "open": open, "emblem": EMBLEM, "seq": world.stored("base", user, user)["seq"]}


## What holds between the alliances, their names, their members and the cards, whatever has been done.
func _check_whole() -> void:
	var seen := {}
	for object: Dictionary in world.host.storage.all("alliance"):
		var alliance: Dictionary = object["value"]
		assert_eq(world.stored("alliance_name", AllianceRules.folded(alliance["name"]), ""), {"alliance_id": alliance["alliance_id"]})
		for entry: Dictionary in alliance["members"]:
			assert_false(seen.has(entry["user_id"]), "one alliance a player")
			seen[entry["user_id"]] = alliance["alliance_id"]
			assert_eq(world.stored("player", entry["user_id"], entry["user_id"])["alliance"]["id"], alliance["alliance_id"])
	assert_eq(world.host.storage.all("alliance_name").size(), world.host.storage.all("alliance").size(), "no name of nobody's")
	for object: Dictionary in world.host.storage.all("member"):
		assert_eq(object["value"]["alliance_id"], seen.get(object["key"], ""), "a member is in the roster")


func _view(user: String, id: String) -> Dictionary:
	return world.ask(user, "alliance_get", {"alliance_id": id}).payload.get("view", {})


func _roles(id: String) -> Dictionary:
	var roles := {}
	for entry: Dictionary in world.stored("alliance", id, "").get("members", []):
		roles[entry["user_id"]] = entry["role"]
	return roles


## What a user has been told, oldest first, and let go of.
func _told(user: String) -> Array:
	var ask := func(call: String, args: Dictionary) -> Dictionary:
		return BackendResult.parse(world.host.answer(JSON.stringify({"token": world.tokens[user], "call": call, "args": args}), world.at)).payload
	var page: Dictionary = ask.call("list_notifications", {"limit": 100, "cursor": ""})
	ask.call("delete_notifications", {"ids": page["notifications"].map(func(notice: Dictionary) -> String: return notice["id"])})
	return page["notifications"].map(func(notice: Dictionary) -> String: return notice["subject"])


# --- The calls ----------------------------------------------------------------------

func test_founding_charges_the_base_once() -> void:
	var ann := world.player("ann")
	world.sync(ann)
	var metal := world.bases[ann].resources["metal"]
	var wanted := _wanted(ann)
	var first := _ask(ann, "found", wanted, "once")
	assert_true(first.ok, first.message)
	assert_eq(first.payload["events"].size(), 1)
	assert_eq(_ask(ann, "found", wanted, "once").payload, first.payload, "asked again, the same answer")
	assert_eq(world.stored("base", ann, ann)["resources"]["metal"], metal - 100, "and charged once")
	assert_eq(world.sync(ann)["status"], OnlineApi.OK)
	assert_eq([world.bases[ann].resources["metal"], world.bases[ann].online_seq], [metal - 100, 1])
	var standing := world.ask(ann, "base_sync", world.sync_body(ann)).payload
	assert_eq([standing["alliance"]["name"], standing["alliance"]["role"], standing["player"]["alliance"]["name"]], ["The Foxes", 0, "The Foxes"])
	assert_eq(_do(ann, "found", wanted), AllianceRules.ERR_IN_ALLIANCE)


## The same request again once the host no longer keeps its answer, the alliance gone on without its founder, or
## gone: refused, and nothing written over, made or charged.
func test_a_founding_repeated_late_founds_nothing() -> void:
	for how: String in ["passed on", "dissolved"]:
		world = World.new()
		var ann := world.player("ann")
		var bob := world.player("bob")
		for user: String in [ann, bob]:
			world.sync(user)
		var wanted := _wanted(ann, "The Foxes", true)
		var id: String = _ask(ann, "found", wanted, "the one").payload["alliance"]["alliance_id"]
		world.sync(ann)
		if how == "passed on":
			assert_eq(_do(bob, "join", {"alliance_id": id}), "")
			for role: int in [1, 0]:
				assert_eq(_do(ann, "set_role", {"user_id": bob, "role": role}), "")
		assert_eq(_do(ann, "leave"), "")
		for i: int in OnlineHost.ANSWERS_KEPT + 1:
			world.ask(ann, "targets_find", {"request_id": "other-%d" % i, "refresh": false})
		var before := world.host.to_text()
		assert_eq(_do(ann, "found", wanted, "the one"), AllianceRules.ERR_MOVED_ON, how)
		assert_eq([world.stored("base", ann, ann)["seq"], world.stored("member", ann, ann)["alliance_id"]], [1, ""])
		if how == "passed on":
			assert_eq(_do(ann, "found", _wanted(ann, "The Owls"), "the one more"), "", "another request founds another")
			assert_eq(_do(ann, "leave"), "")
			for i: int in OnlineHost.ANSWERS_KEPT + 1:
				world.ask(ann, "targets_find", {"request_id": "more-%d" % i, "refresh": false})
			assert_eq(_do(ann, "found", _wanted(ann, "The Bears"), "the one"), AllianceRules.ERR_EXISTS,
				"nor the old id with a base of now")
			assert_eq(_roles(id), {bob: 0})
			assert_eq(_do(bob, "settings", {"description": "", "open": true}), "", "its leader leads it")
		assert_true(before != "")
		_check_whole()


func test_a_new_base_keeps_the_alliance_and_not_the_charge() -> void:
	# What the record says of a take-over: the alliance stays, and the base before the charge is back.
	var ann := world.player("ann")
	world.sync(ann)
	var before := BaseState.from_dict(world.catalog, world.bases[ann].to_dict())
	var id := _found(ann)
	world.sync(ann)
	world.bases[ann] = before
	assert_eq(world.sync(ann, {"take_over": true})["status"], "never in step")
	assert_eq(world.sync(ann)["status"], OnlineApi.OK)
	assert_eq(world.stored("base", ann, ann)["resources"]["metal"], before.resources["metal"])
	assert_eq([_roles(id), world.stored("player", ann, ann)["alliance"]["id"]], [{ann: 0}, id])


func test_every_call_and_its_refusals() -> void:
	var users: Array[String] = []
	for name: String in ["ann", "bob", "cid"]:
		users.append(world.player(name))
	var ann := users[0]
	var bob := users[1]
	var cid := users[2]
	var id := _found(ann)
	assert_eq(_found(bob, "the foxes"), AllianceRules.ERR_NAME_TAKEN)
	assert_eq(_found(bob, "x"), AllianceRules.ERR_BAD_NAME)
	assert_eq(_do(bob, "join", {"alliance_id": "nobody's"}), AllianceRules.ERR_NO_ALLIANCE)
	assert_eq(world.ask(bob, "alliance_get", {"alliance_id": "nobody's"}).message, AllianceRules.ERR_NO_ALLIANCE)
	for action: String in ["leave", "settings", "accept", "decline", "kick", "set_role"]:
		assert_eq(_do(bob, action, {"user_id": cid, "role": 1, "description": "", "open": true}), AllianceRules.ERR_NOT_MEMBER, action)
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	assert_eq(_told(ann), ["asked"])
	assert_eq(world.ask(bob, "base_sync", world.sync_body(bob)).payload["alliance_requests"], [id])
	assert_eq(_do(bob, "cancel", {"alliance_id": id}), "")
	assert_eq(_do(bob, "cancel", {"alliance_id": id}), AllianceRules.ERR_NO_REQUEST)
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	assert_eq(_do(ann, "decline", {"user_id": bob}), "")
	assert_eq(_told(bob), ["declined"])
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	assert_eq(_do(ann, "accept", {"user_id": bob}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bob, "role": 1}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bob, "role": 2}), "")
	assert_eq(_do(ann, "settings", {"description": "Open now", "open": true}), "")
	assert_eq(_do(cid, "join", {"alliance_id": id}), "")
	assert_eq(_roles(id), {ann: 0, bob: 2, cid: 2})
	assert_eq(_do(ann, "kick", {"user_id": cid}), "")
	assert_eq(_do(cid, "settings", {"description": "", "open": true}), AllianceRules.ERR_NOT_MEMBER, "out is out")
	assert_eq(_do(ann, "set_role", {"user_id": bob, "role": 1}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bob, "role": 0}), "")
	assert_eq(_told(bob), ["accepted", "demoted", "promoted", "leader"], "in order, and nothing that is said again later")
	assert_eq(_told(bob), [], "and let go of")
	assert_eq(_told(cid), ["kicked"])
	assert_eq(_do(bob, "leave"), AllianceRules.ERR_LAST_LEADER)
	assert_eq(_do(ann, "leave"), "")
	assert_eq(_do(bob, "leave"), "")
	assert_eq([world.stored("alliance", id, ""), world.host.storage.all("alliance_name").size()], [{}, 0])
	assert_false(world.stored("player", bob, bob).has("alliance"))


func test_a_search() -> void:
	var ann := world.player("ann")
	for i: int in 23:
		var user := world.player("p%02d" % i)
		assert_true(_found(user, "%s %02d" % ["Fox" if i % 2 == 0 else "Owl", i]).length() == 32)
	var first := world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload
	assert_eq([first["alliances"].size(), first["alliances"][0]["name"]], [20, "Fox 00"])
	var second := world.ask(ann, "alliance_search", {"name": "", "cursor": first["cursor"]}).payload
	assert_eq([second["alliances"].size(), second["cursor"], second["alliances"][-1]["name"]], [3, "", "Owl 21"])
	var foxes := world.ask(ann, "alliance_search", {"name": " fOX ", "cursor": ""}).payload
	assert_eq([foxes["alliances"].size(), foxes["cursor"]], [12, ""])
	assert_eq(world.ask(ann, "alliance_search", {"name": "%", "cursor": ""}).payload["alliances"], [], "no character is a sign")


func test_requests_are_for_those_who_answer_them() -> void:
	var ann := world.player("ann")
	var bob := world.player("bob")
	var cid := world.player("cid")
	var id := _found(ann)
	_do(bob, "join", {"alliance_id": id})
	assert_eq(_view(ann, id)["asking"].map(func(entry: Dictionary) -> String: return entry["user_id"]), [bob])
	for other: String in [bob, cid]:
		assert_eq([_view(other, id)["asking"], _view(other, id)["roster"].size()], [[], 1])
	_do(ann, "accept", {"user_id": bob})
	_do(cid, "join", {"alliance_id": id})
	assert_eq(_view(bob, id)["asking"], [], "nor for a plain member")
	for collection: String in ["alliance", "alliance_name", "member", "notices", "alliance_bots"]:
		for owner: String in ["", ann, bob]:
			var ids := [{"collection": collection, "key": id if owner == "" else owner, "user_id": owner}]
			var read := world.host.handle(bob, {"call": "read_objects", "args": {"ids": ids}}, world.at)
			assert_eq(read["payload"]["objects"], [], "%s of '%s' is nobody's to read" % [collection, owner])
		var write := world.host.handle(bob, {"call": "write_objects", "args": {"objects": [{"collection": collection, "key": bob, "value": {}}]}}, world.at)
		assert_eq(write["code"], BackendResult.DENIED, collection)


func test_junk_in_every_argument() -> void:
	var ann := world.player("ann")
	var id := _found(ann)
	var good := {"request_id": "r", "seq": 1, "name": "Another", "description": "", "open": true, "emblem": EMBLEM, "alliance_id": id,
		"user_id": ann, "role": 1, "cursor": ""}
	var needs := {"found": ["request_id", "name", "description", "open", "emblem", "seq"], "search": ["name", "cursor"], "get": ["alliance_id"],
		"join": ["request_id", "alliance_id"], "cancel": ["request_id", "alliance_id"], "leave": ["request_id"],
		"accept": ["request_id", "user_id"], "decline": ["request_id", "user_id"], "kick": ["request_id", "user_id"],
		"set_role": ["request_id", "user_id", "role"], "settings": ["request_id", "description", "open"]}
	var before := JSON.stringify(world.stored("alliance", id, ""))
	for action: String in needs:
		for part: String in needs[action]:
			for junk: Variant in [null, true, 7, 1.5, "a\nb", "", "x".repeat(200), [], [1], {}, {"a": {}}]:
				if typeof(junk) == typeof(good[part]):
					continue
				var body := good.duplicate()
				body["request_id"] = "junk-%d" % _asked
				_asked += 1
				body[part] = junk
				var result := world.ask(ann, "alliance_" + action, body)
				assert_eq(result.code, BackendResult.INVALID, "%s: %s as %s" % [action, part, str(junk).left(20)])
	for text: String in ["a\nb", "", "x".repeat(200)]:
		for call: Array in [["get", {"alliance_id": text}], ["kick", {"user_id": text}], ["join", {"alliance_id": text}]]:
			assert_eq(_do(ann, call[0], call[1]), BackendResult.INVALID)
	assert_eq(_do(ann, "settings", {"description": "x".repeat(200_000), "open": true}), AllianceRules.ERR_BAD_TEXT)
	assert_eq(JSON.stringify(world.stored("alliance", id, "")), before)


## Two requests that have read the same objects before either stores: what two servers, or two of its functions
## at once, would do. Only one of them is stored.
func test_races_have_one_winner() -> void:
	var users: Array[String] = []
	for name: String in ["ann", "bob", "cid", "dan", "eve", "fay"]:
		users.append(world.player(name))
	var ann := users[0]
	var id := _found(ann, "The Foxes", true)
	var other := _found(users[5], "The Owls", true)
	for user: String in users.slice(1, 4):
		assert_eq(_do(user, "join", {"alliance_id": id}), "")
	var gus := world.player("gus")
	var eve := users[4]
	var bob := users[1]
	var join := func(rpcs: AllianceRpcs, user: String, to: String) -> Dictionary:
		var member := rpcs.member_of(user)
		return AllianceRules.join(world.catalog, rpcs.objects().read("base", user, user), rpcs.alliance_of(to), member, rpcs.card_of(user),
			rpcs.asked_by(member), world.at)
	var leave := func(rpcs: AllianceRpcs, user: String) -> Dictionary:
		return AllianceRules.leave(rpcs.alliance_of(id), rpcs.member_of(user), rpcs.card_of(user), [])
	var kick := func(rpcs: AllianceRpcs, user: String) -> Dictionary:
		return AllianceRules.kick(ann, rpcs.alliance_of(id), rpcs.member_of(user), rpcs.card_of(user))
	var demote := func(rpcs: AllianceRpcs, user: String) -> Dictionary: return AllianceRules.set_role(ann, rpcs.alliance_of(id), user, 2)
	# One who asks and an officer, beside the rest.
	var hal := world.player("hal")
	_do(ann, "set_role", {"user_id": bob, "role": 1})
	_do(ann, "settings", {"description": "", "open": false})
	assert_eq(_do(hal, "join", {"alliance_id": id}), "")
	_do(ann, "settings", {"description": "", "open": true})
	var accept := func(rpcs: AllianceRpcs, user: String) -> Dictionary:
		var member := rpcs.member_of(user)
		return AllianceRules.accept(world.catalog, ann, rpcs.alliance_of(id), member, rpcs.card_of(user), rpcs.asked_by(member), world.at)
	var pass_on := func(rpcs: AllianceRpcs, user: String) -> Dictionary: return AllianceRules.set_role(ann, rpcs.alliance_of(id), user, 0)
	var races := {
		"two for the last place": [join.bind(eve, id), join.bind(gus, id)],
		"one player into two": [join.bind(eve, id), join.bind(eve, other)],
		"a leave and a demotion": [leave.bind(bob), demote.bind(bob)],
		"a kick and a leave": [kick.bind(bob), leave.bind(bob)],
		"a join and a kick": [join.bind(eve, id), kick.bind(bob)],
		"a request accepted and a leave": [accept.bind(hal), leave.bind(bob)],
		"the lead passed and a leave": [pass_on.bind(bob), leave.bind(bob)],
	}
	var file := world.host.to_text()
	for race: String in races:
		for order: int in 2:
			var host := OnlineHost.from_dict(Backend.read_json(file, Backend.MAX_HOST_DEPTH))
			var first := AllianceRpcs.new(host, world.catalog, OnlineObjects.new(host.storage))
			var second := AllianceRpcs.new(host, world.catalog, OnlineObjects.new(host.storage))
			var a: Dictionary = (races[race][order] as Callable).call(first)
			var b: Dictionary = (races[race][1 - order] as Callable).call(second)
			assert_eq([a["error"], b["error"]], ["", ""], race + ": each may, by what it read")
			assert_eq(first.store(a, world.at), "", race)
			assert_eq(second.store(b, world.at), BackendResult.CONFLICT, race)
			var members: Array = host.storage.find("alliance", id, "")["value"]["members"]
			assert_true(members.size() <= 5, race)
			var places := 0
			for alliance: Dictionary in host.storage.all("alliance"):
				places += alliance["value"]["members"].filter(func(entry: Dictionary) -> bool: return entry["user_id"] == eve).size()
			assert_true(places <= 1, race)
			assert_eq(members.filter(func(entry: Dictionary) -> bool: return entry["role"] == AllianceRules.LEADER).size(), 1, race)


## The host made anew from its file between any two steps goes on as if it had not been.
func test_a_host_from_its_file_between_any_two_steps() -> void:
	var texts: Array[String] = []
	for reload: bool in [false, true]:
		world = World.new()
		_asked = 0
		var ann := world.player("ann")
		var bob := world.player("bob")
		var id := _found(ann)
		var steps := [[bob, "join", {"alliance_id": id}], [ann, "accept", {"user_id": bob}], [ann, "set_role", {"user_id": bob, "role": 1}],
			[ann, "set_role", {"user_id": bob, "role": 0}], [bob, "kick", {"user_id": ann}], [ann, "join", {"alliance_id": id}],
			[bob, "settings", {"description": "x", "open": true}], [bob, "decline", {"user_id": ann}], [bob, "leave", {}]]
		for step: Array in steps:
			if reload:
				var host := OnlineHost.from_dict(Backend.read_json(world.host.to_text(), Backend.MAX_HOST_DEPTH))
				host._tokens = world.host._tokens
				world.host = host
				world.rpcs = OnlineRpcs.new(host, world.catalog)
			assert_eq(_do(step[0], step[1], step[2]), "", str(step))
		texts.append(world.host.to_text())
	assert_eq(texts[1], texts[0])


func test_an_attack_moves_the_alliances_points() -> void:
	var ann := world.player("ann")
	var bob := world.player("bob")
	var id := _found(ann, "The Foxes", true)
	_do(bob, "join", {"alliance_id": id})
	for user: String in [ann, bob]:
		world.sync(user)
		world.set_guard(user, {"shield_until": 0, "last_seen": 0})
	world.at += 1000
	assert_eq(world.stored("alliance", id, "")["points"], 1000)
	var cid := world.player("cid")
	world.set_guard(cid, {"shield_until": 0, "last_seen": 0})
	var ticket := world.begin(ann, cid)
	assert_true(ticket.ok, ticket.message)
	var settled := world.submit(ann, ticket.payload, world.fight(ticket.payload))
	assert_true(settled.ok, settled.message)
	var moved: int = settled.payload["outcome"]["points"]
	assert_true(moved != 0)
	assert_eq(world.stored("alliance", id, "")["points"], 1000 + moved)
	# Two of one alliance: what one wins the other loses, in the one object.
	world.sync(ann)
	world.bases[ann].army["melee"] = 10
	world.sync(ann)
	world.at += 1000
	world.set_guard(bob, {"shield_until": 0, "last_seen": 0})
	ticket = world.begin(ann, bob)
	assert_true(ticket.ok, ticket.message)
	assert_true(world.submit(ann, ticket.payload, world.fight(ticket.payload)).ok)
	assert_eq(world.stored("alliance", id, "")["points"], 1000 + moved)
	for entry: Dictionary in world.stored("alliance", id, "")["members"]:
		assert_eq(entry["points"], world.stored("player", entry["user_id"], entry["user_id"])["points"])


## One player's asking and thinking better of it, however often, leaves the news of others where it is.
func test_nobody_pushes_out_the_news_of_others() -> void:
	var ann := world.player("ann")
	var bob := world.player("bob")
	var cid := world.player("cid")
	var id := _found(ann, "The Foxes", true)
	assert_eq(_do(bob, "join", {"alliance_id": id}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bob, "role": 1}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bob, "role": 0}), "")
	assert_eq(_do(bob, "settings", {"description": "", "open": false}), "")
	for i: int in OnlineHost.NOTICES_KEPT + 10:
		assert_eq(_do(cid, "join", {"alliance_id": id}), "")
		if i < OnlineHost.NOTICES_KEPT + 9:
			assert_eq(_do(cid, "cancel", {"alliance_id": id}), "")
	assert_eq(_told(bob), ["promoted", "leader", "asked"], "asked once, as it stands")
	assert_eq(_told(ann), ["asked"], "an officer too")
	assert_eq(_do(cid, "cancel", {"alliance_id": id}), "")
	assert_eq(_do(cid, "join", {"alliance_id": id}), "")
	assert_eq(_do(cid, "cancel", {"alliance_id": id}), "")
	assert_eq(_told(bob), [], "and nothing of a request taken back")
	for answer: String in ["accept", "decline"]:
		_do(cid, "join", {"alliance_id": id})
		assert_eq(_do(bob, answer, {"user_id": cid}), "")
		assert_eq([_told(ann), _told(bob)], [[], []], "nor of one answered: " + answer)
		if answer == "accept":
			_do(bob, "kick", {"user_id": cid})
	assert_eq(_told(cid), ["accepted", "kicked", "declined"])
	# Nor of one that ends with the alliance.
	var dan := world.player("dan")
	assert_eq(_do(cid, "join", {"alliance_id": _found(dan, "The Owls")}), "")
	assert_eq(world.stored("notices", dan, dan)["notices"].size(), 1)
	assert_eq(_do(dan, "leave"), "")
	assert_eq([_told(dan), _told(cid)], [[], ["dissolved"]])
	# The same from those who have the say: a role given and taken a hundred times is told as it stands.
	for i: int in OnlineHost.NOTICES_KEPT:
		_do(bob, "set_role", {"user_id": ann, "role": 2 if i % 2 == 0 else 1})
	assert_eq(_told(ann), ["demoted", "promoted"])


func test_notices_are_kept_paged_and_let_go_of() -> void:
	var ann := world.player("ann")
	for i: int in OnlineHost.NOTICES_KEPT + 5:
		world.host.notify(ann, {"subject": "n%d" % i, "code": 10, "content": {}, "sender_id": ""}, world.at)
	var ask := func(call: String, args: Dictionary) -> Dictionary: return world.host.handle(ann, {"call": call, "args": args}, world.at)
	var page: Dictionary = ask.call("list_notifications", {"limit": 60, "cursor": ""})["payload"]
	assert_eq([page["notifications"].size(), page["notifications"][0]["subject"]], [60, "n5"], "the oldest went")
	var rest: Dictionary = ask.call("list_notifications", {"limit": 60, "cursor": page["cursor"]})["payload"]
	assert_eq([rest["notifications"].size(), rest["notifications"][-1]["subject"]], [40, "n104"])
	for args: Dictionary in [{}, {"limit": 0}, {"limit": 101}, {"limit": "1"}, {"limit": 5, "cursor": 7}]:
		assert_eq(ask.call("list_notifications", args)["code"], BackendResult.INVALID, str(args))
	for ids: Variant in [null, "x", [1], [""], range(101).map(func(i: int) -> String: return str(i))]:
		assert_eq(ask.call("delete_notifications", {"ids": ids})["code"], BackendResult.INVALID)
	var gone: Array = page["notifications"].map(func(notice: Dictionary) -> String: return notice["id"])
	for i: int in 2:
		assert_true(ask.call("delete_notifications", {"ids": gone})["ok"])
	assert_eq(ask.call("list_notifications", {"limit": 100, "cursor": ""})["payload"]["notifications"].size(), 40)
	world.host.notify(ann, {"subject": "new", "code": 10, "content": {}, "sender_id": ""}, world.at)
	assert_true(ask.call("list_notifications", {"limit": 100, "cursor": rest["cursor"]})["payload"]["notifications"].size() == 1, "ids go on")


## The raids of a time away are fought before the base is looked at or charged.
func test_a_base_with_raids_due_founds_and_joins_nothing() -> void:
	var ann := _among_simulated()
	world.sync(ann)
	world.set_guard(ann, {"shield_until": 0})
	var id := ""
	for alliance: Dictionary in world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"]:
		if alliance["open"] and alliance["members"] < alliance["max_members"]:
			id = alliance["alliance_id"]
	world.at += 5000
	var before: Dictionary = world.stored("base", ann, ann)
	assert_eq(_found(ann), OnlineApi.ERR_RAIDED)
	assert_eq(_do(ann, "join", {"alliance_id": id}), OnlineApi.ERR_RAIDED)
	assert_eq([world.stored("base", ann, ann), world.stored("member", ann, ann)], [before, {}])
	assert_true(world.rpcs.has_raids(), "and they are up for fighting")
	assert_true(world.ask(ann, "alliance_get", {"alliance_id": id}).ok, "what only looks goes on")
	for i: int in 20:
		if world.rpcs.has_raids():
			world.host.run_own(world.rpcs.work_raid, world.at)
	assert_false(world.rpcs.has_raids())
	world.sync(ann)
	assert_eq(_do(ann, "join", {"alliance_id": id}), "")


# --- Simulated players ------------------------------------------------------------------

## Held here, since what it gives the functions to call keeps nothing.
var _crowd: SimulatedWorld

func _among_simulated(name: String = "ann") -> String:
	_crowd = SimulatedWorld.new(world.catalog)
	_crowd.fill(world.rpcs)
	return world.player(name)


func test_simulated_alliances_are_there_to_be_found() -> void:
	var texts: Array[String] = []
	for i: int in 2:
		world = World.new()
		var ann := _among_simulated()
		assert_eq(world.host.storage.all("alliance").size(), 0, "none before somebody looks")
		var found: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"]
		assert_eq(found.size(), SimulatedAlliances.SIZES_PCT.size())
		var kinds := found.map(func(alliance: Dictionary) -> Array: return [alliance["members"], alliance["open"]])
		kinds.sort()
		assert_eq(kinds, [[1, false], [1, false], [2, true], [5, true]], "of every size, open and closed")
		for alliance: Dictionary in found:
			assert_eq(AllianceRules.check_name(world.catalog, alliance["name"]), "")
			var view := _view(ann, alliance["alliance_id"])
			assert_eq(view["roster"].filter(func(entry: Dictionary) -> bool: return entry["role"] == 0).size(), 1)
			for entry: Dictionary in view["roster"]:
				assert_eq(world.stored("player", entry["user_id"], entry["user_id"])["alliance"]["id"], alliance["alliance_id"])
		texts.append(JSON.stringify(found))
	assert_eq(texts[1], texts[0], "the same account meets the same ones")
	# Another account finds its own beside them.
	var bob := world.player("bob")
	assert_eq(world.ask(bob, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"].size(), 8)


## Whatever a client calls its request, a founding makes an alliance or nothing: those that are there, simulated
## or founded by anybody, stay as they are.
func test_no_founding_writes_over_an_alliance() -> void:
	var ann := _among_simulated()
	var bob := world.player("bob")
	for user: String in [ann, bob]:
		world.sync(user)
	var theirs: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"]
	var open: String = theirs.filter(func(alliance: Dictionary) -> bool: return alliance["open"] and alliance["members"] < 5)[0]["alliance_id"]
	assert_eq(_do(bob, "join", {"alliance_id": open}), "")
	for i: int in 4:
		var before := {}
		for alliance: Dictionary in theirs:
			before[alliance["alliance_id"]] = world.stored("alliance", alliance["alliance_id"], "")
		var result := _ask(ann, "found", _wanted(ann, "Mine %d" % i, true), str(i))
		assert_true(result.ok, "%s" % result.message)
		assert_false(before.has(result.payload["alliance"]["alliance_id"]), "an id of its own")
		for id: String in before:
			assert_eq(world.stored("alliance", id, ""), before[id])
		_check_whole()
		world.sync(ann)
		assert_eq(_do(ann, "leave"), "")
	assert_eq(_do(bob, "leave"), "", "whoever joined one is in it still")
	_check_whole()


## Rules no name of words can meet, or no name at all, end the making of them and nothing else.
func test_names_run_out_and_the_host_goes_on() -> void:
	var changes := {
		"too short for words": func(online: Dictionary) -> void: online["alliance"]["name_max"] = 4,
		"every word refused": func(online: Dictionary) -> void:
			online["alliance"]["refused_words"] = SimulatedAlliances.NAME_FIRST.map(func(word: String) -> String: return word.to_lower()),
		"no name left": func(online: Dictionary) -> void:
			online["alliance"].merge({"name_min": 1, "name_max": 1, "refused_words": range(1, 10).map(func(i: int) -> String: return str(i))}, true),
	}
	for what: String in changes:
		world = World.new(changes[what])
		var ann := _among_simulated()
		var found: Array = world.ask(ann, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"]
		assert_eq(found.map(func(alliance: Dictionary) -> String: return alliance["name"]),
			[] if what == "no name left" else ["001", "002", "003", "004"], what)
		_check_whole()


## A simulated leader answers when the time drawn for it has passed, whichever call comes first.
func test_a_simulated_leader_answers_in_time() -> void:
	var answers := {}
	for name: String in ["ann", "bob", "cid", "dan", "eve", "fay", "gus", "hal", "ida", "jon"]:
		world = World.new()
		var user := _among_simulated(name)
		var closed: Dictionary = world.ask(user, "alliance_search", {"name": "", "cursor": ""}).payload["alliances"].filter(
			func(alliance: Dictionary) -> bool: return not alliance["open"])[0]
		assert_eq(_do(user, "join", {"alliance_id": closed["alliance_id"]}), "")
		world.at += SimulatedAlliances.ANSWER_SECONDS[0] - 1
		assert_eq(world.ask(user, "base_sync", world.sync_body(user)).payload["alliance_requests"], [closed["alliance_id"]], "not yet")
		assert_eq(_told(user), [])
		world.at += SimulatedAlliances.ANSWER_SECONDS[1]
		var standing := world.ask(user, "base_sync", world.sync_body(user)).payload
		assert_eq(standing["alliance_requests"], [])
		var told := _told(user)
		assert_eq(told, ["accepted"] if not standing["alliance"].is_empty() else ["declined"], name)
		answers[told[0]] = true
	assert_eq(answers.size(), 2, "some accept and some do not")


func test_simulated_players_ask_to_join_the_players_alliance() -> void:
	var ann := _among_simulated()
	var id := _found(ann)
	assert_true(id.length() == 32, id)
	world.sync(ann)
	assert_eq(_view(ann, id)["asking"], [])
	world.at += SimulatedAlliances.ASK_SECONDS[1]
	world.ask(ann, "base_sync", world.sync_body(ann))
	var asking: Array = _view(ann, id)["asking"]
	assert_true(asking.size() >= 1, "somebody asks")
	assert_eq(_told(ann), asking.map(func(_entry: Dictionary) -> String: return "asked"))
	var bot: String = asking[0]["user_id"]
	assert_eq(_do(ann, "accept", {"user_id": bot}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bot, "role": 1}), "")
	assert_eq(_do(ann, "set_role", {"user_id": bot, "role": 0}), "")
	assert_eq(_do(ann, "leave"), "")
	assert_eq(world.stored("notices", bot, bot), {}, "nobody is told who is not there")
	# Years away: a few have asked, not thousands.
	var other := _found(ann, "The Owls")
	world.sync(ann)
	world.at += 100_000_000
	world.sync(ann)
	assert_true(_view(ann, other)["asking"].size() <= int(world.catalog.online["alliance"]["requests_alliance"]))
