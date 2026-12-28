extends HarnessScenario
## An attack on another player in the game (docs/reference/online.md, **In the game**), pressed by real
## taps on the debug build's Template base with an army, on the fake backend with its simulated players, or on
## the loopback server with the same (run_pair.sh pvp_attack --bots).
##
## With the server gone the system map shows the outposts alone and says "Offline", and an outpost is raided
## as ever. The server back, three players join them and the chip goes. One is tapped, scouted and attacked:
## Attack says that it is starting and takes no second press; the battle opens in the player mode, the
## defender a rival colony on their planet's own colors; units are deployed and an ability cast by taps
## on the cards and the field, each command noted by the client, and a script fights the rest. The result
## shows at once, waiting, and then what the server decided, in the same places: no part of the card moves.
## The base has then spent and gained just that, is the server's copy to the last number, and no raid of
## its own was applied. The log's newest card is that battle, in the players' green beside the outpost's
## orange, and its replay, fetched, ends on the hash it was fought to; one of older rules is refused.
##
## Then what goes wrong: an attack on a player whose offer has run out, which closes the sheet, says why and
## brings other players; one ended by another base in this one's place, with nobody sent into it, after which
## the map counts down to the next set of players and asks for it; one the server corrects; the server gone
## as a battle ends, when the units out on it cannot be sent on an expedition; the sync stopped in
## mid-battle by another device, or by a base of another version than the server's, which ends the battle
## and applies nothing; the game closed in mid-battle, which is told in a toast once the next start has
## submitted what was fought; the whole army out with the server gone; and a battle that cannot be opened,
## which is given up. Last, a phone's screen with a notch.
##
## With --backend-faults the raids are fought under those faults instead (_under_faults): whatever is lost on
## the way, each settles once at most and the base ends as the server's copy.
##
## The main thread's time for opening the map is logged with and without players.

const FRAMES := 6000
## When it begins, whatever the day of the run: the players offered are drawn by the time.
const FROM := 2_000_000_000
const ARMY := {"ranger": 40, "brawler": 20, "jet_trooper": 10, "hover_tank": 5, "gunship": 2}
const ABILITY := "orbital_strike"
const ATTACK_SEED := 7
## Seconds of battle a frame shows, at speed 2: four ticks, the most one frame steps.
const FRAME_STEP := 0.1
## A request's wait while the scenario looks at what a screen shows before the answer, ms.
const SLOW := "latency=1200"
const TAPS := 6
## The units sent into the battles that are cut short.
const FEW := 12
const RAIDS := 6
const SCREEN := Vector2i(1280, 720)
const WIDE := Vector2i(1560, 720)
const NOTCH := Vector4i(48, 0, 48, 34)

var _main: MainScript
var _map: SystemMap
var _settled: int = 0
var _outcome: Dictionary = {}


func run(main: MainScript) -> void:
	_main = main
	_map = main.system_map
	_map.instant = true
	_listen()
	await _until(func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _idle()
	if harness.faults_given:
		await _under_faults()
		return
	_fill()
	await _in_step("the template base with an army")

	await _offline()
	await _attack()
	await _log()
	await _ran_out()
	await _used_up()
	await _corrected()
	await _gone_at_the_end()
	await _stopped()
	await _restored()
	await _killed()
	await _all_out()
	await _not_opened()
	await _phone()
	_map.close()
	await frames(2)


func _listen() -> void:
	_main.online.attack_settled.connect(func(outcome: Dictionary) -> void:
		_outcome = outcome
		_settled += 1)
	_main.online.attack_ready.connect(_hold_battle)


## After main has opened its battle: it stands still until the scenario runs it, so every command falls on
## the same tick in every run.
func _hold_battle(_ticket: Dictionary) -> void:
	_main.battle.speed = 0


# --- The parts ----------------------------------------------------------------------

## No server: the outposts, the chip, and an expedition as ever. Then the players come.
func _offline() -> void:
	say("-- offline")
	set_server_down(_main, true)
	await _open_map()
	_map.close()
	await frames(2)
	var opening := await _open_map()
	check(_players().is_empty() and _map.view().targets.size() == _main.state.sector.field_count(_main.catalog),
		"with the server gone the map shows the outposts alone")
	check(_map.status_text() == "Offline", "and says why: '%s'" % _map.status_text())
	await wait_seconds(_main, 2.5)
	await screenshot("map-offline")
	var raids := _main.state.raids.size()
	_map.select(_open_field())
	check(_map.status_text() == "", "the chip gives way to the sheet")
	await _until(func() -> bool: return not _map.sheet().is_waiting(), "an outpost is laid out")
	await _tap(_map.sheet().attack_button())
	check(_main.battle != null and _main.battle.mode == BattleView.Mode.EXPEDITION, "Attack on an outpost opens its battle offline")
	_script("edge")
	await _to_result()
	check(_main.battle_hud.result_note() == null, "whose result waits for nobody")
	await _tap(_main.battle_hud.return_button())
	check(_main.state.raids.size() == raids + 1 and _map.is_open(), "it is applied as an expedition's, and the map is back")
	_fill()
	set_server_down(_main, false)
	_main.online.wake()
	await _until(func() -> bool: return _players().size() == 3, "the server back, three players join the outposts")
	check(_map.status_text() == "" and not _map.status_chip().visible, "and the chip is gone")
	await wait_seconds(_main, 2.5)
	await screenshot("map-players")
	_map.close()
	await frames(2)
	var with_players := await _open_map()
	say("the main thread's time to open the map: %.1f ms with the outposts alone, %.1f ms with three players" % [opening, with_players])
	await _idle()


## The attack itself, from a tap on a planet to the result and back.
func _attack() -> void:
	say("-- an attack")
	advance(60)
	var target := await _scout_one("sheet-scouted")
	if target == null:
		return
	var before := _snapshot()
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(_map.sheet().attack_button())
	check(_map.sheet().attack_button().text == TargetSheet.SETTING_OFF and _map.sheet().attack_button().disabled,
		"Attack says that it is '%s' and cannot be pressed" % _map.sheet().attack_button().text)
	await screenshot("sheet-setting-off")
	await _tap(_map.sheet().attack_button())
	_main.hud.practice_button().pressed.emit()
	check(_main.battle == null and _main.hud.toast_text() == "Your attack is starting", "no other battle opens meanwhile: '%s'"
		% _main.hud.toast_text())
	await _until(func() -> bool: return _main.battle != null, "the server begins it")
	set_faults(_main, FaultPlan.new())
	if _main.battle == null:
		return
	var view: BattleView = _main.battle
	var user := RaidTargets.user_of(target.id)
	check(view.mode == BattleView.Mode.PLAYER and view.rival and view.world_hue == target.hue and not _map.is_open(),
		"the battle is on %s, a rival colony on their planet's colors" % target.name)
	check(view.field.palette.terrain.is_equal_approx(GroundPalette.of_player(target.hue).terrain)
		and Biome.PLAYER_KINDS.has(view.field.biome.kind), "its land is of a kind their planet shows (%s)" % view.field.biome.kind)
	check(view.battle_setup["defender"] == stored(_main, "attacks", _attack_id(), "")["setup"]["defender"],
		"on the setup the server froze")
	await wait_seconds(_main, 0.6)
	await screenshot("battle-planet")
	await _fight_by_taps(view)
	_script("edge")
	view.speed = 2
	view.frame_step = FRAME_STEP
	while view.sim.tick < 300 and not view.sim.is_over():
		await frames(1)
	check(_main.online._attack["commands"] == view.sim.result()["commands"], "every command the sim took is noted, %d so far"
		% view.sim.result()["commands"].size())
	view.speed = 0
	await screenshot("battle-fought")
	view.speed = 2
	set_faults(_main, FaultPlan.parse(SLOW))
	await _to_result()
	var hud: BattleHud = _main.battle_hud
	var result := view.sim.result()
	check(hud.result_note_text() == BattleHud.CONFIRMING_TEXT and _settled == 0, "the result shows at once: '%s'" % hud.result_note_text())
	check(_shown_loot(result["loot"]), "with the battle's loot")
	check(_main.state.army == before["army"] and _main.state.resources == before["resources"], "and the base untouched")
	await wait_seconds(_main, 0.3)
	var places := _places(hud)
	await screenshot("result-waiting")
	await _until(func() -> bool: return _settled == 1, "the server settles it")
	await frames(3)
	check(places == _places(hud), "no part of the card has moved")
	check(hud.result_note_text() == "%+d league points" % _outcome["points"] and _shown_loot(OnlineText.banked(_main.catalog, _outcome)),
		"it shows the points and the loot with the bonus: %s, %s" % [hud.result_note_text(), " ".join(hud.result_lines())])
	check(not _outcome["corrected"] and _outcome["stars"] == result["stars"], "the server's battle was the same")
	await screenshot("result-settled")
	set_faults(_main, FaultPlan.new())
	_check_base(before, result["deployed"], result["abilities_used"], _outcome)
	await _tap(hud.return_button())
	check(_main.battle == null and _map.is_open(), "Return leads back to the map")
	await _in_step("after the attack")
	check(_main.state.raids.size() == before["raids"] and _main.state.sector.to_dict() == before["sector"], "no raid of the base's own was applied")
	check(_main.online.battle_log[0]["opponent"] == user, "the server's log has it")
	check(_main.hud.toast_text().find("Attack on") == -1, "what was seen on the result is not told again")
	await _leave_map()
	for res: String in _main.catalog.resources:
		check(_meter_reads(res), "the %s meter shows what the base has" % res)


## The log with the attack beside the outpost's raid, and its replay.
func _log() -> void:
	say("-- the log")
	advance(60)
	await _tap(_main.hud.log_button())
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	var log := _main.hud.battle_log()
	var rows := log.rows()
	for i: int in rows.size():
		say("card %d: %s" % [i, " | ".join(log.card_lines(i))])
	check(rows.size() == 2 and rows[0].attack_id == _outcome["attack_id"] and rows[1].attack_id == "" and rows[1].index == 0,
		"the attack is the newest, the outpost's raid after it")
	check(rows[0].stars == _outcome["stars"] and log.card_lines(0)[3] == "Attack · %+d points" % _outcome["points"], "it reads as it was settled")
	await wait_seconds(_main, 2.6)
	await screenshot("log")
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(log.replay_button(0))
	check(log.replay_button(0).text == BattleLog.LOADING and log.replay_button(0).disabled and _main.battle == null,
		"Replay says '%s' while the battle is fetched" % log.replay_button(0).text)
	await screenshot("log-loading")
	await _until(func() -> bool: return _main.battle != null, "it comes")
	set_faults(_main, FaultPlan.new())
	if _main.battle == null:
		return
	var view: BattleView = _main.battle
	var fought: Dictionary = stored(_main, "attacks", _outcome["attack_id"], "")["result"]
	check(view.mode == BattleView.Mode.REPLAY and view.rival and view.world_hue == RaidTargets.player_hue(_main.online.battle_log[0]["opponent"]),
		"the replay stands on the same planet")
	view.speed = 2
	view.frame_step = FRAME_STEP
	while view.sim.tick < 300:
		await frames(1)
	view.speed = 0
	await screenshot("replay")
	view.speed = 2
	await _to_result()
	check(view.sim.state_hash() == int(fought["hash"]) and view.ended_as_fought(), "it ends on the hash it was fought to, %d" % view.sim.state_hash())
	await _tap(_main.battle_hud.return_button())
	check(_main.battle == null and _main.hud.is_log_open() and not log.replay_button(0).disabled, "and back to the log")
	# Handed other rows, as the server would have them: older rules', and none from before it stamped them.
	var stored: Array = _main.online.battle_log
	check(stored[0]["battle_rules"] == _main.battle_rules, "the server's row has the battle's stamp")
	var old := [stored[0].duplicate(), stored[0].duplicate()]
	old[0]["battle_rules"] = "1-older"
	old[1].erase("battle_rules")
	_main.hud.set_online_battles(old)
	await frames(3)
	check(log.rows().size() == 3 and log.rows()[2].index == 0, "two old battles in the log")
	for i: int in 2:
		check(log.replay_button(i).disabled and log.card_lines(i).has(BattleLogRow.OLDER_RULES), "old battle %d cannot be replayed, and says why" % i)
	await screenshot("log-old")
	await _tap(log.replay_button(0))
	check(_main._fetching == "", "a tap on it asks for nothing")
	_main.hud.set_online_battles(stored)
	await frames(3)
	var stamp := _main.battle_rules
	_main.battle_rules = "1-newer"
	_main.hud.show_message("")
	await _tap(log.replay_button(0))
	await _until(func() -> bool: return _main.hud.toast_text() != "", "whatever the card shows")
	_main.battle_rules = stamp
	check(_main.battle == null and _main.hud.toast_text() == "Replay is from an older version",
		"what is fetched is refused by its own stamp: '%s'" % _main.hud.toast_text())
	set_server_down(_main, true)
	await _tap(log.replay_button(0))
	check(_main.battle == null and _main.hud.toast_text() == "Can't reach the server" and log.replay_button(0).text == BattleLog.REPLAY,
		"with the server gone it says '%s'" % _main.hud.toast_text())
	set_server_down(_main, false)
	_main._fetch_replay("gone")
	_main.online.replay_failed.emit("gone", BackendResult.NOT_FOUND)
	check(_main.hud.toast_text() == "Replay unavailable", "one the server no longer has: '%s'" % _main.hud.toast_text())
	_main.online.attack_failed.emit(BackendResult.NOT_FOUND)
	await _until(func() -> bool: return _main.hud.toast_text() == "This attack didn't count\nSomething went wrong",
		"nor an attack it has no record of")
	await wait_seconds(_main, 2.6)
	await _tap(log.close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


## A player whose offer runs out while their sheet is open.
func _ran_out() -> void:
	say("-- an offer that ran out")
	await _back_online()
	_fill()
	await _open_map()
	var target := await _scout_one("")
	if target == null:
		return
	await _outlast_offer()
	var before := _snapshot()
	await _tap(_map.sheet().attack_button())
	await _until(func() -> bool: return _main.hud.toast_text() == "Can't attack this player now", "the attack cannot begin")
	check(_main.battle == null and not _map.is_sheet_open() and _map.sheet().attack_button().text == TargetSheet.ATTACK, "the sheet closed")
	await _idle()
	check(_players().size() == 3 and _find(target.id) == -1, "other players are offered")
	check(_main.state.army == before["army"], "nothing was spent")
	await screenshot("moved-on")
	# Scouted too late, the sheet has the line until the players who are there now come.
	await _outlast_offer()
	set_faults(_main, FaultPlan.parse(SLOW))
	_map.show_whole()
	await frames(3)
	await tap_screen(_main, _map.planet_center(_players()[0] + 1))
	await _until(func() -> bool: return _map.sheet().has_failed(), "a scout is refused too")
	check(_map.sheet().cleared_line().text == "CAN'T ATTACK THIS PLAYER NOW", "the sheet says '%s'" % _map.sheet().cleared_line().text)
	await screenshot("sheet-moved-on")
	await _until(func() -> bool: return not _map.is_sheet_open(), "and closes as others come")
	set_faults(_main, FaultPlan.new())
	await _idle()
	# As a request refused leaves it: nobody, and no time named.
	_main.online.targets = []
	_main.online.targets_refresh_at = 0
	_main._show_players()
	check(_players().is_empty() and _map.status_text() == "Finding players...", "with no answer the map is '%s'" % _map.status_text())
	advance(MainScript.PLAYERS_RETRY)
	await _until(func() -> bool: return _players().size() == 3 and _map.status_text() == "", "and asks again after a while")


## An attack ended by another base taking this one's place, nobody sent into it: it does not count, and as
## it was not fought there are no players until the next set is due.
func _used_up() -> void:
	say("-- a set used up")
	# A set offered now, so that the next is a while away.
	await _outlast_offer()
	_fill()
	if not await _begin():
		return
	_main.online.take_over()
	await _until(func() -> bool: return _main.battle_hud.is_result_open(), "a take-over ends the battle")
	check(_main.battle_hud.result_note_text() == "This attack didn't count: Your base was replaced",
		"and says why: '%s'" % _main.battle_hud.result_note_text())
	await _tap(_main.battle_hud.return_button())
	await _idle()
	await _in_step("the base again")
	_main.online.find_targets()
	await _idle()
	check(_players().is_empty() and _map.status_text().begins_with("New players in "), "the map waits for the next: '%s'" % _map.status_text())
	await wait_seconds(_main, 2.6)
	await screenshot("map-used-up")
	var said := _map.status_text()
	advance(5)
	await _until(func() -> bool: return _map.status_text() != said, "counting down")
	say("'%s', then '%s'" % [said, _map.status_text()])
	advance(_main.online.targets_refresh_at - now())
	await _until(func() -> bool: return _players().size() == 3 and _map.status_text() == "", "then, the map open, three players come by themselves")


## The server's battle gives something else than the one fought here: half its commands never reach it.
func _corrected() -> void:
	say("-- a result corrected")
	advance(1000)
	_fill()
	if not await _begin():
		return
	var before := _snapshot()
	_script("waves")
	_main.battle.speed = 2
	_main.battle.frame_step = FRAME_STEP
	while _main.battle.sim.tick < 1200 and not _main.battle.sim.is_over():
		await frames(1)
	# Behind another request, the submission waits long enough to be spoiled.
	set_faults(_main, FaultPlan.parse("latency=600"))
	_main.online.refresh_log()
	_main.battle.surrender()
	await _to_result()
	var commands: Array = _main.online._attack["commands"]
	_main.online._attack["commands"] = commands.slice(0, commands.size() / 4)
	var shown := " ".join(_main.battle_hud.result_lines())
	await frames(3)
	var button := _main.battle_hud.return_button().get_global_rect()
	var settled := _settled
	await _until(func() -> bool: return _settled > settled, "the server settles it")
	set_faults(_main, FaultPlan.new())
	await frames(3)
	var hud: BattleHud = _main.battle_hud
	check(_outcome["corrected"] and hud.result_note_text() == "Result updated: %+d league points" % _outcome["points"],
		"the card says so: '%s'" % hud.result_note_text())
	check(" ".join(hud.result_lines()) != shown and _shown_loot(OnlineText.banked(_main.catalog, _outcome))
		and hud.result_lines().has("%d%%" % _outcome["destruction"]), "and shows the server's figures")
	await screenshot("result-corrected")
	var spent := {}
	for unit: String in before["army"]:
		if before["army"][unit] > _main.state.army[unit]:
			spent[unit] = "×%d" % (before["army"][unit] - _main.state.army[unit])
	for ability: String in before["stock"]:
		if before["stock"][ability] > _main.state.stock(ability):
			spent[ability] = "×%d" % (before["stock"][ability] - _main.state.stock(ability))
	check(Dictionary(hud.result_tiles()) == spent and not spent.is_empty(), "the army it shows is the one the base was charged for: %s" % spent)
	check(hud.return_button().get_global_rect() == button, "and Return is where it was")
	await _tap(hud.return_button())
	await _in_step("after a corrected result")


## The server gone as the battle ends: the result left, the units out on it stay out of an expedition, and
## what came of it is told when the server is back.
func _gone_at_the_end() -> void:
	say("-- the server gone as a battle ends")
	advance(1000)
	_fill()
	if not await _begin():
		return
	var before := _snapshot()
	await _deploy(FEW)
	set_server_down(_main, true)
	await _end_battle()
	check(_main.battle_hud.result_note_text() == BattleHud.CONFIRMING_TEXT, "the result waits")
	await _tap(_main.battle_hud.return_button())
	check(_main.battle == null and _map.is_open() and _map.status_text() == "Offline", "it can be left, to a map that is offline")
	var out: Dictionary = _main.online.committed()["units"]
	var sent := 0
	for unit: String in out:
		sent += out[unit]
	check(sent == FEW and _main.state.army == before["army"], "the base still shows the %d units out on it" % sent)
	_main._on_player_attack_pressed("p:somebody")
	check(_main._setting_off == "" and _main.hud.toast_text() == "Still confirming your last attack", "and no other player can be attacked: '%s'"
		% _main.hud.toast_text())
	_map.select(_open_field())
	await _until(func() -> bool: return not _map.sheet().is_waiting(), "an outpost is laid out")
	await _tap(_map.sheet().attack_button())
	check(_main.battle != null, "an expedition can go")
	if _main.battle != null:
		var short := true
		for unit: String in ARMY:
			short = short and int(_main.battle.battle_setup["attacker"]["army"].get(unit, 0)) == before["army"][unit] - int(out.get(unit, 0))
		check(short, "without them: %s" % _main.battle.battle_setup["attacker"]["army"])
		var settled := _settled
		set_server_down(_main, false)
		_main.online.wake()
		await _until(func() -> bool: return _settled > settled and not _main.online._busy, "the server back, it settles during the expedition")
		await _end_battle()
		await _tap(_main.battle_hud.return_button())
		check(_main.hud.toast_text() == "Field still open", "the expedition's end is told first: '%s'" % _main.hud.toast_text())
	await _until(func() -> bool: return _main.hud.toast_text().begins_with("Attack on "), "and the attack's after it")
	say(_main.hud.toast_text().replace("\n", " / "))
	_check_base(before, out, {}, _outcome)
	await screenshot("told-later")
	await _cut_short()
	await _in_step("after it")


## The toast of the attack's end, up now, cut short by another and by a battle: each time it comes again, and
## once it has been up for its time it does not. Then two ends that wait for their rows: both told, in order.
func _cut_short() -> void:
	var hud: Hud = _main.hud
	var told := hud.toast_text()
	hud.show_message("Something else", Hud.ToastKind.REFUSAL)
	check(hud.toast_text() == "Something else", "another toast covers it")
	await _until(func() -> bool: return hud.toast_text() == told, "it comes again after that one")
	_map.close()
	await frames(2)
	var error := _main.open_battle(_main.practice_setup(), BattleView.Mode.PRACTICE)
	await frames(3)
	check(error == "" and hud.toast_text() == "", "a battle takes the screen, and the toast waits")
	_main.battle.surrender()
	await _to_result()
	await _tap(_main.battle_hud.return_button())
	await _until(func() -> bool: return hud.toast_text() == told, "it comes again after the battle's own")
	await wait_seconds(_main, 2.6)
	check(hud.toast_text() == "", "up for its whole time, it is done")
	var rows: Array = _main.online.battle_log
	_main.online.battle_log = []
	for i: int in [1, 0]:
		_main._on_attack_settled({"attack_id": rows[i]["attack_id"], "state": AttackRules.SETTLED, "stars": 0, "destruction": 0,
			"points": -1 - i, "loot": {}, "bonus": {}})
	_main._tell_outcome()
	check(hud.toast_text() == "", "two attacks settled, the log not read: nothing to tell yet")
	_main.online.battle_log = rows
	_main.online.log_changed.emit()
	check(hud.toast_text().ends_with("-2 league points"), "the log read, the first is told")
	await _until(func() -> bool: return hud.toast_text().ends_with("-1 league points"), "and then the second")
	await wait_seconds(_main, 2.6)


## Another device takes the account over in mid-battle.
func _stopped() -> void:
	say("-- the sync stopped in mid-battle")
	advance(1000)
	_fill()
	if not await _begin():
		return
	await _in_step("with the attack open")
	var before := _snapshot()
	await _deploy(FEW)
	var user: String = _main.state.online_account
	# Another device of the account's, its game starting with the base as the server has it.
	var base := stored(_main, "base", user, user)
	var other := await _main.online.backend().call_rpc("base_sync", {"request_id": "another", "device": "another",
		"battle_rules": _main.battle_rules, "account": user, "seq": base["seq"], "rev": base["rev"], "starting": true,
		"take_over": false})
	check(other.ok and other.payload["status"] == OnlineApi.OK, "another device takes the account over")
	_main.online.mark_changed()
	_main.online.wake()
	await _until(func() -> bool: return _main.battle_hud.is_result_open(), "the battle ends")
	await frames(3)
	check(_main.battle_hud.result_note_text() == "This attack didn't count: Signed in on another device"
		and _main.battle_hud.result_lines()[0] == "NO RESULT", "and says why: %s" % " | ".join(_main.battle_hud.result_lines()))
	await wait_seconds(_main, 0.3)
	await screenshot("result-not-counted")
	await _tap(_main.battle_hud.return_button())
	check(_main.state.army == before["army"] and _main.state.resources == before["resources"]
		and _main.state.raids.size() == before["raids"], "nothing of it was applied")
	check(_players().is_empty() and _map.status_text() == "Signed in on another device. Playing offline", "the map has no players and says '%s'" % _map.status_text())
	await wait_seconds(_main, 2.6)
	await screenshot("map-stopped")
	# An expedition's toast has its room beside the chip.
	_map.select(_open_field())
	await _until(func() -> bool: return not _map.sheet().is_waiting(), "an outpost is laid out")
	await _tap(_map.sheet().attack_button())
	_script("edge")
	await _to_result()
	await _tap(_main.battle_hud.return_button())
	await frames(3)
	var toast := _main.hud.toast_rect()
	var header := _map.scan_button().get_global_rect()
	check(_main.hud.toast_text().contains("+") and _map.status_chip().visible and toast.position.y >= header.end.y
		and toast.size.y < SystemMap.HEADER_HEIGHT and toast.position.x > 0.0 and toast.end.x < 1280.0,
		"the toast (%s) lies whole under the header, the chip in it: '%s'" % [toast, _main.hud.toast_text().replace("\n", " / ")])
	await screenshot("map-stopped-toast")
	_map.close()
	_main.online.take_over()
	await _idle()
	await _in_step("this device taking over again")


## The base ahead of the server's copy in mid-battle, as one put back from another state is: the card and the
## chip with the line for it, at 1280x720 and with a phone's notch, where the chip leaves Scan its room.
func _restored() -> void:
	say("-- a base the server has in another version")
	advance(1000)
	_fill()
	if not await _begin():
		return
	await _in_step("with the attack open")
	await _deploy(FEW)
	var user: String = _main.state.online_account
	check(_main.state.apply({"op": "link", "account": user, "seq": _main.state.online_seq + 5}, now()) == "", "the base is another version")
	_main.online.mark_changed()
	_main.online.wake()
	await _until(func() -> bool: return _main.battle_hud.is_result_open(), "the battle ends")
	await wait_seconds(_main, 0.3)
	check(_main.battle_hud.result_note_text() == "This attack didn't count: Your base is out of sync", "and says why: '%s'"
		% _main.battle_hud.result_note_text())
	_check_note(_main.get_viewport().get_visible_rect())
	await screenshot("result-another-version")
	_main.battle_hud.apply_safe_area(await _to_phone())
	await frames(3)
	_check_note(_main.battle_hud.result_panel().get_global_rect())
	await screenshot("phone-result-another-version")
	_main.battle_hud.apply_safe_area(await _to_screen(SCREEN, Vector4i.ZERO))
	await _tap(_main.battle_hud.return_button())
	await wait_seconds(_main, 2.6)
	for shape: Array in [[SCREEN, Vector4i.ZERO, "map-another-version"], [SCREEN, NOTCH, "map-another-version-notch"],
			[WIDE, NOTCH, "phone-map-another-version"]]:
		_main.hud.apply_safe_area(await _to_screen(shape[0], shape[1]))
		await frames(2)
		_map.show_whole()
		await wait_seconds(_main, 0.8)
		var chip := _map.status_chip().get_global_rect()
		check(_map.status_text() == "Your base is out of sync. Playing offline"
			and chip.end.x + SystemMap.TOAST_CLEAR <= _map.scan_button().get_global_rect().position.x,
			"%s: '%s' ends at %.0f, Scan begins at %.0f" % [shape[2], _map.status_text(), chip.end.x, _map.scan_button().get_global_rect().position.x])
		await screenshot(shape[2])
	_main.hud.apply_safe_area(await _to_screen(SCREEN, Vector4i.ZERO))
	_map.close()
	_main.online.take_over()
	await _idle()
	await _in_step("this base taking its place")


## The result's strip lies inside `area`.
func _check_note(area: Rect2) -> void:
	var note := _main.battle_hud.result_note().get_global_rect()
	check(area.encloses(note), "the strip (%s) lies inside %s" % [note, area])


## The window `size` big; its safe area inside `inset`.
func _to_screen(size: Vector2i, inset: Vector4i) -> Rect2:
	_main.get_window().size = size
	await frames(4)
	return _main.get_viewport().get_visible_rect().grow_individual(-inset.x, -inset.y, -inset.z, -inset.w)


func _to_phone() -> Rect2:
	return await _to_screen(WIDE, NOTCH)


## The game closed in mid-battle: the client made anew on the same files, as the next start makes one.
func _killed() -> void:
	say("-- the game closed in mid-battle")
	advance(1000)
	_fill()
	if not await _begin():
		return
	# Nearly no room for what comes home.
	for res: String in _main.catalog.resources:
		_main.state.resources[res] = _main.state.capacity(res) - 3
	_main.online.mark_changed()
	await _in_step("with the stores nearly full")
	var before := _snapshot()
	var id := _attack_id()
	await _deploy(FEW)
	var spent: Dictionary = _main.online.committed()["units"]
	await wait_seconds(_main, OnlineClient.JOURNAL_MSEC / 1000.0 + 0.1)
	_main.remove_child(_main.online)
	_main.online.free()
	_main.start_online(_main._make_backend())
	_listen()
	_main.battle.finished.emit({}, {})
	check(_main.battle == null, "the next start has no battle")
	await _until(func() -> bool: return _main.hud.toast_text().begins_with("Attack on "), "what was fought is submitted, and told")
	say(_main.hud.toast_text().replace("\n", " / "))
	check(_outcome["attack_id"] == id and _outcome["cut_short"] and _main.battle == null, "it is that attack, cut short, not opened again")
	var gave := OnlineText.banked(_main.catalog, _outcome)
	var most: int = gave.values().max()
	check(most > 3 and _main.hud.toast_text().contains("+3 ") and not _main.hud.toast_text().contains("+%s " % Format.amount(most)),
		"the toast gives what the stores had room for, of %s" % gave)
	_check_base(before, spent, {}, _outcome)
	await screenshot("told-at-start")
	await _in_step("and the bases are one")


## Every unit sent in and the server gone: no expedition until it has settled.
func _all_out() -> void:
	say("-- the whole army out")
	advance(1000)
	_fill()
	if not await _begin():
		return
	await _deploy(1 << 20)
	set_server_down(_main, true)
	await _end_battle()
	await _tap(_main.battle_hud.return_button())
	_map.select(_open_field())
	await _until(func() -> bool: return not _map.sheet().is_waiting(), "an outpost is laid out")
	await _tap(_map.sheet().attack_button())
	check(_main.battle == null and _main.hud.toast_text() == "All units are busy\nStill confirming your last attack",
		"an expedition is refused: '%s'" % _main.hud.toast_text().replace("\n", " / "))
	await wait_seconds(_main, 0.5)
	await screenshot("all-out")
	set_server_down(_main, false)
	_main.online.wake()
	await _until(func() -> bool: return _main.hud.toast_text().begins_with("Attack on "), "settled and told")
	check(_main.state.housing_used() == 0 and _main.online.committed() == {"units": {}, "abilities": {}}, "the units are spent, and no longer out")
	await _in_step("after it")


## A setup this game cannot open: the attack is given up, and another can follow.
func _not_opened() -> void:
	say("-- a battle that cannot be opened")
	advance(1000)
	_fill()
	await _idle()
	_main.online.find_targets()
	await _open_map()
	if await _scout_one("") == null:
		return
	_main.online.attack_ready.disconnect(_main._on_attack_ready)
	var spoiled := func(ticket: Dictionary) -> void: _main._on_attack_ready(ticket.merged({"setup": {"attacker": 3}}, true))
	_main.online.attack_ready.connect(spoiled)
	_main.online.attack_ready.disconnect(_hold_battle)
	# The last part's toast gone first.
	await wait_seconds(_main, 2.6)
	var settled := _settled
	await _tap(_map.sheet().attack_button())
	await _until(func() -> bool: return _settled > settled, "the attack is closed at the server")
	check(_main.battle == null and _map.is_open() and not _main.online.is_attacking() and _main._setting_off == "", "no battle, and nothing left open")
	check(_main.hud.toast_text() == "Couldn't start the attack", "the player is told: '%s'" % _main.hud.toast_text())
	_main.online.attack_ready.disconnect(spoiled)
	_main.online.attack_ready.connect(_main._on_attack_ready)
	_main.online.attack_ready.connect(_hold_battle)
	await _until(func() -> bool: return _main.hud.toast_text().begins_with("Attack on "), "and then what it cost")
	await _in_step("after it")


## A phone's screen, its safe area in from the sides and the bottom: the sheet setting off, the tallest
## result a player's attack gives, the log and the chip.
func _phone() -> void:
	say("-- a phone's screen")
	advance(1000)
	_fill()
	for unit: String in _main.catalog.unit_types():
		_main.state.army[unit] = maxi(int(_main.state.army[unit]), 1)
	for ability: String in _main.catalog.ability_types():
		_main.state.ability_stock[ability] = 1
	_main.online.mark_changed()
	var area := await _to_phone()
	_main.hud.apply_safe_area(area)
	await _idle()
	await _open_map()
	if await _scout_one("") == null:
		return
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(_map.sheet().attack_button())
	var attack := _map.sheet().attack_button()
	check(area.encloses(attack.get_global_rect()) and _text_fits(attack), "the sheet's '%s' lies inside the safe area" % attack.text)
	await screenshot("phone-setting-off")
	await _until(func() -> bool: return _main.battle != null, "the server begins it")
	if _main.battle == null:
		return
	_main.battle_hud.apply_safe_area(area)
	await _deploy(1 << 20)
	for ability: String in _main.catalog.ability_types():
		check(_main.battle.cast(ability, Vector2i(24, 24)) == "", "%s is cast" % ability)
	await _end_battle()
	await _until(func() -> bool: return _main.battle_hud.result_note_text().ends_with("league points"), "settled")
	await wait_seconds(_main, 0.3)
	var hud: BattleHud = _main.battle_hud
	var panel := hud.result_panel().get_global_rect()
	check(hud.result_tiles().size() == _main.catalog.unit_types().size() + _main.catalog.ability_types().size(), "every type's tile shows")
	check(area.encloses(panel) and panel.encloses(hud.return_button().get_global_rect()),
		"the tallest result (y %.0f to %.0f) lies inside the safe area (to %.0f)" % [panel.position.y, panel.end.y, area.end.y])
	await screenshot("phone-result")
	set_faults(_main, FaultPlan.new())
	await _tap(hud.return_button())
	await _idle()
	set_server_down(_main, true)
	await wait_seconds(_main, 2.6)
	check(_map.status_text() == "Offline" and area.encloses(_map.status_chip().get_global_rect())
		and _map.status_chip().get_global_rect().end.x < _map.scan_button().get_global_rect().position.x, "the chip has its room in the header")
	await screenshot("phone-map-offline")
	await _leave_map()
	await _tap(_main.hud.log_button())
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	await screenshot("phone-log")


## Raids through the game under whatever faults were asked for: each settles once at most, however often its
## answers are lost, and at the end, the faults over, the base is the server's copy.
func _under_faults() -> void:
	say("-- raids under faults")
	var begun := 0
	for i: int in RAIDS:
		advance(1000)
		_fill()
		await _sign_in()
		await _open_map()
		await _wait(func() -> bool: return not _players().is_empty(), 600)
		var players := _players()
		if players.is_empty():
			say("no players: '%s'" % _map.status_text())
			_map.close()
			await frames(2)
			continue
		_map.select(players[0])
		await _wait(func() -> bool: return not _map.is_sheet_open() or not _map.sheet().is_waiting(), 600)
		if not _map.is_sheet_open() or _map.sheet().attack_button().disabled or not _map.sheet().attack_button().visible:
			say("not scouted")
			_map.close()
			await frames(2)
			continue
		await _tap(_map.sheet().attack_button())
		await _wait(func() -> bool: return _main._setting_off == "", 3000)
		if _main.battle == null:
			say("not begun: '%s'" % _main.hud.toast_text().replace("\n", " / "))
			_map.close()
			await frames(2)
			continue
		begun += 1
		var settled := _settled
		var raids := _main.state.raids.size()
		await _deploy(FEW)
		await _end_battle()
		await _wait(func() -> bool: return _settled > settled, 300)
		say("raid %d: '%s'" % [i, _main.battle_hud.result_note_text()])
		await _tap(_main.battle_hud.return_button())
		check(_main.battle == null and _settled <= settled + 1 and _main.state.raids.size() == raids, "raid %d is over, settled once at most" % i)
		_map.close()
		await frames(2)
	set_faults(_main, FaultPlan.new())
	await _back_online()
	await _until(func() -> bool: return not _main.online.is_attacking(), "nothing is left open once the faults are over")
	say("%d raids begun, %d settled" % [begun, _settled])
	check(begun > 0, "at least one raid was begun")
	await _in_step("at the end")


# --- Steps --------------------------------------------------------------------------

func _attack_id() -> String:
	return _main.online._attack["attack_id"]


func _until(done: Callable, what: String) -> void:
	await _wait(done, FRAMES)
	check(done.call(), what)


func _wait(done: Callable, most: int) -> void:
	for i: int in most:
		if done.call():
			return
		await frames(1)


## The time a set of players is offered for passes, the server hearing from the game as it does: away for as
## long, the base would be raided (the defenses scenario's).
func _outlast_offer() -> void:
	for i: int in 4:
		advance(int(_main.catalog.online["matchmaking"]["offer_seconds"]) / 4 + 15)
		_main.online.wake()
		await frames(2)
		await _idle()


func _idle() -> void:
	await _wait(func() -> bool: return not _main.online._busy, FRAMES)


## Tries to be in a session, as often as a player would wait for.
func _sign_in() -> void:
	for i: int in 40:
		if _main.online.is_online():
			return
		_main.online.wake()
		await _wait(func() -> bool: return _main.online.is_online() and not _main.online._busy, 100)


## In a session again, with players offered.
func _back_online() -> void:
	await _sign_in()
	check(_main.online.is_online(), "in a session")
	_main.online.find_targets()
	await _idle()


## Waits for the server's copy of the base to be the base there is.
func _in_step(what: String) -> void:
	_main.online.mark_changed()
	await _until(func() -> bool:
		if _main.online._busy or _main.online._dirty:
			_main.online.wake()
			return false
		return true, "in step: " + what)
	var account := _main.state.online_account
	var copy := BaseState.from_dict(_main.catalog, stored(_main, "base", account, account))
	copy.advance_to(now())
	var mine := _main.state.to_dict()
	mine["raids"] = []
	check(JSON.stringify(copy.to_dict()) == JSON.stringify(mine), "the server's copy is the same base, at event %d" % copy.online_seq)


## The army and an ability in the base and room in its stores, for the server to hear of.
func _fill() -> void:
	var state := _main.state
	for unit: String in state.army:
		state.army[unit] = ARMY.get(unit, 0)
		state.unit_levels[unit] = _main.catalog.unit_max_level(unit)
	for ability: String in state.ability_stock:
		state.ability_stock[ability] = 1 if ability == ABILITY else 0
	for res: String in _main.catalog.resources:
		state.resources[res] = state.capacity(res) / 2
	state.changed.emit()
	_main.online.mark_changed()


func _tap(button: Button) -> void:
	await tap_screen(_main, button.get_global_rect().get_center())


## The map opened by its button, unless it is open; the main thread's time for it, ms.
func _open_map() -> float:
	var took := 0.0
	if not _map.is_open():
		_main.hud.show_base(true)
		var started := Time.get_ticks_usec()
		_main.open_system_map()
		took = (Time.get_ticks_usec() - started) / 1000.0
	await _settle_map()
	return took


func _settle_map() -> void:
	await frames(3)
	await _wait(func() -> bool: return not _map.view().is_changing(), FRAMES)


func _leave_map() -> void:
	await _tap(_map.close_button())
	await wait_seconds(_main, 0.3)
	check(not _map.is_open(), "the map closed")


func _players() -> PackedInt32Array:
	var found := PackedInt32Array()
	for i: int in _map.view().targets.size():
		if _map.view().targets[i].kind == RaidTarget.PLAYER:
			found.append(i)
	return found


## The first outpost not cleared yet.
func _open_field() -> int:
	for i: int in _map.view().targets.size():
		if _map.view().targets[i].kind == RaidTarget.OUTPOST and not _map.view().targets[i].cleared:
			return i
	return -1


func _find(target_id: String) -> int:
	for i: int in _map.view().targets.size():
		if _map.view().targets[i].id == target_id:
			return i
	return -1


## The first player tapped on the open map, and their base in; null when it did not come. `shot`: a
## screenshot's name, "" for none.
func _scout_one(shot: String) -> RaidTarget:
	await _until(func() -> bool: return _players().size() == 3, "three players are offered")
	await _settle_map()
	if _players().is_empty():
		return null
	_map.deselect()
	_map.show_whole()
	await frames(3)
	var i := _players()[0]
	var target := _map.view().targets[i]
	await tap_screen(_main, _map.planet_center(i + 1))
	check(_map.selected() == i and _map.is_sheet_open(), "a tap on a player's planet selects %s" % target.name)
	await _until(func() -> bool: return not _map.sheet().is_waiting(), "their base is scouted")
	if _map.sheet().has_failed() or _map.selected() != i:
		return null
	if shot != "":
		check(not _map.sheet().attack_button().disabled and _map.sheet().minimap().drawn() > 0, "the sheet shows it, and Attack")
		await wait_seconds(_main, 1.0)
		await screenshot(shot)
	return target


## An attack begun on the first player offered; whether its battle is on.
func _begin() -> bool:
	await _idle()
	_main.online.find_targets()
	await _open_map()
	if await _scout_one("") == null:
		return false
	await _tap(_map.sheet().attack_button())
	await _until(func() -> bool: return _main.battle != null, "the attack begins")
	return _main.battle != null and _main.battle.mode == BattleView.Mode.PLAYER


## Cards tapped and the field tapped: a few units put down where they may be, and the ability cast.
func _fight_by_taps(view: BattleView) -> void:
	var hud: BattleHud = _main.battle_hud
	var unit := "ranger"
	if view.deploy_unit != unit:
		await _tap(hud.card(unit))
	check(view.deploy_unit == unit and hud.is_card_selected(unit), "a tap on its card selects the %s" % unit)
	var down := 0
	for cell: Vector2i in _open_cells(view, TAPS):
		var at := _main.camera.unproject_position(view.field.cell_to_world(cell, 1))
		var left := view.sim.left_to_deploy(unit)
		await tap_screen(_main, at)
		down += left - view.sim.left_to_deploy(unit)
	check(down == TAPS, "%d taps on the field put %d down" % [TAPS, down])
	await _tap(hud.ability_card(ABILITY))
	check(view.cast_ability == ABILITY, "a tap on its card selects the ability")
	var middle := _main.get_viewport().get_visible_rect().size * Vector2(0.5, 0.4)
	await tap_screen(_main, middle)
	check(view.sim.left_to_use(ABILITY) == 0, "and one on the field casts it")


## `count` cells a unit may stand on, apart from each other and clear of the HUD on the screen.
func _open_cells(view: BattleView, count: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var screen := _main.get_viewport().get_visible_rect()
	var clear := Rect2(screen.position + Vector2(230, 110), screen.size - Vector2(460, 300))
	for x: int in range(0, _main.catalog.grid_size.x, 2):
		for y: int in range(0, _main.catalog.grid_size.y, 2):
			var cell := Vector2i(x, y)
			if cells.size() < count and view.sim.is_deploy_cell(cell) \
					and clear.has_point(_main.camera.unproject_position(view.field.cell_to_world(cell, 1))):
				cells.append(cell)
	return cells


## `count` units put down at the field's edge, or all there are, a type after another.
func _deploy(count: int) -> void:
	var view: BattleView = _main.battle
	var down := 0
	for unit: String in view.units_brought():
		while view.sim.left_to_deploy(unit) > 0 and down < count:
			if view.deploy(unit, Vector2i(down % _main.catalog.grid_size.x, 0)) != "":
				break
			down += 1
	await frames(2)
	check(down == count or Array(view.units_brought()).all(func(unit: String) -> bool: return view.sim.left_to_deploy(unit) == 0),
		"%d units are down" % down)


## The rest of the battle fought by a script, from this tick on.
func _script(style: String) -> void:
	var view: BattleView = _main.battle
	var attack: Array[Dictionary] = []
	for command: Dictionary in ScriptedAttack.commands(_main.catalog, view.battle_setup, style, ATTACK_SEED):
		if int(command["tick"]) > view.sim.tick:
			attack.append(command)
	view.script_commands(attack)


func _to_result() -> void:
	_main.battle.speed = 2
	_main.battle.frame_step = FRAME_STEP
	while not _main.battle_hud.is_result_open():
		await frames(1)


## The battle given up, by End and its confirmation.
func _end_battle() -> void:
	await _tap(_main.battle_hud.end_button())
	await _tap(_main.battle_hud.confirm_end_button())
	await _until(func() -> bool: return _main.battle_hud.is_result_open(), "ended by End")


func _snapshot() -> Dictionary:
	var state := _main.state
	return {"army": state.army.duplicate(), "stock": state.ability_stock.duplicate(), "resources": state.resources.duplicate(),
		"raids": state.raids.size(), "sector": state.sector.to_dict(), "seq": state.online_seq}


## The base after an attack: `before` less the units and abilities spent, and what came home up to its
## storage; one event on.
func _check_base(before: Dictionary, deployed: Dictionary, used: Dictionary, outcome: Dictionary) -> void:
	var state := _main.state
	var spent := true
	for unit: String in state.army:
		spent = spent and state.army[unit] == before["army"][unit] - int(deployed.get(unit, 0))
	for ability: String in state.ability_stock:
		spent = spent and state.ability_stock[ability] == before["stock"][ability] - int(used.get(ability, 0))
	check(spent, "the base has spent just the units and abilities used")
	var home := OnlineText.banked(_main.catalog, outcome)
	var gained := PackedStringArray()
	var exact := true
	for res: String in _main.catalog.resources:
		var wanted := mini(int(before["resources"][res]) + home[res], state.capacity(res))
		exact = exact and state.resources[res] == wanted
		gained.append("%s %+d (of %d)" % [res, state.resources[res] - int(before["resources"][res]), home[res]])
	check(exact and state.online_seq == int(before["seq"]) + 1, "and gained the loot and the bonus, once: %s" % ", ".join(gained))


## Whether the result's chips read `loot`.
func _shown_loot(loot: Dictionary) -> bool:
	var lines := _main.battle_hud.result_lines()
	for res: String in _main.catalog.resources:
		if not lines.has("+" + Format.short(int(loot.get(res, 0)))):
			return false
	return true


## Where the result's panel, its lines and Return lie.
func _places(hud: BattleHud) -> Array[Rect2]:
	var places: Array[Rect2] = [hud.result_panel().get_global_rect(), hud.return_button().get_global_rect()]
	for line: Node in hud.result_content().get_children():
		places.append((line as Control).get_global_rect())
	return places


func _text_fits(button: Button) -> bool:
	return button.get_minimum_size().x <= button.size.x


## Whether the top bar's meter for `res` says the base's amount.
func _meter_reads(res: String) -> bool:
	for node: Node in _main.hud.resource_panel(res).find_children("*", "Label", true, false):
		if (node as Label).text.begins_with(Format.short(_main.state.resources[res])) \
				or (node as Label).text.begins_with(Format.amount(_main.state.resources[res])):
			return true
	return false
