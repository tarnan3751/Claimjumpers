extends "res://tools/harness/scenarios/alliance_chat_screen.gd"
## Asking for units and giving them on the screen (docs/reference/hud.md, **Alliance**, **Units**), by taps, on the fake among its
## simulated members, or on the loopback server with the same (run_pair.sh donations_screen --bots).
##
## In an open alliance the player presses Request: their card stands in the chat, fills as simulated members give, each gift a
## sentence, and the Beacon's panel and the deploy bar have the units; a second request is refused with the time left, and
## one without a Beacon says so. Then they give for a member's request through the sheet, up to its limits, out of
## what the army has, once. All of it again with a share of the requests and answers lost (--backend-faults sets another).
## Last every state on a panel nobody answers, at a phone's size and on the narrowest screen: cards of every kind and gifts in
## words, the button's states, the sheet, twenty cards and what they cost, a finger's swipe while cards change; and the
## Beacon's panel.

## Until every simulated member who would give for a request has; and the steps that is waited in.
const GIVEN := 2400
const STEP := 600
const UNITS := {"ranger": 40, "brawler": 6, "titan": 1, "hover_tank": 2}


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
	_codes()
	await _joins_one()
	await _asks(true)
	await _holds()
	await _restarts()
	await _brings()
	await _gives(true)
	say("-- again, with %d of 1000 requests failing and %d answers lost" % [faults.fail_per_mille, faults.lose_per_mille])
	set_faults(main, faults)
	await _asks(false)
	await _gives(false)
	set_faults(main, FaultPlan.new())
	await _in_step(main, "in step again once the faults are over")
	await _put_out()
	await wait_seconds(main, 2.6)
	for size: Vector2i in SIZES:
		await _to(size)
		await _beacon("wide" if size == SIZES[0] else "narrow")
		await _states("wide" if size == SIZES[0] else "narrow")


# --- The parts ----------------------------------------------------------------------

## Every code asking or giving can be refused with has its words.
func _codes() -> void:
	var without := []
	for rules: GDScript in [DonationRules, OnlineDonations]:
		var constants := rules.get_script_constant_map()
		for key: String in constants:
			if key.begins_with("ERR_") and not OnlineText.REASONS.has(constants[key]):
				without.append(constants[key])
	for code: String in [BaseState.ERR_NOT_ENOUGH_UNITS, AttackRules.ERR_ATTACKING, AllianceRules.ERR_BEACON, AllianceRules.ERR_NOT_MEMBER,
			AllianceRules.ERR_MOVED_ON, OnlineApi.TAKEN_OVER]:
		if not OnlineText.REASONS.has(code):
			without.append(code)
	check(without.is_empty(), "every refusal has its words %s" % str(without))


func _own_card() -> RequestCard:
	var own: RequestCard = null
	for card: RequestCard in _chat().cards():
		if card.theme_type_variation == &"ChatOwnRow":
			own = card
	return own


## In touch with the server, and all that waited for it done.
func _synced() -> void:
	_main.online.mark_changed()
	var is_so := func() -> bool: return _main.online.is_online() and not _main.online._dirty and _main.online.chat.is_open()
	await _until(_main, func() -> bool: return _woken(is_so) and not _main.online._busy, "in touch")


func _asks(is_first: bool) -> void:
	say("-- asking")
	advance(int(_main.catalog.online["donations"]["wait_seconds"]))
	for unit: String in _main.state.reinforcements:
		if _main.state.reinforcements[unit] > 0:
			# The room there is for more, which another raid would make.
			check(_main.state.reinforcements_used() < DonationRules.capacity(_main.state), "there is room in the Beacon")
			break
	await _synced()
	_main._refresh_hud()
	if is_first:
		await _without_beacon()
		set_faults(_main, FaultPlan.parse("latency=400"))
		await _tap(_chat().ask_button())
		await frames(2)
		check(_chat().ask_button().text == ChatPage.ASKING and _chat().ask_button().disabled, "units are asked for, and the button says so")
		await screenshot("asking")
		await _until(_main, func() -> bool: return _chat().ask_button().text == ChatPage.ASK, "it is done")
		set_faults(_main, FaultPlan.new())
	for i: int in TRIES:
		if _main.online.donations.ask_at() > now():
			break
		await _synced()
		_main._refresh_hud()
		if not _chat().ask_button().disabled:
			await _tap(_chat().ask_button())
		await _until(_main, func() -> bool: return _chat().ask_button().text == ChatPage.ASK and not _main.online._busy, "it is done")
	check(_main.online.donations.ask_at() > now(), "asked")
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _own_card() != null and _own_card().texts()["amount"].begins_with("0 /") and _own_card().modulate.a == 1.0), "the player's card stands there")
	var room := DonationRules.capacity(_main.state) - _main.state.reinforcements_used()
	var said := _own_card().texts()
	check(said["title"] == "You requested units" and said["amount"] == "0 / %d" % room and said["time"].ends_with(" left") and not _own_card().give_button().visible,
		"with no Donate on it: %s" % str(said))
	_main._refresh_hud()
	await _tap(_chat().ask_button())
	check(_chat().note().begins_with("Next request in ") and not _chat().ask_button().disabled, "not again so soon: %s" % _chat().note())
	var note := _chat().note()
	advance(61)
	_main._refresh_hud()
	check(_chat().note() != note and _chat().note().begins_with("Next request in "), "and the time counts down: %s" % _chat().note())
	if is_first:
		await screenshot("asked")
	var before := _main.state.reinforcements_used()
	for i: int in GIVEN / STEP:
		advance(STEP)
		await _synced()
		await frames(3)
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _main.state.reinforcements_used() > before), "simulated members give")
	var given := _main.state.reinforcements_used() - before
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _own_card().texts()["amount"] == "%d / %d" % [given, room]),
		"the card fills: %s" % _own_card().texts()["amount"])
	var sentences := _chat().row_texts().filter(func(texts: PackedStringArray) -> bool: return texts[0].contains(" donated ") and texts[0].ends_with(" to you"))
	check(not sentences.is_empty(), "each gift in words: %s" % str(sentences.map(func(texts: PackedStringArray) -> String: return texts[0])))
	if is_first:
		_chat().to_foot()
		await frames(4)
		await screenshot("given")


## The Beacon gone from under the button for a moment.
func _without_beacon() -> void:
	var beacons := {}
	for id: int in _main.state.buildings.keys():
		if _hud.is_beacon(_main.state.buildings[id].type):
			beacons[id] = _main.state.buildings[id]
	for id: int in beacons:
		_main.state.buildings.erase(id)
	_main._refresh_hud()
	await _tap(_chat().ask_button())
	check(_chat().note() == OnlineText.REASONS["needs_beacon"], "without a Beacon it says why: %s" % _chat().note())
	await screenshot("no-beacon")
	for id: int in beacons:
		_main.state.buildings[id] = beacons[id]
	_main._refresh_hud()
	check(_chat().note() == "", "and no more once there is one")


func _beacon_id() -> int:
	for id: int in _main.state.buildings:
		if _hud.is_beacon(_main.state.buildings[id].type):
			return id
	return 0


## The game closed and started: the chat opened at once, before the requests have been read, knows which are the player's.
func _restarts() -> void:
	say("-- started anew")
	_kill_client(_main)
	_main.faults = FaultPlan.parse("latency=300")
	_main.start_online(_main._make_backend())
	await _until(_main, func() -> bool: return not _main.online.alliance.is_empty(), "signed in")
	await _tap(_hud.alliance_button())
	await _tap(_panel.tab_button(Page.CHAT))
	await _until(_main, func() -> bool: return _woken(func() -> bool: return not _chat().cards().is_empty()), "the chat is there")
	await _until(_main, func() -> bool: return _own_card() != null and _own_card().texts()["title"] == "You requested units", "with the player's own request theirs")
	check(_chat().row_texts().any(func(texts: PackedStringArray) -> bool: return texts[0].contains(" donated ") and texts[0].ends_with(" to you")), "and what they were given")
	set_faults(_main, FaultPlan.new())
	await _synced()
	await _tap(_panel.close_button())


## The Beacon's panel has what was given.
func _holds() -> void:
	say("-- the Beacon")
	await _tap(_panel.close_button())
	_main.placement.select(_beacon_id())
	await frames(4)
	var kinds := _main.state.reinforcements.values().filter(func(count: int) -> bool: return count > 0)
	check(_hud.info_detail().contains("Reinforcements %d / %d" % [_main.state.reinforcements_used(), DonationRules.capacity(_main.state)]),
		"it says how much it holds: %s" % _hud.info_detail().replace("\n", ", "))
	check(_hud.held_units().size() == kinds.size(), "and the %d kinds: %s" % [kinds.size(), str(_hud.held_units())])
	_main.placement.select(0)
	await frames(3)


## An attack on a player has them on its deploy cards.
func _brings() -> void:
	say("-- into an attack")
	for unit: String in _main.state.army:
		_main.state.army[unit] = UNITS.get(unit, 0)
		_main.state.unit_levels[unit] = _main.catalog.unit_max_level(unit)
	await _synced()
	_main.online.find_targets()
	await _until(_main, func() -> bool: return not _main.online.targets.is_empty() and not _main.online._busy, "somebody to attack")
	_main.online.begin_attack(_main.online.targets[0]["user_id"])
	await _until(_main, func() -> bool: return _main.battle != null, "the battle opens")
	await frames(3)
	var lent := _main.state.reinforcements.keys().filter(func(unit: String) -> bool: return _main.state.reinforcements[unit] > 0)
	check(not lent.is_empty() and lent.all(func(unit: String) -> bool: return _main.battle_hud.card_lent(unit) == "%d ALLIED" % _main.state.reinforcements[unit]),
		"with the %s lent" % str(lent))
	_main.battle.surrender()
	await _until(_main, func() -> bool: return not _main.online.is_attacking(), "and is given up")
	_main.battle.leave()
	await frames(4)
	if _main.system_map.is_open():
		_main.system_map.close()
	await _until(_main, func() -> bool: return _hud.visible and _hud.alliance_button().is_visible_in_tree(), "home again")


## Gives for a member's request through the sheet, with what there is to give.
func _gives(is_first: bool) -> void:
	say("-- giving")
	for unit: String in _main.state.army:
		_main.state.army[unit] = UNITS.get(unit, 0)
	if not _panel.visible:
		await _tap(_hud.alliance_button())
	if _panel.page() != Page.CHAT:
		await _tap(_panel.tab_button(Page.CHAT))
	for i: int in TRIES:
		await _synced()
		_main._refresh_hud()
		await frames(4)
		if _wanted() != null and _room_of(_wanted()) >= 2:
			break
		advance(STEP)
	var card := _wanted()
	check(card != null, "a member asks: %s" % (str(card.texts()) if card != null else "nobody"))
	if card == null:
		return
	var sheet := _panel.gift()
	var most := mini(_room_of(card), int(_main.catalog.online["donations"]["giver_housing"]))
	await _press_card(card)
	check(sheet.visible and sheet.units().is_empty() and sheet.give_button().disabled, "Donate opens the sheet, with nothing chosen: %s" % str(sheet.texts()))
	if is_first:
		check(sheet.cell("titan").is_empty() == (_main.state.army["titan"] == 0) and sheet.cell("bomber").is_empty(), "with what stands in the army alone")
		for i: int in most:
			await _tap(sheet.cell("ranger")["more"] as Button)
		check(sheet.units() == {"ranger": most} and (sheet.cell("ranger")["more"] as Button).disabled and (sheet.cell("brawler")["more"] as Button).disabled,
			"%d rangers, and no more of anything: %s" % [most, str(sheet.texts())])
		await _tap(sheet.cancel_button())
		check(not sheet.visible and _main.online.committed()["units"].is_empty(), "canceled, nothing is given")
		await _another_gift(card)
		await _unheard(_wanted())
		card = _wanted()
	var to := []
	var hear := func(user_id: String, asked_at: int, _units: Dictionary) -> void: to.assign([user_id, asked_at])
	_panel.units_given.connect(hear)
	if is_first and most >= 4:
		await _gives_nearly_all(card)
	else:
		if is_first:
			await _press_card(card)
		await _gives_two(is_first)
	_panel.units_given.disconnect(hear)
	set_faults(_main, FaultPlan.new())
	await _synced()
	await wait_seconds(_main, 2.6)
	_main.online.donations.give(to[0], to[1], {"ranger": 1})
	await _until(_main, func() -> bool: return _hud.toast_text() == OnlineText.REASONS["already_gave"], "not twice: %s" % _hud.toast_text())
	if is_first:
		await screenshot("given-by-player")


## Two rangers, asked for until they are given.
func _gives_two(is_first: bool) -> void:
	var sheet := _panel.gift()
	var seq := _main.state.online_seq
	var rangers := _main.state.army["ranger"]
	for i: int in TRIES:
		if _main.state.online_seq > seq:
			break
		if not sheet.visible:
			if _wanted() == null:
				break
			await _press_card(_wanted())
		if sheet.units().is_empty():
			await _tap(sheet.cell("ranger")["more"] as Button)
			await _tap(sheet.cell("ranger")["more"] as Button)
		if sheet.give_button().disabled:
			_main.online.wake()
			await frames(10)
			continue
		await _tap(sheet.give_button())
		if is_first:
			check(sheet.give_button().text == "Donating..." or not sheet.visible, "it says so")
			check(int((_main.online.committed()["units"] as Dictionary).get("ranger", 0)) == 2 or _main.state.army["ranger"] == rangers - 2, "and they are out of the army at once")
		await _until(_main, func() -> bool: return not sheet.is_giving() or not sheet.visible, "it is over")
		await _synced()
	check(_main.state.online_seq > seq and _main.state.army["ranger"] == rangers - 2 and not sheet.visible, "two rangers are given, once, and the sheet is gone")
	var says := func(each: RequestCard) -> bool: return each.texts()["word"] in ["Donated", "Filled"]
	await _until(_main, func() -> bool: return _woken(func() -> bool: return _chat().cards().any(says)), "the card says so")


## A gift that never reaches the server, all there is of a type: what is chosen stands while nobody can say what became of it, and
## once the base is in step, which has the units still.
func _unheard(card: RequestCard) -> void:
	var sheet := _panel.gift()
	var had := _main.state.army.duplicate()
	for unit: String in _main.state.army:
		_main.state.army[unit] = {"ranger": 3, "brawler": 1}.get(unit, 0)
	await _synced()
	_main._refresh_hud()
	await _press_card(card)
	await _tap(sheet.cell("brawler")["more"] as Button)
	# The base goes through, the gift does not however often it is sent, and then there is no server.
	var plan := FaultPlan.new()
	plan.next = [FaultPlan.Outcome.NONE]
	for i: int in OnlineClient.TRIES:
		plan.next.append(FaultPlan.Outcome.FAIL)
	set_faults(_main, plan)
	_main.online.donations.failed.connect(func(_action: String, _reason: String) -> void: set_server_down(_main, true), CONNECT_ONE_SHOT)
	await _tap(sheet.give_button())
	await _until(_main, func() -> bool: return not sheet.is_giving(), "a gift is not answered")
	_main._refresh_hud()
	await frames(3)
	check(sheet.visible and _main.online.committed()["units"] == {"brawler": 1} and sheet.units() == {"brawler": 1},
		"with nobody to say what became of it, what is chosen stands: %s" % str(sheet.units()))
	set_faults(_main, FaultPlan.new())
	set_server_down(_main, false)
	await _synced()
	_main._refresh_hud()
	check(_main.online.committed()["units"].is_empty() and _main.state.army["brawler"] == 1 and sheet.units() == {"brawler": 1} and not sheet.give_button().disabled,
		"and in step again, the brawler here still: %s" % str(sheet.units()))
	await _tap(sheet.cancel_button())
	_main.state.army.assign(had)
	await _synced()
	_main._refresh_hud()


## The answer to a gift for one request while the sheet is open for another: it is told of beside it, and the sheet is as it was.
func _another_gift(card: RequestCard) -> void:
	var sheet := _panel.gift()
	set_faults(_main, FaultPlan.parse("latency=300"))
	_panel.units_given.emit("somebody", 5, {"ranger": 1})
	await _press_card(card)
	await _tap(sheet.cell("ranger")["more"] as Button)
	await _until(_main, func() -> bool: return _hud.toast_text() == OnlineText.donation_reason("no_such_request"), "a gift for somebody else is refused")
	await frames(3)
	check(sheet.visible and sheet.units() == {"ranger": 1} and sheet.texts()[3] == "" and not sheet.is_giving(), "and this sheet stays as it was: %s" % str(sheet.texts()))
	await _tap(sheet.cancel_button())
	set_faults(_main, FaultPlan.new())
	await _synced()


## Most of one type and all there is of another, with a slow server: nothing on the sheet changes until it is over.
func _gives_nearly_all(card: RequestCard) -> void:
	var sheet := _panel.gift()
	for unit: String in _main.state.army:
		_main.state.army[unit] = {"ranger": 3, "brawler": 1}.get(unit, 0)
	await _synced()
	_main._refresh_hud()
	await _press_card(card)
	for unit: String in ["ranger", "ranger", "brawler"]:
		await _tap(sheet.cell(unit)["more"] as Button)
	set_faults(_main, FaultPlan.parse("latency=300"))
	await _tap(sheet.give_button())
	var seen := {}
	var out := false
	for i: int in FRAMES:
		if not sheet.visible:
			break
		if i == 2:
			_main._refresh_hud()
			await screenshot("giving")
		out = out or int((_main.online.committed()["units"] as Dictionary).get("ranger", 0)) == 2
		var shown := [sheet.cell("ranger")["count"].text if not sheet.cell("ranger").is_empty() else "", sheet.cell("brawler")["count"].text if not sheet.cell("brawler").is_empty() else "",
			sheet.texts()[3], sheet.give_button().text]
		seen[str(shown)] = shown
		await frames(1)
	check(out and seen.values() == [["2 / 3", "1 / 1", "", "Donating..."]], "on their way, and the sheet the same throughout: %s" % str(seen.values()))
	set_faults(_main, FaultPlan.new())
	await _synced()
	check(_main.state.army["ranger"] == 1 and _main.state.army["brawler"] == 0, "two of three rangers and the only brawler are given")
	var is_told := func(texts: PackedStringArray) -> bool: return texts[0].begins_with("You donated 2 Rangers and a Brawler to ")
	var says := func() -> bool: return _chat().row_texts().any(is_told)
	await _until(_main, func() -> bool: return _woken(says), "in words")


## The newest card there is a Donate on, null for none.
func _wanted() -> RequestCard:
	var open := _chat().cards().filter(func(card: RequestCard) -> bool: return card.give_button().visible)
	return open[-1] if not open.is_empty() else null


func _room_of(card: RequestCard) -> int:
	var parts: PackedStringArray = (card.texts()["amount"] as String).split(" / ")
	return int(parts[1]) - int(parts[0])


func _press_card(card: RequestCard) -> void:
	_chat().scroller().ensure_control_visible(card)
	await frames(6)
	await _tap(card.give_button())
	await frames(4)


# --- The Beacon's panel -----------------------------------------------------------------

func _beacon(where: String) -> void:
	say("-- the Beacon, %s" % where)
	var id := _beacon_id()
	for held: Dictionary in [{}, {"ranger": 7, "brawler": 2, "titan": 1}, _one_of_each()]:
		for unit: String in _main.state.reinforcements:
			_main.state.reinforcements[unit] = held.get(unit, 0)
		_main.placement.select(id)
		_main._refresh_hud()
		await frames(4)
		check(_hud.info_detail().contains("Reinforcements") == not held.is_empty() and _hud.info_detail().contains(Hud.ALSO_DEFEND) == not held.is_empty()
			and _hud.held_units().size() == held.size(),
			"holding %d kinds: %s" % [held.size(), _hud.info_detail().replace("\n", ", ")])
		var panel := _hud.info_panel().get_global_rect()
		check(_area.encloses(panel), "inside the safe area, at %s" % panel)
		if not harness.headless:
			await _until(_main, func() -> bool: return not _hud.held_units().has(""), "with their pictures")
			await screenshot("%s-beacon-%d" % [where, held.size()])
		_main.placement.select(0)
		await frames(3)
	for unit: String in _main.state.reinforcements:
		_main.state.reinforcements[unit] = 0


func _one_of_each() -> Dictionary:
	var held := {}
	for unit: String in _main.catalog.unit_types():
		held[unit] = 1
	return held


# --- Every state, on a panel that nobody answers ---------------------------------------------

func _states(where: String) -> void:
	say("-- every state, %s" % where)
	var kept := _panel
	_panel = AlliancePanel.new()
	_hud._base.add_child(_panel)
	_panel.setup(_main.catalog, _hud.preview())
	_panel.gift().wanted_pictures.connect(_hud._want_pictures)
	var alliance := _alliance("a", "The Night Foxes", true, 7, 0)
	_panel.set_standing("me", alliance.merged({"role": 2}), [])
	_panel.show_view(_view(alliance, 7, 0, 2))
	_panel.tick(now())
	_panel.set_army({"ranger": 40, "brawler": 6, "titan": 1, "hover_tank": 2}, _main.state.unit_levels)
	_panel.open()
	_panel._go(Page.CHAT)
	await _cards(where)
	await _button(where)
	await _sheet(where)
	await _many_cards(where)
	_panel.queue_free()
	_panel = kept


func _cards(where: String) -> void:
	var at := now()
	var long := "W".repeat(40)
	var lines: Array[Dictionary] = [
		_ask("over", "Over", 60, at - 40_000), _ask("gone", "LyraDrift", 40, at - 9_000), _ask("twice", "KodaAce", 40, at - 8_000),
		_gift("KodaAce", "twice", at - 8_000, "NyxHawk", {"ranger": 40}), _ask("twice", "KodaAce", 40, at - 5_000), _ask("me", "Me", 40, at - 4_000),
		_gift("Me", "me", at - 4_000, "NyxHawk", {"ranger": 3, "titan": 1}), _ask("a", "NyxHawk", 25, at - 3_000),
		_gift("NyxHawk", "a", at - 3_000, "FlintDrift", {"ranger": 1}),
		_gift("NyxHawk", "a", at - 3_000, "EchoHawk", {"ranger": 2, "breacher": 1, "jet_trooper": 1, "brawler": 2, "skimmer": 1}),
		_ask("b", long, 40, at - 2_000), _ask("new", "PixelOnyx", 10, at - 2),
	]
	var requests := [_request("twice", 40, 5_000, 12), _request("me", 40, 4_000, 28), _request("a", 25, 3_000, 12, {"ranger": 1}), _request("b", 40, 2_000, 0)]
	_panel.show_requests(requests)
	_panel.show_chat(lines, 0, true)
	await frames(8)
	var cards := _chat().cards()
	var words := cards.map(func(card: RequestCard) -> String: return "Donate" if card.give_button().visible else card.texts()["word"])
	check(words == ["Closed", "Closed", "Filled", "Donate", "", "Donated", "Donate", ""], "each card as it stands: %s" % str(words))
	check(cards.all(func(card: RequestCard) -> bool: return card.size.y == cards[0].size.y), "all as tall, whatever they say")
	check(_chat().row_texts()[8][0] == "FlintDrift donated a Ranger to NyxHawk" and _chat().row_texts()[9][0] == "EchoHawk donated 2 Rangers, a Breacher, a Jet Trooper and 3 more to NyxHawk"
		and _chat().row_texts()[6][0] == "NyxHawk donated 3 Rangers and a Titan to you", "gifts in words: %s" % str(_chat().row_texts()[9]))
	await _shot(where, "cards")
	_chat().scroller().scroll_vertical = 0
	await frames(6)
	await _shot(where, "cards-closed")
	_chat().to_foot()
	# The one just told of is read; another fills; another's asker is gone.
	var amounts := func() -> Array: return _chat().cards().map(func(card: RequestCard) -> String: return "%s %s" % [card.texts()["amount"], card.texts()["word"]])
	var stood := _chat().scroller().scroll_vertical
	_panel.show_requests([_request("twice", 40, 5_000, 40), _request("me", 40, 4_000, 28), _request("new", 10, 2, 0)])
	await frames(6)
	check(amounts.call().slice(3) == ["40 / 40 Filled", "28 / 40 ", "13 / 25 Closed", "0 / 40 Closed", "0 / 10 "], "and as they change: %s" % str(amounts.call().slice(3)))
	check(_chat().cards()[-1].give_button().visible and _chat().scroller().scroll_vertical == stood, "with nothing moved")


func _button(where: String) -> void:
	_chat().show_asking("", false)
	check(not _chat().ask_button().disabled and _chat().ask_button().modulate.a == 1.0, "Request can be pressed")
	var asked := [0]
	_panel.units_asked.connect(func() -> void: asked[0] += 1)
	await _tap(_chat().ask_button())
	check(asked[0] == 1, "and asks")
	await _shot(where, "request-ready")
	_chat().show_asking("", true)
	await _tap(_chat().ask_button())
	check(asked[0] == 1, "once")
	await _shot(where, "request-asking")
	for why: Array in [["full", OnlineText.REASONS["reinforcements_full"]], ["lately", "Next request in 29m 59s"], ["no-beacon", OnlineText.REASONS["needs_beacon"]]]:
		_chat().show_asking(why[1], false)
		await _tap(_chat().ask_button())
		check(asked[0] == 1 and _chat().note() == why[1], "refused: %s" % _chat().note())
		await _shot(where, "request-" + str(why[0]))
	for i: int in ChatPage.ASK_NOTE_SECONDS:
		_panel.tick(now())
	check(_chat().note() == "", "and the words go after a while")
	_chat().show_asking("", false)


func _sheet(where: String) -> void:
	var sheet := _panel.gift()
	var given := []
	_panel.units_given.connect(func(user_id: String, asked_at: int, units: Dictionary) -> void: given.append([user_id, asked_at, units]))
	var twenty := _request("b", 40, 2_000, 28).merged({"name": "W".repeat(40)}, true)
	_panel.show_requests([twenty])
	await frames(4)
	await _press_card(_wanted())
	if not harness.headless:
		await _until(_main, func() -> bool: return ["ranger", "titan"].all(func(unit: String) -> bool: return sheet.cell(unit)["picture"].texture != null), "the pictures are there")
	check(sheet.give_button().disabled and (sheet.cell("titan")["more"] as Button).disabled, "nothing chosen, and a titan would not fit twelve")
	await _sheet_shot(where, "sheet-empty")
	for i: int in 3:
		await _tap(sheet.cell("ranger")["more"] as Button)
	await _tap(sheet.cell("hover_tank")["more"] as Button)
	check(sheet.units() == {"ranger": 3, "hover_tank": 1} and not sheet.give_button().disabled, "three rangers and a tank: %s" % str(sheet.texts()))
	await _sheet_shot(where, "sheet-part")
	await _tap(sheet.cell("ranger")["more"] as Button)
	check((sheet.cell("ranger")["more"] as Button).disabled, "as much as there is room for")
	await _sheet_shot(where, "sheet-room")
	_panel.show_requests([twenty.merged({"given": 32}, true)])
	check(sheet.give_button().disabled and sheet.texts()[3] == OnlineText.REASONS["gift_too_large"], "somebody else gave meanwhile: %s" % sheet.texts()[3])
	_panel.show_requests([twenty])
	_panel.set_army({"ranger": 2, "brawler": 6}, _main.state.unit_levels)
	check(sheet.units() == {"ranger": 2} and sheet.texts()[1] == "Housing needed 2 / 12" and sheet.texts()[3] == "" and not (sheet.cell("brawler")["more"] as Button).disabled,
		"the army is smaller by now, and so is what is chosen: %s" % str(sheet.texts()))
	_panel.set_army({"ranger": 40, "brawler": 6, "titan": 1, "hover_tank": 2}, _main.state.unit_levels)
	await frames(4)
	for unit: String in ["ranger", "ranger", "hover_tank"]:
		await _tap(sheet.cell(unit)["more"] as Button)
	await _tap(sheet.give_button())
	check(given == [["b", now() - 2_000, {"ranger": 4, "hover_tank": 1}]] and sheet.give_button().disabled and sheet.give_button().text == "Donating...", "given: %s" % str(given))
	await _sheet_shot(where, "sheet-giving")
	check(_panel.gift_failed("b", now() - 2_000, OnlineText.donation_reason("attack_open")) and not sheet.give_button().disabled, "refused, it says why and can be tried again: %s" % sheet.texts()[3])
	await _sheet_shot(where, "sheet-refused")
	# Taken after all, with nobody heard to say so.
	await _tap(sheet.give_button())
	_panel.gift_failed("b", now() - 2_000, OnlineText.donation_reason("timeout"))
	_panel.show_requests([twenty.merged({"given": 40, "mine": {"ranger": 4, "hover_tank": 1}}, true)])
	check(not sheet.visible and _chat().note() == AlliancePanel.GIVEN, "the request says that it was given, and the sheet goes: %s" % _chat().note())
	await _shot(where, "given-after-all")
	# Not answered: what is chosen stands until it is known what became of the units.
	_panel.show_requests([twenty])
	await _press_card(_wanted())
	for i: int in 2:
		await _tap(sheet.cell("ranger")["more"] as Button)
	await _tap(sheet.give_button())
	var less := {"ranger": 1, "brawler": 6, "titan": 1, "hover_tank": 2}
	_panel.set_army(less, _main.state.unit_levels, true)
	_panel.gift_failed("b", now() - 2_000, OnlineText.donation_reason("timeout"))
	_panel.set_army(less, _main.state.unit_levels, true)
	check(sheet.units() == {"ranger": 2} and not sheet.give_button().disabled, "not answered, both rangers stay chosen: %s" % str(sheet.units()))
	_panel.set_army(less, _main.state.unit_levels)
	check(sheet.units() == {"ranger": 1}, "until the army is known to be smaller: %s" % str(sheet.units()))
	await _tap(sheet.give_button())
	_panel.set_army({"brawler": 6}, _main.state.unit_levels)
	_panel.gift_failed("b", now() - 2_000, OnlineText.donation_reason("attack_open"))
	check(sheet.units().is_empty() and sheet.give_button().disabled, "refused by the server, it goes down at once")
	await _tap(sheet.cancel_button())
	_panel.set_army({"ranger": 40, "brawler": 6, "titan": 1, "hover_tank": 2}, _main.state.unit_levels)
	_panel.show_requests([twenty])
	await _press_card(_wanted())
	var lines := _chat()._lines.duplicate()
	lines.append(_gift(twenty["name"], "b", now() - 2_000, "me", {"ranger": 12}))
	_panel.show_chat(lines, 0, true)
	_panel.show_requests([])
	check(not sheet.visible and _chat().note() == AlliancePanel.GIVEN, "and so when it was filled by it")
	# Another's sheet, as the first one's gift is done; and one whose time runs out.
	var other := _request("me2", 40, 1_000, 0)
	lines.append(_ask("me2", "FlintDrift", 40, now() - 1_000))
	_panel.show_chat(lines, 0, true)
	_panel.show_requests([twenty, other])
	await frames(4)
	await _press_card(_wanted())
	check(sheet.is_for("me2", now() - 1_000), "a sheet for another")
	_panel.gift_done("b", now() - 2_000)
	check(sheet.visible, "which another gift's end leaves alone")
	_panel.tick(int(other["until"]) - 1)
	check(sheet.visible, "open to its last second")
	_panel.tick(int(other["until"]))
	check(not sheet.visible and _chat().note() == "Request closed", "and then closed: %s" % _chat().note())
	_panel.tick(now())
	_panel.show_chat(lines.filter(func(line: Dictionary) -> bool: return line.get("by") != "me"), 0, true)
	_panel.show_requests([_request("b", 40, 2_000, 0)])
	await frames(3)
	await _press_card(_wanted())
	await _tap(sheet.cell("titan")["more"] as Button)
	check((sheet.cell("ranger")["more"] as Button).disabled and sheet.texts()[2] == "Donation limit 25 / 25", "a titan is as much as one may give")
	await _sheet_shot(where, "sheet-gift")
	_panel.show_requests([])
	check(not sheet.visible and _chat().note() == "Request closed", "the request over, the sheet goes and says why: %s" % _chat().note())
	_panel.set_army({}, _main.state.unit_levels)
	_panel.show_requests([_request("b", 40, 2_000, 0)])
	await frames(3)
	await _press_card(_wanted())
	check(sheet.message() == GiftSheet.NONE and sheet.give_button().disabled, "with no army there is nothing to give")
	await _sheet_shot(where, "sheet-none")
	await _tap(sheet.cancel_button())
	var all := {}
	for unit: String in _main.catalog.unit_types():
		all[unit] = 999
	_panel.set_army(all, _main.state.unit_levels)
	await _press_card(_wanted())
	await frames(4)
	if not harness.headless:
		await _until(_main, func() -> bool: return Array(_main.catalog.unit_types()).all(func(unit: String) -> bool: return sheet.cell(unit)["picture"].texture != null), "every picture is there")
	check((sheet.cell("bomber")["root"] as Control).get_global_rect().end.y <= sheet.give_button().get_global_rect().position.y, "all of them in view")
	await _sheet_shot(where, "sheet-every-unit")
	await _tap(sheet.cancel_button())


func _sheet_shot(where: String, name: String) -> void:
	await frames(4)
	var card := _panel.gift().card().get_global_rect()
	check(_area.encloses(card), "%s: the sheet lies inside the safe area, at %s" % [name, card])
	await screenshot("%s-%s" % [where, name])


## A room with twenty requests in it: what they cost, and a finger's swipe through them while every one changes.
func _many_cards(where: String) -> void:
	var reset: Array[Dictionary] = []
	_panel.show_chat(reset, 0, true)
	await frames(4)
	var nodes := Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	var draws := Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
	var requests := []
	for i: int in 20:
		requests.append(_request("u%d" % i, 40, 3_000 - i, i))
	_panel.show_requests(requests)
	var twenty: Array[Dictionary] = []
	for i: int in 20:
		twenty.append(_ask("u%d" % i, "NyxHawk", 40, now() - 3_000 + i))
	var started := Time.get_ticks_usec()
	_panel.show_chat(twenty, 0, true)
	var built := Time.get_ticks_usec() - started
	await frames(12)
	say("twenty requests: %d nodes and %d draw calls more, the first %d cards built in %.1f ms" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT) - nodes,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME) - draws, ChatPage.CHUNK, built / 1000.0])
	started = Time.get_ticks_usec()
	_panel.tick(now() + 1)
	var ticked := Time.get_ticks_usec() - started
	started = Time.get_ticks_usec()
	_panel.show_requests(requests.map(func(request: Dictionary) -> Dictionary: return request.merged({"given": int(request["given"]) + 1}, true)))
	say("a second's countdown on all of them %.2f ms, all of them changed %.2f ms" % [ticked / 1000.0, (Time.get_ticks_usec() - started) / 1000.0])
	check(_chat().cards().size() == 20, "twenty cards")
	await _shot(where, "twenty")
	var changes := func(step: int, _lines: Array[Dictionary]) -> void:
		_panel.show_requests(requests.map(func(request: Dictionary) -> Dictionary: return request.merged({"given": step % 40}, true)).slice(step % 3))
	var went := await _swipe(changes, 90, 14)
	check(absf(went["followed"] - went["finger"]) <= 3.0 and went["flown"] > 300 and went["jumps"].is_empty(),
		"a swipe while every card changes: %d px with a finger that went %d, then %d more %s" % [went["followed"], went["finger"], went["flown"], went["jumps"]])


## Every fifth line of a long room a request.
func _many(count: int) -> Array[Dictionary]:
	var lines := super(count)
	for i: int in range(0, count - 1, 5):
		lines[i] = _ask("u%d" % (i / 5), "NyxHawk", 40, now() - 3_000 + i / 5)
	return lines


# --- Helpers ---------------------------------------------------------------------------

func _ask(user: String, name: String, room: int, at: int) -> Dictionary:
	return {"key": "asks %s %d" % [user, at], "kind": "asks", "sender_id": "", "user_id": user, "name": name, "mine": false, "at": at, "state": "", "reason": "",
		"by": "", "by_name": "", "asked_at": at, "room": room}


func _gift(name: String, user: String, asked_at: int, by: String, units: Dictionary) -> Dictionary:
	return {"key": "gave %s %s %d" % [user, by, asked_at], "kind": "gave", "sender_id": "", "user_id": user, "name": name, "mine": false, "at": asked_at + 60, "state": "",
		"reason": "", "by": by, "by_name": by, "asked_at": asked_at, "units": units}


## An open request, made so many seconds ago.
func _request(user: String, room: int, ago: int, given: int, mine: Dictionary = {}) -> Dictionary:
	return {"user_id": user, "name": "NyxHawk", "asked_at": now() - ago, "until": now() - ago + int(_main.catalog.online["donations"]["open_seconds"]), "room": room,
		"given": given, "mine": mine}
