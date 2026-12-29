extends OnlineScenario
## The units others gave a base, lost and kept as others raid it (docs/reference/online.md, **Units given**), on the fake
## among its simulated players, or on the loopback server with the same (run_pair.sh garrison_raid --bots).
##
## The template base joins an alliance, asks for units and is given some, and the Beacon's panel says that they
## also defend. It is raided until some of them have fallen: at once on the fake (Raid me), else by days away. Each raid takes from the
## Beacon what its row in the log says and nothing else, whatever members give meanwhile; the report and the log's card say how many. One is played
## again on the screen, the garrison drawn, to the hash it was fought to. Then the player attacks simulated ones
## until one has a garrison of its own: no scout has seen it, and the server fights the same battle. Last, what is said when
## the server refuses an attack because every unit is defending.

const FROM := 2_000_000_000
const STEP := 600
const DAY := 86_400
const RAIDS := 24
const SLOT := 28_800
const ATTACKS := 12
const FRAME_STEP := 0.1

var _main: MainScript
## The units members gave meanwhile, by type.
var _gained: Dictionary = {}
## How many the raids told of together have cost.
var _cost: int = 0


func run(main: MainScript) -> void:
	_main = main
	_listen(main)
	main.system_map.instant = true
	main.online.base_events.connect(func(events: Array) -> void:
		for event: Dictionary in events:
			if event["op"] == "reinforced":
				for unit: String in event["units"]:
					_gained[unit] = int(_gained.get(unit, 0)) + int(event["units"][unit]))
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	await _joins()
	await _is_given()
	await _panel()
	var raid := await _is_raided()
	if not raid.is_empty():
		await _report(raid)
		await _played_again(raid)
	await _attacks()
	await _all_defend()


func _joins() -> void:
	_main.online.search_alliances("")
	await _until(_main, func() -> bool: return not _main.online.alliances_found.is_empty(), "the alliances are found")
	var open: Array = _main.online.alliances_found.filter(func(alliance: Dictionary) -> bool:
		return alliance["open"] and int(alliance["members"]) < int(alliance["max_members"]))
	_main.online.join_alliance(open[0]["alliance_id"])
	await _until(_main, func() -> bool: return _main.online.alliance.get("name") == open[0]["name"], "in %s" % open[0]["name"])


func _is_given() -> void:
	say("-- asking")
	_main.online.donations.ask()
	await _until(_main, func() -> bool: return _main.online.donations.ask_at() > now(), "asked")
	for i: int in 4:
		advance(STEP)
		await _in_step(_main, "%d minutes on" % ((i + 1) * STEP / 60))
	check(_main.state.reinforcements_used() > 0, "given: %s" % _held())


func _panel() -> void:
	for id: int in _main.state.buildings:
		if _main.hud.is_beacon(_main.state.buildings[id].type):
			_main.placement.select(id)
	await frames(4)
	var detail := _main.hud.info_detail()
	check(detail.contains("Reinforcements %d / %d" % [_main.state.reinforcements_used(), DonationRules.capacity(_main.state)])
		and detail.contains(Hud.ALSO_DEFEND), "the Beacon's panel: %s" % detail.replace("\n", ", "))
	await wait_seconds(_main, 1.0)
	await screenshot("beacon")
	_main.placement.select(0)
	await frames(3)


## Raids until one has cost some of them: its row in the log.
func _is_raided() -> Dictionary:
	say("-- raided")
	for i: int in RAIDS:
		var due := _held()
		_gained.clear()
		var known := _defenses().map(func(row: Dictionary) -> String: return row["attack_id"])
		if harness.server == null:
			# A minute on, so the log has it first.
			advance(60)
			_main.online.raid_me()
			await _until(_main, func() -> bool: return _defenses().size() > known.size() and _quiet(), "raid %d" % (i + 1))
		else:
			advance(DAY / 4)
			_main.online.mark_changed()
			_main.online.wake()
			await _until(_main, func() -> bool: return _quiet(), "%d hours away" % ((i + 1) * 6))
		var rows := _defenses().filter(func(row: Dictionary) -> bool: return not known.has(row["attack_id"]))
		_cost = 0
		for unit: String in _gained:
			due[unit] = int(due.get(unit, 0)) + int(_gained[unit])
		for row: Dictionary in rows:
			var garrison: Dictionary = stored(_main, "attacks", row["attack_id"], "")["setup"]["defender"].get("garrison", {})
			say("%s: %d stars, %d%%, against %s, lost %s" % [row["opponent_name"], row["stars"], row["destruction"], garrison.get("units", {}),
				row.get("reinforcements", {})])
			_cost += BattleLogRow.units_lost(row)
			for unit: String in row.get("reinforcements", {}):
				due[unit] = int(due[unit]) - int(row["reinforcements"][unit])
		for unit: String in due.keys():
			if int(due[unit]) == 0:
				due.erase(unit)
		check(JSON.stringify(_held(), "", true) == JSON.stringify(due, "", true), "the Beacon lost those and kept the rest: %s" % _held())
		for row: Dictionary in rows:
			if row.has("reinforcements"):
				await _in_step(_main, "in step after it")
				return row
		await _close_report()
		if _main.state.reinforcements_used() == 0:
			break
	check(false, "a raid costs some of them")
	return {}


func _report(raid: Dictionary) -> void:
	var report := _main.hud.report()
	var lost := BattleLogRow.units_lost(raid)
	await _until(_main, func() -> bool: return report.visible, "the report shows")
	check(report.lines().has(DefenseReport.UNITS_LOST % _cost), "with those lost: %s" % " | ".join(report.lines()))
	await wait_seconds(_main, 0.3)
	await screenshot("report")
	await tap_screen(_main, report.log_button().get_global_rect().get_center())
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	var i := _card(raid)
	check(_main.hud.battle_log().card_lines(i).has("-%d" % lost) and _main.hud.battle_log().loot_fits(i), "the log's card has them: %s"
		% " | ".join(_main.hud.battle_log().card_lines(i)))
	await screenshot("log")


## The raid again as the player sees it, from its card.
func _played_again(raid: Dictionary) -> void:
	say("-- played again")
	await tap_screen(_main, _main.hud.battle_log().replay_button(_card(raid)).get_global_rect().get_center())
	await _until(_main, func() -> bool: return _main.battle != null, "it is fetched and opens")
	if _main.battle == null:
		return
	var view: BattleView = _main.battle
	var drawn := 0
	var shot := false
	view.speed = 2
	view.frame_step = FRAME_STEP
	while not _main.battle_hud.is_result_open():
		await frames(1)
		drawn = maxi(drawn, view.garrison.drawn())
		if not shot and view.sim.garrison_alive() > 0 and _fighting(view) != 0:
			shot = true
			zoom_to(_main, 16.0, view.garrison.aim_point(_fighting(view)))
			view.speed = 0
			await frames(3)
			await screenshot("replay")
			view.speed = 2
	check(drawn > 0, "the garrison is drawn, %d at once" % drawn)
	check(view.ended_as_fought() and JSON.stringify(view.sim.result()["garrison_lost"]) == JSON.stringify(raid["reinforcements"]),
		"to the hash it was fought to, %d, with the same lost" % view.sim.state_hash())
	await tap_screen(_main, _main.battle_hud.return_button().get_global_rect().get_center())
	await frames(3)
	await tap_screen(_main, _main.hud.battle_log().close_button().get_global_rect().get_center())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


## One of the garrison that is firing, 0 for none.
func _fighting(view: BattleView) -> int:
	for id: int in range(BattleSim.GARRISON_IDS + 1, BattleSim.GARRISON_IDS + view.sim.garrison_count() + 1):
		if view.sim.unit_state(id) == BattleArmy.ATTACKING:
			return id
	return 0


## Attacks on simulated players until one is defended by units it was given.
func _attacks() -> void:
	say("-- attacking")
	for i: int in ATTACKS:
		advance(SLOT)
		_main.online.mark_changed()
		_main.online.wake()
		await _until(_main, func() -> bool: return _quiet(), "a while later")
		await _close_report()
		await _scouts()
		await _begin(_main)
		if _ticket.is_empty():
			say("no attack (%s)" % _failed)
			continue
		var garrison: Dictionary = _ticket["setup"]["defender"].get("garrison", {})
		say("%s has %s" % [_ticket["user_id"], garrison])
		await _fight_out(_main)
		if garrison.is_empty():
			continue
		var seen := _main.online.scouted_base(_ticket["user_id"])
		check(not seen.is_empty() and not (seen["defender"] as Dictionary).has("garrison"), "no scout saw them")
		check(not _outcome.get("corrected", true), "the server fought the same battle")
		await _in_step(_main, "in step after it")
		await _replayed(_main, _ticket["attack_id"])
		var result: Dictionary = _replay["result"]
		check(result.has("garrison_lost"), "%s of them fell" % result.get("garrison_lost"))
		return
	check(false, "a simulated player has a garrison")


## Looks at everybody offered, an offer that has just run out renewed.
func _scouts() -> void:
	_main.online.find_targets()
	await _until(_main, func() -> bool: return not _main.online._busy, "who can be attacked")
	for i: int in 3:
		var left := _main.online.targets.filter(func(card: Dictionary) -> bool: return _main.online.scouted_base(card["user_id"]).is_empty())
		for card: Dictionary in left:
			_main.online.scout(card["user_id"])
		await _until(_main, func() -> bool: return not _main.online._busy, "%d are looked at" % left.size())


## An attack refused since every unit the player has is defending the base: this side cannot know, so it asks, and
## says what it says of having none.
func _all_defend() -> void:
	_main._set_setting_off(RaidTargets.PLAYER_PREFIX + "somebody")
	_main._on_attack_failed(AttackRules.ERR_NO_ARMY)
	check(_main.hud.toast_text() == "Train some units first", "with every unit defending: '%s'" % _main.hud.toast_text())
	_main.system_map.close()
	await frames(3)


func _held() -> Dictionary:
	var held := {}
	for unit: String in _main.state.reinforcements:
		if _main.state.reinforcements[unit] > 0:
			held[unit] = _main.state.reinforcements[unit]
	return held


func _defenses() -> Array:
	return _main.online.battle_log.filter(func(row: Dictionary) -> bool: return row["side"] == "defense")


## The log's card of `raid`, by its place.
func _card(raid: Dictionary) -> int:
	return _main.hud.battle_log().rows().find_custom(func(row: BattleLogRow) -> bool: return row.attack_id == raid["attack_id"])


func _quiet() -> bool:
	var online := _main.online
	if online.is_online() and not online._busy and not online.is_raided() and not online._dirty and not online._log_behind:
		return true
	online.wake()
	return false


func _close_report() -> void:
	await wait_seconds(_main, 1.1)
	if _main.hud.report().visible:
		await tap_screen(_main, _main.hud.report().close_button().get_global_rect().get_center())
