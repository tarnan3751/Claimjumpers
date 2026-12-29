extends "res://tools/harness/scenarios/donations_screen.gd"
## The requests for units the player can donate to (docs/reference/hud.md, **Alliance**, **Units**), by taps, on the fake among its
## simulated members, who ask by themselves.
##
## With the alliance's panel closed a member asks and the button's second burst counts it, beside the first one's number and alone.
## Then what it counts, the requests set by hand: not the player's own, one they gave to, a full one or one whose time is up, and
## none with no unit that fits, until one does. With the server gone, or the sync stopped, there is none. The panel opens on the chat, whose pill says
## how many and leads to the oldest one's card, which is donated to, and then to the next; a request whose line is gone has its
## sheet opened, and one that no unit here fits has a sheet that says so. Last the pill over a chat of two lines and over a long one, held by a finger or not, at a phone's size and on the
## narrowest screen.

const HALF_HOUR := 1800
## The most half hours waited for members to ask.
const WAITS := 40


func run(main: MainScript) -> void:
	_main = main
	_hud = main.hud
	_panel = main.hud.alliance()
	set_faults(main, FaultPlan.new())
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	await _to(SIZES[0])
	check(_hud.alliance_donate_badge() == "", "no burst in no alliance")
	_army(UNITS)
	await _joins_one()
	await _tap(_panel.close_button())
	await _raised()
	_counted()
	await _offline()
	await _stopped()
	await _jumps()
	await wait_seconds(main, 2.6)
	for size: Vector2i in SIZES:
		await _to(size)
		await _pill("wide" if size == SIZES[0] else "narrow")


# --- The parts ----------------------------------------------------------------------

func _army(units: Dictionary) -> void:
	for unit: String in _main.state.army:
		_main.state.army[unit] = units.get(unit, 0)


## The requests there are, set by hand until they are read again, and what the burst says of them at once.
func _with(requests: Array) -> String:
	_main.online.donations._requests = requests
	_main.online.donations.changed.emit()
	return _hud.alliance_donate_badge()


## Later, and all of it heard.
func _later(seconds: int) -> void:
	advance(seconds)
	await _synced()
	await _until(_main, func() -> bool: return not _main.online.donations.is_behind() and not _main.online._busy, "the requests are read")
	_main._refresh_hud()
	await frames(3)


## The requests there are of others with room left that have nothing of the player's.
func _others() -> Array:
	return _main.online.donations.requests().filter(func(request: Dictionary) -> bool:
		return request["user_id"] != _main.online.session.user_id and int(request["given"]) < int(request["room"]) and (request["mine"] as Dictionary).is_empty())


func _raised() -> void:
	say("-- a member asks")
	check(_with([]) == "", "no burst with no requests")
	for i: int in WAITS:
		await _later(HALF_HOUR)
		if _others().size() >= 2:
			break
	check(not _panel.visible and _others().size() >= 2 and _hud.alliance_donate_badge() == str(_others().size()),
		"with the panel closed the burst counts them: %s" % _hud.alliance_donate_badge())
	check(_hud.alliance_badge() == Format.badge(_main.online.chat.unread()) and _hud.alliance_badge() != _hud.alliance_donate_badge(),
		"and the other what is unread: %s" % _hud.alliance_badge())
	await wait_seconds(_main, 2.6)
	await screenshot("both")
	await _tap(_hud.alliance_button())
	check(_panel.page() == Page.CHAT, "the panel opens on the chat")
	await frames(6)
	await _tap(_panel.close_button())
	await frames(4)
	check(_hud.alliance_badge() == "" and _hud.alliance_donate_badge() == str(_others().size()), "all read, the requests are still to donate to")
	await screenshot("alone")
	_hud.apply_safe_area(_main.get_viewport().get_visible_rect())
	await frames(3)
	var burst := _hud._donate_badge.get_global_rect()
	check(_main.get_viewport().get_visible_rect().encloses(burst) and not burst.intersects(_hud._alliance_badge.get_global_rect()),
		"on a screen with no notch it is whole: %s" % burst)
	await screenshot("no-notch")
	await _to(SIZES[0])
	await _tap(_hud.alliance_button())
	check(_panel.page() == Page.CHAT, "the panel opens on the chat for a request alone")
	await _tap(_panel.close_button())


## What is counted, with nothing awaited in between, so that nothing is read meanwhile.
func _counted() -> void:
	say("-- what is counted")
	var me := _main.online.session.user_id
	var most: int = _main.catalog.online["donations"]["giver_housing"]
	_army({"ranger": 3})
	_main._refresh_hud()
	check(_with([_request("a", 40, 900, 0)]) == "1", "a member's request")
	check(_with([_request("a", 40, 900, 0), _request(me, 40, 800, 0)]) == "1", "not the player's own")
	check(_with([_request("a", 40, 900, 0), _request("b", 40, 800, 5, {"ranger": 5})]) == "1", "not one they gave to")
	check(_with([_request("a", 40, 900, 40)]) == "", "not a full one")
	var ends := _request("a", 40, 0, 0)
	ends["until"] = now() + 30
	check(_with([ends]) == "1", "one with its last seconds to go")
	advance(31)
	_main._refresh_hud()
	check(_hud.alliance_donate_badge() == "", "and no more once they are over")
	var two := [_request("a", 40, 900, 0), _request("b", 10, 800, 0)]
	_with(two)
	_army({})
	_main._refresh_hud()
	check(_hud.alliance_donate_badge() == "", "none with no army")
	_army({"titan": 1})
	_main._refresh_hud()
	check(_main.catalog.unit_housing("titan") <= most and _hud.alliance_donate_badge() == "1", "with a titan alone the one it fits")
	check(_with([_request("b", 10, 800, 0)]) == "", "and none that it does not")
	_army({"titan": 1, "ranger": 1})
	_main._refresh_hud()
	check(_hud.alliance_donate_badge() == "1", "until there is a ranger")
	_main.online.donations._gift = {"units": {"ranger": 1}, "sent": false}
	_main._refresh_hud()
	check(_hud.alliance_donate_badge() == "", "but not one on its way to somebody")
	_main.online.donations._gift = {}
	_army(UNITS)
	_main._refresh_hud()
	_main.online.donations.refresh()


func _offline() -> void:
	say("-- no server")
	await _later(1)
	check(_hud.alliance_donate_badge() != "", "there are some: %s" % _hud.alliance_donate_badge())
	set_server_down(_main, true)
	await _until(_main, func() -> bool: return _woken(func() -> bool: return not _main.online.is_online()), "the server is gone")
	check(_hud.alliance_donate_badge() == "", "none without it")
	set_server_down(_main, false)
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _hud.alliance_donate_badge() != ""), "and with it some again")
	say("the burst says %s" % _hud.alliance_donate_badge())


## The sync stopped, as by a sign-in on another device, with the server there and the session kept.
func _stopped() -> void:
	say("-- the sync stopped")
	await _tap(_hud.alliance_button())
	await frames(4)
	check(_hud.alliance_donate_badge() != "" and _chat().pill().is_visible_in_tree(), "the burst and the pill are there: %s" % _hud.alliance_donate_badge())
	_main.online._stop(OnlineApi.SUPERSEDED)
	check(_main.online.is_online() and _hud.alliance_donate_badge() == "" and not _chat().pill().visible, "and go at once")
	_main._refresh_hud()
	await frames(4)
	check(_hud.alliance_donate_badge() == "" and not _chat().pill().visible, "and stay away")
	await _tap(_panel.close_button())
	await frames(4)
	await screenshot("stopped")
	_main.online.take_over()
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.online.stopped == "" and not _main.online._dirty and not _main.online._busy), "taken over")
	_main._refresh_hud()
	check(_hud.alliance_donate_badge() != "", "with this base the account's there are some again: %s" % _hud.alliance_donate_badge())


## The card of the oldest request to donate to, null when its line is not there.
func _oldest_card() -> RequestCard:
	for card: RequestCard in _chat().cards():
		if card.give_button().visible:
			return card
	return null


func _is_clear(card: Control) -> bool:
	var place := card.get_global_rect()
	return place.position.y >= _chat().pill().get_global_rect().end.y and place.end.y <= _chat().scroller().get_global_rect().end.y + 1.0


func _words_for(count: int) -> String:
	return "1 unit request" if count == 1 else "%d unit requests" % count


func _jumps() -> void:
	say("-- the pill")
	for i: int in WAITS:
		if _others().size() >= 2:
			break
		await _later(HALF_HOUR)
	await _tap(_hud.alliance_button())
	await frames(10)
	var count := _others().size()
	var pill := _chat().pill()
	check(_panel.page() == Page.CHAT and pill.is_visible_in_tree() and pill.text == _words_for(count), "over the chat: %s" % pill.text)
	check(_is_at_end(), "which is at its foot")
	await screenshot("pill")
	await _tap(pill)
	await frames(6)
	check(_is_clear(_oldest_card()), "a tap brings the oldest one's card under it")
	await screenshot("pill-tapped")
	var title: String = _oldest_card().texts()["title"]
	await _tap(_oldest_card().give_button())
	await _tap(_panel.gift().cell("ranger")["more"] as Button)
	await _tap(_panel.gift().give_button())
	await _until(_main, func() -> bool: return not _panel.gift().visible, "a ranger is donated")
	await _synced()
	_main._refresh_hud()
	await frames(4)
	count = _others().size()
	check(count > 0 and pill.text == _words_for(count) and _hud.alliance_donate_badge() == str(count), "and there is one less: %s" % pill.text)
	await _tap(pill)
	await frames(6)
	check(_is_clear(_oldest_card()), "the next tap leads to the next: %s, after %s" % [_oldest_card().texts()["title"], title])
	await _tap(_panel.close_button())


# --- On a panel that nobody answers ----------------------------------------------------------

func _pill(where: String) -> void:
	say("-- the pill, %s" % where)
	var kept := _panel
	_panel = AlliancePanel.new()
	_hud._base.add_child(_panel)
	_panel.setup(_main.catalog, _hud.preview())
	var alliance := _alliance("a", "The Night Foxes", true, 7, 0)
	_panel.set_standing("me", alliance.merged({"role": 2}), [])
	_panel.show_view(_view(alliance, 7, 0, 2))
	_panel.tick(now())
	_panel.set_army(UNITS, _main.state.unit_levels)
	var pill := _chat().pill()
	var one := _request("a", 40, 3_000, 12)
	var short: Array[Dictionary] = [_ask("a", "NyxHawk", 40, now() - 3_000), _say(0)]
	_panel.show_requests([one])
	_panel.show_donatable([one])
	_panel.show_chat(short, 0, true)
	_panel.open()
	await frames(8)
	check(_panel.page() == Page.CHAT and pill.text == "1 unit request" and _is_clear(_oldest_card()), "over a chat of two lines it covers neither")
	check(pill.size.y >= 56.0, "tall enough for a finger: %s" % pill.size)
	await _shot(where, "pill-short")

	var lines: Array[Dictionary] = []
	for i: int in 60:
		lines.append(_say(i))
	lines[2] = _ask("a", "NyxHawk", 40, now() - 3_000)
	lines[58] = _ask("b", "FlintDrift", 40, now() - 2_000)
	var two := [one, _request("b", 40, 2_000, 0)]
	_panel.show_requests(two)
	_panel.show_chat(lines, 0, true)
	_panel.show_donatable(two)
	await frames(12)
	check(_is_at_end() and pill.text == "2 unit requests", "over a long one, at its foot")
	await _shot(where, "pill-foot")
	await _tap(pill)
	await frames(6)
	check(_is_clear(_oldest_card()) and not _chat().is_at_foot(), "to the third line of sixty")
	await _shot(where, "pill-far")
	var stood := _oldest_card().get_global_rect().position.y
	_panel.show_donatable([])
	await frames(6)
	check(not pill.visible and absf(_oldest_card().get_global_rect().position.y - stood) < 2.0, "the pill gone, the lines stay where they are")
	_panel.show_donatable([two[1]])
	await frames(6)
	check(absf(_oldest_card().get_global_rect().position.y - stood) < 2.0, "and as it comes back")
	await _tap(pill)
	await frames(6)
	var last := _chat().cards()[-1]
	check(_is_clear(last) and _is_at_end(), "the last line but one, at the foot")

	# A finger on the list as the pill goes: nothing moves until it is let go.
	await _tap(pill)
	var at := _chat().scroller().get_global_rect().get_center()
	touch_screen(_main, at, true)
	await frames(2)
	stood = last.get_global_rect().position.y
	_panel.show_donatable([])
	await frames(4)
	check(absf(last.get_global_rect().position.y - stood) < 1.0, "nothing moves under a finger")
	touch_screen(_main, at, false)
	await frames(8)
	check(_is_at_end(), "and it is at its foot once let go")

	# A request whose line the room no longer has.
	_panel.show_donatable([_request("gone", 40, 9_000, 0)])
	await frames(4)
	await _tap(pill)
	check(_panel.gift().visible and _panel.gift().is_for("gone", now() - 9_000), "with no card to lead to, its sheet opens")
	await _tap(_panel.gift().cancel_button())
	await _none_fits(where)
	_panel.queue_free()
	_panel = kept


## The sheet of a request with less room than any unit here takes, its card offering Donate all the same.
func _none_fits(where: String) -> void:
	var sheet := _panel.gift()
	var lines: Array[Dictionary] = [_ask("a", "NyxHawk", 40, now() - 3_000), _say(1)]
	_panel.set_army({"titan": 1}, _main.state.unit_levels)
	_panel.show_donatable([])
	_panel.show_requests([_request("a", 40, 3_000, 30)])
	_panel.show_chat(lines, 0, true)
	await frames(8)
	await _tap(_oldest_card().give_button())
	check(sheet.message() == GiftSheet.NONE_FIT and sheet.give_button().disabled, "a titan alone for a room of ten: %s" % sheet.message())
	await _sheet_shot(where, "sheet-none-fit")
	_panel.show_requests([_request("a", 40, 3_000, 0)])
	check(sheet.message() == "" and not (sheet.cell("titan")["more"] as Button).disabled, "with room for it, it can be chosen")
	await frames(4)
	await _tap(sheet.cell("titan")["more"] as Button)
	_panel.show_requests([_request("a", 40, 3_000, 30)])
	check(sheet.message() == "" and sheet.texts()[3] == OnlineText.REASONS["gift_too_large"], "one chosen before the room went stays in view: %s" % sheet.texts()[3])
	_panel.set_army({}, _main.state.unit_levels)
	check(sheet.message() == GiftSheet.NONE, "with no army: %s" % sheet.message())
	await _tap(sheet.cancel_button())


## Something said, the player's own every seventh.
func _say(i: int) -> Dictionary:
	var said: Array = [["LazyPanda", "anyone up for raids tonight?"], ["RedFox", "just hit CC 6 lol"], ["MadViper", "nice, grats"],
		["CosmicPilot", "ty for the rangers"], ["LazyPanda", "that last base was rough"], ["RedFox", "need more storage first"], ["BigMike", "on after dinner"]][i % 7]
	return {"key": "say %d" % i, "kind": "say", "sender_id": "", "user_id": "", "name": said[0], "mine": said[0] == "BigMike", "at": now() - 3_600 + i * 55,
		"state": "", "reason": "", "by": "", "by_name": "", "text": said[1]}
