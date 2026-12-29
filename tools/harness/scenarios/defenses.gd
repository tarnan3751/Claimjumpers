extends HarnessScenario
## The base raided while its player is away (docs/reference/online.md, **Raids while a player is away**), on
## the fake backend with its simulated players, who raid it. The base is one of the simulated players' own,
## which raids of its level sometimes win and sometimes lose.
##
## A day away: the first sync answers at once and says that there is more; the raids come as events, once and
## in order, and the base is the server's copy to the last number. The report shows once the base is in view,
## with what the log's defenses add up to, and gives way to the Battle log, which has a card each; one of
## them is played again to the hash it was fought to. The shield's chip counts down, the target sheet says
## what attacking takes off it, and it goes as the shield ends. A start later tells of nothing again. "Raid
## me" brings one raid. A report waits behind a panel, the map and a battle, and tells of no raid that came
## as it waited; one after the stores were spent offline says that nothing was lost. Rows made by hand show the reinforcements a
## defense lost, in the report and on the log's card. Then the game is killed at
## moments of the raids being fought, its files copied as they lie: every restart ends with the same raids,
## each once, and in step. Last a phone's screen with a notch, and the costs.
##
## On the loopback server (run_pair.sh defenses --bots) it ends where the fake alone is asked for more.
##
## With --backend-faults it is absences under those faults instead (_under_faults).

const FRAMES := 6000
## When it begins, whatever the day of the run: the raids are drawn from the time, among others.
const FROM := 2_000_000_000
const DAY := 86_400
const CC := 6
const FRAME_STEP := 0.1
const SCREEN := Vector2i(1280, 720)
const WIDE := Vector2i(1560, 720)
const NOTCH := Vector4i(48, 0, 48, 34)
## The moments the game is killed at, ms after the player is back, or as many raids in.
const KILLS := 8
## More of each resource than any raid takes of a base at the top level with full stores.
const MOST_LOST := {"metal": 888_800, "crystal": 888_800, "antimatter": 8_800}
const ABSENCES := 5

var _main: MainScript
var _map: SystemMap
var _events: Array = []


func run(main: MainScript) -> void:
	_main = main
	_map = main.system_map
	_map.instant = true
	_listen()
	await _until(func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	_settle_in()
	await _in_step("a base of Command Center %d" % CC)
	check(not main.online.is_raided() and main.hud.toast_text().find("raid") == -1, "a base just taken over has no raids behind it")
	if harness.faults_given:
		await _under_faults()
		return
	await _come_back()
	await _log()
	await _shield()
	await _beside()
	await _again()
	if harness.server != null:
		return
	await _raid_me()
	await _waits()
	await _told_apart()
	await _bent()
	await _units()
	await _spent()
	await _replaced()
	await _killed()
	await _phone()
	await _costs()


func _listen() -> void:
	_main.online.base_events.connect(func(events: Array) -> void: _events.append_array(events))
	_main.online.sync_stopped.connect(func(reason: String) -> void: check(false, "the sync stopped: " + reason))


# --- The parts ----------------------------------------------------------------------

func _come_back() -> void:
	say("-- a day away")
	var points: int = _main.online.player["points"]
	advance(DAY)
	var held := _main.state.resources.duplicate()
	_events.clear()
	_main.online.wake()
	var asked := Time.get_ticks_msec()
	await _until(func() -> bool: return _main.online.is_raided(), "the first sync says that there are raids")
	say("answered after %d ms, with %d events" % [Time.get_ticks_msec() - asked, _events.size()])
	check(_events.is_empty() and not _main.hud.report().visible, "before any is fought, and nothing is told yet")
	await _until(func() -> bool: return not _main.online.is_raided() and not _main.online._busy, "then they come")
	say("all told after %d ms" % (Time.get_ticks_msec() - asked))
	var rows := _defenses()
	check(rows.size() >= 2, "%d raids fell in the day" % rows.size())
	check(_events.size() == rows.size() and _main.state.online_seq == rows.size(), "each came once, as events %s"
		% str(_events.map(func(event: Dictionary) -> int: return event["seq"])))
	var in_order := true
	for i: int in _events.size():
		in_order = in_order and _events[i]["op"] == "defense_loss" and _events[i]["attack_id"] == rows[-1 - i]["attack_id"]
	check(in_order, "in the order they fell")
	for res: String in _main.catalog.resources:
		var lost := 0
		for event: Dictionary in _events:
			lost += event["loot"][res]
		check(_main.state.resources[res] >= int(held[res]) - lost and (lost == 0 or _main.state.resources[res] < int(held[res])),
			"%s: %d of %d left after %d taken" % [res, _main.state.resources[res], held[res], lost])
	for row: Dictionary in rows:
		var attack := stored(_main, "attacks", row["attack_id"], "")
		say("%s, %d h in: %d stars, %d %%, took %s, %+d points, brought %s" % [row["opponent_name"],
			(int(attack["begun_at"]) - (now() - DAY)) / 3600, row["stars"], row["destruction"], row["loot"], row["points"],
			attack["setup"]["attacker"]["army"]])
	check(rows.any(func(row: Dictionary) -> bool: return row["stars"] > 0), "one at least broke in")
	var moved := 0
	for row: Dictionary in rows:
		moved += row["points"]
	check(_main.online.player["points"] == points + moved, "the points moved by %d" % moved)
	await _check_report(rows, _lost_since(held))
	await wait_seconds(_main, 0.3)
	await screenshot("report")
	await _in_step("after the raids")


## The report shows and says what `rows` add up to, and what the base has lost to them, `lost` by resource.
func _check_report(rows: Array, lost: Dictionary) -> void:
	var report := _main.hud.report()
	await _until(func() -> bool: return report.visible, "the report shows")
	var lines := report.lines()
	say(" | ".join(lines))
	check(lines[1] == DefenseReport.count_text(rows.size()), "with how many there were")
	var points := 0
	for row: Dictionary in rows:
		points += row["points"]
	check(lines.has("%+d league points" % points), "their points")
	for res: String in lost:
		check(lines.has(Format.amount(-lost[res])) if lost[res] > 0 else true, "%d %s lost" % [lost[res], res])
	check(lines.has(DefenseReport.NOTHING_LOST) == (lost.values().max() == 0), "or nothing at all")
	var left := _main.online.shield_until - now()
	check(lines.has("Shield: " + Format.duration(left)) if left > 0 else not lines[-1].begins_with("Shield"), "the shield: %d s left" % maxi(left, 0))
	check(_main.online.untold_defenses().is_empty(), "and they count as told")


func _log() -> void:
	say("-- the log")
	# An outpost's raid beside them.
	var report := _main.hud.report()
	await _tap(report.log_button())
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	check(not report.visible and _main.hud.is_log_open(), "the report gives way to the Battle log")
	var log := _main.hud.battle_log()
	var rows := _defenses()
	check(log.rows().size() == rows.size(), "a card a defense")
	for i: int in rows.size():
		var row := log.rows()[i]
		say("card %d: %s" % [i, " | ".join(log.card_lines(i))])
		check(row.kind == BattleLogRow.Kind.DEFENSE and row.title == rows[i]["opponent_name"] and row.stars == rows[i]["stars"]
			and log.card_lines(i)[3] == "Defense · %+d points" % rows[i]["points"] and row.replayable, "card %d is the defense" % i)
	await _tap(log.replay_button(0))
	await _until(func() -> bool: return _main.battle != null, "a defense is fetched and played again")
	if _main.battle == null:
		return
	var view: BattleView = _main.battle
	check(view.mode == BattleView.Mode.REPLAY and not view.rival, "on the player's own base, in its own colors")
	view.speed = 2
	view.frame_step = FRAME_STEP
	while view.sim.tick < 260 and not view.sim.is_over():
		await frames(1)
	view.speed = 0
	await screenshot("replay-of-a-defense")
	view.speed = 2
	while not _main.battle_hud.is_result_open():
		await frames(1)
	var fought: Dictionary = stored(_main, "attacks", rows[0]["attack_id"], "")["result"]
	check(view.sim.state_hash() == int(fought["hash"]) and view.ended_as_fought(), "it ends on the hash it was fought to, %d" % view.sim.state_hash())
	await _tap(_main.battle_hud.return_button())
	await _tap(log.close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


func _shield() -> void:
	say("-- the shield")
	if _main.online.shield_until <= now() + 60:
		check(false, "no shield to look at")
		return
	var hud: Hud = _main.hud
	await _until(func() -> bool: return hud.shield_chip().visible, "its chip shows")
	var said := hud.shield_text()
	check(said == Format.duration(_main.online.shield_until - now()), "with its time left, %s" % said)
	await screenshot("shield-chip")
	advance(60)
	await _until(func() -> bool: return hud.shield_text() != said, "counting down: %s" % hud.shield_text())
	say("now %s" % hud.shield_text())
	_main.state.army["ranger"] = 40
	await _open_sheet()
	check(_map.sheet().shield_cost() == "Attacking cuts your shield by 3h 00m", "the sheet warns: '%s'" % _map.sheet().shield_cost())
	check(not _map.sheet().attack_button().disabled, "and Attack can be pressed")
	await wait_seconds(_main, 1.0)
	await screenshot("sheet-shield")
	advance(_main.online.shield_until - now() - 100)
	await _until(func() -> bool: return _map.sheet().shield_cost() == "Attacking ends your shield", "with less than that left, it says '%s'"
		% _map.sheet().shield_cost())
	_map.close()
	await frames(3)
	await _until(func() -> bool: return hud.shield_chip().visible, "a little is left")
	advance(101)
	await _until(func() -> bool: return not hud.shield_chip().visible, "it ends, and the chip goes")
	await _open_sheet()
	check(_map.sheet().shield_cost() == "", "and nothing to warn of")
	_map.close()
	await _all_told()


## An attack of the player's own and an outpost's raid, whose cards stand beside the defenses'.
func _beside() -> void:
	say("-- beside the player's own battles")
	for target_kind: String in [RaidTarget.PLAYER, RaidTarget.OUTPOST]:
		advance(30)
		_main.state.army["ranger"] = 40
		_main.online.mark_changed()
		await _open_sheet()
		if target_kind == RaidTarget.OUTPOST:
			for i: int in _map.view().targets.size():
				if _map.view().targets[i].kind == RaidTarget.OUTPOST:
					_map.select(i)
					break
			await _until(func() -> bool: return not _map.sheet().is_waiting(), "an outpost is laid out")
		await _tap(_map.sheet().attack_button())
		await _until(func() -> bool: return _main.battle != null, "the battle opens")
		if _main.battle == null:
			return
		var view: BattleView = _main.battle
		view.script_commands(Array(ScriptedAttack.commands(_main.catalog, view.battle_setup, "edge", 7), TYPE_DICTIONARY, &"", null))
		view.speed = 2
		view.frame_step = FRAME_STEP
		while not _main.battle_hud.is_result_open():
			await frames(1)
		await _tap(_main.battle_hud.return_button())
		await _until(func() -> bool: return _is_done() and not _main.online.is_attacking(), "and is over")
		_map.close()
		await frames(2)
	_main.hud.log_button().pressed.emit()
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS + 5.0)
	var kinds := _main.hud.battle_log().rows().map(func(row: BattleLogRow) -> int: return row.kind)
	check(kinds.slice(0, 3) == [BattleLogRow.Kind.RAID, BattleLogRow.Kind.ATTACK, BattleLogRow.Kind.DEFENSE], "newest first, whatever they are: %s" % str(kinds))
	await screenshot("log")
	await _tap(_main.hud.battle_log().close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


## A start later: nothing is told again.
func _again() -> void:
	say("-- the next start")
	await _close_report()
	_restart_client()
	await _all_told()
	await wait_seconds(_main, 1.2)
	check(not _main.hud.report().visible and _main.online.untold_defenses().is_empty() and not _defenses().is_empty(),
		"a start later tells of no defense again")


func _raid_me() -> void:
	say("-- a raid when asked for")
	var seq := _main.state.online_seq
	var held := _main.state.resources.duplicate()
	check(_main.hud.raid_button().visible, "the debug row has Raid me on the fake")
	await _tap(_main.hud.raid_button())
	await _until(func() -> bool: return _main.hud.report().visible, "one raid comes")
	check(_main.state.online_seq == seq + 1, "as one event")
	await _check_report([_defenses()[0]], _lost_since(held))
	await screenshot("raid-me")
	await _close_report()
	await _in_step("after it")
	# Under a shield, which no other raid minds.
	var until: int = _main.online.shield_until
	_main.online.raid_me()
	await _until(func() -> bool: return _main.hud.report().visible and _main.state.online_seq == seq + 2, "and another, whatever the shield")
	check(_main.online.shield_until >= until, "which is no shorter for it")
	await _close_report()


## A report waits while something else has the screen.
func _waits() -> void:
	say("-- a report that waits")
	var hud: Hud = _main.hud
	hud.log_button().pressed.emit()
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	_main.online.raid_me()
	await _until(func() -> bool: return not _main.online._busy and _main.online.untold_defenses().size() == 1, "a raid while the log is open")
	await wait_seconds(_main, 1.2)
	check(not hud.report().visible, "is not told of over a panel")
	await _tap(hud.battle_log().close_button())
	_main.open_system_map()
	await wait_seconds(_main, 1.2)
	check(not hud.report().visible, "nor over the map")
	_map.close()
	_main.state.army["ranger"] = 40
	check(_main.open_battle(_main.practice_setup(), BattleView.Mode.PRACTICE) == "", "a practice raid")
	await wait_seconds(_main, 1.2)
	check(not hud.report().visible, "nor over a battle")
	_main.battle.finished.emit({}, {})
	await _until(func() -> bool: return hud.report().is_visible_in_tree(), "but on the base, once it is back")
	_main.open_system_map(true)
	await frames(3)
	check(_map.is_open() and not hud.report().is_visible_in_tree(), "a map that opens has the screen")
	_map.close()
	await frames(3)
	check(hud.report().is_visible_in_tree(), "and the report is there again after it")
	await _close_report()


## A report waiting behind a panel as a day passes and another session brings that day's raids, over a phone's
## connection: the panel closed while they are fought and the log has the first, the report tells of the one it
## waited with and no other, and the next tells of the rest.
func _told_apart() -> void:
	say("-- a report that waits as more raids come")
	var hud: Hud = _main.hud
	hud.log_button().pressed.emit()
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	_main.online.raid_me()
	await _until(func() -> bool: return not _main.online._busy and _main.online.untold_defenses().size() == 1, "a raid while the log is open")
	var waiting: Array = _main.online.untold_defenses()
	await _until(func() -> bool: return hud._defenses.size() == 1, "its report waits")
	set_server_down(_main, true)
	advance(DAY)
	set_server_down(_main, false)
	set_faults(_main, FaultPlan.played())
	_main.online.wake()
	await _until(func() -> bool: return _main.online.is_raided() and _main.online.untold_defenses().size() > 1,
		"the log has more while they are fought")
	hud.battle_log().closed.emit()
	_main._refresh_hud()
	check(hud.report().visible and hud.report().lines()[1] == DefenseReport.count_text(waiting.size()), "the panel closed, the report is of the one: %s"
		% " | ".join(hud.report().lines()))
	check(not _main.online.untold_defenses().is_empty(), "%d are still to be told of" % _main.online.untold_defenses().size())
	set_faults(_main, FaultPlan.new())
	await _until(func() -> bool: return _is_done(), "the last is in")
	var rest := _defenses().filter(func(row: Dictionary) -> bool: return int(row["at"]) > int(waiting[0]["at"]))
	await _close_report()
	await _until(func() -> bool: return hud.report().visible, "and a report of the others follows")
	check(hud.report().lines()[1] == DefenseReport.count_text(rest.size()), "all %d of them" % rest.size())
	await _close_report()
	check(_main.online.untold_defenses().is_empty(), "nothing is left to tell")


## Rows bent on the way: the report shows those it can read, and only they are told; with none it does not show.
func _bent() -> void:
	say("-- rows that cannot be read")
	var hud: Hud = _main.hud
	var good: Dictionary = _defenses()[0].merged({"lost": {"metal": 12}}, true)
	var bent := [good.merged({"lost": 5}, true), good.merged({"points": "many"}, true), good.merged({"lost": {"metal": "all"}}, true), 7,
		good.merged({"reinforcements": 3}, true), good.merged({"reinforcements": {"ranger": "all"}}, true)]
	var shown: Array = []
	var keep := func(rows: Array) -> void: shown.append_array(rows)
	hud.defenses_shown.connect(keep)
	hud.set_defenses(bent)
	await wait_seconds(_main, 1.2)
	check(not hud.report().visible and shown.is_empty(), "none that can be read: no report, and nothing told")
	hud.set_defenses(bent + [good])
	await _until(func() -> bool: return hud.report().visible, "one that can")
	check(hud.report().lines()[1] == DefenseReport.count_text(1) and hud.report().lines().has("-12") and shown == [good], "is shown and told alone: %s"
		% " | ".join(hud.report().lines()))
	hud.defenses_shown.disconnect(keep)
	await _close_report()


## Reinforcements lost in a defense: in the report, summed over its defenses, with resources lost or none, and on the
## log's card after them, whatever the amounts.
func _units() -> void:
	say("-- reinforcements lost")
	var hud: Hud = _main.hud
	var row: Dictionary = _defenses()[0]
	var bare := row.merged({"lost": {}, "loot": {}, "bonus": {}}, true)
	var units := bare.merged({"reinforcements": {"brawler": 3, "ranger": 37}}, true)
	hud.set_defenses([bare])
	await _until(func() -> bool: return hud.report().visible, "a defense that lost nothing")
	check(hud.report().lines().has(DefenseReport.NOTHING_LOST) and not " | ".join(hud.report().lines()).contains("Reinforcements"),
		"says so and no more: %s" % " | ".join(hud.report().lines()))
	await _close_report()
	hud.set_defenses([units, units])
	await _until(func() -> bool: return hud.report().visible, "two that lost units alone")
	check(hud.report().lines().has("Reinforcements lost: 80") and not hud.report().lines().has(DefenseReport.NOTHING_LOST),
		"say how many: %s" % " | ".join(hud.report().lines()))
	await screenshot("report-units")
	await _close_report()
	hud.set_defenses([units.merged({"lost": MOST_LOST}, true)])
	await _until(func() -> bool: return hud.report().visible, "one that lost the most there is")
	check(_main.get_viewport().get_visible_rect().encloses(hud.report().card().get_global_rect()) and hud.report().card().size.x <= DefenseReport.WIDTH,
		"fits its panel, %.0f wide" % hud.report().card().size.x)
	await screenshot("report-units-most")
	await _close_report()
	hud.log_button().pressed.emit()
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	var log := hud.battle_log()
	var battles := [units, units.merged({"loot": {"metal": 28_000}}, true), units.merged({"loot": MOST_LOST}, true),
		units.merged({"reinforcements": {"ranger": "all"}}, true)]
	log.show_rows(BattleLogRow.of_battles(_main.catalog, battles, hud.battle_rules, now()), now())
	await frames(3)
	for i: int in battles.size():
		say("card %d: %s" % [i, " | ".join(log.card_lines(i))])
	check(log.card_lines(0).has("-40") and not log.card_lines(0).has("Nothing lost") and log.card_lines(1).has("-28K") and log.card_lines(1).has("-40"),
		"a card has them after the resources")
	check(range(3).all(func(i: int) -> bool: return log.loot_fits(i)), "inside its sides, the most there is too")
	check(log.rows()[3].units == 0 and log.card_lines(3).has("Nothing lost"), "and none that cannot be read")
	await screenshot("log-units")
	# The battles there are again, whatever was shown by hand.
	hud._log_count = -1
	hud._refresh_log(_main.state)
	await _tap(log.close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


## Another base in the place of the one raided, after a day away: the raids are told of in the same session, and
## the new base has lost nothing.
func _replaced() -> void:
	say("-- another base in its place after a day")
	var had := _defenses().size()
	advance(DAY)
	_settle_in()
	await _until(func() -> bool: return _is_done(), "taken over once the raids are fought")
	await _until(func() -> bool: return _main.hud.report().visible, "the report comes in the same session")
	check(_defenses().size() > had and _main.hud.report().lines()[1] == DefenseReport.count_text(_defenses().size() - had)
		and _main.hud.report().lines().has(DefenseReport.NOTHING_LOST), "of raids that took nothing from this base: %s" % " | ".join(_main.hud.report().lines()))
	await _close_report()
	await _in_step("the new base")


## The stores spent offline before the return: the raiders took what the server's copy had, and this base lost
## nothing, which is what the report says.
func _spent() -> void:
	say("-- the stores spent before the return")
	await _in_step("before the day")
	set_server_down(_main, true)
	advance(DAY)
	for res: String in _main.catalog.resources:
		_main.state.resources[res] = 0
	set_server_down(_main, false)
	_main.online.wake()
	await _until(func() -> bool: return _main.hud.report().visible, "the report shows")
	var rows := _newest(_main.hud.report().lines()[1])
	check(rows.any(func(row: Dictionary) -> bool: return row["loot"].values().max() > 0), "the raiders took something: %s"
		% str(rows.map(func(row: Dictionary) -> Dictionary: return row["loot"])))
	check(_main.hud.report().lines().has(DefenseReport.NOTHING_LOST), "of the server's copy: %s" % " | ".join(_main.hud.report().lines()))
	await _close_report()
	await _in_step("after it")


## The newest defenses, as many as the report's line `said` counts.
func _newest(said: String) -> Array:
	var rows := _defenses()
	for count: int in range(1, rows.size() + 1):
		if DefenseReport.count_text(count) == said:
			return rows.slice(0, count)
	return []


## The game killed while the raids of a day are fought: the files as they lay then, and another start on them.
func _killed() -> void:
	say("-- killed while raids are fought")
	await _in_step("before the day")
	_main.online.set_process(false)
	var before := _files()
	advance(DAY)
	var expected := {}
	var seen := {}
	for i: int in KILLS + 1:
		_start_on(before)
		_events.clear()
		var from := Time.get_ticks_msec()
		var taken := {}
		# The first goes to its end, for what the others must come to.
		for frame: int in FRAMES:
			if i > 0 and Time.get_ticks_msec() - from >= i * i * 12 or i == 0 and _is_done():
				break
			_main.online.wake()
			await frames(1)
		if i > 0:
			taken = _files()
			seen[taken["backend.json"].md5_text() + taken["base.json"].md5_text()] = true
			_start_on(taken)
		await _until(func() -> bool: return _is_done(), "killed after %d ms, started again" % [i * i * 12])
		var raids := {}
		for row: Dictionary in _defenses():
			raids[row["attack_id"]] = [row["at"], row["points"], row["loot"], stored(_main, "attacks", row["attack_id"], "")["result"].get("hash")]
		if i == 0:
			expected = raids
			check(raids.size() >= 2, "%d defenses in the log" % raids.size())
		check(raids == expected and _main.state.online_seq == stored(_main, "base", _main.state.online_account, _main.state.online_account)["seq"],
			"the same raids, each once, the base at event %d" % _main.state.online_seq)
		await _in_step("and the two are one")
		await _all_told()
	check(seen.size() >= 4, "%d different moments" % seen.size())


func _phone() -> void:
	say("-- a phone's screen")
	_main.get_window().size = WIDE
	await frames(4)
	var area := _main.get_viewport().get_visible_rect().grow_individual(-NOTCH.x, -NOTCH.y, -NOTCH.z, -NOTCH.w)
	_main.hud.apply_safe_area(area)
	await _all_told()
	var told := _defenses().map(func(row: Dictionary) -> String: return row["attack_id"])
	advance(DAY)
	_main.state.changed.emit()
	var held := _main.state.resources.duplicate()
	_main.online.wake()
	await _until(func() -> bool: return _main.hud.report().visible, "a day later there is more to tell")
	await _check_report(_defenses().filter(func(row: Dictionary) -> bool: return not told.has(row["attack_id"])), _lost_since(held))
	var card := _main.hud.report().card().get_global_rect()
	check(area.encloses(card) and absf(card.get_center().x - area.get_center().x) < 2.0, "the report (%s) lies inside the safe area" % card)
	await wait_seconds(_main, 0.3)
	await screenshot("phone-report")
	await _close_report()
	# A shield to show, whether or not the day's raids left one.
	await _all_told()
	var user: String = _main.state.online_account
	var guard := stored(_main, "guard", user, user).merged({"shield_until": now() + 40_000}, true)
	(_main.online.backend() as LocalBackend)._host.storage.put("guard", user, user, guard, 0, 0, "", now())
	_main.online.wake()
	var chip := _main.hud.shield_chip()
	await _until(func() -> bool: return chip.visible, "a shield stands")
	await _all_told()
	check(chip.is_visible_in_tree() and not _main.hud.is_panel_open(), "with nothing over it")
	check(area.encloses(chip.get_global_rect()), "its chip (%s) lies inside the safe area too" % chip.get_global_rect())
	await screenshot("phone-shield")
	await _open_sheet()
	await wait_seconds(_main, 1.0)
	var attack := _map.sheet().attack_button().get_global_rect()
	check(_map.sheet().shield_cost() != "" and area.encloses(attack), "and so does the sheet's Attack (%s) under the warning" % attack)
	await screenshot("phone-sheet-shield")
	_map.close()
	await _all_told()
	_main.hud.log_button().pressed.emit()
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	check(_main.hud.is_log_open() and not _main.hud.report().visible, "the log, with nothing over it")
	await screenshot("phone-log")
	await _tap(_main.hud.battle_log().close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


## What raids cost on the template base: the main thread in the game, a frame at a time; the worker, a raid at a
## time on a host of the scenario's own; and the server's file after a week of absences, a day each.
func _costs() -> void:
	say("-- costs, on the template base")
	await _close_report()
	_main.hud.template_button().pressed.emit()
	await _in_step("the template base")
	var idle := await _slowest(func() -> bool: return false, 60)
	advance(DAY)
	_main.online.wake()
	await _until(func() -> bool: return _main.online.is_raided(), "raids on it")
	var busy := await _slowest(func() -> bool: return _main.hud.report().visible, FRAMES)
	say("the slowest frame: %.1f ms while the raids came and were told, %.1f ms with nothing going on" % [busy, idle])

	var catalog := _main.catalog
	var host := OnlineHost.new("the scenario's secret")
	var rpcs := OnlineRpcs.new(host, catalog)
	var world := SimulatedWorld.new(catalog)
	world.fill(rpcs)
	# In a dictionary, as a lambda keeps a copy of a number.
	var clock := {"at": FROM}
	var state := BaseState.from_dict(catalog, TemplateBase.build(catalog, catalog.grid_size, FROM))
	var ask := func(what: String) -> Dictionary:
		var at: int = clock["at"]
		var session := BackendResult.parse(host.answer(JSON.stringify({"call": "authenticate",
			"args": {"device_id": "a-device-of-its-own", "create": true}}), at)).payload
		state.advance_to(at)
		var text := JSON.stringify({"token": session["token"], "call": "rpc", "args": {"id": "base_sync", "payload": {
			"request_id": "r%d-%s" % [at, what], "battle_rules": _main.battle_rules, "device": "a device",
			"account": state.online_account, "seq": state.online_seq, "rev": -1, "starting": true, "take_over": false,
			"base": state.to_dict()}}})
		var from := Time.get_ticks_usec()
		var answer := BackendResult.parse(host.answer(text, at)).payload
		if what == "first" and answer.get("more", false):
			say("the sync that finds raids due: %.1f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
		for event: Dictionary in answer.get("events", []):
			state.apply(event, at)
		return answer
	ask.call("link")
	ask.call("base")
	clock["at"] += int(catalog.online["shield"]["new_player_seconds"])
	ask.call("shielded")
	var fell := 0
	for day: int in 7:
		clock["at"] += DAY
		ask.call("first")
		var took := PackedStringArray()
		while rpcs.has_raids():
			var from := Time.get_ticks_usec()
			host.run_own(rpcs.work_raid, clock["at"])
			world.tidy(host.storage, rpcs)
			took.append("%.0f" % ((Time.get_ticks_usec() - from) / 1000.0))
		fell += took.size()
		say("day %d: raids of %s ms" % [day + 1, ", ".join(took)])
		ask.call("events")
		ask.call("in step")
	check(fell >= 7 and state.online_seq == fell, "%d raids in a week" % fell)
	say("the server's file then: %d KB, for %d battles" % [host.to_text().length() / 1024, host.storage.all("attacks").size()])


## The longest frame until `done` says so, or for `most` frames, ms.
func _slowest(done: Callable, most: int) -> float:
	var slowest := 0.0
	for i: int in most:
		if done.call():
			break
		var from := Time.get_ticks_usec()
		await frames(1)
		slowest = maxf(slowest, (Time.get_ticks_usec() - from) / 1000.0)
	return slowest


## Absences under whatever faults were asked for: each raid comes once, and once the faults are over the base is the
## server's copy.
func _under_faults() -> void:
	say("-- absences under faults")
	var faults: FaultPlan = _main.online.backend().get("faults")
	_events.clear()
	for i: int in ABSENCES:
		advance(DAY)
		for frame: int in 400:
			_main.online.wake()
			await frames(1)
	set_faults(_main, FaultPlan.new())
	await _until(func() -> bool: return _is_done(), "the faults over, all is told")
	set_faults(_main, faults)
	var fell := _defenses().size()
	check(fell >= ABSENCES and _main.state.online_seq == fell and _events.size() == fell, "%d raids, each once" % fell)
	set_faults(_main, FaultPlan.new())
	await _in_step("at the end")
	check(_main.hud.report().visible, "and the player is told")


# --- Steps --------------------------------------------------------------------------

## The player's defenses as the client has them, newest first.
func _defenses() -> Array:
	return _main.online.battle_log.filter(func(row: Dictionary) -> bool: return row["side"] == "defense")


## What the stores have lost since they held `held`.
func _lost_since(held: Dictionary) -> Dictionary:
	var lost := {}
	for res: String in held:
		lost[res] = int(held[res]) - _main.state.resources[res]
	return lost


## Another base in the place of the player's: a simulated player's, with half of what it can store.
func _settle_in() -> void:
	var card := {"user_id": SimulatedWorld.PREFIX + "home", "cc": CC}
	var save := SimulatedWorld.new(_main.catalog).base_of(card, now()).to_dict()
	save["online"] = {"account": "", "seq": 0}
	var state := BaseState.from_dict(_main.catalog, save)
	for res: String in _main.catalog.resources:
		state.resources[res] = state.capacity(res) / 2
	_main._replace_base(state)
	_main._save()


## Whether every raid due is fought, told and in the base.
func _is_done() -> bool:
	var online := _main.online
	if online.is_online() and not online._busy and not online.is_raided() and not online._dirty and not online._log_behind:
		return true
	online.wake()
	return false


func _until(done: Callable, what: String) -> void:
	for i: int in FRAMES:
		if done.call():
			break
		await frames(1)
	check(done.call(), what)


## Waits for whatever fell meanwhile to be told, and closes the report on it.
func _all_told() -> void:
	await _until(func() -> bool: return _is_done(), "all is told")
	await wait_seconds(_main, 1.1)
	await _close_report()


func _close_report() -> void:
	if _main.hud.report().visible:
		await _tap(_main.hud.report().close_button())
	check(not _main.hud.report().visible, "the report is closed")


func _in_step(what: String) -> void:
	_main.online.mark_changed()
	await _until(func() -> bool: return _is_done(), "in step: " + what)
	var account := _main.state.online_account
	var copy := BaseState.from_dict(_main.catalog, stored(_main, "base", account, account))
	copy.advance_to(now())
	var mine := _main.state.to_dict()
	mine["raids"] = []
	check(JSON.stringify(copy.to_dict()) == JSON.stringify(mine), "the server's copy is the same base, at event %d" % copy.online_seq)


## The client gone and made anew on the files there are, as the next start makes one.
func _restart_client() -> void:
	_main.placement.command_applied.disconnect(_main.online.note_command)
	_main.remove_child(_main.online)
	_main.online.free()
	_main.start_online(_main._make_backend())
	_listen()


## What the run's files hold.
func _files() -> Dictionary:
	var files := {}
	for file: String in ["base.json", "backend.json", "device.json"]:
		files[file] = FileAccess.get_file_as_string(_main._beside_save(file))
	return files


## The game started on `files`: the last one's client gone, what it wrote in going written over.
func _start_on(files: Dictionary) -> void:
	_main.placement.command_applied.disconnect(_main.online.note_command)
	_main.remove_child(_main.online)
	_main.online.free()
	for file: String in files:
		var out := FileAccess.open(_main._beside_save(file), FileAccess.WRITE)
		out.store_string(files[file])
		out.close()
	_main._set_state(BaseState.from_dict(_main.catalog, JSON.parse_string(files["base.json"])))
	_main.state.advance_to(now())
	_main.hud.set_online_battles([])
	_main.hud.set_defenses([])
	_main.hud.report().visible = false
	_main.start_online(_main._make_backend())
	_listen()


## The map opened, and the sheet of the first player on it once the set offered has come.
func _open_sheet() -> void:
	_main.open_system_map()
	await _until(func() -> bool: return _is_done() and _players().size() == 3 and not _map.view().is_changing(), "three players on the map")
	_map.select(_players()[0])
	await _until(func() -> bool: return not _map.sheet().is_waiting(), "one is scouted")


func _players() -> PackedInt32Array:
	var found := PackedInt32Array()
	for i: int in _map.view().targets.size():
		if _map.view().targets[i].kind == RaidTarget.PLAYER:
			found.append(i)
	return found


func _tap(button: Button) -> void:
	await tap_screen(_main, button.get_global_rect().get_center())
