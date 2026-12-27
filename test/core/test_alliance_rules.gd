extends TestCase
## Alliances (docs/reference/online-rules.md, **Alliances**), over the fixture's rules: five members, names of 3
## to 12 characters, a Hangar for a Beacon, 100 metal and 50 crystal to found one, two requests a player and
## three an alliance. The objects are kept here as a host keeps them, every answer's writes stored.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 5000

var catalog: Catalog
## "collection/key" -> the value stored.
var objects: Dictionary
## The last answer's notices, as "user kind".
var told: Array
## And those it takes back, as "user kind asker".
var withdrawn: Array
var events: Array


func before_each() -> void:
	catalog = Fixtures.online_catalog()
	objects = {}


# --- A host in small ------------------------------------------------------------

func _player(user: String, points: int = 500, change: Callable = Callable()) -> void:
	var state := BaseState.create_new(catalog, NOW)
	for res: String in catalog.resources:
		state.resources[res] = state.capacity(res)
	assert_eq(state.apply({"op": "place", "type": "hangar", "cell": [2, 2]}, NOW), "")
	state.advance_to(NOW + 1000)
	state.apply({"op": "link", "account": user, "seq": 3}, NOW + 1000)
	for res: String in catalog.resources:
		state.resources[res] = 300
	if change.is_valid():
		change.call(state)
	objects["base/" + user] = BaseSnapshot.stored_state(state, 1, "device")
	objects["player/" + user] = BaseSnapshot.card_of(state, user, user.to_upper(), points)
	objects["member/" + user] = AllianceRules.new_member(user)


func _of(collection: String, key: String) -> Dictionary:
	return objects.get("%s/%s" % [collection, key], {})


func _asked(user: String) -> Array:
	return _of("member", user)["requests"].map(func(id: String) -> Dictionary: return _of("alliance", id))


## Stores an answer as a host does, through JSON; its error.
func _keep(answer: Dictionary) -> String:
	assert_eq(answer.keys(), ["error", "writes", "events", "notices", "alliance"])
	if answer["error"] != "":
		assert_eq([answer["writes"], answer["events"], answer["notices"], answer["alliance"]], [[], [], [], {}], "an error alone")
		return answer["error"]
	var addresses := {}
	for write: Dictionary in answer["writes"]:
		var address := "%s/%s" % [write["collection"], write["key"]]
		assert_false(addresses.has(address), "one write of " + address)
		addresses[address] = true
		if write.get("delete", false):
			objects.erase(address)
		else:
			objects[address] = JSON.parse_string(JSON.stringify(write["value"]))
	told = answer["notices"].filter(func(notice: Dictionary) -> bool: return not notice.get("withdrawn", false)).map(
		func(notice: Dictionary) -> String: return "%s %s" % [notice["user_id"], notice["kind"]])
	withdrawn = answer["notices"].filter(func(notice: Dictionary) -> bool: return notice.get("withdrawn", false)).map(
		func(notice: Dictionary) -> String: return "%s %s %s" % [notice["user_id"], notice["kind"], notice["content"]["player"]["user_id"]])
	events = answer["events"]
	_check_whole()
	return ""


## What must hold of the stored objects whatever has been done.
func _check_whole() -> void:
	var seen := {}
	for address: String in objects:
		if not address.begins_with("alliance/"):
			continue
		var alliance: Dictionary = objects[address]
		var points := 0
		var leaders := 0
		for entry: Dictionary in alliance["members"]:
			assert_false(seen.has(entry["user_id"]), "one alliance a player")
			seen[entry["user_id"]] = alliance["alliance_id"]
			points += int(entry["points"])
			leaders += 1 if int(entry["role"]) == AllianceRules.LEADER else 0
			assert_eq(_of("player", entry["user_id"])["alliance"]["id"], alliance["alliance_id"])
		assert_eq(leaders, 1, "one leader")
		assert_eq(int(alliance["points"]), points)
		assert_true(alliance["members"].size() <= int(catalog.online["alliance"]["members"]))
		assert_eq(_of("alliance_name", AllianceRules.folded(alliance["name"]))["alliance_id"], alliance["alliance_id"])
		for request: Dictionary in alliance["requests"]:
			assert_true(_of("member", request["user_id"])["requests"].has(alliance["alliance_id"]), "asked on both sides")
	for address: String in objects:
		if address.begins_with("member/"):
			var member: Dictionary = objects[address]
			assert_eq(member["alliance_id"], seen.get(member["user_id"], ""))
			assert_eq(_of("player", member["user_id"]).has("alliance"), member["alliance_id"] != "")
			for id: String in member["requests"]:
				assert_true(AllianceRules._index_of(_of("alliance", id)["requests"], member["user_id"]) >= 0)


func _found(user: String, name: String = "The Foxes", open: bool = true, change: Dictionary = {}) -> String:
	var wanted := {"name": name, "description": "", "open": open, "emblem": {"shape": 1, "colour": 2},
		"seq": _of("base", user)["seq"]}.merged(change, true)
	return _keep(AllianceRules.found(catalog, wanted, "of-" + user, _of("alliance", "of-" + user), _of("base", user), _of("member", user), _of("player", user),
		_of("alliance_name", AllianceRules.folded(name)), _asked(user), NOW + 1000))


func _join(user: String, leader: String) -> String:
	return _keep(AllianceRules.join(catalog, _of("base", user), _of("alliance", "of-" + leader), _of("member", user),
		_of("player", user), _asked(user), NOW + 2000))


func _accept(by: String, user: String, leader: String) -> String:
	return _keep(AllianceRules.accept(catalog, by, _of("alliance", "of-" + leader), _of("member", user), _of("player", user),
		_asked(user), NOW + 3000))


func _kick(by: String, user: String, leader: String = "ann") -> String:
	return _keep(AllianceRules.kick(by, _of("alliance", "of-" + leader), _of("member", user), _of("player", user)))


func _role(by: String, user: String, role: int, leader: String = "ann") -> String:
	return _keep(AllianceRules.set_role(by, _of("alliance", "of-" + leader), user, role))


func _leave(user: String) -> String:
	var alliance := _of("alliance", _of("member", user)["alliance_id"])
	var askers: Array = alliance.get("requests", []).map(func(request: Dictionary) -> Dictionary:
		return {"member": _of("member", request["user_id"]), "card": _of("player", request["user_id"])})
	return _keep(AllianceRules.leave(alliance, _of("member", user), _of("player", user), askers))


func _roles(leader: String = "ann") -> Dictionary:
	var roles := {}
	for entry: Dictionary in _of("alliance", "of-" + leader)["members"]:
		roles[entry["user_id"]] = int(entry["role"])
	return roles


## Ann's alliance with an officer, two plain members and, closed since, one who asks.
func _people() -> void:
	for user: String in ["ann", "olaf", "pia", "pim", "rob"]:
		_player(user)
	_found("ann")
	for user: String in ["olaf", "pia", "pim"]:
		assert_eq(_join(user, "ann"), "")
	assert_eq(_role("ann", "olaf", AllianceRules.OFFICER), "")
	assert_eq(_keep(AllianceRules.change(catalog, "ann", _of("alliance", "of-ann"), "Closed", false)), "")
	assert_eq(_join("rob", "ann"), "")


# --- Founding -------------------------------------------------------------------

func test_founding_takes_the_cost_and_makes_a_leader() -> void:
	_player("ann", 640)
	assert_eq(_found("ann", "  The   Foxes "), "")
	var alliance := _of("alliance", "of-ann")
	assert_eq([alliance["name"], alliance["creator_id"], int(alliance["points"])], ["The Foxes", "ann", 640])
	assert_eq(_roles(), {"ann": AllianceRules.LEADER})
	assert_eq(events, [{"user_id": "ann", "event": {"op": "alliance_founded", "seq": 4, "alliance_id": "of-ann",
		"cost": {"metal": 100, "crystal": 50}}}])
	var base := BaseState.from_dict(catalog, _of("base", "ann"))
	assert_eq([base.resources["metal"], base.resources["crystal"], base.online_seq, int(_of("base", "ann")["rev"])], [200, 250, 4, 2])
	assert_eq(_of("player", "ann")["alliance"], {"id": "of-ann", "name": "The Foxes", "emblem": {"shape": 1.0, "colour": 2.0}})
	assert_eq(_found("ann", "Another"), AllianceRules.ERR_IN_ALLIANCE)


## A founding is of the base it was asked from: met again after it has happened, whatever has become of the
## alliance, it founds nothing, and it never writes over an alliance that is there.
func test_a_founding_happens_once() -> void:
	_player("ann")
	_player("bob")
	var before: int = _of("base", "ann")["seq"]
	assert_eq(_found("ann", "The Foxes", true, {"seq": before + 1}), AllianceRules.ERR_MOVED_ON)
	assert_eq(_found("ann"), "")
	assert_eq(_leave("ann"), "")
	assert_eq(_found("ann", "The Foxes", true, {"seq": before}), AllianceRules.ERR_MOVED_ON, "asked before, and dissolved since")
	assert_eq(_found("ann"), "")
	_join("bob", "ann")
	_role("ann", "bob", AllianceRules.OFFICER)
	_role("ann", "bob", AllianceRules.LEADER)
	assert_eq(_leave("ann"), "")
	assert_eq(_found("ann", "The Owls", true, {"seq": before}), AllianceRules.ERR_MOVED_ON)
	assert_eq(_found("ann", "The Owls"), AllianceRules.ERR_EXISTS, "one of this id goes on without them")
	assert_eq(_roles(), {"bob": 0})


func test_founding_needs_a_beacon_and_the_cost() -> void:
	_player("ann", 500, func(state: BaseState) -> void: state.buildings.erase(state.buildings.keys().back()))
	assert_eq(_found("ann"), AllianceRules.ERR_BEACON)
	_player("ann", 500, func(state: BaseState) -> void: state.buildings[state.buildings.keys().back()].level = 0)
	assert_eq(_found("ann"), AllianceRules.ERR_BEACON, "one still being built")
	for short: String in ["metal", "crystal"]:
		_player("ann", 500, func(state: BaseState) -> void: state.resources[short] = int(catalog.online["alliance"]["cost"][short]) - 1)
		assert_eq(_found("ann"), AllianceRules.ERR_COST, short)
	_player("ann", 500, func(state: BaseState) -> void:
		state.resources["metal"] = 100
		state.resources["crystal"] = 50)
	assert_eq(_found("ann"), "", "to the last one")


func test_names() -> void:
	for good: String in ["abc", "123456789012", " a b c ", "A-Team", "O'Hara", "x  y  z", "42nd"]:
		assert_eq(AllianceRules.check_name(catalog, good), "", good)
	for bad: String in ["", "ab", "  ab  ", "1234567890123", "a\nbc", "a\tbc", "a\u0001bc", "héro", "日本語", "a_bc", "---", "' '", "a\u202Ebc",
			"a\u00A0bc", "🚀🚀🚀", " ".repeat(20) + "abc" + " ".repeat(40), "x".repeat(100_000)]:
		assert_eq(AllianceRules.check_name(catalog, bad), AllianceRules.ERR_BAD_NAME, bad.left(20).c_escape())
	for refused: String in ["grobnitz", "GROBNITZ", "a Grobnitz", "grobnitz-x"]:
		assert_eq(AllianceRules.check_name(catalog, refused), AllianceRules.ERR_WORDS, refused)
	assert_eq(AllianceRules.check_name(catalog, "grobnitzer"), "", "a word is a whole word")
	_player("ann")
	_player("bob")
	assert_eq(_found("ann", "The Foxes"), "")
	for same: String in ["The Foxes", "THE FOXES", " the  foxes "]:
		assert_eq(_found("bob", same), AllianceRules.ERR_NAME_TAKEN, same)
	assert_eq(_leave("ann"), "")
	assert_eq(_found("bob", "the foxes"), "", "free again")


func test_descriptions_and_emblems() -> void:
	for good: String in ["", "x".repeat(40), "Grüße, 日本語 🚀!", "a\u200Db", "👨\u200D👩\u200D👧"]:
		assert_eq(AllianceRules.check_description(catalog, good), "", good)
	for bad: String in ["x".repeat(41), "a\nb", "a\u0007", "a\u0085", "a\u2028b", "a\u2029b", "a\u200Eb", "a\u200Fb", "a\u061Cb", "a\u202Ab",
			"a\u202Eb", "a\u2066b", "a\u2069b", " ", "\u200B", "\u200B\u200D\u2060", "\uFEFF \u00A0", "\u3164", "\u2800", "\uFE0F"]:
		assert_eq(AllianceRules.check_description(catalog, bad), AllianceRules.ERR_BAD_TEXT, bad.c_escape())
	assert_eq(AllianceRules.check_description(catalog, "no (Grobnitz)!"), AllianceRules.ERR_WORDS)
	_player("ann")
	for bad: Dictionary in [{}, {"shape": 4, "colour": 0}, {"shape": 0, "colour": 3}, {"shape": -1, "colour": 0}, {"shape": 0.5, "colour": 0},
			{"shape": "1", "colour": 0}, {"shape": 1}]:
		assert_eq(_found("ann", "The Foxes", true, {"emblem": bad}), AllianceRules.ERR_BAD_EMBLEM, str(bad))
	assert_eq(_found("ann", "The Foxes", true, {"emblem": {"shape": 3, "colour": 2}, "description": "x".repeat(41)}), AllianceRules.ERR_BAD_TEXT)
	assert_eq(_found("ann", "The Foxes", true, {"emblem": {"shape": 3, "colour": 2}}), "")


## What a founding is refused for, in the order it is reported in when there is more than one reason.
const FOUND_ORDER := ["in_alliance", "base_moved_on", "alliance_exists", "needs_beacon", "bad_name", "bad_description",
	"bad_emblem", "name_taken", "cannot_afford"]
## The same of joining, or asking to.
const JOIN_ORDER := ["needs_beacon", "in_alliance", "no_such_alliance", "alliance_full", "already_asked", "too_many_requests",
	"alliance_has_too_many_requests"]


## Every set of `order`'s entries, each of them in its order.
func _sets(order: Array) -> Array:
	return range(1 << order.size()).map(func(bits: int) -> Array:
		return order.filter(func(fault: String) -> bool: return bits >> order.find(fault) & 1 == 1))


## Ann's stored base, without a Beacon and short of the cost when `faults` say so.
func _base_with(faults: Array) -> Dictionary:
	_player("ann", 500, func(state: BaseState) -> void:
		if faults.has("needs_beacon"):
			state.buildings.erase(state.buildings.keys().back())
		if faults.has("cannot_afford"):
			state.resources["crystal"] = 0)
	return _of("base", "ann")


func test_of_several_faults_of_a_founding_the_first_is_told() -> void:
	for faults: Array in _sets(FOUND_ORDER):
		var base := _base_with(faults)
		var member := AllianceRules.new_member("ann")
		member["alliance_id"] = "another" if faults.has("in_alliance") else ""
		var wanted := {"name": "a" if faults.has("bad_name") else "The Foxes", "description": "a\nb" if faults.has("bad_description") else "",
			"open": true, "emblem": {"shape": 99 if faults.has("bad_emblem") else 1, "colour": 2},
			"seq": int(base["seq"]) + (1 if faults.has("base_moved_on") else 0)}
		var there := {"alliance_id": "new"} if faults.has("alliance_exists") else {}
		var named := {"alliance_id": "theirs"} if faults.has("name_taken") else {}
		var answer := AllianceRules.found(catalog, wanted, "new", there, base, member, _of("player", "ann"), named, [], NOW + 1000)
		assert_eq(answer["error"], faults[0] if not faults.is_empty() else "", str(faults))
		# What the server alone knows aside, whoever asks beforehand is told the same.
		if not faults.has("base_moved_on") and not faults.has("alliance_exists"):
			assert_eq(AllianceRules.check_found(catalog, _state_of(base), member["alliance_id"], wanted, named), answer["error"], str(faults))


func test_of_several_faults_of_a_join_the_first_is_told() -> void:
	for faults: Array in _sets(JOIN_ORDER):
		var base := _base_with(faults)
		var member := AllianceRules.new_member("ann")
		member["alliance_id"] = "another" if faults.has("in_alliance") else ""
		member["requests"] = (["theirs"] if faults.has("already_asked") else []) + (["b", "c"] if faults.has("too_many_requests") else [])
		var people := func(count: int) -> Array: return range(count).map(func(i: int) -> Dictionary:
			return {"user_id": "u%d" % i, "role": mini(i, 2), "joined_at": 0, "points": 0, "at": 0})
		var alliance := {"alliance_id": "theirs", "name": "Theirs", "description": "", "open": false, "emblem": {"shape": 0, "colour": 0},
			"points": 0, "members": people.call(5 if faults.has("alliance_full") else 1),
			"requests": people.call(3 if faults.has("alliance_has_too_many_requests") else 0)}
		if faults.has("no_such_alliance"):
			alliance = {}
		var answer := AllianceRules.join(catalog, base, alliance, member, _of("player", "ann"), [], NOW + 1000)
		assert_eq(answer["error"], faults[0] if not faults.is_empty() else "", str(faults))
		var seen := AllianceRules.summary(catalog, alliance) if not alliance.is_empty() else {}
		var said := AllianceRules.check_join(catalog, _state_of(base), seen, member["alliance_id"], member["requests"])
		assert_eq(said, answer["error"] if answer["error"] != "alliance_has_too_many_requests" else "", str(faults))
		if not faults.has("needs_beacon"):
			assert_eq(AllianceRules.check_enter(catalog, seen, member["alliance_id"], member["requests"]), said, "a base with the Beacon")


## What a player can be shown before anything is named: the Beacon, the cost, and what is missing of it.
func test_what_founding_needs_of_a_base() -> void:
	var check := func(change: Callable) -> Array:
		_player("ann", 500, change)
		var state := _state_of(_of("base", "ann"))
		return [AllianceRules.check_beacon(catalog, state), AllianceRules.check_found(catalog, state, ""), AllianceRules.short_of(catalog, state)]
	assert_eq(check.call(Callable()), ["", "", [] as Array[String]])
	assert_eq(check.call(func(state: BaseState) -> void:
		state.resources["crystal"] = 49
		state.resources["metal"] = 99), ["", "cannot_afford", ["metal", "crystal"] as Array[String]])
	assert_eq(check.call(func(state: BaseState) -> void:
		state.resources["crystal"] = 49
		state.buildings[state.buildings.keys().back()].level = 0), ["needs_beacon", "needs_beacon", ["crystal"] as Array[String]])
	assert_eq(AllianceRules.check_found(catalog, _state_of(_of("base", "ann")), "mine"), "in_alliance")
	# A search's alliance, as the game has it, open and full.
	var seen := {"alliance_id": "a", "open": true, "members": 4}
	assert_eq(AllianceRules.check_enter(catalog, seen, "", ["a", "b", "c"]), "", "an open one lets in whoever has asked elsewhere")
	assert_eq(AllianceRules.check_enter(catalog, seen.merged({"members": 5}, true), "", []), "alliance_full")


## A form is asked about as it is filled in, whatever is in it: what is there is checked and what is not there is not,
## and nothing malformed is let through or raises.
func test_a_form_half_filled_in() -> void:
	const WRONG := [null, true, 7, 1.5, [], [1], {}, {"a": 1}]
	_player("ann")
	var state := _state_of(_of("base", "ann"))
	var check := func(wanted: Dictionary) -> String: return AllianceRules.check_found(catalog, state, "", wanted)
	var good := {"name": "The Foxes", "description": "Hello", "emblem": {"shape": 1, "colour": 2}}
	for field: String in good:
		assert_eq(check.call({field: good[field]}), "", "%s alone" % field)
	assert_eq([check.call({}), check.call(good), check.call({"other": 1})], ["", "", ""])
	assert_eq([check.call({"name": "Fo"}), check.call({"name": ""}), check.call({"name": "Foxes", "description": "a\nb"})],
		["bad_name", "bad_name", "bad_description"])
	var refusals := {"name": "bad_name", "description": "bad_description", "emblem": "bad_emblem"}
	for wrong: Variant in WRONG:
		for field: String in refusals:
			assert_eq(check.call({field: wrong}), refusals[field], "%s as %s" % [field, str(wrong)])
			assert_eq(check.call(good.merged({field: wrong}, true)), refusals[field], "%s among good ones as %s" % [field, str(wrong)])
		for part: String in ["shape", "colour"]:
			if typeof(wrong) != TYPE_INT and typeof(wrong) != TYPE_FLOAT:
				assert_eq(check.call({"emblem": {"shape": 1, "colour": 1}.merged({part: wrong}, true)}), "bad_emblem")
	assert_eq([check.call({"emblem": "a text"}), check.call({"emblem": {"shape": 1}})], ["bad_emblem", "bad_emblem"])


## What is no summary is no alliance, and a list of requests that cannot be read lets nobody ask.
func test_junk_is_nothing_to_join() -> void:
	const WRONG := [null, true, 7, 1.5, "a text", [], {}, -1]
	_player("ann")
	var state := _state_of(_of("base", "ann"))
	var both := func(seen: Dictionary, requests: Array) -> String:
		var said := AllianceRules.check_enter(catalog, seen, "", requests)
		assert_eq(AllianceRules.check_join(catalog, state, seen, "", requests), said)
		return said
	for open: bool in [true, false]:
		var good := {"alliance_id": "a", "open": open, "members": 1}
		assert_eq(both.call(good, ["b"]), "")
		for field: String in good:
			for wrong: Variant in WRONG:
				if typeof(wrong) == typeof(good[field]) and not (typeof(wrong) == TYPE_INT and wrong < 0):
					continue
				assert_eq(both.call(good.merged({field: wrong}, true), []), "no_such_alliance", "%s as %s" % [field, str(wrong)])
			var less := good.duplicate()
			less.erase(field)
			assert_eq(both.call(less, []), "no_such_alliance", "no " + field)
		for wrong: Variant in WRONG:
			if typeof(wrong) != TYPE_STRING:
				assert_eq(both.call(good, [wrong]), "already_asked", str(wrong))
	assert_eq([both.call({}, []), both.call({"x": 1}, []), both.call({"members": null, "open": null}, [])],
		["no_such_alliance", "no_such_alliance", "no_such_alliance"])


func _state_of(base: Dictionary) -> BaseState:
	var state := BaseState.from_dict(catalog, base)
	state.advance_to(NOW + 1000)
	return state


# --- Who hears that it changed ----------------------------------------------------

## Every kind of change: who is told to look again, among ann the leader, olaf an officer, pia and pim plain members,
## and rob, who asks.
func test_who_is_told_that_an_alliance_changed() -> void:
	var told_by := func(by: String, act: Callable) -> Array:
		objects = {}
		_people()
		_player("sam")
		var before := _of("alliance", "of-ann")
		assert_eq(act.call(), "")
		return AllianceRules.nudged(before, _of("alliance", "of-ann"), by)
	var of_ann := func() -> Dictionary: return _of("alliance", "of-ann")
	assert_eq(told_by.call("ann", func() -> String: return _role("ann", "pia", 1)), ["olaf", "pia", "pim"], "a role")
	assert_eq(told_by.call("ann", func() -> String: return _role("ann", "olaf", 2)), ["olaf", "pia", "pim"], "a role taken")
	assert_eq(told_by.call("ann", func() -> String: return _role("ann", "olaf", 0)), ["olaf", "pia", "pim"], "the lead")
	assert_eq(told_by.call("olaf", func() -> String: return _kick("olaf", "pia")), ["ann", "pim"], "put out, who is not told")
	assert_eq(told_by.call("pim", func() -> String: return _leave("pim")), ["ann", "olaf", "pia"], "left")
	assert_eq(told_by.call("ann", func() -> String: return _accept("ann", "rob", "ann")), ["olaf", "pia", "pim", "rob"], "let in, who is one of them")
	assert_eq(told_by.call("ann", func() -> String:
		return _keep(AllianceRules.change(catalog, "ann", of_ann.call(), "Other words", false))), ["olaf", "pia", "pim"], "the settings")
	assert_eq(told_by.call("sam", func() -> String: return _join("sam", "ann")), ["ann", "olaf"], "asked: those who may answer")
	assert_eq(told_by.call("rob", func() -> String:
		return _keep(AllianceRules.cancel(of_ann.call(), _of("member", "rob"), _of("player", "rob")))), ["ann", "olaf"], "taken back")
	assert_eq(told_by.call("olaf", func() -> String:
		return _keep(AllianceRules.decline("olaf", of_ann.call(), _of("member", "rob"), _of("player", "rob")))), ["ann"], "declined")
	assert_eq(told_by.call("ann", func() -> String: return _role("ann", "olaf", 1)), [], "nothing")
	objects = {}
	_people()
	assert_eq(AllianceRules.nudged(of_ann.call(), AllianceRules.with_points(of_ann.call(), "pia", 900)["value"], "pia"), [], "points")
	assert_eq(AllianceRules.nudged(of_ann.call(), {}, "ann"), [], "dissolved")
	var open: Dictionary = of_ann.call().merged({"open": true}, true)
	assert_eq(AllianceRules.nudged(of_ann.call(), open, "ann"), ["olaf", "pia", "pim"], "opened")


# --- Coming in ------------------------------------------------------------------

func test_an_open_alliance_lets_in_and_a_closed_one_is_asked() -> void:
	for user: String in ["ann", "bob", "cid"]:
		_player(user, 100)
	_found("ann")
	assert_eq(_join("bob", "ann"), "")
	assert_eq([_roles(), int(_of("alliance", "of-ann")["points"])], [{"ann": 0, "bob": 2}, 200])
	assert_eq(_join("bob", "ann"), AllianceRules.ERR_IN_ALLIANCE)
	assert_eq(_join("cid", "nobody"), AllianceRules.ERR_NO_ALLIANCE)
	_keep(AllianceRules.change(catalog, "ann", _of("alliance", "of-ann"), "", false))
	assert_eq(_join("cid", "ann"), "")
	assert_eq(told, ["ann asked"], "those who can answer")
	assert_eq([_roles().size(), _of("member", "cid")["alliance_id"], _of("member", "cid")["requests"]], [2, "", ["of-ann"]])
	assert_eq(_join("cid", "ann"), AllianceRules.ERR_ASKED)
	assert_eq(_keep(AllianceRules.cancel(_of("alliance", "of-ann"), _of("member", "cid"), _of("player", "cid"))), "")
	assert_eq([told, withdrawn], [[], ["ann asked cid", "bob asked cid"]], "and nobody need hear of it")
	assert_eq(_of("alliance", "of-ann")["requests"], [])
	assert_eq(_keep(AllianceRules.cancel(_of("alliance", "of-ann"), _of("member", "cid"), _of("player", "cid"))), AllianceRules.ERR_NO_REQUEST)
	assert_eq(_keep(AllianceRules.cancel({}, _of("member", "cid"), _of("player", "cid"))), AllianceRules.ERR_NO_REQUEST)


func test_joining_needs_a_beacon() -> void:
	_player("ann")
	_found("ann")
	_player("bob", 500, func(state: BaseState) -> void: state.buildings.erase(state.buildings.keys().back()))
	assert_eq(_join("bob", "ann"), AllianceRules.ERR_BEACON)


func test_the_limits() -> void:
	for user: String in ["ann", "bob", "cid", "dan", "eve", "fay", "gus"]:
		_player(user)
	_found("ann")
	for user: String in ["bob", "cid", "dan", "eve"]:
		assert_eq(_join(user, "ann"), "")
	assert_eq(_join("fay", "ann"), AllianceRules.ERR_FULL, "five is all")
	# Three requests an alliance, two a player.
	for user: String in ["l1", "l2", "l3", "a1", "a2", "a3", "a4"]:
		_player(user)
	for i: int in [1, 2, 3]:
		assert_eq(_found("l%d" % i, "Closed %d" % i, false), "")
		assert_eq(_join("a%d" % i, "l1"), "")
	assert_eq(_join("a4", "l1"), AllianceRules.ERR_ASKED_BY_ENOUGH)
	assert_eq(_join("a1", "l2"), "")
	assert_eq(_join("a1", "l3"), AllianceRules.ERR_ASKED_ENOUGH)


func test_every_request_ends_when_a_player_is_in() -> void:
	for how: String in ["join", "accept", "found"]:
		objects = {}
		for user: String in ["l1", "l2", "l3", "ask"]:
			_player(user)
		_found("l1", "One", false)
		_found("l2", "Two", false)
		_found("l3", "Three", true)
		_join("ask", "l1")
		_join("ask", "l2")
		assert_eq(_join("ask", "l3") if how == "join" else _accept("l1", "ask", "l1") if how == "accept" else _found("ask", "Four"), "", how)
		assert_eq([_of("alliance", "of-l1")["requests"], _of("alliance", "of-l2")["requests"], _of("member", "ask")["requests"]], [[], [], []], how)
		assert_eq(withdrawn, ["l1 asked ask", "l2 asked ask"], how)
		assert_eq(_accept("l2", "ask", "l2"), AllianceRules.ERR_NO_REQUEST)


func test_a_request_is_answered() -> void:
	_people()
	_player("eve")
	assert_eq(_accept("pia", "rob", "ann"), AllianceRules.ERR_NOT_ALLOWED)
	assert_eq(_accept("eve", "rob", "ann"), AllianceRules.ERR_NOT_MEMBER)
	assert_eq(_accept("rob", "rob", "ann"), AllianceRules.ERR_NOT_MEMBER, "nobody lets themselves in")
	assert_eq(_accept("olaf", "eve", "ann"), AllianceRules.ERR_NO_REQUEST)
	assert_eq(_accept("olaf", "rob", "ann"), "")
	assert_eq([told, _roles()["rob"]], [["rob accepted"], AllianceRules.PLAIN])
	assert_eq(withdrawn, ["ann asked rob", "olaf asked rob", "pia asked rob", "pim asked rob"])
	assert_eq(_join("eve", "ann"), AllianceRules.ERR_FULL)
	assert_eq(_kick("ann", "pim"), "")
	assert_eq(_join("eve", "ann"), "")
	var decline := func(by: String) -> String: return _keep(AllianceRules.decline(by, _of("alliance", "of-ann"), _of("member", "eve"), _of("player", "eve")))
	assert_eq(decline.call("pia"), AllianceRules.ERR_NOT_ALLOWED)
	assert_eq(decline.call("ann"), "")
	assert_eq([told, _of("member", "eve")["requests"]], [["eve declined"], []])
	assert_eq(decline.call("ann"), AllianceRules.ERR_NO_REQUEST)
	# Full meanwhile: the request stays, for when there is room.
	assert_eq(_join("eve", "ann"), "")
	_player("fay")
	_keep(AllianceRules.change(catalog, "ann", _of("alliance", "of-ann"), "", true))
	assert_eq(_join("fay", "ann"), "")
	assert_eq(_accept("ann", "eve", "ann"), AllianceRules.ERR_FULL)
	assert_eq(_of("alliance", "of-ann")["requests"].size(), 1)


# --- Roles ----------------------------------------------------------------------

## Every role against every other, each deed on the people as they were.
func test_who_may_do_what_to_whom() -> void:
	const ANN := "ann"
	const NO := AllianceRules.ERR_NOT_ALLOWED
	var table := {
		# by: {on: [kick, make officer, make plain, make leader]}
		"ann": {"ann": ["not_yourself", "not_yourself", "not_yourself", "not_yourself"], "olaf": ["", "", "", ""],
			"pia": ["", "", "", "not_an_officer"], "rob": ["no_such_member", "no_such_member", "no_such_member", "no_such_member"]},
		"olaf": {"ann": [NO, NO, NO, NO], "olaf": ["not_yourself", "not_yourself", "not_yourself", "not_yourself"],
			"pia": ["", "", NO, NO], "rob": ["no_such_member", "no_such_member", NO, NO]},
		"pia": {"ann": [NO, NO, NO, NO], "olaf": [NO, NO, NO, NO], "pia": ["not_yourself", "not_yourself", "not_yourself", "not_yourself"],
			"pim": [NO, NO, NO, NO], "rob": [NO, NO, NO, NO]},
		"rob": {"ann": ["not_in_alliance", "not_in_alliance", "not_in_alliance", "not_in_alliance"],
			"rob": ["not_in_alliance", "not_in_alliance", "not_in_alliance", "not_in_alliance"]},
	}
	_people()
	var whole := objects.duplicate(true)
	for by: String in table:
		for on: String in table[by]:
			var expected: Array = table[by][on]
			for i: int in 4:
				objects = whole.duplicate(true)
				var got := _kick(by, on) if i == 0 else _role(by, on, [AllianceRules.OFFICER, AllianceRules.PLAIN, AllianceRules.LEADER][i - 1])
				assert_eq(got, expected[i], "%s on %s, deed %d" % [by, on, i])
				if got == "" and i == 3:
					assert_eq([_roles()[by], _roles()[on]], [AllianceRules.OFFICER, AllianceRules.LEADER], "the lead passes")
	for role: int in [-1, 3, 4]:
		assert_eq(_role(ANN, "pia", role), AllianceRules.ERR_BAD_ROLE)


func test_a_role_asked_for_twice_is_given_once() -> void:
	_people()
	for i: int in 2:
		assert_eq(_role("ann", "pia", AllianceRules.OFFICER), "")
		assert_eq([_roles()["pia"], told], [AllianceRules.OFFICER, ["pia promoted"] if i == 0 else []], "no step further")
	assert_eq(_role("ann", "pia", AllianceRules.PLAIN), "")
	assert_eq(told, ["pia demoted"])
	assert_eq(_role("ann", "olaf", AllianceRules.LEADER), "")
	assert_eq(told, ["olaf leader"])
	assert_eq(_role("ann", "olaf", AllianceRules.LEADER), AllianceRules.ERR_NOT_ALLOWED, "the lead is passed")


func test_only_the_leader_changes_the_settings() -> void:
	_people()
	for by: String in ["olaf", "pia"]:
		assert_eq(_keep(AllianceRules.change(catalog, by, _of("alliance", "of-ann"), "", true)), AllianceRules.ERR_NOT_ALLOWED)
	assert_eq(_keep(AllianceRules.change(catalog, "rob", _of("alliance", "of-ann"), "", true)), AllianceRules.ERR_NOT_MEMBER)
	assert_eq(_keep(AllianceRules.change(catalog, "ann", _of("alliance", "of-ann"), "a\nb", true)), AllianceRules.ERR_BAD_TEXT)
	assert_eq(_keep(AllianceRules.change(catalog, "ann", _of("alliance", "of-ann"), "Hello", true)), "")
	assert_eq([_of("alliance", "of-ann")["description"], _of("alliance", "of-ann")["open"]], ["Hello", true])


# --- Going out ------------------------------------------------------------------

func test_leaving_at_each_role() -> void:
	_people()
	assert_eq(_leave("rob"), AllianceRules.ERR_NOT_MEMBER)
	assert_eq(_leave("ann"), AllianceRules.ERR_LAST_LEADER)
	assert_eq(_leave("olaf"), "")
	assert_eq(_leave("pia"), "")
	assert_eq(_leave("pim"), "")
	assert_eq(_roles(), {"ann": 0})
	assert_eq(_leave("ann"), "", "alone, the leader dissolves it")
	assert_eq(told, ["rob dissolved"], "and who had asked is told")
	assert_eq(withdrawn, ["ann asked rob"], "and it is news to nobody that they asked")
	assert_eq([_of("alliance", "of-ann"), _of("alliance_name", "the foxes"), _of("member", "rob")["requests"]], [{}, {}, []])


func test_the_leader_leaves_once_the_lead_is_passed() -> void:
	_people()
	assert_eq(_role("ann", "olaf", AllianceRules.LEADER), "")
	assert_eq(_leave("ann"), "")
	assert_eq(_roles(), {"olaf": 0, "pia": 2, "pim": 2})


func test_a_kicked_player_is_out_and_may_ask_again() -> void:
	_people()
	assert_eq(_kick("olaf", "pia"), "")
	assert_eq([told, _of("member", "pia")["alliance_id"], _of("player", "pia").has("alliance")], [["pia kicked"], "", false])
	assert_eq(_join("pia", "ann"), "")


# --- Points and what is shown -----------------------------------------------------

func test_points_move_with_the_members() -> void:
	_player("ann", 100)
	_player("bob", 50)
	_found("ann")
	_join("bob", "ann")
	var write := AllianceRules.with_points(_of("alliance", "of-ann"), "bob", 80)
	assert_eq([write["collection"], write["key"], write["value"]["points"]], ["alliance", "of-ann", 180])
	assert_eq(AllianceRules.with_points(_of("alliance", "of-ann"), "bob", 50), {}, "nothing new")
	assert_eq(AllianceRules.with_points(_of("alliance", "of-ann"), "cid", 50), {}, "not theirs")
	assert_eq(AllianceRules.with_points({}, "bob", 50), {})


func test_what_is_shown_to_whom() -> void:
	_people()
	var alliance := _of("alliance", "of-ann")
	var seen := AllianceRules.summary(catalog, alliance)
	assert_eq([seen["members"], seen["max_members"], seen["name"], seen.has("requests"), seen.has("role")], [4, 5, "The Foxes", false, false])
	assert_eq(AllianceRules.standing(catalog, alliance, "olaf")["role"], AllianceRules.OFFICER)
	assert_eq(AllianceRules.standing(catalog, alliance, "rob"), {})
	assert_eq(AllianceRules.standing(catalog, {}, "rob"), {})
	for user: String in ["ann", "olaf"]:
		assert_eq(AllianceRules.requests_seen(alliance, user).size(), 1)
	for user: String in ["pia", "rob", "eve"]:
		assert_eq(AllianceRules.requests_seen(alliance, user), [], user)


func test_nothing_given_is_changed() -> void:
	_people()
	var before := JSON.stringify(objects)
	var alliance := _of("alliance", "of-ann")
	AllianceRules.accept(catalog, "ann", alliance, _of("member", "rob"), _of("player", "rob"), [alliance], NOW)
	AllianceRules.kick("ann", alliance, _of("member", "pia"), _of("player", "pia"))
	AllianceRules.set_role("ann", alliance, "olaf", AllianceRules.LEADER)
	AllianceRules.with_points(alliance, "pia", 9)
	AllianceRules.decline("ann", alliance, _of("member", "rob"), _of("player", "rob"))
	assert_eq(JSON.stringify(objects), before)
