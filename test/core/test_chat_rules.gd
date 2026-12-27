extends TestCase
## Alliance chat (docs/reference/online-rules.md, **Chat**), over the fixture's rules: lines of 20 characters, two
## in 10 seconds, "’" and "–" beside Latin-1, and "grobnitz" refused.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 5000
## A value of every JSON type, to stand where another belongs.
const WRONG := [null, true, 7, 1.5, "", "a text", [], [1], {}, {"a": 1}]

var catalog: Catalog


func before_each() -> void:
	catalog = Fixtures.online_catalog()


func _say(text: String, id: String = "one") -> Dictionary:
	return {"kind": "say", "id": id, "text": text}


func _line(sender: String, id: String, at: int) -> Dictionary:
	return {"sender_id": sender, "content": _say("hello", id), "create_usec": at * 1_000_000}


func test_a_player_is_in_their_own_alliances_room() -> void:
	var member := AllianceRules.new_member("ann")
	assert_eq(ChatRules.check_room(member, "alliance:"), "not_in_alliance", "in none, no room")
	member["alliance_id"] = "a1"
	assert_eq(ChatRules.check_room(member, ChatRules.room_of("a1")), "")
	for room: String in ["alliance:a2", "a1", "", "alliance:a1 ", "ALLIANCE:a1", "alliance:", "2...alliance:a1"]:
		assert_eq(ChatRules.check_room(member, room), "not_in_alliance", room)


func test_what_can_be_said() -> void:
	for text: String in ["hi", "x".repeat(20), "  " + "x".repeat(20) + " ", "Où ça ? Là – oui’", "\\ \"quoted\" {}[]", "!"]:
		assert_eq(ChatRules.check_text(catalog, text), "", text)
	for text: String in ["", "   ", "\u00a0", "x".repeat(21), "x".repeat(1000), "two\nlines", "a\ttab", "\u007f", "\u00ad", "\u200b",
			"\u202eback", "Привет", "😀", "a\u0301", "…"]:
		assert_eq(ChatRules.check_text(catalog, text), "bad_line", text.c_escape())
	for text: String in ["Grobnitz!", "a grobnitz", "GROBNITZ"]:
		assert_eq(ChatRules.check_text(catalog, text), "refused_words", text)
	assert_eq(ChatRules.check_text(catalog, "grobnitzers"), "")
	assert_eq(ChatRules.cleaned("  one\u00a0 two   three "), "one two three")


## What the rules let through is what the HUD's body font can draw.
func test_the_shipped_characters_are_the_fonts() -> void:
	var shipped := Catalog.load_default()
	var font: FontFile = load("res://assets/fonts/lilitaone/LilitaOne-Regular.ttf")
	var allowed := 0
	for code: int in range(1, 0x2FFF) + range(0xF900, 0xFFFE) + range(0x1F300, 0x1F700):
		if ChatRules.check_text(shipped, "a%sb" % String.chr(code)) == "":
			allowed += 1
			assert_true(font.has_char(code) or code == 0xA0, "U+%04X" % code)
	assert_true(allowed > 200, "%d characters" % allowed)


func test_a_line_is_made_anew_of_what_it_may_hold() -> void:
	var given := _say("  hi   there ")
	given.merge({"sender_id": "", "by": "me", "deep": [[[]]]})
	assert_eq(ChatRules.said(catalog, given), {"error": "", "content": _say("hi there")})
	assert_eq(given["text"], "  hi   there ", "what was given stays")
	for kind: String in ChatRules.SERVER_KINDS + ["", "SAY", "request"]:
		assert_eq(ChatRules.said(catalog, _say("hi").merged({"kind": kind}, true)), {"error": "bad_line", "content": {}}, kind)
	assert_eq(ChatRules.said(catalog, _say("grobnitz")), {"error": "refused_words", "content": {}})


func test_nothing_malformed_is_said() -> void:
	for wrong: Variant in WRONG:
		assert_eq(ChatRules.said(catalog, wrong)["error"], "bad_line", str(wrong))
		for part: String in ["kind", "id", "text"]:
			if typeof(wrong) == TYPE_STRING and wrong != "" and part == "text":
				continue
			var content := _say("hi")
			content[part] = wrong
			assert_eq(ChatRules.said(catalog, content)["error"], "bad_line", "%s as %s" % [part, str(wrong)])
	for id: String in ["x".repeat(41), "a b", "é", "a\n", "a/b", "a:b", "a_b"]:
		assert_eq(ChatRules.said(catalog, _say("hi", id))["error"], "bad_line", id.c_escape())
	assert_eq(ChatRules.said(catalog, _say("hi", "Aa-09".repeat(8)))["error"], "")


func test_only_so_many_lines_in_so_long() -> void:
	var check := func(recent: Array, now: int = NOW) -> String: return ChatRules.check_pace(catalog, "ann", "new", recent, now)
	assert_eq(check.call([]), "")
	assert_eq(check.call([_line("ann", "a", NOW)]), "")
	var two := [_line("ann", "a", NOW), _line("bob", "x", NOW), _line("ann", "b", NOW - 9)]
	assert_eq(check.call(two), "too_fast")
	assert_eq(check.call(two, NOW + 1), "", "ten seconds later the first is out of it")
	assert_eq(check.call([_line("bob", "a", NOW), _line("bob", "b", NOW), _line("bob", "c", NOW)]), "", "others' do not count")
	assert_eq(check.call([_line("ann", "a", NOW + 90), _line("ann", "b", NOW + 90)]), "", "nor what a clock set back left ahead")
	var told := {"sender_id": "", "content": {"kind": "joined"}, "create_usec": NOW * 1_000_000}
	assert_eq(check.call([told, told, told]), "")


## A line sent twice is told by who sent it and its id, never by the id alone, or anyone could make another's line
## read as sent.
func test_a_repeat_is_the_same_players() -> void:
	var recent := [_line("bob", "one", NOW), _line("ann", "two", NOW - 5000)]
	assert_eq(ChatRules.check_pace(catalog, "ann", "one", recent, NOW), "", "bob's")
	assert_eq(ChatRules.check_pace(catalog, "bob", "one", recent, NOW), "already_sent")
	assert_eq(ChatRules.check_pace(catalog, "ann", "two", recent, NOW), "already_sent", "however long ago")
	recent = [_line("ann", "a", NOW), _line("ann", "b", NOW), _line("ann", "c", NOW)]
	assert_eq(ChatRules.check_pace(catalog, "ann", "c", recent, NOW), "already_sent", "rather than too fast")
	for wrong: Variant in WRONG:
		var odd := {"sender_id": "ann", "content": {"kind": wrong, "id": wrong}, "create_usec": NOW}
		assert_eq(ChatRules.check_pace(catalog, "ann", "a text", [odd], NOW), "", str(wrong))


func _alliance(roles: Dictionary) -> Dictionary:
	return {"alliance_id": "a1", "members": roles.keys().map(func(user: String) -> Dictionary:
		return {"user_id": user, "role": roles[user]})}


func test_what_a_change_is_told_as() -> void:
	var told := func(before: Dictionary, after: Dictionary, by: String) -> Array:
		return ChatRules.told(_alliance(before), _alliance(after), by).map(func(line: Dictionary) -> String:
			return "%s %s %s" % [line["kind"], line["user_id"], line["by"]])
	var base := {"ann": 0, "bob": 2}
	assert_eq(told.call(base, {"ann": 0, "bob": 2, "cid": 2}, "cid"), ["joined cid "])
	assert_eq(told.call(base, {"ann": 0, "bob": 2, "cid": 2}, "ann"), ["joined cid ann"])
	assert_eq(told.call(base, {"ann": 0}, "bob"), ["left bob "])
	assert_eq(told.call(base, {"ann": 0}, "ann"), ["kicked bob ann"])
	assert_eq(told.call(base, {"ann": 0, "bob": 1}, "ann"), ["promoted bob ann"])
	assert_eq(told.call({"ann": 0, "bob": 1}, {"ann": 1, "bob": 0}, "ann"), ["leader bob ann"])
	assert_eq(told.call({"ann": 0, "bob": 1}, base, "ann"), [], "a demotion is not told")
	assert_eq(told.call(base, base, "ann"), [])
	assert_eq(ChatRules.told({}, _alliance(base), "ann"), [], "founded")
	assert_eq(ChatRules.told(_alliance({"ann": 0}), {}, "ann"), [], "dissolved")


func test_a_server_line_names_whom_it_is_about() -> void:
	assert_eq(ChatRules.server_line({"kind": "left", "user_id": "bob", "by": ""}, "Bob", ""), {"kind": "left", "user_id": "bob", "name": "Bob"})
	assert_eq(ChatRules.server_line({"kind": "kicked", "user_id": "bob", "by": "ann"}, "Bob", "Ann"),
		{"kind": "kicked", "user_id": "bob", "name": "Bob", "by": "ann", "by_name": "Ann"})


func test_a_request_and_a_gift_as_lines() -> void:
	var request := {"user_id": "bob", "alliance_id": "a1", "asked_at": 9, "room": 15, "gifts": []}
	var line := ChatRules.units_line(request, "")
	assert_eq(ChatRules.server_line(line, "Bob", ""), {"kind": "asks", "user_id": "bob", "name": "Bob", "asked_at": 9, "room": 15})
	request["gifts"] = [{"user_id": "cid", "at": 9, "units": {"melee": 9}}, {"user_id": "ann", "at": 9, "units": {"melee": 2}}]
	line = ChatRules.units_line(request, "ann")
	assert_eq(ChatRules.server_line(line, "Bob", "Ann"), {"kind": "gave", "user_id": "bob", "name": "Bob", "by": "ann", "by_name": "Ann",
		"asked_at": 9, "units": {"melee": 2}}, "the last gift")


func test_a_kind_is_believed_of_its_sender_alone() -> void:
	assert_true(ChatRules.is_line("ann", _say("hi")))
	assert_false(ChatRules.is_line("", _say("hi")), "the server says nothing as a player")
	for kind: String in ChatRules.SERVER_KINDS:
		assert_true(ChatRules.is_line("", {"kind": kind}))
		assert_false(ChatRules.is_line("ann", {"kind": kind}), "forged")
	for wrong: Variant in WRONG:
		for sender: String in ["", "ann"]:
			assert_false(ChatRules.is_line(sender, {"kind": wrong}))
			assert_false(ChatRules.is_line(sender, {}))
