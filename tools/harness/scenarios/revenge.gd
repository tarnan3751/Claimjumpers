extends OnlineScenario
## Revenge and the league's board with no screen (docs/reference/online.md, **Revenge, as the client carries it**,
## **The league, as the client carries it**), headless, on the fake among its simulated players, or on the loopback
## server with the same (run_pair.sh revenge --bots). The template base is away for a day and raided. The board, asked
## for as the first thing on the return, comes by itself once the raids are fought. Each raider is scouted and attacked
## for it, once: the log says so, another try is refused, the league points move and the player's row on the board is the
## server's at once. The hours move the simulated players on the board.
##
## Then more days of the same under heavy faults, no defence avenged twice. --backend-faults sets other faults for that
## part. Last what the board costs, on a host of the scenario's own.

const HEAVY := "seed=3,latency=0-30,fail=150,lose=150"
const FROM := 2_000_000_000
const DAY := 86_400
const DAYS_UNDER_FAULTS := 4

var _main: MainScript
var _boards: int = 0
var _no_board: Array[String] = []


func run(main: MainScript) -> void:
	_main = main
	_hear()
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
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


## The defences that can still be avenged, the oldest first.
func _open() -> Array:
	var rows := _main.online.battle_log.filter(func(row: Dictionary) -> bool:
		return RevengeRules.check(_main.catalog, row, row["opponent"], now()) == "")
	rows.reverse()
	return rows


## The defences the server has a revenge for, by its attacks; one there twice is a failure.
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


## Every defence that is open avenged as far as the network lets it, the board asked for in between.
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
