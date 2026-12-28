extends OnlineScenario
## Alliances with no screen (docs/reference/online.md, **Alliances, as the client carries them**), headless,
## on the fake among its simulated players, or on the loopback server with the same (run_pair.sh alliances
## --bots): the template base, which has a Beacon, founds one and pays for it once; the others are searched and
## looked at; it leaves, joins an open one, is still in it after the client is made anew, leaves, asks to join a
## closed one and is answered by its leader some minutes later. Then it leads: a simulated player asks to join
## and is accepted, promoted, demoted and put out, the settings change, the lead is passed to another and the
## player leaves. After every step the base is the server's copy of it.
##
## Then all of what the player does again under heavy faults, each thing asked for until it is so, and done once.
## The first part has no faults, whatever --backend-faults says: it sets other ones for the second.

const HEAVY := "seed=5,latency=0-30,fail=150,lose=150"
const FROM := 2_000_000_000
const EMBLEM := {"shape": 3, "colour": 2}
## The longest a simulated leader takes to answer, and a simulated player to ask.
const ANSWERED := 600
const ASKED := 900
const TRIES := 40

var _main: MainScript
## The faults there should be, for a client made anew as for the one before it.
var _faults: FaultPlan


func run(main: MainScript) -> void:
	_main = main
	var faults: FaultPlan = main.faults if harness.faults_given else FaultPlan.parse(HEAVY)
	_break(FaultPlan.new())
	_listen(main)
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	await _founds("The Night Foxes")
	await _looks()
	await _joins()
	await _asks()
	await _leads("Space Pirates")
	_check_faults()
	say("-- again, with %d of 1000 requests failing and %d answers lost" % [faults.fail_per_mille, faults.lose_per_mille])
	_break(faults)
	await _founds("Night Foxes 2")
	await _joins()
	await _asks()
	await _leads("Space Pirates 2")
	_check_faults()
	_break(FaultPlan.new())
	await _sync("in touch once the faults are over")
	await _in_step(main, "in step again once the faults are over")
	_costs()


func _break(faults: FaultPlan) -> void:
	_faults = faults
	set_faults(_main, faults)


## The plan the client's backend goes by, and not the one it was meant to.
func _check_faults() -> void:
	var live: FaultPlan = _main.online.backend().get("faults")
	check(live == _faults, "the faults are the ones set: %d and %d of 1000" % [live.fail_per_mille, live.lose_per_mille])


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
	await _beat(func() -> bool: return _main.online.is_online() and not _main.online._dirty and not _main.online._busy, what)


func _role() -> int:
	return _main.online.alliance.get("role", -1)


func _beat(done: Callable, what: String) -> void:
	await _until_so(func() -> void: _main.online.wake(), done, what)


func _founds(name: String) -> void:
	say("-- founding")
	for res: String in _main.catalog.resources:
		_main.state.resources[res] = _main.state.capacity(res) / 2
	var held := _main.state.resources.duplicate()
	var seq := _main.state.online_seq
	await _until_so(func() -> void: _main.online.found_alliance(name, "Friendly and active", true, EMBLEM),
		func() -> bool: return _role() == AllianceRules.LEADER and _main.state.online_seq > seq, "%s is founded" % name)
	check(_main.state.online_seq == seq + 1, "with one event")
	var cost: Dictionary = _main.catalog.online["alliance"]["cost"]
	for res: String in cost:
		check(held[res] - _main.state.resources[res] == int(cost[res]), "%d %s paid" % [cost[res], res])
	if _faults.fail_per_mille == 0:
		await _in_step(_main, "and the server says the same")
	check(_main.online.alliance["name"] == name and stored(_main, "player", _user(), _user())["alliance"]["name"] == name,
		"the player's card shows it")
	await _until_so(func() -> void: _main.online.leave_alliance(), func() -> bool: return _main.online.alliance.is_empty(), "left alone, it is dissolved")
	check(not server_host(_main).storage.all("alliance").any(func(object: Dictionary) -> bool: return object["value"]["name"] == name),
		"and is gone")


func _user() -> String:
	return _main.state.online_account


func _looks() -> void:
	say("-- looking")
	await _search("")
	for alliance: Dictionary in _main.online.alliances_found:
		say("%s: %d of %d, %s, %d points" % [alliance["name"], alliance["members"], alliance["max_members"],
			"open" if alliance["open"] else "closed", alliance["points"]])
	check(_main.online.alliances_found.size() >= 4, "%d alliances found" % _main.online.alliances_found.size())
	var first: Dictionary = _main.online.alliances_found[0]
	await _search((first["name"] as String).to_upper())
	check(_main.online.alliances_found.map(func(alliance: Dictionary) -> String: return alliance["name"]).has(first["name"]), "one by its name")
	await _look(first["alliance_id"])
	var seen := _main.online.alliance_seen(first["alliance_id"])
	check(seen["roster"].size() == int(first["members"]) and seen["asking"].is_empty(), "its %d members are shown, and nobody who asks" % seen["roster"].size())


func _search(name: String) -> void:
	var heard := [false]
	var hear := func() -> void: heard[0] = true
	_main.online.alliances_searched.connect(hear)
	await _until_so(func() -> void: _main.online.search_alliances(name), func() -> bool: return heard[0], "searched for '%s'" % name)
	_main.online.alliances_searched.disconnect(hear)


## The first alliance found that `fits`.
func _one(fits: Callable) -> Dictionary:
	await _search("")
	for alliance: Dictionary in _main.online.alliances_found:
		if fits.call(alliance) and int(alliance["members"]) < int(alliance["max_members"]):
			return alliance
	return {}


func _joins() -> void:
	say("-- joining an open one")
	var open: Dictionary = await _one(func(alliance: Dictionary) -> bool: return alliance["open"])
	await _until_so(func() -> void: _main.online.join_alliance(open["alliance_id"]),
		func() -> bool: return _role() == AllianceRules.PLAIN, "in %s" % open["name"])
	_kill_client(_main)
	_start_client(_main)
	_check_faults()
	await _beat(func() -> bool: return _role() == AllianceRules.PLAIN and _main.online.alliance["alliance_id"] == open["alliance_id"],
		"and after a new start")
	await _until_so(func() -> void: _main.online.leave_alliance(), func() -> bool: return _main.online.alliance.is_empty(), "and out")


func _asks() -> void:
	say("-- asking to join a closed one")
	for i: int in 8:
		var closed: Dictionary = await _one(func(alliance: Dictionary) -> bool: return not alliance["open"])
		_news.clear()
		await _until_so(func() -> void: _main.online.join_alliance(closed["alliance_id"]),
			func() -> bool: return _main.online.alliance_requests.has(closed["alliance_id"]), "%s is asked" % closed["name"])
		advance(ANSWERED)
		await _beat(func() -> bool: return not _news.is_empty() and _main.online.alliance_requests.is_empty(), "its leader answers")
		say("answers: %s" % str(_news))
		if _role() == AllianceRules.PLAIN:
			break
	check(_role() == AllianceRules.PLAIN and _news == [AllianceRules.TOLD_ACCEPTED], "accepted, and told of it once")
	await _until_so(func() -> void: _main.online.leave_alliance(), func() -> bool: return _main.online.alliance.is_empty(), "and out")


func _leads(name: String) -> void:
	say("-- leading one")
	for res: String in _main.catalog.resources:
		_main.state.resources[res] = _main.state.capacity(res) / 2
	await _until_so(func() -> void: _main.online.found_alliance(name, "", false, EMBLEM),
		func() -> bool: return _role() == AllianceRules.LEADER, "%s is founded" % name)
	var id: String = _main.online.alliance["alliance_id"]
	var bot: String = await _somebody_asks(id)
	if bot == "":
		return
	await _until_so(func() -> void: _main.online.accept_member(bot), func() -> bool: return _their_role(id, bot) == AllianceRules.PLAIN, "accepted")
	for role: int in [AllianceRules.OFFICER, AllianceRules.PLAIN]:
		await _until_so(func() -> void: _main.online.set_member_role(bot, role), func() -> bool: return _their_role(id, bot) == role,
			"promoted" if role == AllianceRules.OFFICER else "demoted")
	await _until_so(func() -> void: _main.online.kick_member(bot), func() -> bool: return _their_role(id, bot) == -1, "put out")
	check(int(_main.online.alliance["members"]) == 1, "alone again")
	await _until_so(func() -> void: _main.online.change_alliance("Request to join", false),
		func() -> bool: return _main.online.alliance["description"] == "Request to join", "the settings change")
	bot = await _somebody_asks(id)
	if bot == "":
		return
	await _until_so(func() -> void: _main.online.accept_member(bot), func() -> bool: return _their_role(id, bot) == AllianceRules.PLAIN, "another is accepted")
	_refused = ""
	await _until_so(func() -> void: _main.online.set_member_role(bot, AllianceRules.OFFICER),
		func() -> bool: return _their_role(id, bot) == AllianceRules.OFFICER, "made an officer")
	await _until_so(func() -> void: _main.online.set_member_role(bot, AllianceRules.LEADER),
		func() -> bool: return _role() == AllianceRules.OFFICER, "and the leader, the player an officer")
	await _until_so(func() -> void: _main.online.leave_alliance(), func() -> bool: return _main.online.alliance.is_empty(), "the player leaves")
	var left: Dictionary = stored(_main, "alliance", id, "")
	check(left["members"].size() == 1 and AllianceRules.role_of(left, bot) == AllianceRules.LEADER, "and it goes on without them")


## Has an alliance shown as it is now.
func _look(id: String) -> void:
	var heard := [false]
	var hear := func(shown: String) -> void: heard[0] = heard[0] or shown == id
	_main.online.alliance_shown.connect(hear)
	await _until_so(func() -> void: _main.online.show_alliance(id), func() -> bool: return heard[0], "looked at")
	_main.online.alliance_shown.disconnect(hear)


## Waits for a simulated player to ask to join, and gives their id.
func _somebody_asks(id: String) -> String:
	_news.clear()
	for i: int in 4:
		advance(ASKED)
		await _sync("a while later")
		await _look(id)
		if not _main.online.alliance_seen(id)["asking"].is_empty():
			break
	var asking: Array = _main.online.alliance_seen(id)["asking"]
	check(not asking.is_empty(), "somebody asks to join")
	return asking[0]["user_id"] if not asking.is_empty() else ""


func _their_role(id: String, user: String) -> int:
	for entry: Dictionary in _main.online.alliance_seen(id).get("roster", []):
		if entry["user_id"] == user:
			return entry["role"]
	return -1


func _costs() -> void:
	var kept := server_host(_main)
	var bytes := {"all": kept.to_text().length()}
	for collection: String in ["alliance", "alliance_name", "member", "notices", "player"]:
		bytes[collection] = 0
		for object: Dictionary in kept.storage.all(collection):
			bytes[collection] += JSON.stringify(object).length()
	say("the server's file: %s bytes, with %d alliances" % [bytes, kept.storage.all("alliance").size()])
