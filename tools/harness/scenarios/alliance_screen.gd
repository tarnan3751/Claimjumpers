extends OnlineScenario
## The alliance on the screen (docs/reference/hud.md, **Alliance**), by taps and typed text, on the fake among its simulated
## players, or on the loopback server with the same (run_pair.sh alliance_screen --bots).
##
## The button over Expedition opens the panel. In no alliance the player finds one by its name, looks at it, joins an open
## one and leaves it, asks a closed one, takes that back, asks again and is answered by its leader, and founds one, which
## the meters pay for. Then they lead it: a simulated player asks, the badge says so, and is accepted, promoted, demoted,
## promoted, kicked; the settings change, others change the alliance while that is on its way, and another is made
## leader. All of it again with a share of the requests
## and answers lost (--backend-faults sets another), each button pressed until it is so. With the server gone the panel says so,
## and goes on by itself once it is back. Then every state of it on a panel of the scenario's own, at a phone's size and on
## the narrowest screen, up to fifty members and the longest texts, with what that costs; a phone's keyboard; and a
## toast for every notice.

const FROM := 2_000_000_000
const LOSSES := "seed=4,latency=0-40,fail=120,lose=120"
const SLOW := "latency=700"
const SIZES: Array[Vector2i] = [Vector2i(1560, 720), Vector2i(1280, 720)]
const NOTCH := Vector4i(48, 0, 48, 34)
## The longest a simulated leader takes to answer, and a simulated player to ask.
const ANSWERED := 600
const ASKED := 900
const TRIES := 40
const Page := AlliancePanel.Page

var _main: MainScript
var _hud: Hud
var _panel: AlliancePanel
var _area: Rect2


func run(main: MainScript) -> void:
	_main = main
	_hud = main.hud
	_panel = main.hud.alliance()
	var faults: FaultPlan = main.faults if harness.faults_given else FaultPlan.parse(LOSSES)
	set_faults(main, FaultPlan.new())
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	await _to(SIZES[0])
	await _corner()
	await _plays("The Night Foxes")
	await _another_search()
	await _gone()
	say("-- again, with %d of 1000 requests failing and %d answers lost" % [faults.fail_per_mille, faults.lose_per_mille])
	set_faults(main, faults)
	await _plays("Night Foxes 2")
	set_faults(main, FaultPlan.new())
	await _in_step(main, "in step again once the faults are over")
	await _toasts()
	for size: Vector2i in SIZES:
		await _to(size)
		await _looks("wide" if size == SIZES[0] else "narrow")


# --- The parts ----------------------------------------------------------------------

func _corner() -> void:
	say("-- the button")
	_shield_up()
	_hud.set_alliance(true, 3)
	await frames(3)
	var parts: Array[Control] = [_hud.gear_button(), _hud.log_button(), _hud.league_button(), _hud.shield_chip(), _hud.alliance_button(),
		_hud.expedition_button(), _hud.build_button()]
	for i: int in parts.size():
		var rect := parts[i].get_global_rect()
		check(parts[i].is_visible_in_tree() and _area.encloses(rect), "part %d of the corners stands at %s" % [i, rect])
		for other: Control in parts.slice(0, i):
			check(not other.get_global_rect().grow(4).intersects(rect), "clear of the others")
	check(_hud.alliance_badge() == "3", "the badge counts what waits")
	await wait_seconds(_main, 2.2)
	_hud.set_alliance(true, 3)
	await frames(2)
	await screenshot("button")
	_main._refresh_hud()


func _shield_up() -> void:
	_main.online.shield_until = now() + 34_000
	_main._refresh_hud()


## All of what a player does, from none to none.
func _plays(name: String) -> void:
	var is_first := _faults().fail_per_mille == 0
	await _open()
	check(_panel.page() == Page.FIND, "in none, it opens on those there are")
	await _until(_main, func() -> bool: return not _panel.list(Page.FIND).rows().is_empty(), "which come")
	if is_first:
		await screenshot("find")
		await _tap(_panel.tab_button(Page.ASKED))
		await _says_empty(Page.ASKED, AlliancePanel.NONE_ASKED)
		await screenshot("asked-none")
		await _tap(_panel.tab_button(Page.FIND))
	var open: Dictionary = _one(func(alliance: Dictionary) -> bool: return alliance["open"])
	var closed: Dictionary = _one(func(alliance: Dictionary) -> bool: return not alliance["open"])
	say("-- joining %s" % open["name"])
	await _type(_panel.search_field(), (open["name"] as String).to_upper())
	await _tap(_panel.search_button())
	await _until(_main, func() -> bool: return _names() == [open["name"]], "found by its name")
	await _tap_row(open)
	check(_panel.page() == Page.VIEW, "its row opens it")
	await _until(_main, func() -> bool: return _panel.list(Page.VIEW).rows().size() == int(open["members"]), "with its %d members" % open["members"])
	check(_panel.join_button().text == "Join", "to be joined")
	if is_first:
		await screenshot("view-open")
	await _press(_panel.join_button, func() -> bool: return _role() == AllianceRules.PLAIN, "in it")
	await _until(_main, func() -> bool: return _panel.page() == Page.MEMBERS and _panel.list(Page.MEMBERS).rows().size() == int(open["members"]) + 1,
		"the panel turns to it by itself")
	check(not _panel.tab_button(Page.REQUESTS).visible and not _panel.tab_button(Page.SETTINGS).visible, "with no more than its members for a member")
	await _leaves("rejoin later", "Leave")

	say("-- asking %s" % closed["name"])
	for i: int in 12:
		await _find(closed)
		check(_panel.join_button().text == "Request to join", "it is asked")
		await _press(_panel.join_button, func() -> bool: return _main.online.alliance_requests.has(closed["alliance_id"]), "asked")
		check(_panel.join_button().text == "Cancel request" and _panel.note() != "", "it says so: %s" % _panel.note())
		if i == 0:
			if is_first:
				await screenshot("view-asked")
			await _tap(_panel.back_button())
			await _tap(_panel.tab_button(Page.ASKED))
			await _until(_main, func() -> bool: return _panel.list(Page.ASKED).rows().size() == 1, "it stands among those asked")
			await _tap(_panel.list(Page.ASKED).rows()[0] as Button)
			await _press(_panel.join_button, func() -> bool: return _main.online.alliance_requests.is_empty(), "taken back")
			await _press(_panel.join_button, func() -> bool: return not _main.online.alliance_requests.is_empty(), "asked again")
		advance(ANSWERED)
		_main.online.mark_changed()
		await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.alliance_requests.is_empty()), "it is answered")
		if _role() == AllianceRules.PLAIN:
			break
		check(_panel.join_button().text == "Request to join", "no, and the panel has it")
	await _until(_main, func() -> bool: return _panel.page() == Page.MEMBERS, "taken in, and the panel turns to it")
	await _until(_main, func() -> bool: return _hud.toast_text() == OnlineText.news("accepted", closed["name"]), "told: %s" % _hud.toast_text())
	await _leaves("request to join again", "Leave")

	await _founds(name, is_first)
	await _leads(is_first)
	await _tap(_panel.close_button())
	check(not _panel.visible, "closed")


func _founds(name: String, is_first: bool) -> void:
	say("-- founding %s" % name)
	for res: String in _main.catalog.resources:
		_main.state.resources[res] = _main.state.capacity(res) / 2
	_main._refresh_hud()
	await _tap(_panel.tab_button(Page.FOUND))
	var form := _panel.form(Page.FOUND)
	check(form.submit_button().disabled and form.reason() != "", "nothing to found yet: %s" % form.reason())
	await _type(form.name_field(), "Q")
	check(form.submit_button().disabled and form.reason() == OnlineText.REASONS["bad_name"], "a name too short: %s" % form.reason())
	await _type(form.name_field(), name)
	await _type(form.text_field(), "Friendly\nand active")
	check(form.wanted()["name"] == name and form.wanted()["description"] == "Friendly and active", "typed: %s" % form.wanted())
	await _tap(form.choice_button(false))
	check(not form.submit_button().disabled and form.reason() == "" and not form.wanted()["open"], "ready")
	var held := _main.state.resources.duplicate()
	await _press(form.submit_button, func() -> bool: return _role() == AllianceRules.LEADER, "founded")
	var cost: Dictionary = _main.catalog.online["alliance"]["cost"]
	var paid := true
	for res: String in cost:
		paid = paid and int(held[res]) - _main.state.resources[res] == int(cost[res])
	check(paid, "and paid for once: %s" % cost)
	await _until(_main, func() -> bool: return _panel.page() == Page.MEMBERS and _panel.list(Page.MEMBERS).rows().size() == 1, "the panel turns to it")
	if is_first:
		await _tap(_panel.tab_button(Page.REQUESTS))
		await _says_empty(Page.REQUESTS, AlliancePanel.NOBODY_ASKS)
		await screenshot("requests-none")
		await _tap(_panel.tab_button(Page.MEMBERS))
		check(_main.online.alliance["description"] == "Friendly and active" and not _main.online.alliance["open"], "as it was written")


func _leads(is_first: bool) -> void:
	say("-- leading it")
	var id: String = _main.online.alliance["alliance_id"]
	var bot := await _somebody_asks(id)
	if bot == "":
		return
	var waited := _panel.waiting()
	await _press(_answer_button.bind(1), func() -> bool: return _their_role(id, bot) == AllianceRules.PLAIN, "accepted")
	var left := _panel.waiting()
	check(left == waited - 1 and _hud.alliance_badge() == ("" if left == 0 else str(left)) \
		and _panel.tab_button(Page.REQUESTS).text == "Requests" + ("" if left == 0 else " %d" % left), "and one fewer waits, %d" % left)
	await _tap(_panel.tab_button(Page.MEMBERS))
	await _until(_main, func() -> bool: return _panel.list(Page.MEMBERS).rows().size() == 2, "a member more")
	await _tap(_member_row())
	if is_first:
		await screenshot("leader-row")
	for role: int in [AllianceRules.OFFICER, AllianceRules.PLAIN, AllianceRules.OFFICER]:
		await _press(_member_button.bind(0), func() -> bool: return _their_role(id, bot) == role, "promoted" if role == AllianceRules.OFFICER else "demoted")
	await _tap(_member_button(2))
	check(_panel.confirm_words().contains("request to join again"), "asked first, by request only: %s" % _panel.confirm_words())
	await _tap(_panel.decline_button())
	await _press(_member_button.bind(2), func() -> bool: return _their_role(id, bot) == -1, "put out, once confirmed", "Kick ")
	await _tap(_panel.tab_button(Page.SETTINGS))
	var form := _panel.form(Page.SETTINGS)
	await _type(form.text_field(), "Request to join")
	await _press(form.submit_button, func() -> bool: return _main.online.alliance["description"] == "Request to join", "the settings change")
	if is_first:
		await _changes_meanwhile(id, form)
	bot = await _somebody_asks(id)
	if bot == "":
		return
	await _press(_answer_button.bind(1), func() -> bool: return _their_role(id, bot) == AllianceRules.PLAIN, "another is accepted")
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().contains("leader first") and not _panel.confirm_button().visible, "a leader who is not alone is told: %s" % _panel.confirm_words())
	await _tap(_panel.decline_button())
	await _tap(_panel.tab_button(Page.MEMBERS))
	await _until(_main, func() -> bool: return _panel.list(Page.MEMBERS).rows().size() == 2, "both are there")
	await _tap(_member_row())
	await _press(_member_button.bind(0), func() -> bool: return _their_role(id, bot) == AllianceRules.OFFICER, "made an officer")
	await _press(_member_button.bind(1), func() -> bool: return _role() == AllianceRules.OFFICER, "the lead passed, once confirmed", "Make ")
	check(not _panel.tab_button(Page.SETTINGS).visible and _panel.tab_button(Page.REQUESTS).visible, "what opens is an officer's now")
	await _leaves("request to join again", "Leave")


## Others change the alliance while something of the player's own is on its way: its answer may be older than that, one
## the server has kept from an earlier try, so the alliance is looked at once more when it is over, and once only.
func _changes_meanwhile(id: String, form: AllianceForm) -> void:
	await _until(_main, func() -> bool: return not _main.online._busy, "the client is done")
	var shown := [0]
	var count := func(_id: String) -> void: shown[0] += 1
	_main.online.alliance_shown.connect(count)
	set_faults(_main, FaultPlan.parse(SLOW))
	await _type(form.text_field(), "Request to join, we're quick")
	await _tap(form.submit_button())
	check(_panel.is_working(), "something is on its way")
	# With none waiting to be told, this one is told at once and not after the answer.
	_main.online._nudge_at = OnlineClient.NEVER
	_main.online._nudged_at = -OnlineClient.LOOK_MSEC
	_main.online._on_notice({"code": OnlineApi.NOTICE_ALLIANCE, "content": {"alliance_id": id}})
	await frames(3)
	check(_panel.is_working() and shown[0] == 0, "and the alliance changes meanwhile")
	await _until(_main, func() -> bool: return not _panel.is_working(), "it is done")
	set_faults(_main, FaultPlan.new())
	await _until(_main, func() -> bool: return not _main.online._busy, "the client is done")
	await frames(10)
	check(shown[0] == 2, "its own answer, and one look after it: %d" % shown[0])
	_main.online.alliance_shown.disconnect(count)


## Leaves, answering the question, which has `words`.
func _leaves(words: String, yes: String) -> void:
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().contains(words) and _panel.confirm_button().text == yes, "asked first: %s" % _panel.confirm_words())
	await _tap(_panel.decline_button())
	check(_role() >= 0 and not _panel.is_working(), "and nothing done for a no")
	await _press(_panel.leave_button, func() -> bool: return _main.online.alliance.is_empty(), "out", "Leave ")
	check(_panel.page() == Page.FIND, "the panel turns to those there are")


## A tab with nothing in it, tapped as it stands: it says so, and still does once whatever it asked for has come.
func _says_empty(page: Page, words: String) -> void:
	var list := _panel.list(page)
	await _until(_main, func() -> bool: return list.shown == AllianceList.Shown.EMPTY and list.message() == words, "nothing there: '%s'" % words)
	await _until(_main, func() -> bool: return not _main.online._busy, "all is answered")
	await frames(3)
	check(list.message() == words, "and still '%s'" % list.message())


## Another name searched for before the first has its answer: that one is never shown under it, whether its own comes or not.
func _another_search() -> void:
	say("-- one search after another")
	await _open()
	await _until(_main, func() -> bool: return _names().size() >= 2, "there are some")
	var first: String = _names()[0]
	var second: String = _names()[1]
	set_faults(_main, FaultPlan.parse(SLOW))
	for fails: bool in [false, true]:
		await _until(_main, func() -> bool: return not _main.online._busy, "all is answered")
		if fails:
			_faults().next = [FaultPlan.Outcome.NONE, FaultPlan.Outcome.FAIL, FaultPlan.Outcome.FAIL, FaultPlan.Outcome.FAIL] as Array[FaultPlan.Outcome]
		for name: String in [first, second]:
			await _type(_panel.search_field(), name)
			await _tap(_panel.search_button())
		var list := _panel.list(Page.FIND)
		var wrong := []
		for i: int in FRAMES:
			if _names().has(first):
				wrong = _names()
			if list.shown == AllianceList.Shown.FAILED or _names() == [second]:
				break
			await frames(1)
		check(wrong.is_empty(), "no answer to '%s' under '%s' %s" % [first, second, wrong])
		check((list.shown == AllianceList.Shown.FAILED and list.retry_button().is_visible_in_tree()) if fails else _names() == [second],
			"but %s" % (list.message().replace("\n", ". ") if fails else str(_names())))
	# A page of the first search comes after the second has begun.
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.is_online()) and not _main.online._busy \
		and _names() == [second], "all is answered")
	await _type(_panel.search_field(), first)
	await _tap(_panel.search_button())
	var found: Array = _main.online.alliances_found
	_main.online.alliances_found = found + [found[0].merged({"name": "A page late"}, true)]
	_main.online.alliances_searched.emit()
	check(_panel.list(Page.FIND).shown == AllianceList.Shown.LOADING, "a page of an older search is not shown under it: %s" % str(_names()))
	await _until(_main, func() -> bool: return _names() == [first], "but its own answer")
	set_faults(_main, FaultPlan.new())
	# The list's end is neared, and the client has no more after all.
	_main.online._search_cursor = ""
	_panel._has_more = true
	_panel.list(Page.FIND).end_neared.emit()
	check(not _panel._is_searching and not _panel._has_more, "a page there is none of is not waited for")
	await _type(_panel.search_field(), "")
	await _tap(_panel.search_button())
	await _until(_main, func() -> bool: return _names().size() >= 2, "and the next search has its answer")
	await _tap(_panel.close_button())


func _gone() -> void:
	say("-- the server gone")
	set_server_down(_main, true)
	await _until(_main, func() -> bool: return not _main.online.is_online() and not _main.online._busy, "offline")
	_panel._found = []
	await _tap(_hud.alliance_button())
	var list := _panel.list(Page.FIND)
	check(list.shown == AllianceList.Shown.FAILED and list.message() == OnlineText.no_session(_main.online), "it says why: %s" % list.message())
	check(list.retry_button().is_visible_in_tree(), "with Retry")
	await screenshot("no-session")
	await _tap(list.retry_button())
	await frames(4)
	check(list.shown == AllianceList.Shown.FAILED, "which asks again")
	set_server_down(_main, false)
	_main.online.wake()
	await _until(_main, func() -> bool: return list.shown == AllianceList.Shown.ROWS, "and they come by themselves with the server")
	await _tap(_panel.close_button())


## A toast in words for every notice there is.
func _toasts() -> void:
	say("-- the news")
	await wait_seconds(_main, 2.6)
	var content := {"alliance_id": "none", "name": "The Night Foxes", "player": {"user_id": "u", "name": "NyxHawk"}}
	var constants := (AllianceRules as GDScript).get_script_constant_map()
	var kinds := constants.keys().filter(func(key: String) -> bool: return key.begins_with("TOLD_")).map(func(key: String) -> String: return constants[key])
	check(kinds.size() == 8, "%d kinds" % kinds.size())
	for kind: String in kinds:
		_main.online.noticed.emit([{"id": kind, "subject": kind, "code": 1, "content": content, "create_time": now()}])
	for kind: String in kinds:
		var words := OnlineText.asking(["NyxHawk"]) if kind == "asked" else OnlineText.news(kind, "The Night Foxes")
		await _until(_main, func() -> bool: return _hud.toast_text() == words, "%s: %s" % [kind, words])
		await wait_seconds(_main, 0.2)
		await screenshot("toast-" + kind)
	check(OnlineText.asking(["A", "B", "C"]) == "A and 2 more want to join", "several who ask are told of at once")
	var without := []
	for key: String in constants:
		if key.begins_with("ERR_") and not OnlineText.REASONS.has(constants[key]):
			without.append(constants[key])
	check(without.is_empty(), "every refusal has its words %s" % str(without))
	await wait_seconds(_main, 2.6)


# --- Every state, on a panel that nobody answers -------------------------------------------

func _looks(where: String) -> void:
	say("-- every state, %s" % where)
	var own := _panel
	_panel = AlliancePanel.new()
	_hud._base.add_child(_panel)
	_panel.setup(_main.catalog, _hud.preview())
	var found := []
	for i: int in 24:
		found.append(_alliance("a%d" % i, ["The Night Foxes", "Iron Wolves", "W.W.W. & Sons", "Moon Squad"][i % 4], i % 3 != 1, [7, 30, 12, 28][i % 4], i))
	_panel.set_standing("me", {}, ["a1"])
	_panel.open()
	await _shot(where, "list-loading")
	# The very first search fails, and something else happens after it.
	_panel.show_failed("search", OnlineText.alliance_reason("timeout"))
	_panel.set_means("none", "none", [])
	_panel.set_means("", "", [])
	_panel.set_standing("me", {}, ["a1", "a2"])
	_panel.set_standing("me", {}, ["a1"])
	check(_panel.list(Page.FIND).shown == AllianceList.Shown.FAILED and _panel.list(Page.FIND).retry_button().is_visible_in_tree(),
		"it stays, with Retry: %s" % _panel.list(Page.FIND).message().replace("\n", ". "))
	await _shot(where, "list-failed-later")
	_panel.show_found(found.slice(0, 20), true)
	await _shot(where, "list-results")
	var more := [0]
	_panel.wanted_more.connect(func() -> void: more[0] += 1)
	var kept := _panel.list(Page.FIND).rows()[0]
	await _drag(_panel.list(Page.FIND).get_global_rect().get_center() + Vector2(0, 100), Vector2(0, -60), 30)
	check(more[0] == 1, "scrolled to its end, the list asks for more, once")
	_panel.show_found(found, false)
	await frames(2)
	check(_panel.list(Page.FIND).rows().size() == 24 and _panel.list(Page.FIND).rows()[0] == kept, "which follow those there are")
	_panel.list(Page.FIND).scroll_to_top()
	_panel._ask_search("Zz")
	_panel.show_found([], false)
	await _shot(where, "list-empty")
	_panel._ask_search("Foxes")
	_panel.show_failed("search", OnlineText.alliance_reason("timeout"))
	await _shot(where, "list-failed")
	await _tap(_panel.tab_button(Page.ASKED))
	_panel.show_view(_view(found[1], 30, 0))
	await _shot(where, "asked")

	_panel._look_at(found[0].merged({"asked": false}))
	_panel.show_view(_view(found[0], 7, 0))
	await _shot(where, "view-open")
	_panel._look_at(found[4].merged({"open": false}, true))
	_panel.show_view(_view(found[4].merged({"open": false}, true), 7, 0))
	await _shot(where, "view-closed")
	_panel._look_at(found[1])
	await _shot(where, "view-asked")

	_panel._go(Page.FOUND)
	var form := _panel.form(Page.FOUND)
	await _shot(where, "form-empty")
	form.name_field().text = "No * stars"
	form.text_field().text = "Friendly and active"
	form._check()
	await _shot(where, "form-refused")
	form.name_field().text = "The Night Foxes"
	form._check()
	await _shot(where, "form-ready")
	_panel.set_means("", OnlineText.alliance_reason("cannot_afford"), ["crystal"])
	await _shot(where, "form-short")
	_panel.set_means(OnlineText.alliance_reason("needs_beacon"), OnlineText.alliance_reason("needs_beacon"), [])
	await _shot(where, "form-no-beacon")
	_panel.set_means("", "", [])
	await _keyboard(where, form)

	for role: int in [AllianceRules.PLAIN, AllianceRules.OFFICER, AllianceRules.LEADER]:
		var name: String = ["leader", "officer", "member"][role]
		_panel.set_standing("me", found[0].merged({"role": role}), [])
		_panel._go(Page.MEMBERS)
		_panel.show_view(_view(found[0], 7, 4, role))
		check(_panel.tab_button(Page.REQUESTS).visible == (role <= AllianceRules.OFFICER) and _panel.waiting() == (4 if role <= AllianceRules.OFFICER else 0),
			"who asks is for those who answer")
		await _shot(where, "own-" + name)
	await _tap(_member_row())
	check(_member_words() == ["Demote", "Make leader", "Kick"], "what a leader may do to an officer: %s" % str(_member_words()))
	await _shot(where, "own-leader-actions")
	await _tap(_member_button(1))
	await _shot(where, "confirm-lead")
	await _tap(_panel.decline_button())
	await _tap(_member_button(2))
	check(_panel.confirm_words().contains("rejoin later"), "who is put out of an open one can come back: %s" % _panel.confirm_words())
	await _shot(where, "confirm-kick")
	# Somebody else has changed how it is joined: its view says so before the player's standing does.
	var closed := found[0].merged({"open": false}, true) as Dictionary
	_panel.show_view(_view(closed, 7, 4, AllianceRules.LEADER))
	check(_panel.confirm_words() == "", "the question goes with the way of joining it was asked under")
	await frames(4)
	await _tap(_member_button(2))
	check(_panel.confirm_words().contains("request to join again"), "and is asked anew by the new one: %s" % _panel.confirm_words())
	await _shot(where, "confirm-kick-closed")
	_panel.show_view(_view(closed, 1, 4, AllianceRules.LEADER))
	check(_panel.confirm_words() == "", "the question goes with the member it was about")
	_panel.show_view(_view(found[0], 7, 4, AllianceRules.LEADER))
	await _tap(_panel.leave_button())
	await _shot(where, "confirm-lead-first")
	_panel.set_standing("me", found[0].merged({"role": 1}), [])
	check(_panel.confirm_words() == "", "the question goes with the role it was asked under")
	_panel.set_standing("me", found[0].merged({"role": 0}), [])
	# The last other member has left, and the standing has not heard yet.
	_panel.show_view(_view(found[0].merged({"members": 1}, true), 1, 4, AllianceRules.LEADER))
	check(_panel._count.text.begins_with("1 of"), "as many members as there are rows: %s" % _panel._count.text)
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().begins_with("Disband ") and _panel.confirm_button().text == "Disband", "and leaving ends it")
	await _shot(where, "confirm-dissolve")
	await _tap(_panel.decline_button())
	_panel.show_view(_view(found[0], 7, 4, AllianceRules.LEADER))
	_panel.set_standing("me", found[0].merged({"role": AllianceRules.PLAIN}), [])
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().contains("rejoin later"), "one who leaves an open one can come back: %s" % _panel.confirm_words())
	await _shot(where, "confirm-leave")
	_panel.show_view(_view(closed, 7, 4, AllianceRules.LEADER))
	check(_panel.confirm_words() == "", "this question goes too")
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().contains("request to join again"), "and is asked anew: %s" % _panel.confirm_words())
	await _shot(where, "confirm-leave-closed")
	# The standing told of it last: it counts, whatever the older view has.
	_panel.set_standing("me", closed.merged({"role": AllianceRules.PLAIN}), [])
	_panel.set_standing("me", found[0].merged({"role": AllianceRules.PLAIN}), [])
	check(_panel.confirm_words() == "", "nor does it stay when the standing says otherwise")
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().contains("rejoin later"), "which is then believed: %s" % _panel.confirm_words())
	_panel.show_view(_view(found[0], 7, 4, AllianceRules.LEADER))
	await _tap(_panel.decline_button())
	_panel.set_standing("me", found[0].merged({"role": 0}), [])
	await _tap(_panel.tab_button(Page.REQUESTS))
	await _shot(where, "requests")
	var pressed_at := _answer_button(1)
	await _tap(pressed_at)
	check(_panel.is_working() and pressed_at.disabled and pressed_at.text == "Accepting..." and _panel.leave_button().disabled,
		"one thing at a time, and its button says so")
	await _shot(where, "requests-working")
	await _tap(_panel.tab_button(Page.SETTINGS))
	await _type(_panel.form(Page.SETTINGS).text_field(), "Typed meanwhile")
	check(_panel.form(Page.SETTINGS).reason() == "" and _panel.form(Page.SETTINGS).submit_button().disabled, "Save waits too, whatever is typed")
	await _tap(_panel.tab_button(Page.REQUESTS))
	pressed_at = _answer_button(1)
	_panel.finish()
	check(not _panel.form(Page.SETTINGS).submit_button().disabled and pressed_at.text == "Accept" and not pressed_at.disabled and not _panel.leave_button().disabled, "and they are back")
	_panel.show_view(_view(found[0], 7, 0, 0))
	await _shot(where, "requests-none")
	await _tap(_panel.tab_button(Page.SETTINGS))
	await _shot(where, "settings")
	await _fullest(where)
	_panel.set_session("%s\n%s" % [OnlineText.STOPPED["superseded"], OnlineText.STOPPED_STILL], true)
	_panel._go(Page.MEMBERS)
	check(not _panel.leave_button().is_visible_in_tree() and not _panel.list(Page.VIEW).retry_button().is_visible_in_tree(), "with nothing to press")
	await _shot(where, "stopped")
	_panel.queue_free()
	_panel = own


## Fifty members, whatever the rules allow now, with the longest name and description, and what they cost.
func _fullest(where: String) -> void:
	_panel.visible = false
	await frames(8)
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var inside := _panel.find_children("*", "", true, false).size()
	var rules: Dictionary = _main.catalog.online["alliance"]
	var alliance := _alliance("full", "W".repeat(int(rules["name_max"])), true, 50, 5).merged({"max_members": 50, "points": 50 * RaidTargets.MOST_POINTS,
		"description": "W".repeat(int(rules["description_max"]))}, true)
	var view := _view(alliance, 50, 50, 0)
	for member: Dictionary in view["roster"]:
		member["name"] = "W".repeat(40)
		member["points"] = RaidTargets.MOST_POINTS
	_panel.set_standing("me", alliance.merged({"role": 0}), [])
	_panel.show_chat([] as Array[Dictionary], 0, true)
	_panel.open()
	_panel.show_chat([] as Array[Dictionary], 120, true)
	var started := Time.get_ticks_usec()
	_panel.show_view(view)
	say("fifty members' rows are built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	_panel.show_view(view.duplicate(true))
	_panel.set_standing("me", alliance.merged({"role": 0}), [])
	say("and shown the same again in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	await frames(8)
	say("the fullest panel: %d nodes in it (%d without rows), %d more in the tree, %d draw calls more" % [_panel.find_children("*", "", true, false).size(),
		inside, Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) - draws])
	check(_panel.list(Page.MEMBERS).rows().size() == 50, "fifty members")
	await _shot(where, "fullest")
	check(_panel.card().size.is_equal_approx(AlliancePanel.SIZE), "the longest tabs and a full left column leave the card its size: %s" % _panel.card().size)
	var settings := _panel.tab_button(Page.SETTINGS).get_global_rect()
	check(settings.size.y >= 56.0 and settings.end.y < _panel.leave_button().get_global_rect().position.y and settings.end.x <= _panel.tab_button(Page.MEMBERS).get_global_rect().position.x,
		"Settings stands over Leave, beside the page: %s" % settings)
	_panel.show_chat([] as Array[Dictionary], 0, true)
	await _drag(_panel.list(Page.MEMBERS).get_global_rect().get_center() + Vector2(0, 100), Vector2(0, -20), 10)
	# It swings on after the finger is up, for as long as the frames take.
	var last := [-1, 0]
	await _until(_main, func() -> bool:
		var stands := _panel.list(Page.MEMBERS).scroller().scroll_vertical
		last[1] = last[1] + 1 if stands == last[0] else 0
		last[0] = stands
		return last[1] >= 20, "the list comes to rest")
	var at := _panel.list(Page.MEMBERS).scroller().scroll_vertical
	var newer := view.duplicate(true)
	newer["roster"][1]["points"] = 7
	_panel.show_view(newer)
	await frames(4)
	check(at > 50 and _panel.list(Page.MEMBERS).scroller().scroll_vertical == at and AlliancePanel.texts(_panel.list(Page.MEMBERS).rows()[1])[3] == "7",
		"a drag on the rows scrolls them, to %d, and a newer view leaves them there (%d)" % [at, _panel.list(Page.MEMBERS).scroller().scroll_vertical])


## A keyboard over the lower half of the screen: every field typed in stands clear of it.
func _keyboard(where: String, form: AllianceForm) -> void:
	var height := _main.get_viewport().get_visible_rect().size.y * 0.55
	var before := _panel.card().position
	for field: Control in [form.name_field(), form.text_field()]:
		await _tap_at(field)
		check(_main.get_viewport().gui_get_focus_owner() == field, "a tap goes into the field")
		_panel.lift(height)
		await frames(2)
		check(field.get_global_rect().end.y <= _main.get_viewport().get_visible_rect().size.y - height and field.get_global_rect().position.y >= 0.0,
			"the field at %s stands clear of a keyboard %d tall" % [field.get_global_rect(), roundi(height)])
	await screenshot("%s-form-keyboard" % where, true)
	await tap_screen(_main, _panel.card().get_global_rect().position + Vector2(150, 400))
	await frames(2)
	check(_main.get_viewport().gui_get_focus_owner() == null and _panel.card().position.is_equal_approx(before), "a touch beside it ends the typing, the card back in its place")


func _alliance(id: String, name: String, open: bool, members: int, i: int) -> Dictionary:
	return {"alliance_id": id, "name": name, "description": "Friendly and active. We raid every day, donate when you can.", "open": open,
		"emblem": {"shape": i % 12, "color": i % 8}, "points": 31_000 - i * 970, "members": members, "max_members": 30}


## A view with the player among its `members`, in `role` (-1 for not), and `asking` players who ask.
func _view(alliance: Dictionary, members: int, asking: int, role: int = -1) -> Dictionary:
	var people := []
	var askers := []
	for i: int in maxi(members, asking):
		var person := {"user_id": "u%d" % i, "name": ["NyxHawk", "FlintDrift", "KodaAce", "PixelOnyx", "LyraDrift", "EchoHawk"][i % 6], "cc": 3 + i % 8,
			"points": 1298 - 17 * i, "tier": 1}
		if i < members:
			people.append(person.merged({"role": 0 if i == 0 else 1 if i < 3 else 2, "joined_at": 0}))
		if i < asking:
			askers.append(person.merged({"user_id": "k%d" % i, "at": 0}, true))
	if role >= 0:
		var mine: int = [0, 1, 4][role] if members > 4 else 0
		people[mine] = people[mine].merged({"user_id": "me", "name": "You", "role": role}, true)
	return alliance.merged({"roster": people, "asking": askers if role >= 0 and role <= 1 else []})


# --- Helpers ---------------------------------------------------------------------------

func _shot(where: String, name: String, may_repeat: bool = false) -> void:
	await frames(4)
	var card := _panel.card().get_global_rect()
	var out := PackedStringArray()
	for node: Node in _panel.card().find_children("*", "Control", true, false):
		var part := node as Control
		if (part is Label or part is Button) and part.is_visible_in_tree() and not _scrolls(part) and not card.encloses(part.get_global_rect()):
			out.append(str(part.get("text")))
	check(_area.encloses(card) and out.is_empty(), "%s: the card lies inside the safe area with everything in it %s" % [name, str(out)])
	await screenshot("%s-%s" % [where, name], may_repeat)


static func _scrolls(part: Node) -> bool:
	while part != null and not part is ScrollContainer:
		part = part.get_parent()
	return part != null


func _faults() -> FaultPlan:
	return _main.online.backend().get("faults")


func _role() -> int:
	return _main.online.alliance.get("role", -1)


func _their_role(id: String, user: String) -> int:
	for entry: Dictionary in _main.online.alliance_seen(id).get("roster", []):
		if entry["user_id"] == user:
			return entry["role"]
	return -1


func _open() -> void:
	# A toast of before lies over the button's way or not; the panel is opened by its button.
	await _tap(_hud.alliance_button())
	check(_panel.visible, "the button opens the panel")


## `done`, the client woken while it is not.
func _woken(done: Callable) -> bool:
	if done.call():
		return true
	if not _main.online._busy:
		_main.online.wake()
	return false


## Presses `button` until `done`: with answers lost it may have to be pressed again. `question` is how the question that comes
## first begins, "" for none.
func _press(button: Callable, done: Callable, what: String, question: String = "") -> void:
	for i: int in TRIES:
		if done.call():
			break
		var act: Button = button.call()
		if act == null or act.disabled or not act.is_visible_in_tree():
			_main.online.wake()
			await frames(4)
			continue
		await _tap(act)
		if question != "":
			check(_panel.confirm_words().begins_with(question), "asked first: %s" % _panel.confirm_words())
			await _tap(_panel.confirm_button())
		for frame: int in FRAMES:
			if not _panel.is_working():
				break
			await frames(1)
		check(not _panel.is_working(), "%s: over" % what)
		# What the next beat says of one whose answers were lost.
		for frame: int in 200:
			if done.call() or _main.online.is_online() and not _main.online._busy and _main.online._next_at != 0:
				break
			await frames(1)
	check(done.call(), what if done.call() else "%s (%s)" % [what, _hud.toast_text()])
	await frames(3)


## The alliance `wanted` found among those there are, and opened.
func _find(wanted: Dictionary) -> void:
	if _panel.page() == Page.VIEW:
		return
	await _tap(_panel.tab_button(Page.FIND))
	await _type(_panel.search_field(), "")
	await _tap(_panel.search_button())
	await _until(_main, func() -> bool:
		if _panel.list(Page.FIND).shown == AllianceList.Shown.FAILED:
			_main.online.wake()
			_panel.list(Page.FIND).retry_button().pressed.emit()
		return _names().has(wanted["name"]), "%s is among them" % wanted["name"])
	await _tap_row(wanted)


func _one(fits: Callable) -> Dictionary:
	for alliance: Dictionary in _main.online.alliances_found:
		if fits.call(alliance) and int(alliance["members"]) < int(alliance["max_members"]):
			return alliance
	return {}


func _names() -> Array:
	return _panel.list(Page.FIND).rows().map(func(row: Node) -> String: return AlliancePanel.texts(row)[0])


func _tap_row(wanted: Dictionary) -> void:
	for row: Node in _panel.list(Page.FIND).rows():
		if AlliancePanel.texts(row)[0] == wanted["name"]:
			_panel.list(Page.FIND).scroller().ensure_control_visible(row as Control)
			await frames(2)
			await _tap(row as Button)
			return
	check(false, "no row of %s" % wanted["name"])


## Waits for a simulated player to ask to join, by the badge, with the requests open; their id.
func _somebody_asks(id: String) -> String:
	for i: int in 4:
		advance(ASKED)
		_main.online.mark_changed()
		for frame: int in 600:
			if _hud.alliance_badge() != "" or not _woken(func() -> bool: return _main.online.is_online() and not _main.online._dirty) and frame > 590:
				break
			await frames(1)
		if _hud.alliance_badge() != "":
			break
	check(_hud.alliance_badge() == str(_panel.waiting()) and _panel.waiting() > 0, "the badge says that %s ask" % _hud.alliance_badge())
	await _tap(_panel.tab_button(Page.REQUESTS))
	await _until(_main, func() -> bool: return _panel.list(Page.REQUESTS).rows().size() == _panel.waiting() and _panel.waiting() > 0, "and here they are")
	check(_panel.tab_button(Page.REQUESTS).text == "Requests %d" % _panel.waiting(), "the tab has their number")
	var asking: Array = _main.online.alliance_seen(id).get("asking", [])
	return asking[0]["user_id"] if not asking.is_empty() else ""


## The first request's button: 0 Decline, 1 Accept; null when there is none.
func _answer_button(index: int) -> Button:
	var rows := _panel.list(Page.REQUESTS).rows()
	return rows[0].find_children("*", "Button", true, false)[index] if not rows.is_empty() else null


## The first member's row that opens, and its buttons.
func _member_row() -> Button:
	for row: Node in _panel.list(Page.MEMBERS).rows():
		if row is VBoxContainer:
			return row.get_child(0) as Button
	return null


func _member_button(index: int) -> Button:
	var row := _member_row()
	if row == null:
		return null
	var acts := (row.get_parent().get_child(1) as Control).get_children()
	if not (row.get_parent().get_child(1) as Control).visible:
		row.pressed.emit()
	return acts[index] as Button if index < acts.size() else null


func _member_words() -> Array:
	return (_member_row().get_parent().get_child(1) as Control).get_children().map(func(act: Node) -> String: return (act as Button).text)


func _tap(button: Button) -> void:
	await tap_screen(_main, button.get_global_rect().get_center())


func _tap_at(field: Control) -> void:
	await tap_screen(_main, field.get_global_rect().get_center())


## Types `text` in `field` in place of what it holds, a key a character, into whatever has the focus after a tap on it.
func _type(field: Control, text: String) -> void:
	field.set("text", "")
	if field is TextEdit:
		(field as TextEdit).text_changed.emit()
	else:
		(field as LineEdit).text_changed.emit("")
	await _tap_at(field)
	for i: int in text.length():
		for pressed: bool in [true, false]:
			var key := InputEventKey.new()
			key.pressed = pressed
			if text[i] == "\n":
				key.keycode = KEY_ENTER
			else:
				key.unicode = text.unicode_at(i) if pressed else 0
			Input.parse_input_event(key)
	await frames(3)


func _drag(from: Vector2, step: Vector2, steps: int) -> void:
	var transform := _main.get_viewport().get_final_transform()
	touch_screen(_main, from, true)
	await frames(1)
	for i: int in steps:
		var drag := InputEventScreenDrag.new()
		drag.position = transform * (from + step * (i + 1))
		drag.relative = transform.basis_xform(step)
		Input.parse_input_event(drag)
		await frames(1)
	touch_screen(_main, from + step * steps, false)
	await frames(2)


func _to(size: Vector2i) -> void:
	_main.get_window().size = size
	await frames(4)
	_area = _main.get_viewport().get_visible_rect().grow_individual(-NOTCH.x, -NOTCH.y, -NOTCH.z, -NOTCH.w)
	_hud.apply_safe_area(_area)
	await frames(2)
