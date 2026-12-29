extends OnlineScenario
## A war between alliances with no screen (docs/reference/online.md, **Wars**), headless on the fake among its simulated
## players: the client's part alone. Run it a second time with --backend-faults seed=4,fail=120,lose=120.
##
## The player leads an alliance of five with four simulated members. A search for five a side is answered by a simulated
## alliance; an enemy is scouted while both prepare, and cannot be attacked yet, and again once the battle has begun. Two attacks
## are fought by a script and settled, the war following each; a third is refused. Then the day passes by beats: the score moves,
## the player's own base is attacked, and that battle is fetched and ends on its hash. The war ends, its bonus comes into the base once,
## the client made anew included, and the next search begins and is ended.

const FROM := 2_000_000_000
## When the search begins, however long the alliance took to fill: whom it meets and what they do follows from it.
const SEARCHED := FROM + 220_000
const SIZE := 5
const ANSWERED := 120
const EMBLEM := {"shape": 3, "color": 2}

var _main: MainScript
var _wars: Array = []
var _paid: Array = []


func run(main: MainScript) -> void:
	_main = main
	var faults: FaultPlan = main.faults if harness.faults_given else FaultPlan.new()
	set_faults(main, FaultPlan.new())
	_listen(main)
	_hear()
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	set_faults(main, faults)
	var is_clean := faults.fail_per_mille == 0 and faults.lose_per_mille == 0
	await _fill_alliance(main, "The Night Foxes", SIZE, EMBLEM)
	await _finds_one(is_clean)
	await _prepares(is_clean)
	await _attacks(is_clean)
	await _the_day()
	await _ends()
	await _the_next()
	set_faults(main, FaultPlan.new())
	await _ask_until(main, main.online.wake, func() -> bool: return main.online.is_online(), "in touch at the end")
	await _in_step(main, "in step at the end")


## What the war's part of the client says, and what it pays.
func _hear() -> void:
	_main.online.wars.done.connect(func(action: String) -> void: _wars.append(action))
	_main.online.wars.failed.connect(func(action: String, reason: String) -> void: _wars.append("%s: %s" % [action, reason]))
	_main.online.base_events.connect(func(events: Array) -> void:
		_paid.append_array(events.filter(func(event: Dictionary) -> bool: return event["op"] == "war_reward")))


func _phase() -> String:
	return _main.online.wars.state().get("phase", "")


func _war() -> Dictionary:
	return _main.online.wars.state().get("war", {})


func _finds_one(is_clean: bool) -> void:
	say("-- the search")
	advance(SEARCHED - now())
	await _sync_until(_main, func() -> bool: return _phase() == WarRules.NONE, "no war yet")
	if is_clean:
		_wars.clear()
		_main.online.wars.start(SIZE * 2)
		await _until(_main, func() -> bool: return not _wars.is_empty(), "too few for one of ten")
		check(_wars == ["start: " + WarRules.ERR_TOO_FEW], str(_wars))
	await _ask_until(_main, func() -> void: _main.online.wars.start(SIZE), func() -> bool: return _phase() == WarRules.SEARCHING, "searching")
	check(int(_main.online.wars.state()["size"]) == SIZE and _war().is_empty(), "for %d a side" % SIZE)
	advance(ANSWERED)
	await _sync_until(_main, func() -> bool: return _phase() == WarRules.PREP, "and matched")
	var war := _war()
	for side: String in ["mine", "theirs"]:
		say("%s: %s" % [war[side]["name"], war[side]["roster"].map(func(base: Dictionary) -> String: return "%s CC %d" % [base["name"], base["cc"]])])
		check((war[side]["roster"] as Array).size() == SIZE, "%d of them" % SIZE)
	check(war["in_war"] and war["attacks_left"] == 2 and war["defenses"] == [], "the player is in it, with two attacks")


func _foe(place: int) -> String:
	return _war()["theirs"]["roster"][place]["user_id"]


## Scouts an enemy: their base as shown.
func _scout(place: int) -> Dictionary:
	var foe := _foe(place)
	_main.online._scouted.erase(foe)
	await _ask_until(_main, func() -> void: _main.online.scout(foe, "", _war()["war_id"]),
		func() -> bool: return not _main.online.scouted_base(foe).is_empty(), "%s is scouted" % _war()["theirs"]["roster"][place]["name"])
	var shown: Dictionary = _main.online.scouted_base(foe).get("defender", {})
	check((shown["resources"] as Dictionary).values().all(func(held: int) -> bool: return held == 0) and not shown.has("garrison"),
		"with nothing to take, and nothing said of who defends it")
	return shown


func _prepares(is_clean: bool) -> void:
	say("-- preparing")
	await _scout(SIZE - 1)
	if is_clean:
		await _ready_army()
		check(await _tries(SIZE - 1) == WarRules.ERR_NOT_BEGUN, "not to be attacked yet")
	if not is_clean:
		advance(int(_war()["battle_at"]) - now())
		await _sync_until(_main, func() -> bool: return _phase() == WarRules.BATTLE, "the battle begins")
		return
	# The read as the time is up fails, with every try of it, and the game reads again by itself.
	var plan: FaultPlan = _main.online.backend().get("faults")
	await _until(_main, func() -> bool: return not _main.online._busy, "the client is done")
	for i: int in OnlineClient.TRIES:
		plan.next.append(FaultPlan.Outcome.FAIL)
	_wars.clear()
	advance(int(_war()["battle_at"]) - now())
	await _until(_main, func() -> bool: return not _wars.is_empty() or _phase() == WarRules.BATTLE, "the war is read as its time is up")
	check(_phase() == WarRules.PREP and _wars.size() == 1 and (_wars[0] as String).begins_with("get: "), "and not heard: %s" % str(_wars))
	for second: int in AllianceLink.PHASE_READS:
		if _phase() == WarRules.BATTLE:
			break
		advance(1)
		await wait_seconds(_main, 1.1)
	check(_phase() == WarRules.BATTLE, "the battle begins, read again without a beat")


func _ready_army() -> void:
	for unit: String in _main.state.army:
		_main.state.army[unit] = ARMY.get(unit, 0)
		_main.state.unit_levels[unit] = _main.catalog.unit_max_level(unit)
	await _sync_until(_main, func() -> bool: return _main.online.is_online() and not _main.online._dirty, "the army is there")


## Begins an attack on an enemy: why not, "" for one begun, its setup in _ticket.
func _tries(place: int) -> String:
	_ticket = {}
	_failed = ""
	_main.online.begin_attack(_foe(place), "", _war()["war_id"])
	await _until(_main, func() -> bool: return not _ticket.is_empty() or _failed != "", "an answer (%s)" % _failed)
	return _failed


func _attacks(is_clean: bool) -> void:
	say("-- attacking")
	for place: int in range(SIZE - 1, -1, -1):
		if int(_war()["attacks_left"]) == 0:
			break
		await _scout(place)
		await _ready_army()
		var stars := int(_war()["mine"]["stars"])
		var why := await _tries(place)
		if why != "":
			# A beginning that nobody heard of has used an attack all the same.
			check(not is_clean, "it begins: " + why)
			await _sync_until(_main, func() -> bool: return _main.online.is_online() and not _main.online.wars.is_behind(), "the war is read again")
			continue
		check(_ticket["war"] == _war()["war_id"] and _ticket["setup"]["defender"].has("buildings"), "on the frozen base")
		await _fight_out(_main)
		check(_outcome.get("war", {}).get("war_id") == _war()["war_id"] and int(_outcome["points"]) == 0, "a war's: %s" % _outcome.get("war"))
		await _sync_until(_main, func() -> bool: return _war()["theirs"]["roster"][place]["hit"], "and the war has it")
		check(int(_war()["mine"]["stars"]) >= stars + int(_outcome["war"]["gained"]), "with its stars: %d, after %d" % [_war()["mine"]["stars"], stars])
		if is_clean and int(_war()["attacks_left"]) == 1:
			await _ready_army()
			check(await _tries(place) == WarRules.ERR_ATTACKED, "not the same base again")
	await _sync_until(_main, func() -> bool: return int(_war()["attacks_left"]) == 0, "both attacks used")
	await _ready_army()
	check(await _tries(0) == WarRules.ERR_NONE_LEFT or not is_clean and _failed != "", "no third: " + _failed)


## The day by the hour: what simulated players do falls as it passes.
func _the_day() -> void:
	say("-- the day")
	var score := [int(_war()["mine"]["stars"]), int(_war()["theirs"]["stars"])]
	var moves := 0
	while now() + 3600 < int(_war()["ends_at"]):
		advance(3600)
		await _sync_until(_main, func() -> bool: return _main.online.is_online() and not _main.online._dirty and not _main.online.wars.is_behind(), "an hour on")
		var is_now := [int(_war()["mine"]["stars"]), int(_war()["theirs"]["stars"])]
		check(is_now[0] >= score[0] and is_now[1] >= score[1], "the score stands at %s" % str(is_now))
		if is_now != score:
			moves += 1
		score = is_now
	check(moves > 0, "it moved %d times" % moves)
	await _sync_until(_main, func() -> bool: return not (_war()["defenses"] as Array).is_empty(), "the player's base was attacked")
	for defense: Dictionary in _war()["defenses"]:
		var kept := await _replayed(_main, defense["attack_id"])
		check(kept == int(_replay["result"]["hash"]) and int(_replay["result"]["stars"]) == int(defense["stars"]),
			"by %s: %d stars, %d%%, seen again" % [defense["name"], defense["stars"], defense["destruction"]])


func _ends() -> void:
	say("-- the end")
	for res: String in _main.catalog.resources:
		_main.state.resources[res] = _main.state.capacity(res) / 2
	await _ready_army()
	_paid.clear()
	advance(int(_war()["ends_at"]) - now())
	await _sync_until(_main, func() -> bool: return _phase() == WarRules.ENDED, "it ends")
	var war := _war()
	say("%s: %d stars and %d%% against %d and %d%%, reward %s" % [war["result"], war["mine"]["stars"], war["mine"]["destruction"], war["theirs"]["stars"],
		war["theirs"]["destruction"], war["reward"]])
	var by_score := signi((int(war["mine"]["stars"]) - int(war["theirs"]["stars"])) * 100_000 + int(war["mine"]["destruction"]) - int(war["theirs"]["destruction"]))
	check(war["result"] == [WarRules.LOST, WarRules.DRAWN, WarRules.WON][by_score + 1], "as the score says")
	var is_paid := not (war["reward"] as Dictionary).values().all(func(amount: int) -> bool: return amount == 0)
	await _sync_until(_main, func() -> bool: return _paid.size() == int(is_paid), "the bonus came")
	if is_paid:
		check(_paid[0]["war_id"] == war["war_id"] and JSON.stringify(_paid[0]["reward"]) == JSON.stringify(war["reward"]), "as the war says")
	_kill_client(_main)
	_start_client(_main)
	_hear()
	await _ask_until(_main, _main.online.wake, func() -> bool: return _main.online.is_online() and _phase() == WarRules.ENDED, "the client made anew")
	await _sync_until(_main, func() -> bool: return not _main.online._dirty, "and in touch")
	check(_paid.size() == int(is_paid), "and it is not paid again")


func _the_next() -> void:
	say("-- the next")
	await _ask_until(_main, func() -> void: _main.online.wars.start(SIZE), func() -> bool: return _phase() == WarRules.SEARCHING, "another search")
	await _ask_until(_main, _main.online.wars.cancel, func() -> bool: return _phase() == WarRules.ENDED, "ended, the last war stands again")
	var record: Dictionary = _main.online.wars.state()["record"]
	check(int(record["won"]) + int(record["lost"]) + int(record["drawn"]) == 1, "on the record: %s" % record)
