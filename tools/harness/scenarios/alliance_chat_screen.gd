extends "res://tools/harness/scenarios/alliance_screen.gd"
## The alliance's chat on the screen (docs/reference/hud.md, **Alliance**, **Chat**), by taps and typed text, on the fake among
## its simulated members, or on the loopback server with the same (run_pair.sh alliance_chat_screen --bots).
##
## The player joins an open alliance and opens its chat, where what was said before stands; says a line, which is dim until
## it is said; hears simulated members, whose lines come by themselves; is told of a refused word as it is typed and of one
## line too many on the line itself, sends that again and removes another; finds the badge when the panel was closed, and the
## chat first as it opens; and is out of the alliance while typing, which takes the tab away. Then it all again with a share
## of the requests and answers lost (--backend-faults sets another). Last every state on a panel nobody answers, at a phone's
## size and on the narrowest screen, up to a full room of the longest lines, with what that costs.

const LATER := 1800
const WORD := "grobnitz"
## A finger's swipe, in px a second.
const SWIPE_SPEED := 900.0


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
	_words()
	await _joins_one()
	await _talks()
	await _hears()
	await _badge()
	await _put_out()
	say("-- again, with %d of 1000 requests failing and %d answers lost" % [faults.fail_per_mille, faults.lose_per_mille])
	set_faults(main, faults)
	await _joins_one()
	await _talks_through()
	set_faults(main, FaultPlan.new())
	await _put_out()
	check(not main.online.chat.is_open(), "and the room is left")
	await wait_seconds(main, 2.6)
	for size: Vector2i in SIZES:
		await _to(size)
		await _states("wide" if size == SIZES[0] else "narrow")


# --- The parts ----------------------------------------------------------------------

func _chat() -> ChatPage:
	return _panel.chat()


## Every code a line can be refused with, and every kind the server says, has its words, but for those of units: the
## chat passes over them until asking and giving have a screen.
func _words() -> void:
	var without := []
	var constants := (ChatRules as GDScript).get_script_constant_map()
	for key: String in constants:
		if key.begins_with("ERR_") and not OnlineText.REASONS.has(constants[key]):
			without.append(constants[key])
	for kind: String in ChatRules.SERVER_KINDS:
		if not OnlineShapes.UNIT_LINES.has(kind) and OnlineText.chat_line({"kind": kind, "name": "A", "by_name": "B"}) == "":
			without.append(kind)
	check(without.is_empty() and OnlineText.REASONS.has(OnlineChat.ERR_NOT_OPEN), "every refusal and every kind has its words %s" % str(without))


func _joins_one() -> void:
	say("-- into an alliance")
	await _open()
	await _until(_main, func() -> bool:
		if _panel.list(Page.FIND).shown == AllianceList.Shown.FAILED:
			_panel.list(Page.FIND).retry_button().pressed.emit()
		return not _names().is_empty(), "there are some")
	check(not _panel.tab_button(Page.CHAT).visible, "no chat for a player in none")
	await _tap_row(_one(func(alliance: Dictionary) -> bool: return alliance["open"]))
	await _press(_panel.join_button, func() -> bool: return _role() == AllianceRules.PLAIN, "in one")
	await _until(_main, func() -> bool: return _panel.tab_button(Page.CHAT).visible, "and it has a chat")
	await _tap(_panel.tab_button(Page.CHAT))
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.chat.is_open()), "in the room")
	await _until(_main, func() -> bool: return _chat().row_texts().size() >= mini(2, _main.online.chat.lines().size()) and not _chat().row_texts().is_empty(),
		"with what was said before")
	check(_chat().row_texts()[-1][0].ends_with(" joined"), "last that the player joined: %s" % _chat().row_texts()[-1][0])


func _talks() -> void:
	say("-- talking")
	set_faults(_main, FaultPlan.parse("latency=400"))
	await _says("  Hello   from orbit ")
	var row := _chat().rows()[-1] as Control
	check(_said_text(row) == "Hello from orbit" and row.modulate.a < 1.0, "a line stands there at once, dim")
	check(_chat().field().text == "" and _main.get_viewport().gui_get_focus_owner() == _chat().field(), "the field is empty for the next, and typed in still")
	await screenshot("sending")
	await _until(_main, func() -> bool: return (_chat().rows()[-1] as Control).modulate.a == 1.0, "and is said")
	check(_said_text(_chat().rows()[-1]) == "Hello from orbit", "as it was")
	set_faults(_main, FaultPlan.new())

	var refused: Array = _main.catalog.online["alliance"]["refused_words"]
	_main.catalog.online["alliance"]["refused_words"] = [WORD]
	await _type(_chat().field(), "You %s!" % WORD)
	check(_chat().send_button().disabled and _chat().note() == OnlineText.REASONS["refused_words"], "a refused word is told of as it is typed: %s" % _chat().note())
	check(_is_at_end(), "the list as it was")
	await frames(3)
	await screenshot("refused-word")
	_main.catalog.online["alliance"]["refused_words"] = refused
	await _type(_chat().field(), "Привет")
	check(_chat().send_button().disabled and _chat().note() == OnlineText.REASONS["bad_line"], "and what cannot be drawn: %s" % _chat().note())
	await _type(_chat().field(), "x".repeat(150))
	check(_chat().note() == "150 / 160" and not _chat().send_button().disabled, "a long line's letters are counted: %s" % _chat().note())

	advance(int(_main.catalog.online["chat"]["seconds"]))
	for i: int in 6:
		await _says("Line %d" % i)
	await _until(_main, func() -> bool: return _failed_key() != "", "the sixth in a row fails")
	var key := _failed_key()
	check(AlliancePanel.texts(_chat().rows()[-1]).has(OnlineText.REASONS["too_fast"]), "and says why: %s" % str(AlliancePanel.texts(_chat().rows()[-1])))
	await frames(4)
	await screenshot("too-fast")
	advance(int(_main.catalog.online["chat"]["seconds"]))
	await _tap(_chat().actions(key)[1] as Button)
	await _until(_main, func() -> bool: return _failed_key() == "" and _state_of(key) == OnlineChat.SAID, "sent again, it is said")

	set_server_down(_main, true)
	await _until(_main, func() -> bool: return not _main.online.is_online(), "the server is gone")
	await _says("Anybody?")
	await _until(_main, func() -> bool: return _failed_key() != "", "nothing can be said: %s" % _chat().note())
	await frames(4)
	await _tap(_chat().actions(_failed_key())[0] as Button)
	check(_failed_key() == "" and _said_text(_chat().rows()[-1]) == "Line 5", "and the line is removed")
	var chat := _main.online.chat
	for i: int in OnlineApi.CHAT_KEPT:
		chat.send("Waiting %d" % i)
	await _says("One more")
	check(_hud.toast_text() == "Too many lines wait to be sent" and _chat().field().text == "One more", "with a hundred unsaid it says why, and keeps the text")
	for line: Dictionary in chat.lines():
		chat.drop(line["key"])
	_chat().clear_field()
	set_server_down(_main, false)
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.chat.is_open()), "in the room again")


func _hears() -> void:
	say("-- hearing")
	var held := _said().size()
	advance(LATER)
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _said().size() > held), "simulated members say something")
	await _until(_main, func() -> bool: return not _main.online._busy, "all of it")
	await frames(6)
	check(_said_text(_chat().rows()[-1]) == str(_said()[-1]["text"]), "their lines come by themselves: %s" % str(_chat().row_texts()[-1]))
	check(_main.online.chat.unread() == 0 and _is_at_end(), "and are read, the list at its foot")
	await screenshot("heard")


## What members have said, without what the server tells of.
func _said() -> Array:
	return _main.online.chat.lines().filter(func(line: Dictionary) -> bool: return line["kind"] == ChatRules.SAY)


func _badge() -> void:
	say("-- the badge")
	await _tap(_panel.close_button())
	_hud.set_alliance(true, 100)
	check(_hud.alliance_badge() == "99+", "a hundred on the badge: %s" % _hud.alliance_badge())
	await screenshot("badge-full")
	advance(LATER)
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.chat.unread() > 0), "something is said meanwhile")
	await _until(_main, func() -> bool: return not _main.online._busy, "all of it")
	check(_hud.alliance_badge() == str(_main.online.chat.unread()), "the button's badge counts it: %s" % _hud.alliance_badge())
	await screenshot("badge")
	await _tap(_hud.alliance_button())
	check(_panel.page() == Page.CHAT, "the panel opens on the chat")
	await frames(6)
	check(_main.online.chat.unread() == 0 and _hud.alliance_badge() == "" and _is_at_end(), "and it is read")


## Out of the alliance with a line half typed.
func _put_out() -> void:
	say("-- out of the alliance")
	if _panel.page() != Page.CHAT:
		await _tap(_panel.tab_button(Page.CHAT))
	await _type(_chat().field(), "I was just about to")
	await _until(_main, func() -> bool:
		if not _main.online.alliance.is_empty() and _main.online.is_online() and not _main.online._busy:
			_main.online.leave_alliance()
		return _woken(func() -> bool: return _main.online.alliance.is_empty()), "out")
	check(_panel.page() == Page.FIND and not _panel.tab_button(Page.CHAT).visible and not _chat().is_visible_in_tree(), "the tab is gone")
	check(_main.get_viewport().gui_get_focus_owner() == null and _chat().field().text == "" and _chat().rows().is_empty(), "with all that was in it")
	await _tap(_panel.close_button())


func _talks_through() -> void:
	for i: int in 12:
		advance(int(_main.catalog.online["chat"]["seconds"]))
		var text := "Through the storm %d" % i
		await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.is_online()), "a server")
		await _says(text)
		var key: String = _main.online.chat.lines()[-1]["key"]
		for k: int in TRIES:
			await _until(_main, func() -> bool: return _state_of(key) != OnlineChat.SENDING, "an answer")
			if _state_of(key) == OnlineChat.SAID:
				break
			await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.is_online()), "a server")
			await frames(4)
			if _state_of(key) == OnlineChat.FAILED and not _chat().actions(key).is_empty():
				_chat().scroller().ensure_control_visible(_chat().actions(key)[1] as Control)
				await frames(2)
				await _tap(_chat().actions(key)[1] as Button)
		check(_state_of(key) == OnlineChat.SAID, "\"%s\" is said" % text)
	var texts := _main.online.chat.lines().map(func(line: Dictionary) -> String: return line.get("text", ""))
	check(range(12).all(func(i: int) -> bool: return texts.count("Through the storm %d" % i) == 1), "twelve lines, each once")


# --- Every state, on a panel that nobody answers ---------------------------------------------

func _states(where: String) -> void:
	say("-- every state, %s" % where)
	var own := _panel
	_panel = AlliancePanel.new()
	_hud._base.add_child(_panel)
	_panel.setup(_main.catalog)
	_panel.tick(now())
	var reads := [0]
	_panel.chat_read.connect(func() -> void: reads[0] += 1)
	var alliance := _alliance("a", "The Quiet Foxes", true, 7, 0)
	_panel.set_standing("me", alliance.merged({"role": 2}), [])
	_panel.show_view(_view(alliance, 7, 0, 2))
	var none: Array[Dictionary] = []
	_panel.show_chat(none, 0, false)
	_panel.open()
	check(_panel.page() == Page.MEMBERS, "with nothing unread the panel opens on the members")
	await frames(4)
	await _tap(_panel.tab_button(Page.CHAT))
	check(_chat().message() == ChatPage.COMING, "the room is not open: %s" % _chat().message())
	await _shot(where, "not-open")
	_panel.show_chat(none, 0, true)
	check(_chat().message() == ChatPage.EMPTY, "nothing was said: %s" % _chat().message())
	await _shot(where, "empty")
	_panel.set_session("The server cannot be reached", false)
	check(_chat().retry_button().is_visible_in_tree() and _chat().message() == "The server cannot be reached", "no session: %s" % _chat().message())
	await _shot(where, "no-session")
	_panel.set_session("", false)

	var lines := _busy()
	_panel.show_chat(lines, 0, true)
	await frames(6)
	check(_chat().rows().size() == lines.size() - 1, "a row a line, but for the kind nobody knows")
	check(_is_at_end(), "at its foot")
	await _shot(where, "busy")
	_panel.set_session("The server cannot be reached", false)
	check(_chat().note() == "The server cannot be reached" and not _chat().rows().is_empty(), "the lines stay without a session, and why there is none")
	await _shot(where, "busy-no-session")
	_panel.set_session("", false)
	await _full(where, reads)
	await _swipes(where)

	await _type(_chat().field(), "Is anybody awake?")
	var height := _main.get_viewport().get_visible_rect().size.y * 0.55
	_panel.lift(height)
	await frames(3)
	var room := _main.get_viewport().get_visible_rect().size.y - height
	check(_chat().field().get_global_rect().end.y <= room and _chat().field().get_global_rect().position.y > 0.0, "the field stands clear of a keyboard %d tall" % roundi(height))
	var last := (_chat().rows()[-1] as Control).get_global_rect()
	check(last.position.y >= 0.0 and last.end.y < room, "with the newest line over it, at %s" % last)
	await screenshot("%s-keyboard" % where)
	_panel.lift(0.0)

	_panel.show_chat(lines, 3, true)
	_panel.close()
	_panel.open()
	check(_panel.page() == Page.CHAT, "with something unread it opens on the chat")
	_panel._go(Page.MEMBERS)
	check(_panel.tab_button(Page.CHAT).text == "Chat 3", "whose tab counts it: %s" % _panel.tab_button(Page.CHAT).text)
	await _shot(where, "tab-badge")
	_panel.queue_free()
	_panel = own


## A full room of the longest lines the rules allow: built as it is scrolled, keeping its place as lines come.
func _full(where: String, reads: Array) -> void:
	_panel.show_chat([] as Array[Dictionary], 0, true)
	await frames(4)
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var lines: Array[Dictionary] = []
	for i: int in 100:
		lines.append(_line(i, "say", {"name": "W".repeat(40) if i % 2 == 0 else "Me", "mine": i % 2 == 1, "text": "%d %s" % [i, "W".repeat(156)]}))
	var started := Time.get_ticks_usec()
	_panel.show_chat(lines, 0, true)
	var built := Time.get_ticks_usec() - started
	var first := _chat().rows().size()
	started = Time.get_ticks_usec()
	await _main.get_tree().process_frame
	say("a full room of the longest lines opens with %d rows built in %.1f ms, the frame after %.1f ms" % [first, built / 1000.0,
		(Time.get_ticks_usec() - started) / 1000.0])
	started = Time.get_ticks_usec()
	_panel.show_chat(lines, 0, true)
	say("shown the same again in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	await frames(14)
	check(_chat().rows().size() == 100 and _is_at_end(), "all hundred rows a few frames on, at its foot")
	check(not _chat().is_processing(), "and nothing runs any more")
	say("it adds %d nodes and %d draw calls" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) - draws])
	await _shot(where, "full")

	# Opened anew: the newest row is drawn where it stays from the first, however many are built over it.
	_panel._go(Page.MEMBERS)
	_panel.show_chat([] as Array[Dictionary], 0, true)
	_panel._go(Page.CHAT)
	await frames(4)
	_panel.show_chat(lines, 0, true)
	var newest := _chat().rows()[-1] as Control
	var drawn := []
	var most := 0
	var watch := func() -> void: drawn.append(roundi(newest.get_global_rect().end.y))
	_main.get_tree().process_frame.connect(watch)
	for i: int in 12:
		started = Time.get_ticks_usec()
		await frames(1)
		most = maxi(most, Time.get_ticks_usec() - started)
	_main.get_tree().process_frame.disconnect(watch)
	check(_chat().rows().size() == 100 and drawn.all(func(y: int) -> bool: return y == drawn[-1]), "the newest row never moves as the others come: %s" % str(drawn))
	say("the slowest frame until all are there %.1f ms" % (most / 1000.0))
	# In the middle: a line comes, and the oldest goes.
	_chat().scroller().scroll_vertical = 900
	await frames(6)
	check(not _chat().is_at_foot() and not _chat().chip().visible, "scrolled up, with no news")
	var row := _top_row()
	var stood := row.get_global_rect().position.y
	var read_before: int = reads[0]
	lines.remove_at(0)
	lines.append(_line(100, "say", {"name": "NyxHawk", "text": "Down here!"}))
	_panel.show_chat(lines, 1, true)
	await frames(8)
	check(is_instance_valid(row) and absf(row.get_global_rect().position.y - stood) < 2.0, "what is read stays where it is (%.0f)" % (row.get_global_rect().position.y - stood))
	check(_chat().chip().visible and reads[0] == read_before, "a chip says that there is more, and it is not read")
	await _shot(where, "chip")
	await _tap(_chat().chip())
	await frames(8)
	check(_is_at_end() and not _chat().chip().visible and reads[0] > read_before, "a tap on it goes down, and it is read")
	# A finger does it too.
	await _drag(_chat().scroller().get_global_rect().get_center() - Vector2(0, 100), Vector2(0, 25), 10)
	await wait_seconds(_main, 1.0)
	check(not _chat().is_at_foot(), "a drag on the rows scrolls them")
	_chat().to_foot()
	await frames(6)


## A finger's swipe up through the list, against what comes meanwhile: the list goes as far as the finger, flies on when it is
## let go, whatever comes, and no frame is drawn with the list back where it was. How far it flies depends on the frames.
func _swipes(where: String) -> void:
	var comes := func(step: int, lines: Array[Dictionary], at: int) -> void:
		if step == at:
			lines.append(_line(900, "say", {"name": "NyxHawk", "text": "Meanwhile"}))
			if lines.size() > 100:
				lines.remove_at(0)
			_panel.show_chat(lines, 1, true)
	for case: Array in [["with nothing coming", -1, 90, 14], ["as a line comes with the finger", 0, 90, 14], ["as one comes under it", 5, 90, 14],
			["as one comes in its flight", 14, 90, 14], ["as one comes and the oldest goes", 5, 100, 14], ["before all rows are there", -1, 90, 1]]:
		var went := await _swipe(comes.bind(case[1]), case[2], case[3])
		check(absf(went["followed"] - went["finger"]) <= 3.0 and went["flown"] > 300 and went["jumps"].is_empty(),
			"a swipe %s: %d px with a finger that went %d, then %d more %s" % [case[0], went["followed"], went["finger"], went["flown"], went["jumps"]])
		await frames(12)
		check(_chat().rows().size() == mini(100, case[2] + int(case[1] >= 0)) and _chat().chip().visible == (case[1] >= 0) and not _chat().is_at_foot(),
			"and every line is there once it rests%s" % (", with the chip" if case[1] >= 0 else ""))

	await _to_the_foot()

	# The newest fifteen all sentences, lower than the list is tall.
	var lines := _many(60)
	for i: int in 20:
		lines.append(_line(100 + i, "joined", {"name": "KodaAce"}))
	_panel.show_chat([] as Array[Dictionary], 0, true)
	_panel.show_chat(lines, 0, true)
	await frames(12)
	check(_chat().rows().size() == 80 and _is_at_end(), "every line has its row, whatever the newest are")
	await _drag(_chat().scroller().get_global_rect().get_center() - Vector2(0, 100), Vector2(0, 25), 10)
	var stood := [0, -1]
	await _until(_main, func() -> bool:
		var stands := _chat().scroller().scroll_vertical
		stood[0] = stood[0] + 1 if stands == stood[1] else 0
		stood[1] = stands
		return stood[0] >= 20, "it comes to rest")
	check(not _chat().is_at_foot() and _chat().scroller().scroll_vertical < _chat().scroller().get_v_scroll_bar().max_value - 600.0, "and can be scrolled to")

	# A line comes in before one of the player's that failed.
	lines = _many(40)
	lines.append(_line(200, "say", {"name": "Me", "mine": true, "text": "Nobody heard this", "state": OnlineChat.FAILED, "reason": "offline"}))
	_panel.show_chat([] as Array[Dictionary], 0, true)
	_chat().to_foot()
	_panel.show_chat(lines, 0, true)
	await frames(12)
	_chat().scroller().scroll_vertical = 100
	await frames(6)
	check(not _chat().chip().visible, "scrolled up over a failed line")
	lines.insert(40, _line(150, "say", {"name": "NyxHawk", "text": "I did"}))
	_panel.show_chat(lines, 1, true)
	await frames(6)
	check(_chat().chip().visible, "a line that comes before it has the chip")
	_panel.show_chat(lines, 100, true)
	check(_panel.tab_button(Page.CHAT).text == "Chat 99+", "a hundred unread: %s" % _panel.tab_button(Page.CHAT).text)
	await _shot(where, "many-unread")
	_chat().to_foot()
	await frames(6)


## What asks for the foot while the list flies has it, and the list stays there: the chip, a line said, and the tab opened anew.
func _to_the_foot() -> void:
	var line := _line(900, "say", {"name": "NyxHawk", "text": "Meanwhile"})
	var says := func(text: String) -> void: _panel.show_chat(_many(90) + ([_line(901, "say", {"name": "Me", "mine": true, "text": text})] as Array[Dictionary]), 0, true)
	_panel.said.connect(says)
	var asks := {
		"a tap on the chip": func() -> void: await _tap(_chat().chip()),
		"a line said": func() -> void: await _says("Here I am"),
		"another tab and back": func() -> void:
			await _tap(_panel.tab_button(Page.MEMBERS))
			await _tap(_panel.tab_button(Page.CHAT)),
		"the panel closed and opened": func() -> void:
			_panel.close()
			await frames(2)
			_panel.open()
			_panel._go(Page.CHAT),
	}
	for how: String in asks:
		var flew := [0]
		var during := func(step: int, lines: Array[Dictionary]) -> void:
			if step == 5:
				lines.append(line)
				_panel.show_chat(lines, 1, true)
			elif step == 14:
				var was := _chat().scroller().scroll_vertical
				await frames(1)
				flew[0] = was - _chat().scroller().scroll_vertical
				await (asks[how] as Callable).call()
		await _swipe(during, 90, 14)
		await frames(30)
		check(flew[0] > 0 and _is_at_end() and not _chat().chip().visible, "%s ends a throw (%d px a frame), at the foot" % [how, flew[0]])
		if how == "a line said":
			check(_said_text(_chat().rows()[-1]) == "Here I am", "with the line in view")
	_panel.said.disconnect(says)
	_chat().clear_field()

	# Send again takes away the row its finger is on; then a line comes while something else is pressed.
	var lines := _many(40)
	lines.append(_line(200, "say", {"name": "Me", "mine": true, "text": "Nobody heard this", "state": OnlineChat.FAILED, "reason": "offline"}))
	_panel.show_chat([] as Array[Dictionary], 0, true)
	_panel.show_chat(lines, 0, true)
	await frames(14)
	var sends := func(_key: String) -> void:
		lines[-1] = lines[-1].merged({"state": OnlineChat.SENDING, "reason": ""}, true)
		_panel.show_chat(lines, 0, true)
	_panel.said_again.connect(sends)
	await _tap(_chat().actions("k200")[1] as Button)
	check(lines[-1]["state"] == OnlineChat.SENDING, "a failed line is sent again")
	await frames(8)
	touch_screen(_main, _chat().field().get_global_rect().get_center(), true)
	await frames(2)
	lines.append(line)
	_panel.show_chat(lines, 1, true)
	await frames(20)
	check(_is_at_end() and not _chat().chip().visible, "a line that comes with a finger on the field is at the foot, in view")
	touch_screen(_main, _chat().field().get_global_rect().get_center(), false)
	await frames(4)
	_panel.said_again.disconnect(sends)
	_panel._let_go_of_field()


## A room of `count` lines opened, `after` frames later a finger down on it, moved at SWIPE_SPEED for ten steps and up, and the list left
## until it rests, with `during` called in every frame: how far the finger went, how far the newest row did with it and how
## far after, and where it was drawn going back (each frame's place, read as the next begins).
func _swipe(during: Callable, count: int, after: int) -> Dictionary:
	var lines := _many(count)
	_panel.show_chat([] as Array[Dictionary], 0, true)
	_chat().to_foot()
	await frames(4)
	_panel.show_chat(lines, 0, true)
	await frames(after)
	var newest := _chat().rows()[-1] as Control
	var drawn := []
	var from := roundi(newest.get_global_rect().position.y)
	var watch := func() -> void: drawn.append(roundi(newest.get_global_rect().position.y))
	_main.get_tree().process_frame.connect(watch)
	var at := _chat().scroller().get_global_rect().get_center() - Vector2(0, 150)
	var transform := _main.get_viewport().get_final_transform()
	touch_screen(_main, at, true)
	await frames(1)
	await during.call(0, lines)
	# As far in a frame as its time is long, so the throw is as fast whatever the frames.
	var down := 0.0
	var last := Time.get_ticks_usec()
	for i: int in 10:
		while Time.get_ticks_usec() - last < 14_000:
			await frames(1)
		var step := SWIPE_SPEED * (Time.get_ticks_usec() - last) / 1_000_000.0
		last = Time.get_ticks_usec()
		down += step
		var drag := InputEventScreenDrag.new()
		drag.position = transform * (at + Vector2(0, down))
		drag.relative = transform.basis_xform(Vector2(0, step))
		drag.velocity = transform.basis_xform(Vector2(0, SWIPE_SPEED))
		Input.parse_input_event(drag)
		await frames(1)
		await during.call(i + 1, lines)
	await frames(1)
	var followed := newest.get_global_rect().position.y - from
	touch_screen(_main, at + Vector2(0, down), false)
	for i: int in 30:
		await frames(1)
		await during.call(11 + i, lines)
	await _until(_main, func() -> bool: return drawn.slice(-20).all(func(y: int) -> bool: return y == drawn[-1]), "it comes to rest")
	_main.get_tree().process_frame.disconnect(watch)
	var jumps := []
	for i: int in range(1, drawn.size()):
		if drawn[i] < drawn[i - 1] - 2:
			jumps.append([drawn[i - 1], drawn[i]])
	return {"finger": down, "followed": followed, "flown": drawn[-1] - from - followed, "jumps": jumps}


func _many(count: int) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	for i: int in count:
		lines.append(_line(i, "say", {"name": "NyxHawk", "text": "Line %d. %s" % [i, "Tall enough that no throw reaches the oldest. ".repeat(3)]}))
	return lines


func _top_row() -> Control:
	for row: Node in _chat().rows():
		if (row as Control).get_global_rect().end.y > _chat().scroller().get_global_rect().position.y:
			return row as Control
	return null


## A room with every kind of line.
func _busy() -> Array[Dictionary]:
	return [
		_line(0, "joined", {"name": "NyxHawk"}), _line(1, "say", {"name": "NyxHawk", "text": "Hello all"}),
		_line(2, "joined", {"name": "KodaAce", "by_name": "FlintDrift"}), _line(3, "promoted", {"name": "NyxHawk", "by_name": "FlintDrift"}),
		_line(4, "say", {"name": "FlintDrift", "text": "Raid tonight, then? Somebody took half my crystal while I was out."}),
		_line(5, "gave", {"name": "NyxHawk"}), _line(6, "say", {"name": "Me", "mine": true, "text": "Count me in"}),
		_line(7, "kicked", {"name": "PixelOnyx", "by_name": "FlintDrift"}), _line(8, "leader", {"name": "NyxHawk", "by_name": "FlintDrift"}),
		_line(9, "left", {"name": "FlintDrift"}), _line(10, "say", {"name": "W".repeat(40), "text": ("Long lines wrap where they must. ".repeat(8)).left(160)}),
		_line(11, "say", {"name": "Me", "mine": true, "text": "Too fast for you?", "state": OnlineChat.FAILED, "reason": "too_fast"}),
		_line(12, "say", {"name": "Me", "mine": true, "text": "On its way", "state": OnlineChat.SENDING}),
	] as Array[Dictionary]


func _line(i: int, kind: String, change: Dictionary) -> Dictionary:
	return {"key": "k%d" % i, "kind": kind, "sender_id": "u" if kind == "say" else "", "name": "", "mine": false, "at": now() - (100 - i) * 97, "state": "",
		"reason": ""}.merged(change, true)


# --- Helpers ---------------------------------------------------------------------------

## Types a line and sends it with the keyboard's Return.
func _says(text: String) -> void:
	await _type(_chat().field(), text + "\n")


func _state_of(key: String) -> String:
	for line: Dictionary in _main.online.chat.lines():
		if line["key"] == key:
			return line["state"]
	return ""


## The first line that failed, "" for none.
func _failed_key() -> String:
	for line: Dictionary in _main.online.chat.lines():
		if line["state"] == OnlineChat.FAILED:
			return line["key"]
	return ""


func _said_text(row: Node) -> String:
	var texts := AlliancePanel.texts(row)
	return texts[2] if texts.size() > 2 else ""


func _is_at_end() -> bool:
	var bar := _chat().scroller().get_v_scroll_bar()
	return _chat().is_at_foot() and bar.value + bar.page >= bar.max_value - 2.0
