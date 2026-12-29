extends OnlineScenario
## Revenge and the league's board, on the fake among its simulated players, or on the loopback server with the same
## (run_pair.sh revenge --bots). First in the game by taps (docs/reference/hud.md, **Battle log**; _by_taps), left out
## with --backend-faults. Then with no screen (docs/reference/online.md, **Revenge, as the client carries it**,
## **The league, as the client carries it**): the template base is away for a day and raided. The board, asked
## for as the first thing on the return, comes by itself once the raids are fought. Each raider is scouted and attacked
## for it, once: the log says so, another try is refused, the league points move and the player's row on the board is the
## server's at once. The hours move the simulated players on the board.
##
## Then more days of the same under heavy faults, no defense avenged twice. --backend-faults sets other faults for that
## part. Last what the board costs, on a host of the scenario's own.

const HEAVY := "seed=3,latency=0-30,fail=150,lose=150"
const FROM := 2_000_000_000
const DAY := 86_400
const DAYS_UNDER_FAULTS := 4
const WIDE := Vector2i(1560, 720)
const NOTCH := Vector4i(48, 0, 48, 34)

var _main: MainScript
var _boards: int = 0
var _log: BattleLog
var _no_board: Array[String] = []


func run(main: MainScript) -> void:
	_main = main
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	if not harness.faults_given:
		await _by_taps()
	_hear()
	var faults: FaultPlan = main.faults if harness.faults_given else FaultPlan.parse(HEAVY)
	set_faults(main, FaultPlan.new())
	await _day()
	await _avenge_all()
	await _hours()
	say("-- under heavy faults")
	var before := _avenged().size()
	for i: int in DAYS_UNDER_FAULTS:
		set_faults(main, FaultPlan.new())
		advance(DAY)
		main.online.wake()
		await _quiet()
		_arm()
		set_faults(main, faults)
		await _avenge_under_faults()
	set_faults(main, FaultPlan.new())
	main.online.wake()
	await _in_step(main, "in step again once the faults are over")
	await _board_is_right("and the board is right")
	check(_avenged().size() >= before + DAYS_UNDER_FAULTS, "%d revenges under faults" % (_avenged().size() - before))
	check(main.online.stopped == "", "the sync never stopped")
	_costs()


# --- In the game, by taps ------------------------------------------------------------

## A revenge as a player takes it, on a phone's screen with a notch: from the report to the log, Revenge on a card, the
## raider's planet and sheet, the attack and its result, and the card that says it is taken; what refuses one; and
## one whose time runs out as the log is open.
func _by_taps() -> void:
	say("-- by taps")
	var hud: Hud = _main.hud
	_log = hud.battle_log()
	_main.system_map.instant = true
	var area := await _to_phone()
	advance(DAY)
	_main.online.wake()
	await _until(_main, func() -> bool: return hud.report().visible, "the report of a day away")
	await _quiet()
	_arm()
	await _tap(hud.report().log_button())
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	var rows := _log.rows()
	check(rows.size() >= 2 and rows.all(func(row: BattleLogRow) -> bool: return row.revenge == BattleLogRow.Revenge.OPEN),
		"%d defenses, each with Revenge beside Replay" % rows.size())
	for i: int in rows.size():
		check(_log.card(i).get_global_rect().grow(8.0).encloses(_log.revenge_button(i).get_global_rect()) \
			and not _log.revenge_button(i).get_global_rect().intersects(_log.replay_button(i).get_global_rect()) \
			and _log.revenge_button(i).size.y >= 56.0, "card %d has room for both" % i)
	await screenshot("log-open")

	say("-- what refuses one")
	set_server_down(_main, true)
	await _tap(_log.revenge_button(0))
	await _until(_main, func() -> bool: return hud.toast_text() == OnlineText.reason(BackendResult.OFFLINE, ""), "with the server gone: %s" % hud.toast_text())
	check(_log.revenge_button(0).text == BattleLog.REVENGE and not _main.system_map.is_open(), "and the log is as it was")
	await screenshot("log-refused")
	set_server_down(_main, false)
	_main.online.wake()
	await _until(_main, func() -> bool: return _main.online.is_online() and not _main.online._busy, "the server is back")
	if harness.server == null:
		await _shielded(rows[0])

	await _stopped_on_the_map(rows[0])

	say("-- Revenge")
	var row: BattleLogRow = rows[0]
	set_faults(_main, FaultPlan.parse("latency=900"))
	await _tap(_log.revenge_button(0))
	await frames(2)
	check(_log.revenge_button(0).text == BattleLog.LOADING and _log.revenge_button(0).disabled, "the raider is being looked at")
	await screenshot("log-looking")
	await _tap(_log.replay_button(0))
	check(_main._fetching == row.attack_id, "and a replay is asked for meanwhile")
	var map: SystemMap = _main.system_map
	await _until(_main, func() -> bool: return map.is_open(), "the map opens")
	await _until(_main, func() -> bool: return _main._fetching == "", "and the replay has come")
	check(_main.battle == null, "which does not open over it")
	set_faults(_main, FaultPlan.new())
	await _until(_main, func() -> bool: return map.is_sheet_open() and not map.sheet().is_waiting() and not map.view().is_changing(), "on the raider's sheet")
	check(map.sheet().target().id == RaidTargets.player_id(row.opponent), "the raider's: %s" % map.sheet().target().name)
	check(area.encloses(map.sheet().attack_button().get_global_rect()), "its Attack inside the safe area")
	await wait_seconds(_main, 1.0)
	await screenshot("map-raider")
	await _tap(map.sheet().attack_button())
	await _until(_main, func() -> bool: return _main.battle != null, "the battle opens")
	if _main.battle == null:
		return
	var view: BattleView = _main.battle
	view.script_commands(Array(ScriptedAttack.commands(_main.catalog, view.battle_setup, "waves", 3), TYPE_DICTIONARY, &"", null))
	view.speed = 2
	view.frame_step = 0.1
	while not _main.battle_hud.is_result_open():
		await frames(1)
	await _until(_main, func() -> bool: return not _main.online.is_attacking(), "and is settled")
	await _tap(_main.battle_hud.return_button())
	await frames(3)
	map.close()
	await _quiet()
	await frames(3)
	check(hud.is_log_open(), "back on the log")
	rows = _log.rows()
	check(rows[0].kind == BattleLogRow.Kind.ATTACK and rows[0].subtitle.begins_with("Revenge"), "the newest is the revenge: %s" % rows[0].subtitle)
	var avenged := rows.find_custom(func(each: BattleLogRow) -> bool: return each.attack_id == row.attack_id)
	check(rows[avenged].revenge == BattleLogRow.Revenge.TAKEN and _log.revenge_button(avenged) == null
		and _log.card_lines(avenged).has(BattleLog.REVENGED), "the defense says that it is avenged")
	await wait_seconds(_main, 0.3)
	await screenshot("log-taken")

	await _every_card()
	say("-- the time runs out with the log open")
	set_server_down(_main, true)
	advance(int(_main.catalog.online["revenge"]["open_seconds"]))
	_main._refresh_hud()
	check(range(_log.rows().size()).all(func(i: int) -> bool: return _log.revenge_button(i) == null), "no card has Revenge anymore")
	await _tap(_log.close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)
	set_server_down(_main, false)
	_main.online.wake()
	await _until(_main, func() -> bool: return _main.online.is_online() and hud.report().visible, "the days away are told of")
	await _quiet()
	await _tap(hud.report().close_button())


## A raider with a shield: a toast, and the revenge is left. On the fake, whose store the scenario can reach.
func _shielded(row: BattleLogRow) -> void:
	var storage := (_main.online.backend() as LocalBackend)._host.storage
	var guard := stored(_main, "guard", row.opponent, row.opponent)
	storage.put("guard", row.opponent, row.opponent, guard.merged({"shield_until": now() + 5000}, true), 0, 0, "", now())
	await _tap(_log.revenge_button(0))
	await _until(_main, func() -> bool: return _main.hud.toast_text() == OnlineText.reason(Matchmaking.ERR_SHIELDED, ""), "with a shield: %s" % _main.hud.toast_text())
	await _quiet()
	check(_log.revenge_button(0) != null and not _log.revenge_button(0).disabled, "which leaves it")
	storage.put("guard", row.opponent, row.opponent, guard, 0, 0, "", now())


## The sync stopped with the raider's sheet open: they go as the players offered do, and the chip says why.
func _stopped_on_the_map(row: BattleLogRow) -> void:
	say("-- the sync stopped on the raider's sheet")
	var map: SystemMap = _main.system_map
	await _tap(_log.revenge_button(0))
	await _until(_main, func() -> bool: return map.is_open() and map.is_sheet_open() and not map.sheet().is_waiting(), "the raider's sheet")
	await _quiet()
	_main.online._stop(OnlineApi.SUPERSEDED)
	await frames(3)
	check(not map.is_sheet_open() and not map.view().targets.any(func(target: RaidTarget) -> bool: return target.kind == RaidTarget.PLAYER),
		"no player is left on the map, %s neither" % row.title)
	check(map.status_chip().visible and map.status_text() != "", "and the chip says why: %s" % map.status_text())
	map.close()
	_main.online.take_over()
	await _quiet()
	await _until(_main, func() -> bool: return _main.online.is_online() and _main.online.stopped == "" and not _main.online._taking_over, "in step again")
	_arm()
	await _quiet()
	check(_log.revenge_button(0) != null, "with the revenge left")


## A card of each kind side by side, made of a defense there is: open, open with a battle too old to replay, avenged,
## too late, too old and too late, and a defense against a revenge.
func _every_card() -> void:
	var real: Array = _main.online.battle_log
	var base: Dictionary = real.filter(func(row: Dictionary) -> bool: return row["side"] == "defense")[0].duplicate(true)
	base.erase("revenged")
	var past := {"at": now() - 300_000}
	var made := []
	# The widest three figures a card can have, at each size of the unit.
	var most: Array[Dictionary] = []
	for figure: int in [888_800, 888_800_000, 666_600_000, 999_900_000_000]:
		var lost := {}
		for res: String in _main.catalog.resources:
			lost[res] = figure
		most.append({"loot": lost})
	for change: Dictionary in [{}, {"battle_rules": "old"}, {"revenged": "x"}, {"revenge": true}, past, past.merged({"battle_rules": "old"})] + most:
		made.append(base.merged(change, true).merged({"attack_id": "made-%d" % made.size()}, true))
	_main.hud.set_online_battles(made)
	await frames(3)
	var has := range(made.size()).map(func(i: int) -> bool: return _log.revenge_button(i) != null)
	check(has == [true, true, false, false, false, false, true, true, true, true], "Revenge on those that can be avenged alone")
	check(range(made.size()).all(func(i: int) -> bool: return _log.loot_fits(i)), "every loot row keeps inside its card's %.0f px: %s" % [
		BattleLog.CARD_SIZE.x - 2.0 * BattleLog.SIDE, range(made.size()).map(func(i: int) -> int: return ceili(_log.loot_row(i).get_combined_minimum_size().x))])
	await screenshot("log-cards")
	_log.strip().scroll_horizontal = 612
	await frames(3)
	await screenshot("log-cards-more")
	_log.strip().scroll_horizontal = 10_000
	await frames(3)
	await screenshot("log-loot")
	_main.hud.set_online_battles(real)
	await frames(2)


func _tap(button: Button) -> void:
	await tap_screen(_main, button.get_global_rect().get_center())


## A phone's screen with a notch: its safe area.
func _to_phone() -> Rect2:
	_main.get_window().size = WIDE
	await frames(4)
	var area := _main.get_viewport().get_visible_rect().grow_individual(-NOTCH.x, -NOTCH.y, -NOTCH.z, -NOTCH.w)
	_main.hud.apply_safe_area(area)
	await frames(2)
	return area


# --- With no screen --------------------------------------------------------------------

func _hear() -> void:
	_listen(_main)
	_main.online.board_changed.connect(func() -> void: _boards += 1)
	_main.online.board_failed.connect(func(reason: String) -> void: _no_board.append(reason))


func _quiet() -> void:
	await _until(_main, func() -> bool: return not _main.online._busy and not _main.online.is_raided(), "nothing under way")


func _account() -> String:
	return _main.state.online_account


## The army at home, as after training.
func _arm() -> void:
	for unit: String in _main.state.army:
		_main.state.army[unit] = ARMY.get(unit, 0)
		_main.state.unit_levels[unit] = _main.catalog.unit_max_level(unit)
	_main.online.mark_changed()


## The defenses that can still be avenged, the oldest first.
func _open() -> Array:
	var rows := _main.online.battle_log.filter(func(row: Dictionary) -> bool:
		return RevengeRules.check(_main.catalog, row, row["opponent"], now()) == "")
	rows.reverse()
	return rows


## The defenses the server has a revenge for, by its attacks; one there twice is a failure.
func _avenged() -> Array:
	var found := []
	for object: Dictionary in server_host(_main).storage.all("attacks"):
		if object["value"].has("revenge_of"):
			check(not found.has(object["value"]["revenge_of"]), "%s is avenged once" % object["value"]["revenge_of"])
			found.append(object["value"]["revenge_of"])
	return found


## A day away, and the league looked at as the first thing on the return.
func _day() -> void:
	say("-- a day away, and the board first")
	advance(DAY)
	_boards = 0
	_no_board.clear()
	_main.online.refresh_board()
	await _until(_main, func() -> bool: return _boards > 0 or not _no_board.is_empty(), "the board comes")
	check(_no_board.is_empty(), "by itself, with no failure told of: %s" % str(_no_board))
	await _quiet()
	var rows := _open()
	check(rows.size() >= 2, "after %d raids" % rows.size())
	await _board_is_right("and has what they moved")
	for row: Dictionary in rows:
		say("%s: %d stars, %+d points" % [row["opponent_name"], row["stars"], row["points"]])


func _board_is_right(what: String) -> void:
	var before := _boards
	_main.online.refresh_board()
	await _until(_main, func() -> bool: return _boards > before, "the board is read")
	var me: Dictionary = _main.online.board["me"]
	var card := stored(_main, "player", _account(), _account())
	check(me.get("points") == card["points"] and me.get("tier") == card["tier"], "%s: place %d, %d points, %s" % [what, me.get("rank", 0),
		me.get("points", -1), LeagueRules.name_of(_main.catalog, int(me.get("tier", 1)))])
	check(_main.online.board["around"].has(me), "among those around")


func _avenge_all() -> void:
	for row: Dictionary in _open():
		say("-- revenge on %s" % row["opponent_name"])
		_arm()
		var target: String = row["opponent"]
		_main.online.scout(target, row["attack_id"])
		await _until(_main, func() -> bool: return not _main.online._busy, "asked for a look")
		if int(stored(_main, "guard", target, target)["shield_until"]) > now():
			check(_open().has(row), "shielded since the last revenge on them, this one waits")
			continue
		check(not _main.online.scouted_base(target).is_empty(), "the raider is scouted, offered or not")
		_ticket = {}
		_failed = ""
		_main.online.begin_attack(target, row["attack_id"])
		await _until(_main, func() -> bool: return not _ticket.is_empty() or _failed != "", "an answer to the attack (%s)" % _failed)
		if _ticket.is_empty():
			check(false, "no revenge: " + _failed)
			continue
		await _quiet()
		check(_open().all(func(other: Dictionary) -> bool: return other["attack_id"] != row["attack_id"]), "the log says that it is taken")
		var points: int = stored(_main, "player", _account(), _account())["points"]
		var result := _fight(_main)
		for command: Dictionary in result["commands"]:
			_main.online.note_attack_command(command)
		advance(result["ticks"] / BattleSim.TICKS_PER_SECOND)
		var settled := _settled
		_main.online.submit_attack(result)
		await _until(_main, func() -> bool: return _settled > settled, "the attack settles")
		check(_outcome["stars"] == result["stars"] and not _outcome["corrected"], "%d stars, %+d points" % [_outcome["stars"], _outcome["points"]])
		await _board_is_right("the board at once")
		check(_main.online.board["me"]["points"] == points + int(_outcome["points"]), "moved by those points")
		await _quiet()
		_arm()
		_failed = ""
		_main.online.begin_attack(target, row["attack_id"])
		await _until(_main, func() -> bool: return _failed != "", "a second revenge")
		check(_failed == RevengeRules.ERR_TAKEN, "is refused: " + _failed)
	await _quiet()
	await _in_step(_main, "in step after them")


## Hours pass, and simulated players who had no part in any raid or attack are not where they were: the raids that fall
## in the same hours move points too, and only those of who fought them.
func _hours() -> void:
	say("-- the hours move the board")
	await _board_is_right("now")
	var before := _bystanders()
	advance(3 * SimulatedLeague.HOUR)
	_main.online.wake()
	await _quiet()
	await _board_is_right("three hours on")
	var after := _bystanders()
	var moved := after.keys().filter(func(id: String) -> bool: return after[id] != before[id])
	check(not moved.is_empty(), "%d of %d who fought nobody of the player's have moved" % [moved.size(), after.size()])


## The points, by user id, of every player the server has no attack of or on.
func _bystanders() -> Dictionary:
	var host := server_host(_main)
	var points := {}
	for object: Dictionary in host.storage.all("player"):
		points[object["user_id"]] = object["value"]["points"]
	for object: Dictionary in host.storage.all("attacks"):
		points.erase(object["value"]["attacker"])
		points.erase(object["value"]["defender"])
	return points


## Every defense that is open avenged as far as the network lets it, the board asked for in between.
func _avenge_under_faults() -> void:
	for row: Dictionary in _open():
		if not _main.online.is_online():
			await _until(_main, func() -> bool:
				if not _main.online._busy and not _main.online.is_online():
					_main.online.wake()
				return _main.online.is_online() and not _main.online._busy, "found the server again")
		_ticket = {}
		_failed = ""
		_main.online.begin_attack(row["opponent"], row["attack_id"])
		await _until(_main, func() -> bool: return not _ticket.is_empty() or _failed != "", "an answer to a revenge (%s)" % _failed)
		if _ticket.is_empty():
			continue
		var settled := _settled
		var result := _fight(_main)
		for command: Dictionary in result["commands"]:
			_main.online.note_attack_command(command)
		_main.online.submit_attack(result)
		_main.online.refresh_board()
		await _until(_main, func() -> bool:
			if _settled == settled and not _main.online._busy:
				_main.online.wake()
			return _settled > settled, "settled")
		advance(60)
		await _until(_main, func() -> bool: return not _main.online._busy, "the client is done")
		_arm()


## What a board costs with ever more accounts on one server, each with its sixty simulated players: through the
## host's door, on this thread.
func _costs() -> void:
	say("-- costs")
	var host := OnlineHost.new("the scenario's secret")
	var rpcs := OnlineRpcs.new(host, _main.catalog)
	var world := SimulatedWorld.new(_main.catalog)
	world.fill(rpcs)
	var at := now()
	for i: int in 10:
		var token := _signed_in(host, i, at)
		var save := BaseState.create_new(_main.catalog, at).to_dict()
		save.erase("raids")
		host.answer(JSON.stringify({"token": token, "call": "rpc", "args": {"id": "base_sync", "payload": {"request_id": "s",
			"battle_rules": _main.battle_rules, "device": "d%d" % i, "account": "", "seq": 0, "rev": -1, "starting": true,
			"take_over": false, "base": save}}}), at)
		if i in [0, 9]:
			_cost_of_a_board(host, i, at, "%d accounts, %d players" % [i + 1, host.storage.all("player").size()])


func _signed_in(host: OnlineHost, i: int, at: int) -> String:
	return BackendResult.parse(host.answer(JSON.stringify({"call": "authenticate",
		"args": {"device_id": "a-device-numbered-%d" % i, "create": true}}), at)).payload["token"]


func _cost_of_a_board(host: OnlineHost, i: int, at: int, what: String) -> void:
	var ask := func(when: int) -> Array:
		var text := JSON.stringify({"token": _signed_in(host, i, when), "call": "rpc", "args": {"id": "league_board", "payload": {}}})
		var started := Time.get_ticks_usec()
		var answer := host.answer(text, when)
		return [(Time.get_ticks_usec() - started) / 1000.0, answer]
	# The first notes the hour; every simulated alliance is made too, whose members' rows are longer.
	var before := host.to_text().length()
	ask.call(at)
	say("%s: the first board adds %d bytes to the file" % [what, host.to_text().length() - before])
	host.answer(JSON.stringify({"token": _signed_in(host, i, at), "call": "rpc", "args": {"id": "alliance_search",
		"payload": {"name": "", "cursor": ""}}}), at)
	var length := host.to_text().length()
	var asked: Array = ask.call(at)
	var caught_up: Array = ask.call(at + 100 * SimulatedLeague.HOUR)
	say("%s: a board %.1f ms and %d bytes; with %d hours caught up with %.1f ms, the file %+d bytes on %d" % [what, asked[0],
		(asked[1] as String).to_utf8_buffer().size(), SimulatedLeague.HOURS_AT_MOST, caught_up[0], host.to_text().length() - length, length])
	for answer: Array in [asked, caught_up]:
		check(BackendResult.parse(answer[1]).ok and (answer[1] as String).length() < Backend.MAX_ANSWER_BYTES / 10, "well within an answer's limit")
