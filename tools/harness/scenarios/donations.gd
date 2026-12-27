extends OnlineScenario
## Units given between members of an alliance (docs/reference/online.md, **Units given, as the client carries
## them**), on the fake among its simulated players, or on the loopback server with the same (run_pair.sh donations
## --bots): the template base joins an open alliance and asks for units; simulated members give some, which come as
## events with the lines in the room; it raids an outpost, with none of them, and can give nothing of what is in that
## battle; it attacks a player with them beside its own army, those lent spent first, and
## the server's run of the battle agrees; it gives for a simulated member's request, and the units are gone from its
## army. After every step the base is the server's copy of it.
##
## Then the same under heavy faults (--backend-faults sets others), each thing asked for until it is so and done
## once; another base in this one's place with no server, and the game closed on it; and a month away, for what that adds to the server's file.
##
## Rendered it also takes the room, and the battle's deploy tray with every type of unit in it, some lent, at a phone's size and
## at 1280x720, before and after the lent ones of one type are deployed.

const HEAVY := "seed=23,latency=0-30,fail=150,lose=150"
const FROM := 2_000_000_000
const TRIES := 40
## Until every simulated member who would give for a request has.
const GIVEN := 2400
const STEP := 600
const SIZES: Array[Vector2i] = [Vector2i(1560, 720), Vector2i(1280, 720)]

var _main: MainScript
var _done: Array[String] = []


func run(main: MainScript) -> void:
	_main = main
	_listen(main)
	main.online.donations.done.connect(func(action: String) -> void: _done.append(action))
	main.online.donations.failed.connect(func(action: String, reason: String) -> void: _refused = "%s: %s" % [action, reason])
	var faults: FaultPlan = main.faults if harness.faults_given else FaultPlan.parse(HEAVY)
	set_faults(main, FaultPlan.new())
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	await _joins()
	await _is_given()
	await _room()
	await _raids()
	await _attacks()
	await _gives()
	say("-- again, with %d of 1000 requests failing and %d answers lost" % [faults.fail_per_mille, faults.lose_per_mille])
	set_faults(main, faults)
	await _is_given()
	await _attacks()
	await _gives()
	set_faults(main, FaultPlan.new())
	await _sync("in touch once the faults are over")
	await _in_step(main, "in step again once the faults are over")
	await _is_replaced()
	await _is_away()
	await _tray()


func _user() -> String:
	return _main.state.online_account


## Asks for something until it is so: under faults an answer may be lost for good.
func _until_so(ask: Callable, done: Callable, what: String) -> void:
	for i: int in TRIES:
		if done.call():
			break
		if _main.online.is_online():
			ask.call()
		else:
			_main.online.wake()
		await _until_quiet()
	check(done.call(), what if done.call() else "%s (%s)" % [what, _refused])


func _until_quiet() -> void:
	for i: int in FRAMES:
		await frames(1)
		if not _main.online._busy:
			return


## Waits until a sync begun after now has its answer.
func _sync(what: String) -> void:
	_main.online.mark_changed()
	await _until_so(func() -> void: _main.online.wake(), func() -> bool:
		return _main.online.is_online() and not _main.online._dirty and not _main.online._busy, what)


## The army and the reinforcements in one count, units of a type each.
func _held(units: Dictionary) -> int:
	return DonationRules.housing_of(_main.catalog, units)


func _joins() -> void:
	_main.online.search_alliances("")
	await _until(_main, func() -> bool: return not _main.online.alliances_found.is_empty(), "the alliances are found")
	var open: Array = _main.online.alliances_found.filter(func(alliance: Dictionary) -> bool:
		return alliance["open"] and int(alliance["members"]) < int(alliance["max_members"]))
	_main.online.join_alliance(open[0]["alliance_id"])
	await _until(_main, func() -> bool: return _main.online.alliance.get("name") == open[0]["name"], "in %s, %d members" % [
		open[0]["name"], int(open[0]["members"]) + 1])


## Asks, and comes back until every simulated member who would give has.
func _is_given() -> void:
	say("-- asking")
	var before := _held(_main.state.reinforcements)
	await _until_so(func() -> void: _main.online.donations.ask(), func() -> bool:
		return stored(_main, "unit_request", _user(), _user()).get("asked_at", 0) > now() - 60 and _main.online.donations.ask_at() > now(), "asked")
	var asked := stored(_main, "unit_request", _user(), _user())
	check(asked["room"] == DonationRules.capacity(_main.state) - before, "for the %d housing the Beacon has room for" % asked["room"])
	for i: int in GIVEN / STEP:
		advance(STEP)
		await _sync("%d minutes on" % ((i + 1) * STEP / 60))
	var request := stored(_main, "unit_request", _user(), _user())
	var given := int(request["room"]) - DonationRules.room_left(_main.catalog, request)
	say("given: %s" % str((request["gifts"] as Array).map(func(gift: Dictionary) -> Dictionary: return gift["units"])))
	check(given > 0 and _held(_main.state.reinforcements) == before + given, "%d housing was given, and is in the base" % given)
	await _until_so(func() -> void: _main.online.donations.refresh(), func() -> bool:
		return _main.online.donations.ask_at() == int(request["asked_at"]) + int(_main.catalog.online["donations"]["wait_seconds"]), "the requests are read")
	await _until_so(func() -> void: _main.online.wake(), func() -> bool:
		return _main.online.chat.is_open() and _main.online.chat.lines().filter(func(line: Dictionary) -> bool:
			return line["kind"] == ChatRules.GAVE and line["user_id"] == _user() and line["asked_at"] == request["asked_at"]).size() == request["gifts"].size(),
		"the room told of each")


## The room on the screen, with a request and gifts among its lines: they have no words yet, and are passed over.
func _room() -> void:
	say("-- the room on the screen")
	var panel := _main.hud.alliance()
	_main.hud.alliance_button().pressed.emit()
	await frames(3)
	panel.tab_button(AlliancePanel.Page.CHAT).pressed.emit()
	var lines := _main.online.chat.lines()
	var kinds := lines.map(func(line: Dictionary) -> String: return line["kind"])
	var shown := kinds.filter(func(kind: String) -> bool: return not OnlineShapes.UNIT_LINES.has(kind)).size()
	await _until(_main, func() -> bool: return panel.chat().rows().size() == shown and panel.chat().is_visible_in_tree(), "%d of its %d lines stand there" % [
		shown, lines.size()])
	check(kinds.has(ChatRules.ASKS) and kinds.has(ChatRules.GAVE) and not panel.chat().row_texts().any(func(texts: PackedStringArray) -> bool:
		return texts.is_empty() or texts[0] == ""), "with a request and a gift among the rest, and no row empty")
	if not harness.headless:
		await wait_seconds(_main, 0.6)
		await screenshot("room")
	panel.close_button().pressed.emit()
	await frames(3)


## Raids an outpost while some are lent: they are in no part of it, and what is in it is not to give.
func _raids() -> void:
	say("-- raiding an outpost")
	for unit: String in _main.state.army:
		_main.state.army[unit] = ARMY.get(unit, 0)
	_main.online.mark_changed()
	await _in_step(_main, "with an army")
	if _main.state.sector.epoch == 0:
		_main.placement.scan()
	var pool: Dictionary = _main.state.to_dict()["reinforcements"]
	var own: Dictionary = _main.state.to_dict()["army"]
	_main._on_attack_pressed(0, OutpostGenerator.generate(_main.catalog, _main.state, 0))
	await frames(3)
	check(_main.battle != null and _main.battle.mode == BattleView.Mode.EXPEDITION, "the battle opens")
	var attacker: Dictionary = _main.battle.battle_setup["attacker"]
	check(not pool.is_empty() and JSON.stringify(attacker["army"], "", true) == JSON.stringify(own, "", true) and not attacker.has("reinforcements"),
		"with the army of the Hangars alone, while %s are lent" % pool)
	check(_main.battle.units_brought().size() == own.size() and Array(_main.battle.units_brought()).all(func(unit: String) -> bool:
		return _main.battle_hud.card_lent(unit) == "" and _main.battle_hud.card_count(unit) == "×%d" % int(own[unit])), "and so say the cards")
	_refused = ""
	_main.online.donations.give("somebody", 5, {"ranger": 1})
	check(_refused == "give: units_in_battle" and _main.online.committed()["units"].is_empty(), "nobody is given a ranger out of it (%s)" % _refused)
	for i: int in 3:
		_deploy_one("ranger")
	_main.battle.surrender()
	_main.battle.leave()
	await frames(3)
	check(_main.battle == null and _main.state.army["ranger"] == int(own["ranger"]) - 3
		and JSON.stringify(_main.state.to_dict()["reinforcements"]) == JSON.stringify(pool), "the three rangers deployed are spent, and nobody lent")
	_main.system_map.close()
	# The last unit given away is on its way for a moment, and no battle takes it.
	for unit: String in _main.state.army:
		_main.state.army[unit] = 1 if unit == "ranger" else 0
	_main.online.donations.give("somebody", 5, {"ranger": 1})
	_main._on_attack_pressed(1, OutpostGenerator.generate(_main.catalog, _main.state, 1))
	check(_main.battle == null and _main.hud.toast_text() == "The last of your units are on their way\nto your alliance",
		"no raid without it: '%s'" % _main.hud.toast_text().replace("\n", " / "))
	await _until_quiet()
	check(_refused == "give: no_such_request" and _main.online.committed()["units"].is_empty(), "nobody asked for it, and it is home")
	await _in_step(_main, "in step after it")


## The template base again, with units lent and no server, and the game closed before there is one.
func _is_replaced() -> void:
	say("-- another base in its place, and the game closed")
	await _is_given()
	set_server_down(_main, true)
	_main.hud.template_button().pressed.emit()
	await frames(3)
	check(_main.state.reinforcements_used() == 0, "the new base holds none")
	_kill_client(_main)
	_start_client(_main)
	_main.online.donations.done.connect(func(action: String) -> void: _done.append(action))
	_main.online.donations.failed.connect(func(action: String, reason: String) -> void: _refused = "%s: %s" % [action, reason])
	set_server_down(_main, false)
	_main.online.wake()
	await _until(_main, func() -> bool: return _main.online.is_online() and not _main.online._busy, "back")
	await _in_step(_main, "in step")
	check(_main.online.stopped == "" and stored(_main, "base", _user(), _user())["reinforcements"].is_empty(), "the base is the account's, and holds none")


## Attacks a player with what was lent and the army, by the client alone.
func _attacks() -> void:
	say("-- attacking with them")
	# Whatever of the last battles is over, and a target that can be attacked.
	for i: int in TRIES:
		advance(1000)
		await _sync("a while later")
		_main.online.donations.refresh()
		await _begin(_main)
		if not _ticket.is_empty():
			break
	check(not _ticket.is_empty(), "an attack begins (%s)" % _failed)
	if _ticket.is_empty():
		return
	var lent: Dictionary = _ticket["setup"]["attacker"]["reinforcements"]
	var brought: Dictionary = _ticket["setup"]["attacker"]["army"]
	check(JSON.stringify(lent) == JSON.stringify(_main.state.to_dict()["reinforcements"]), "the setup has the %s lent" % lent)
	var short := lent.keys().filter(func(unit: String) -> bool: return int(brought[unit]) != int(ARMY.get(unit, 0)) + int(lent[unit]))
	check(short.is_empty(), "beside the army: %s" % brought)
	var army := _main.state.army.duplicate()
	var result := _fight(_main)
	for command: Dictionary in result["commands"]:
		_main.online.note_attack_command(command)
	var out: Dictionary = _main.online.committed()["units"]
	for unit: String in result["deployed"]:
		if int(out.get(unit, 0)) != maxi(0, int(result["deployed"][unit]) - int(lent.get(unit, 0))):
			check(false, "the %s out on it are the player's own alone: %s" % [unit, out])
	advance(result["ticks"] / BattleSim.TICKS_PER_SECOND)
	_outcome = {}
	_main.online.submit_attack(result)
	await _until_so(func() -> void: _main.online.wake(), func() -> bool: return not _outcome.is_empty(), "settled")
	check(not _outcome.get("corrected", true), "the server fought the same battle, %d stars" % _outcome.get("stars", 0))
	await _sync("in touch after it")
	for unit: String in result["deployed"]:
		var total := int(result["deployed"][unit])
		var first := mini(total, int(lent.get(unit, 0)))
		if _main.state.reinforcements[unit] != int(lent.get(unit, 0)) - first or _main.state.army[unit] != army[unit] - (total - first):
			check(false, "%d %s deployed: %d lent and %d own are left" % [total, unit, _main.state.reinforcements[unit], _main.state.army[unit]])
	check(_held(result["deployed"]) > 0 and _held(_main.state.reinforcements) < _held(lent), "those lent were spent first, %d housing of %d left" % [
		_held(_main.state.reinforcements), _held(lent)])
	if _main.online.backend().get("faults").fail_per_mille == 0:
		await _in_step(_main, "and the server says the same")
		await _replayed(_main, _ticket["attack_id"])


## Gives for a simulated member's request, waiting for one.
func _gives() -> void:
	say("-- giving")
	var wanted := {}
	for i: int in TRIES:
		advance(STEP)
		await _sync("%d minutes on" % ((i + 1) * STEP / 60))
		_main.online.donations.refresh()
		await _until_quiet()
		for request: Dictionary in _main.online.donations.requests():
			if request["user_id"] != _user() and (request["mine"] as Dictionary).is_empty():
				wanted = request
		if not wanted.is_empty():
			break
	check(not wanted.is_empty(), "%s asks for %d housing, %d given" % [wanted.get("name"), wanted.get("room", 0), wanted.get("given", 0)])
	if wanted.is_empty():
		return
	for unit: String in _main.state.army:
		_main.state.army[unit] = ARMY.get(unit, 0)
	_main.online.mark_changed()
	var seq := _main.state.online_seq
	var rangers := _main.state.army["ranger"]
	await _until_so(func() -> void: _main.online.donations.give(wanted["user_id"], wanted["asked_at"], {"ranger": 1}),
		func() -> bool: return _main.state.online_seq > seq, "a ranger is given")
	check(_main.state.army["ranger"] == rangers - 1 and _main.state.online_seq == seq + 1 and _main.online.committed()["units"].is_empty(),
		"it is gone from the army, once, and none is on its way")
	var gifts: Array = stored(_main, "unit_request", wanted["user_id"], wanted["user_id"])["gifts"]
	check(gifts.filter(func(gift: Dictionary) -> bool: return gift["user_id"] == _user()).size() == 1, "and is the other's")


## A month away: what the server's file gains by simulated members who go on asking and giving.
func _is_away() -> void:
	say("-- a month away")
	var bytes := server_host(_main).to_text().length()
	advance(30 * 86400)
	await _until_so(func() -> void: _main.online.wake(), func() -> bool:
		return _main.online.is_online() and not _main.online.is_raided() and not _main.online._busy and _main.state.now >= now() - 60, "back")
	await _in_step(_main, "in step")
	var host := server_host(_main)
	var of_units := 0
	for collection: String in ["unit_request", "unit_bots"]:
		for object: Dictionary in host.storage.all(collection):
			of_units += JSON.stringify(object).length()
	say("the server's file: %d bytes before, %d after; %d requests and how far they are: %d bytes" % [bytes, host.to_text().length(),
		host.storage.all("unit_request").size(), of_units])
	check(of_units < 40_000, "what was asked for stays small")


## The deploy tray as a player sees it with every type in it.
func _tray() -> void:
	say("-- the deploy tray")
	var army := {}
	var levels := {}
	var lent := {"ranger": 12, "brawler": 3, "siege_walker": 1, "titan": 1, "bomber": 2}
	for unit: String in _main.catalog.unit_types():
		army[unit] = 20 if unit == "ranger" else 4
		levels[unit] = _main.catalog.unit_max_level(unit)
	var setup := _main.practice_setup()
	setup["seed"] = 5
	setup["attacker"] = {"army": army, "unit_levels": levels, "abilities": {"repair_swarm": 2, "orbital_strike": 1}, "ability_levels": {},
		"reinforcements": lent}
	check(_main.open_battle(setup, BattleView.Mode.PRACTICE) == "", "a battle with some lent opens")
	var hud := _main.battle_hud
	await frames(3)
	for unit: String in army:
		var said := "%d LENT" % lent[unit] if lent.has(unit) else ""
		if hud.card_lent(unit) != said or hud.card_count(unit) != "×%d" % army[unit]:
			check(false, "%s: '%s' of %s" % [unit, hud.card_lent(unit), hud.card_count(unit)])
	if not harness.headless:
		# Until the pictures have been rendered.
		await wait_seconds(_main, 2.0)
		for size: Vector2i in SIZES:
			_main.get_window().size = size
			await frames(4)
			await screenshot("tray-%d" % size.x)
	for i: int in 3:
		_deploy_one("brawler")
	# The tray is refreshed as the battle steps.
	await wait_seconds(_main, 0.2)
	check(hud.card_lent("brawler") == "" and hud.card_count("brawler") == "×1", "with three deployed no brawler is lent and one is left")
	for i: int in 4:
		_deploy_one("ranger")
	await wait_seconds(_main, 0.2)
	check(hud.card_lent("ranger") == "8 LENT" and hud.card_count("ranger") == "×16", "and of the rangers eight of sixteen")
	if not harness.headless:
		for size: Vector2i in SIZES:
			_main.get_window().size = size
			await frames(4)
			await screenshot("tray-spent-%d" % size.x)
	_main.battle.surrender()
	_main.battle.leave()
	await frames(3)
	check(_main.battle == null, "the battle is left")


func _deploy_one(unit: String) -> void:
	for x: int in _main.catalog.grid_size.x:
		if _main.battle.deploy(unit, Vector2i(x, 0)) == "":
			return
	check(false, "a %s is deployed" % unit)
