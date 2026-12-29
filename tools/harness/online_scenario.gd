class_name OnlineScenario
extends HarnessScenario
## What the scenarios of the online game share (docs/reference/online.md): the client's news kept as it
## comes, waiting for it, the base brought in step, and a raid begun and fought with no screen. On
## whatever backend the run has: the server's side is read from its file (stored).

## The longest anything is waited for, in frames.
const FRAMES := 3000
## How often something is asked for until it is so (_ask_until), and how long a simulated player waits at the most to ask to join.
const ASKED_MOST := 40
const ASKING_WAITS := 900
const ARMY := {"ranger": 100, "brawler": 40, "jet_trooper": 20, "hover_tank": 5, "gunship": 2}

var _ticket: Dictionary
var _scouted: Dictionary
var _failed: String
var _outcome: Dictionary
var _settled: int = 0
var _replay: Dictionary
## The last thing refused of what was asked of an alliance, and all the client was told of others' doings.
var _refused: String = ""
var _news: Array = []


## The scenario in the place of the game, which would open its own battle on the attack.
func _listen(main: MainScript) -> void:
	main.online.attack_ready.disconnect(main._on_attack_ready)
	main.online.attack_failed.disconnect(main._on_attack_failed)
	main.online.attack_settled.disconnect(main._on_attack_settled)
	main.online.attack_ready.connect(func(ticket: Dictionary) -> void: _ticket = ticket)
	main.online.attack_failed.connect(func(reason: String) -> void: _failed = reason)
	main.online.attack_settled.connect(func(outcome: Dictionary) -> void:
		_outcome = outcome
		_settled += 1)
	main.online.alliance_failed.connect(func(action: String, reason: String) -> void: _refused = "%s: %s" % [action, reason])
	main.online.noticed.connect(func(notices: Array) -> void:
		_news.append_array(notices.map(func(notice: Dictionary) -> String: return notice["subject"])))
	main.online.replay_ready.connect(func(replay: Dictionary) -> void: _replay = replay)
	main.online.sync_stopped.connect(func(reason: String) -> void: check(false, "the sync stopped: " + reason))


func _until(main: MainScript, done: Callable, what: String) -> void:
	for i: int in FRAMES:
		if done.call():
			break
		await frames(1)
	check(done.call(), what)


## Waits for the server's copy of the base to be the base there is.
func _in_step(main: MainScript, what: String) -> void:
	main.online.mark_changed()
	main.online.wake()
	await _until(main, func() -> bool:
		if main.online._busy or main.online._dirty:
			main.online.wake()
			return false
		return true, what)
	var account := main.state.online_account
	var copy := BaseState.from_dict(main.catalog, stored(main, "base", account, account))
	copy.advance_to(now())
	var mine := main.state.to_dict()
	mine["raids"] = []
	check(JSON.stringify(copy.to_dict()) == JSON.stringify(mine), "the server's copy is the same base, at event %d" % copy.online_seq)


## The army in the Hangars and room in the stores, then a target, looked at first when `scout`, and its
## setup in _ticket ({} for none).
func _begin(main: MainScript, scout: bool = false) -> void:
	for unit: String in main.state.army:
		main.state.army[unit] = ARMY.get(unit, 0)
		main.state.unit_levels[unit] = main.catalog.unit_max_level(unit)
	for res: String in main.catalog.resources:
		main.state.resources[res] = main.state.capacity(res) / 2
	main.online.mark_changed()
	_ticket = {}
	_failed = ""
	main.online.find_targets()
	await _until(main, func() -> bool: return not main.online._busy, "the server was asked for players")
	if main.online.targets.is_empty():
		_failed = "no targets"
		return
	_scouted = {}
	if scout:
		var target: String = main.online.targets[0]["user_id"]
		main.online.scout(target)
		await _until(main, func() -> bool: return not main.online.scouted_base(target).is_empty(), "one is scouted")
		_scouted = main.online.scouted_base(target)
	main.online.begin_attack(main.online.targets[0]["user_id"])
	await _until(main, func() -> bool: return not _ticket.is_empty() or _failed != "", "an answer to the attack (%s)" % _failed)


func _fight(main: MainScript) -> Dictionary:
	var setup: Dictionary = _ticket["setup"].duplicate(true)
	setup["commands"] = ScriptedAttack.commands(main.catalog, setup, "waves", 3)
	return BattleSim.run(main.catalog, setup)


## Fights the battle of _ticket by the script and submits it: its outcome in _outcome.
func _fight_out(main: MainScript) -> void:
	var result := _fight(main)
	for command: Dictionary in result["commands"]:
		main.online.note_attack_command(command)
	advance(result["ticks"] / BattleSim.TICKS_PER_SECOND)
	_outcome = {}
	main.online.submit_attack(result)
	await _until(main, func() -> bool: return not _outcome.is_empty(), "the attack settles")
	say("%d stars, loot %s, %+d points" % [_outcome.get("stars", 0), _outcome.get("loot", {}), _outcome.get("points", 0)])


## Asks for something until it is so: under faults an answer may be lost for good.
func _ask_until(main: MainScript, ask: Callable, done: Callable, what: String) -> void:
	for i: int in ASKED_MOST:
		if done.call():
			break
		if main.online.is_online():
			ask.call()
		else:
			main.online.wake()
		await frames(1)
		for frame: int in FRAMES:
			if not main.online._busy:
				break
			await frames(1)
	check(done.call(), what)


## Syncs, one begun after now at the least, and all they lead to, until `done`.
func _sync_until(main: MainScript, done: Callable, what: String) -> void:
	main.online.mark_changed()
	await _ask_until(main, func() -> void:
		main.online.wake(), func() -> bool: return main.online.is_online() and not main.online._dirty and not main.online.wars.is_behind(), "in touch")
	await _ask_until(main, func() -> void:
		main.online.mark_changed()
		main.online.wake(), done, what)


## Founds the closed alliance `name` and takes in simulated players who ask, until it has `count` members. An alliance's id
## follows from the request that founds it, and everything simulated players do in its wars from that id, so the requests are named
## anew here: the client's own names are random, and every run would be another.
func _fill_alliance(main: MainScript, name: String, count: int, emblem: Dictionary) -> void:
	for res: String in main.catalog.resources:
		main.state.resources[res] = main.state.capacity(res) / 2
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	main.online._run_id = "founds-" + name
	main.online._requests = 0
	await _ask_until(main, func() -> void: main.online.found_alliance(name, "Active every day. War every weekend!", false, emblem),
		func() -> bool: return main.online.alliance.get("role", -1) == AllianceRules.LEADER, "%s is founded" % name)
	var id: String = main.online.alliance.get("alliance_id", "")
	var members := func() -> int: return (main.online.alliance_seen(id).get("roster", []) as Array).size()
	for i: int in 30:
		if members.call() >= count:
			break
		advance(ASKING_WAITS)
		await _sync_until(main, func() -> bool: return true, "a while later")
		main.online.show_alliance(id)
		await _until(main, func() -> bool: return not main.online._busy, "the alliance is looked at")
		var asking: Array = main.online.alliance_seen(id).get("asking", [])
		if not asking.is_empty():
			main.online.accept_member(asking[0]["user_id"])
			await _until(main, func() -> bool: return not main.online._busy, "one is answered")
			main.online.show_alliance(id)
			await _until(main, func() -> bool: return not main.online._busy, "and looked at")
	check(members.call() == count, "with %d members" % members.call())


## Reads the league's board, on which this player and `other` are alone, each with the points the server has for them.
func _on_the_board(main: MainScript, other: String) -> void:
	var heard := [false]
	var hear := func() -> void: heard[0] = true
	main.online.board_changed.connect(hear)
	main.online.refresh_board()
	await _until(main, func() -> bool: return heard[0], "the league's board is read")
	main.online.board_changed.disconnect(hear)
	var top: Array = main.online.board["top"]
	check(top.size() == 2 and top.all(func(place: Dictionary) -> bool:
		return place["points"] == stored(main, "player", place["user_id"], place["user_id"])["points"]), "both as the server has them: %s" % [
			top.map(func(place: Dictionary) -> String: return "%d. %s %d" % [place["rank"], place["name"], place["points"]])])
	check(top.any(func(place: Dictionary) -> bool: return place["user_id"] == other) and top.has(main.online.board["me"]), "the other and this one")


## The client gone with nothing said, as when the game is killed; its files stay.
func _kill_client(main: MainScript) -> void:
	main.placement.command_applied.disconnect(main.online.note_command)
	main.remove_child(main.online)
	main.online.free()


## A client made on the files there are, as at a start.
func _start_client(main: MainScript) -> void:
	main.start_online(main._make_backend())
	_listen(main)


# --- Pairs ---------------------------------------------------------------------------

## Both of a pair on their template bases, in step with the server and past a new player's shield: the
## other's user id.
func _meet(main: MainScript) -> String:
	_listen(main)
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	tell_other("ready", {"user_id": main.state.online_account})
	var other: String = (await hear_other("ready"))["user_id"]
	check(other != main.state.online_account, "the other is somebody else")
	if harness.role == "a":
		advance(int(main.catalog.online["shield"]["new_player_seconds"]))
		tell_other("unshielded")
	else:
		await hear_other("unshielded")
	return other


## The client falls silent, its game put away, until _wake_client: past seen_seconds its player can be
## attacked.
func _rest_client(main: MainScript) -> void:
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	main.online.set_process(false)


func _wake_client(main: MainScript) -> void:
	main.online.set_process(true)
	main.online.wake()


## Lets the time pass after which a player who has fallen silent can be attacked.
func _pass_unseen(main: MainScript) -> void:
	advance(int(main.catalog.online["matchmaking"]["seen_seconds"]))


## Asks for players and says who are offered.
func _offered(main: MainScript) -> Array:
	# Nobody offered and nothing heard look the same but for the signal.
	var answers := [0]
	var count := func() -> void: answers[0] += 1
	main.online.targets_changed.connect(count)
	main.online.find_targets()
	await _until(main, func() -> bool: return not main.online._busy, "the server was asked for players")
	main.online.targets_changed.disconnect(count)
	check(answers[0] == 1 and main.online.is_online(), "and has answered")
	return main.online.targets.map(func(card: Dictionary) -> String: return card["user_id"])


## Takes the loss of a raid in at the next sync: `raid` is what the raider told of it.
func _suffer(main: MainScript, raid: Dictionary, what: String) -> void:
	main.state.advance_to(now())
	var held := main.state.resources.duplicate()
	var seq := main.state.online_seq
	await _in_step(main, what)
	check(main.state.online_seq == seq + 1, "the loss came as event %d" % main.state.online_seq)
	var lost := {}
	for res: String in main.catalog.resources:
		lost[res] = int(held[res]) - main.state.resources[res]
	check(JSON.stringify(lost) == JSON.stringify(raid["loot"]), "and took what the raider took: %s" % lost)
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	main.online.refresh_log()
	await _until(main, func() -> bool: return not main.online._busy, "the log is read")
	var row: Dictionary = main.online.battle_log[0] if not main.online.battle_log.is_empty() else {}
	check(row.get("side") == "defense" and row.get("attack_id") == raid["attack_id"] and row["points"] == -int(raid["points"]),
		"the log has the defense")


## A battle fetched back and run again: its hash.
func _replayed(main: MainScript, attack_id: String) -> int:
	_replay = {}
	main.online.fetch_replay(attack_id)
	await _until(main, func() -> bool: return not _replay.is_empty(), "the battle is fetched back")
	var again := BattleVerify.run(main.catalog, _replay["setup"], _replay["result"])
	check(again["matches"], "and runs again to the same end")
	return again["result"]["hash"]
