extends HarnessScenario
## An attack on another player's base with no screen (docs/reference/online.md, **An attack**),
## headless, on the fake with its simulated players: the template base with an army is brought in step
## with the server (its new base tied to the account the last one had), players of its level are
## offered, one is scouted, attacked, fought on the setup the server froze by a scripted attack run
## through the sim, and submitted. The base gains the spoils and spends the units, its copy on the
## server is the same base, the defender's lost what was taken, the log has its row, and the battle
## fetched back gives the same hash.
##
## Then three times again under heavy faults, each raid settling at most once; and once with the client
## killed in mid-battle and made anew on the same files, which submits what had been fought. At the end
## the costs of the server's calls on two template bases, on a host of the scenario's own.

const FRAMES := 3000
const ARMY := {"ranger": 100, "brawler": 40, "jet_trooper": 20, "hover_tank": 5, "gunship": 2}
## The longest a pause may take the main thread, on the Mac: a tenth of what it may on a phone.
const PAUSE_MS := 20.0
## When the raids begin, whatever the day of the run.
const FROM := 2_000_000_000
const HEAVY := "seed=11,latency=0-30,fail=150,lose=150"

var _ticket: Dictionary
var _scouted: Dictionary
var _failed: String
var _outcome: Dictionary
var _settled: int = 0
var _replay: Dictionary


func run(main: MainScript) -> void:
	_listen(main)
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	var account := main.state.online_account
	# The harness's device is the same in every run; at the same time too, so are the players offered.
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	check(main.state.online_account == account, "the template base is tied to the same account")
	await _in_step(main, "the template base is taken in place of the last")
	check(main.online.player["cc"] == main.state.cc_level(), "the player's card is at Command Center %d" % main.state.cc_level())

	say("-- a raid")
	await _raid(main, true)

	say("-- raids under heavy faults: %s" % HEAVY)
	_fake(main).faults = FaultPlan.parse(HEAVY)
	var settled := 0
	for i: int in 3:
		advance(1000)
		settled += 1 if await _raid(main, false) else 0
	_fake(main).faults = FaultPlan.new()
	main.online.wake()
	await _in_step(main, "in step again once the faults are over (%d of 3 raids settled)" % settled)

	say("-- the client killed in mid-battle")
	advance(1000)
	await _begin(main)
	if _ticket.is_empty():
		return
	var id: String = _ticket["attack_id"]
	var deployed := 30
	for command: Dictionary in _fight(main).get("commands", []).slice(0, deployed):
		main.online.note_attack_command(command)
	await wait_seconds(main, OnlineClient.JOURNAL_MSEC / 1000.0 + 0.1)
	var before := main.state.army.duplicate()
	main.placement.command_applied.disconnect(main.online.note_command)
	main.remove_child(main.online)
	main.online.free()
	_outcome = {}
	main.start_online(main._make_backend())
	_listen(main)
	await _until(main, func() -> bool: return not _outcome.is_empty(), "the client made anew submits it")
	check(_outcome.get("attack_id") == id and _outcome["cut_short"] and _outcome["state"] == AttackRules.SETTLED,
		"the same attack, cut short and settled")
	var spent := 0
	for unit: String in before:
		spent += before[unit] - main.state.army[unit]
	check(spent == deployed, "the %d units it had deployed are spent (%d)" % [deployed, spent])
	await _in_step(main, "and the two bases are one")
	check(main.online.stopped == "", "the sync never stopped")

	_costs(main)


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
	main.online.replay_ready.connect(func(replay: Dictionary) -> void: _replay = replay)
	main.online.sync_stopped.connect(func(reason: String) -> void: check(false, "the sync stopped: " + reason))


func _fake(main: MainScript) -> LocalBackend:
	return main.online.backend()


func _stored(main: MainScript, collection: String, key: String, user: String) -> Dictionary:
	return _fake(main)._host.storage.find(collection, key, user).get("value", {})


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
	var copy := BaseState.from_dict(main.catalog, _stored(main, "base", account, account))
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


## A raid from the offer to its settlement; whether it settled. `sure`: nothing may go wrong.
func _raid(main: MainScript, sure: bool) -> bool:
	await _begin(main, sure)
	if _ticket.is_empty():
		check(not sure, "no attack begun: " + _failed)
		return false
	var target: String = _ticket["user_id"]
	if sure:
		check(main.online.targets.size() == int(main.catalog.online["matchmaking"]["targets"]), "%d players offered: %s" % [
			main.online.targets.size(), ", ".join(main.online.targets.map(func(card: Dictionary) -> String:
				return "%s (CC %d, %d)" % [card["name"], card["cc"], card["points"]]))])
		var shown: Array = _scouted["defender"]["buildings"]
		var frozen: Array = _ticket["setup"]["defender"]["buildings"]
		check(shown.size() < frozen.size() and not shown.any(func(entry: Dictionary) -> bool: return main.catalog.is_hidden(entry["type"])),
			"%d of its %d buildings are shown, none hidden" % [shown.size(), frozen.size()])
	var result := _fight(main)
	for command: Dictionary in result["commands"]:
		main.online.note_attack_command(command)
	advance(result["ticks"] / BattleSim.TICKS_PER_SECOND)
	var held := main.state.resources.duplicate()
	var army := main.state.army.duplicate()
	var seq := main.state.online_seq
	var theirs: Dictionary = _stored(main, "base", target, target)
	var settled := _settled
	main.online.submit_attack(result)
	var over := func() -> bool:
		if _settled == settled and not main.online._busy:
			main.online.wake()
		return _settled > settled
	await _until(main, over, "the attack settles")
	if _settled == settled:
		return false
	say("%d stars, %d %%, loot %s, bonus %s, %+d points" % [_outcome["stars"], _outcome["destruction"], _outcome["loot"],
		_outcome["bonus"], _outcome["points"]])
	check(_settled == settled + 1 and main.state.online_seq == seq + 1, "once, as event %d" % main.state.online_seq)
	check(not _outcome["corrected"] and _outcome["loot"] == result["loot"] and _outcome["stars"] == result["stars"],
		"with what the battle showed")
	var spent := true
	for unit: String in army:
		spent = spent and army[unit] - main.state.army[unit] == int(result["deployed"].get(unit, 0))
	check(spent, "the units deployed are spent")
	for res: String in main.catalog.resources:
		var gained := main.state.resources[res] - int(held[res])
		check(gained >= mini(int(_outcome["loot"][res]) + int(_outcome["bonus"][res]), main.state.capacity(res) - int(held[res])),
			"%s: %+d" % [res, gained])
	await _until(main, func() -> bool: return not main.online._busy, "the client is done")
	if not sure:
		return true
	await _in_step(main, "the bases agree")
	var robbed := BaseState.from_dict(main.catalog, theirs)
	robbed.advance_to(now())
	var left: Dictionary = _stored(main, "base", target, target)["resources"]
	var lost := true
	for res: String in main.catalog.resources:
		lost = lost and left[res] == robbed.resources[res] - int(result["loot"][res])
	check(lost, "the defender lost what was taken")
	check(main.online.battle_log.size() == 1 and main.online.battle_log[0]["attack_id"] == _ticket["attack_id"], "the log has its row")
	main.online.fetch_replay(_ticket["attack_id"])
	await _until(main, func() -> bool: return not _replay.is_empty(), "the battle is fetched back")
	var again := BattleVerify.run(main.catalog, _replay["setup"], _replay["result"])
	check(again["matches"] and again["result"]["hash"] == result["hash"], "and gives the same hash, %d" % result["hash"])
	return true


## What the server's calls cost with two maxed bases: each through the host's door, on this thread, the
## best of a few.
func _costs(main: MainScript) -> void:
	say("-- costs, on two template bases")
	var catalog := main.catalog
	var host := OnlineHost.new("the scenario's secret")
	var rpcs := OnlineRpcs.new(host, catalog)
	var tokens: Array[String] = []
	var users: Array[String] = []
	var saves: Array[Dictionary] = []
	var stamp := main.battle_rules
	for i: int in 2:
		var session := BackendResult.parse(host.answer(JSON.stringify({"call": "authenticate",
			"args": {"device_id": "a-device-numbered-%d" % i, "create": true}}), now())).payload
		tokens.append(session["token"])
		users.append(session["user_id"])
		var state := BaseState.from_dict(catalog, TemplateBase.build(catalog, catalog.grid_size, now()))
		for unit: String in ARMY:
			state.army[unit] = ARMY[unit]
			state.unit_levels[unit] = catalog.unit_max_level(unit)
		state.apply({"op": "link", "account": users[i], "seq": 0}, now())
		saves.append(state.to_dict())
	var asked := [0]
	var ask := func(i: int, id: String, body: Dictionary, what: String) -> Dictionary:
		asked[0] += 1
		body["request_id"] = "r%d" % asked[0]
		var text := JSON.stringify({"token": tokens[i], "call": "rpc", "args": {"id": id, "payload": body}})
		var started := Time.get_ticks_usec()
		var answer := host.answer(text, now())
		var spent := Time.get_ticks_usec() - started
		var result := BackendResult.parse(answer)
		if what != "":
			say("%s: %.1f ms, %d bytes sent, %d back" % [what, spent / 1000.0, text.to_utf8_buffer().size(), answer.to_utf8_buffer().size()])
			check(result.ok and text.to_utf8_buffer().size() < Backend.MAX_HTTP_BYTES / 2, "%s is well within the limit" % what)
		return result.payload
	for i: int in [1, 0, 0]:
		ask.call(i, "base_sync", {"battle_rules": stamp, "device": "device %d" % i, "account": users[i], "seq": 0, "rev": -1,
			"starting": true, "take_over": false, "base": saves[i]}, "base_sync" if i == 0 else "")
	var guard: Dictionary = host.storage.find("guard", users[1], users[1])["value"].merged({"shield_until": 0, "last_seen": 0}, true)
	host.storage.put("guard", users[1], users[1], guard, 0, 0, "", now())
	host.storage.put("offers", users[0], users[0], {"user_id": users[0], "offered_at": now(), "attacked_at": 0, "fought": false,
		"targets": [users[1]]}, 0, 0, "", now())
	_ticket = ask.call(0, "attack_begin", {"battle_rules": stamp, "user_id": users[1]}, "attack_begin")
	var started := Time.get_ticks_usec()
	var result := _fight(main)
	say("the battle itself: %.0f ms for %d ticks" % [(Time.get_ticks_usec() - started) / 1000.0, result["ticks"]])
	var claimed := result.duplicate()
	claimed.erase("commands")
	ask.call(0, "attack_submit", {"attack_id": _ticket["attack_id"], "commands": result["commands"], "claimed": claimed}, "attack_submit")
	check(rpcs != null, "two maxed bases were served")
	started = Time.get_ticks_usec()
	main.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var took := (Time.get_ticks_usec() - started) / 1000.0
	main.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(took < PAUSE_MS, "a pause takes the main thread %.1f ms, the save and all" % took)
	_fake(main)._host.changed = true
	started = Time.get_ticks_usec()
	LocalBackend.write_file(main.save_path.get_base_dir().path_join("costs.json"), _fake(main)._host)
	say("the fake's file of %d players and %d battles, written with each change on the worker: %.1f ms" % [
		_fake(main)._host.storage.all("player").size(), _fake(main)._host.storage.all("attacks").size(),
		(Time.get_ticks_usec() - started) / 1000.0])
	started = Time.get_ticks_usec()
	var save := main.state.to_dict()
	save.erase("raids")
	var text := JSON.stringify(save)
	say("the client's part of a sync, on the main thread: %.1f ms for %d bytes" % [(Time.get_ticks_usec() - started) / 1000.0, text.length()])
	started = Time.get_ticks_usec()
	BattleSim.rules_stamp(catalog)
	say("the rules' stamp, once a run: %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
