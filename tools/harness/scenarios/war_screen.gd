extends "res://tools/harness/scenarios/alliance_screen.gd"
## Wars between alliances on the screen (docs/reference/hud.md, **War**). First a war by taps, on the fake: the player, who
## leads an alliance of five, starts a search and has the debug row's Skip war answer it; scouts an enemy while both prepare
## and comes back to the war; and in the battle attacks two of them through the system map, each result with the stars it added.
## The day passes, a defense is watched again, and the war ends with its bonus told once and in the stores.
##
## Then every state of the war's page on a panel of the scenario's own that nobody answers, at a phone's size with a notch and on the narrowest screen, for whoever may start one
## and whoever may not, up to thirty a side with the longest names and numbers, with what that costs.

const Show := WarPage.Show
const FOES := ["GalacticGrimReaper", "Zedd", "MoonshotMarie", "xX_Vortex_Xx", "Big Dave", "Tinkerbell77", "OrbitOllie", "SgtPepper", "NovaKane", "RustyNail"]
const FRIENDS := ["CaptainComet", "Stardust", "JunkyardJoe", "Mika", "TurboTurtle", "QueenBee", "Ironclad42", "Dusty", "LunaLovesTacos", "Patches"]


func run(main: MainScript) -> void:
	_main = main
	_hud = main.hud
	_panel = main.hud.alliance()
	await _until(main, func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _in_step(main, "on the template base")
	_words()
	await wait_seconds(main, 2.6)
	await _to(SIZES[0])
	await _wages()
	for size: Vector2i in SIZES:
		await _to(size)
		await _states("wide" if size == SIZES[0] else "narrow")


## Every code a war is refused with has its words.
func _words() -> void:
	var without := []
	var constants := (WarRules as GDScript).get_script_constant_map()
	for key: String in constants:
		if key.begins_with("ERR_") and not OnlineText.REASONS.has(constants[key]):
			without.append(constants[key])
	check(without.is_empty(), "every refusal has its words %s" % str(without))
	var owed := {"metal": 100, "antimatter": 0}
	for result: String in OnlineText.WAR_OVER.keys() + [""]:
		check(OnlineText.war_over(_main.catalog, result, {"metal": 0}, owed).ends_with("\n" + OnlineText.WAR_FULL)
			and not OnlineText.war_over(_main.catalog, result, {"metal": 5}, owed).contains(OnlineText.WAR_FULL)
			and not OnlineText.war_over(_main.catalog, result, {}, {}).contains("\n"), "what a war paid, and that nothing fit: %s" %
			OnlineText.war_over(_main.catalog, result, {"metal": 0}, owed).replace("\n", " / "))
	var failed := {"state": AttackRules.EXPIRED, "stars": 0, "destruction": 0, "war": {"name": "Zedd", "gained": 0}}
	check(OnlineText.war_outcome(failed).ends_with("\nNo stars") and OnlineText.war_outcome(failed.merged({"state": AttackRules.SETTLED}, true)).ends_with("\nNo new stars"),
		"an attack that failed, and one that added none")


# --- A war by taps ------------------------------------------------------------------------

func _wars() -> Dictionary:
	return _main.online.wars.state()


func _page() -> WarPage:
	return _panel.war()


## Waits for a toast whose first line is that of `words`.
func _told(words: String, what: String) -> void:
	await _until(_main, func() -> bool: return _hud.toast_text().begins_with(words), "%s: %s" % [what, words])
	say("toast: %s" % _hud.toast_text().replace("\n", " / "))


## The war's page, opened as a player does.
func _open_war() -> void:
	await _open()
	await _tap(_panel.tab_button(Page.WAR))
	check(_panel.is_on_war(), "the war's page")


func _skip(what: String, phase: String) -> void:
	await _tap(_panel.close_button())
	await _past_report()
	await _tap(_hud.skip_war_button())
	await _until(_main, func() -> bool: return _wars().get("phase") == phase, what)


## When the search begins, however long the alliance took to fill: whom it meets and what they do follows from it.
const SEARCHED := FROM + 220_000


## How many of the bases attacked had a garrison that was seen to fight.
var _garrisons: int = 0


## With no panel over the base, the report of raids in the time that passed comes up; it is closed.
func _past_report() -> void:
	await wait_seconds(_main, 1.2)
	if _hud.report().visible:
		await _tap(_hud.report().close_button())


func _wages() -> void:
	say("-- a war by taps")
	check(_hud.skip_war_button().is_visible_in_tree(), "the debug row has Skip war on the fake")
	# One who has left is still paid by the war's result, which nobody tells them.
	_main.alliances.tell_reward("a war of before", {"metal": 100}, {"metal": 100})
	advance(AllianceLink.REWARD_WAITS)
	await _told(OnlineText.WAR_PAID, "in no alliance, what a war paid is told by itself")
	await _fill_alliance(_main, "The Night Foxes", 5, {"shape": 0, "color": 0})
	advance(SEARCHED - now())
	await _sync_until(_main, func() -> bool: return not _main.online.is_raided(), "the time until then has passed")
	await _past_report()
	await _tap(_hud.skip_war_button())
	await _told(WarPage.NO_WAR, "nothing to skip")
	await _open_war()
	await _until(_main, func() -> bool: return _page().start_button().is_visible_in_tree(), "there is none, and one can be started")
	check(not _page().size_button(5).disabled and _page().size_button(10).disabled, "with five")
	await screenshot("play-none")
	await _tap(_page().start_button())
	await _tap(_panel.confirm_button())
	await _until(_main, func() -> bool: return _page().cancel_button().is_visible_in_tree(), "searching")
	await _tap(_page().cancel_button())
	await _until(_main, func() -> bool: return _page().start_button().is_visible_in_tree() and not _panel.is_working(), "and not anymore")
	await _tap(_page().start_button())
	await _tap(_panel.confirm_button())
	await _until(_main, func() -> bool: return _page().cancel_button().is_visible_in_tree(), "searching again")
	await screenshot("play-searching")
	await _skip("skipped to a match", WarRules.PREP)
	await _told("War found!", "told")
	await screenshot("play-found")

	await _open_war()
	await screenshot("play-prep")
	var foe := await _look_at(4, "sheet-prep")
	check(_main.system_map.sheet().shield_cost().begins_with(OnlineText.BATTLE_STARTS % "") and _main.system_map.sheet().attack_button().disabled, "not to be attacked yet: %s" % _main.system_map.sheet().shield_cost())
	await _leave_map()
	await _skip("skipped to the battle", WarRules.BATTLE)
	await _told(OnlineText.WAR_BEGUN, "told")

	await _open_war()
	await screenshot("play-battle")
	# The weakest, and one that has a garrison.
	for place: int in [4, 1]:
		for unit: String in _main.state.army:
			_main.state.army[unit] = ARMY.get(unit, 0)
			_main.state.unit_levels[unit] = _main.catalog.unit_max_level(unit)
		await _in_step(_main, "the army is there")
		await _attacks(place, place == 4)
	check(_garrisons > 0, "%d of them had a garrison, which came out" % _garrisons)
	check(_page().lines().has(OnlineText.attacks_left(0)), "both used: %s" % str(_page().lines()))
	await screenshot("play-both-used")
	foe = await _look_at(0, "sheet-none-left")
	check(foe != "" and _main.system_map.sheet().shield_cost() == OnlineText.attacks_left(0) and _main.system_map.sheet().attack_button().disabled, "a look alone at the rest")
	await _leave_map()

	advance(int(_wars()["war"]["ends_at"]) - now() - 60)
	for i: int in 40:
		if not (_wars()["war"]["defenses"] as Array).is_empty() and _wars()["war"]["mine"]["roster"].size() == 5:
			break
		_main.online.mark_changed()
		_main.online.wake()
		await frames(30)
	check(not (_wars()["war"]["defenses"] as Array).is_empty(), "the player's base was attacked")
	await _crossed()
	await _tap(_page().list_button(Show.DEFENSES))
	await screenshot("play-defenses")
	var defense: Dictionary = _wars()["war"]["defenses"][0]
	await _tap(_page().row_button(defense["attack_id"]))
	await _until(_main, func() -> bool: return _main.battle != null, "which is shown again")
	if _main.battle != null:
		await wait_seconds(_main, 1.0)
		await screenshot("play-replay")
		_main.battle.speed = 2
		_main.battle.frame_step = 0.1
		while not _main.battle_hud.is_result_open():
			await frames(1)
		check(_main.battle.ended_as_fought(), "to the same end")
		await _tap(_main.battle_hud.return_button())
	await _until(_main, func() -> bool: return _main.battle == null and _panel.is_visible_in_tree(), "back on the war")

	for res: String in _main.catalog.resources:
		_main.state.resources[res] = 0
	await _in_step(_main, "the stores are empty")
	var rewards := [0]
	_main.online.base_events.connect(func(events: Array) -> void:
		rewards[0] += events.filter(func(event: Dictionary) -> bool: return event["op"] == "war_reward").size())
	await _tap(_panel.close_button())
	await _past_report()
	await _tap(_hud.skip_war_button())
	await _until(_main, func() -> bool: return _wars().get("phase") == WarRules.ENDED, "skipped to the end")
	var war: Dictionary = _wars()["war"]
	await _told(OnlineText.WAR_OVER[war["result"]], "told once the bonus is in")
	check(rewards[0] == 1, "paid once")
	for res: String in war["reward"]:
		check(_main.state.resources[res] >= int(war["reward"][res]), "%d %s are in the stores" % [war["reward"][res], res])
	await screenshot("play-over")
	await _open_war()
	await screenshot("play-ended")
	await _tap(_panel.close_button())
	await wait_seconds(_main, 2.6)


## The battle to its result; with a frozen garrison, that it is nowhere to be seen until it comes out, and a look at it fighting.
func _to_the_end(view: BattleView, place: int) -> void:
	var is_early := false
	var has_shot := false
	while not _main.battle_hud.is_result_open():
		await frames(1)
		if view.garrison == null:
			continue
		is_early = is_early or view.garrison.drawn() > view.sim.garrison_count()
		var fighting := _fighting(view)
		if not has_shot and fighting != 0:
			has_shot = true
			_garrisons += 1
			var size := _main.camera.size
			var focus := _main.camera.focus
			view.speed = 0
			zoom_to(_main, 16.0, view.garrison.aim_point(fighting))
			await frames(4)
			await screenshot("garrison-%d" % place)
			_main.camera.size = size
			_main.camera.nudge(focus - _main.camera.focus)
			view.speed = 2
	if view.garrison != null:
		check(not is_early, "the base's garrison shows only once it is out; %d came" % view.sim.garrison_count())


## One of the garrison that is firing, 0 for none.
func _fighting(view: BattleView) -> int:
	for id: int in range(BattleSim.GARRISON_IDS + 1, BattleSim.GARRISON_IDS + view.sim.garrison_count() + 1):
		if view.sim.unit_state(id) == BattleArmy.ATTACKING:
			return id
	return 0


## Two things asked for at once: the map opens over a replay still to come, which is then not shown. Another player's attack
## refused on that map is not the war's. And a battle of the log's that comes while the war's page shows is none of a war's.
func _crossed() -> void:
	say("-- a base looked at, and a replay asked for meanwhile")
	await _until(_main, func() -> bool: return not _main.online._busy, "the client is done")
	var map := _main.system_map
	var foe: String = _wars()["war"]["theirs"]["roster"][0]["user_id"]
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(_page().row_button(foe))
	await _tap(_page().list_button(Show.DEFENSES))
	var defense: String = _wars()["war"]["defenses"][0]["attack_id"]
	await _tap(_page().row_button(defense))
	check(_main._fetching == defense and not map.is_open(), "both are on their way")
	await _until(_main, func() -> bool: return map.is_open(), "the map opens")
	await _until(_main, func() -> bool: return _main._fetching == "", "and the replay has come")
	await frames(5)
	check(_main.battle == null and map.is_open(), "which does not open over it")
	set_faults(_main, FaultPlan.new())
	await _until(_main, func() -> bool: return map.is_sheet_open() and not map.view().is_changing(), "the base's sheet")

	map.deselect()
	_main._set_setting_off("p:somebody")
	_main._on_attack_failed(Matchmaking.ERR_SHIELDED)
	check(map.is_open() and _main._aimed.get("user_id") == foe and _main._setting_off == "", "another player's refused attack leaves the map open, and the war's base on it")
	await _leave_map()

	var fought := func() -> Array: return _main.online.battle_log.filter(func(entry: Dictionary) -> bool: return entry.get("battle_rules") == _main.battle_rules)
	if fought.call().is_empty():
		_main.online.raid_me()
		await _until(_main, func() -> bool: return not fought.call().is_empty(), "a raid, as the day had none")
	var battles: Array = fought.call()
	check(not battles.is_empty(), "the log has a battle of the day's")
	if battles.is_empty():
		return
	await _tap(_panel.close_button())
	await _past_report()
	await _tap(_hud.log_button())
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	var at := _hud.battle_log().rows().find_custom(func(row: BattleLogRow) -> bool: return row.attack_id == battles[0]["attack_id"])
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(_hud.battle_log().replay_button(at))
	_hud.alliance_button().pressed.emit()
	await _tap(_panel.tab_button(Page.WAR))
	check(_main._fetching != "" and _panel.is_on_war(), "a replay of the log's is on its way on the war's page")
	await _until(_main, func() -> bool: return _main._fetching == "", "and has come")
	set_faults(_main, FaultPlan.new())
	await frames(5)
	check(_main.battle == null or not _main.battle.war, "it is no war's")
	if _main.battle != null:
		await _tap(_main.battle_hud.end_button())
		await _until(_main, func() -> bool: return _main.battle == null, "left")
	if _hud.is_log_open():
		_hud.battle_log().closed.emit()
		await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)
	check(_panel.is_on_war() and _panel.is_visible_in_tree(), "back on the war")


## A row's button pressed: the map opens on that base's sheet. Their id.
func _look_at(place: int, shot: String) -> String:
	var foe: Dictionary = _wars()["war"]["theirs"]["roster"][place]
	_page().list().scroller().ensure_control_visible(_page().row_button(foe["user_id"]))
	await frames(3)
	await _tap(_page().row_button(foe["user_id"]))
	var map := _main.system_map
	await _until(_main, func() -> bool: return map.is_open() and map.is_sheet_open() and not map.sheet().is_waiting() and not map.view().is_changing(),
		"the map opens on %s" % foe["name"])
	check(map.sheet().target().id == RaidTargets.player_id(foe["user_id"]) and map.sheet().loot_line().text == "No loot", "their base, with nothing to take")
	await wait_seconds(_main, 1.0)
	await screenshot(shot)
	return foe["user_id"]


func _leave_map() -> void:
	_main.system_map.leave()
	await _until(_main, func() -> bool: return not _main.system_map.is_open(), "the map closes")
	await frames(3)
	check(_panel.is_on_war() and _panel.is_visible_in_tree(), "back on the war")


func _attacks(place: int, is_first: bool) -> void:
	await _look_at(place, "sheet-%d" % place)
	var sheet := _main.system_map.sheet()
	check(sheet.shield_cost() == OnlineText.attacks_left(2 if is_first else 1) and not sheet.attack_button().disabled, "it can be attacked: %s" % sheet.shield_cost())
	await _tap(sheet.attack_button())
	await _until(_main, func() -> bool: return _main.battle != null, "the battle opens")
	if _main.battle == null:
		return
	var view: BattleView = _main.battle
	view.script_commands(Array(ScriptedAttack.commands(_main.catalog, view.battle_setup, "waves", 3), TYPE_DICTIONARY, &"", null))
	await wait_seconds(_main, 1.5)
	await screenshot("battle-%d" % place)
	view.speed = 2
	view.frame_step = 0.1
	await _to_the_end(view, place)
	await _until(_main, func() -> bool: return _main.battle_hud.result_note_text().begins_with("War attack: "), "its result: %s" % _main.battle_hud.result_note_text())
	await wait_seconds(_main, 0.5)
	await screenshot("result-%d" % place)
	await _tap(_main.battle_hud.return_button())
	await _until(_main, func() -> bool: return _main.battle == null, "left")
	await frames(3)
	check(_panel.is_on_war() and _panel.is_visible_in_tree() and not _main.system_map.is_open(), "back on the war")
	var foe: Dictionary = _wars()["war"]["theirs"]["roster"][place]
	await _until(_main, func() -> bool: return _page().row_button(foe["user_id"]) != null and _page().row_button(foe["user_id"]).text == WarPage.ATTACKED, "whose page has it")


# --- Every state, on a panel that nobody answers -------------------------------------------

func _states(where: String) -> void:
	say("-- every state, %s" % where)
	var own := _panel
	_panel = AlliancePanel.new()
	_hud._base.add_child(_panel)
	_panel.setup(_main.catalog, _hud.preview(), _main.battle_rules)
	_panel.tick(now())
	var page := _panel.war()
	var asked := []
	_panel.asked.connect(func(action: String, arguments: Array) -> void: asked.append([action, arguments]))
	_panel.base_pressed.connect(func(base: Dictionary) -> void: asked.append(["base", base["user_id"]]))
	_panel.replay_pressed.connect(func(defense: Dictionary) -> void: asked.append(["replay", defense["attack_id"]]))
	_panel.wanted_war.connect(func() -> void: asked.append(["read"]))
	_stand(AllianceRules.LEADER, 23)
	_panel.open()
	await frames(4)
	await _tap(_panel.tab_button(Page.WAR))
	check(asked == [["read"]] and page.list().message() == WarPage.LOADING, "turned to, it is read: %s" % page.list().message())
	await _war_shot(where, "loading")
	_panel.show_war_failed(OnlineText.reason("timeout", ""))
	check(page.list().retry_button().is_visible_in_tree(), "not read: %s" % page.list().message().replace("\n", ". "))
	await _war_shot(where, "failed")
	await _tap(page.list().retry_button())
	check(asked.size() == 2 and page.list().shown == AllianceList.Shown.LOADING, "Retry reads it again")
	asked.clear()

	var none := _state(WarRules.NONE)
	_panel.show_war(none)
	check(page.size_button(20).theme_type_variation == &"TabSelected" and page.size_button(30).disabled, "the largest there are members for is chosen")
	await _tap(page.size_button(15))
	await _war_shot(where, "none")
	await _tap(page.start_button())
	check(_panel.confirm_words() == "%s %s" % [WarPage.ASK_TITLE % [15, 15], WarPage.ASK_WORDS % 15], "asked first: %s" % _panel.confirm_words())
	await _war_shot(where, "size")
	await _tap(_panel.confirm_button())
	check(asked == [["war_start", [15]]] and page.start_button().text == AlliancePanel.WORKING["start"] and page.start_button().disabled, "asked for: %s" % str(asked))
	await _war_shot(where, "starting")
	_panel.finish()
	check(page.start_button().text == WarPage.START and not page.start_button().disabled, "refused, it can be pressed again")
	_stand(AllianceRules.OFFICER, 4)
	check(page.list().message() == WarPage.TOO_FEW % 5, "too few: %s" % page.list().message())
	await _war_shot(where, "too-few")
	_stand(AllianceRules.PLAIN, 23)
	await _war_shot(where, "none-member")

	asked.clear()
	_panel.show_war(_state(WarRules.SEARCHING, {"size": 15, "since": now() - 60}))
	check(not page.cancel_button().visible, "a member waits")
	_stand(AllianceRules.OFFICER, 23)
	await _war_shot(where, "searching")
	await _tap(page.cancel_button())
	check(asked == [["war_cancel", []]] and page.cancel_button().text == AlliancePanel.WORKING["cancel"], "the search can be ended: %s" % page.cancel_button().text)
	_panel.finish()

	asked.clear()
	var prep := _state(WarRules.PREP, {}, _war(10, 0))
	_panel.show_war(prep)
	check(page.lines().has(OnlineText.BATTLE_STARTS % Format.duration(HOURS_4)), "prepared: %s" % str(page.lines()))
	await _war_shot(where, "prep")
	_panel.tick(now() + 3661)
	check(page.lines().has(OnlineText.BATTLE_STARTS % Format.duration(HOURS_4 - 3661)), "the time runs: %s" % str(page.lines()))
	_panel.tick(now())
	await _tap(page.row_button("foe0"))
	check(asked == [["base", "foe0"]], "an enemy is to be scouted: %s" % str(asked))
	page.set_looking("foe0")
	check(page.row_button("foe0").text == WarPage.LOADING and page.row_button("foe0").disabled, "its button says so")
	await _war_shot(where, "scouting")
	page.set_looking("")
	check(page.row_button("foe0").text == WarPage.SCOUT and not page.row_button("foe0").disabled, "until it is there")
	var out := _war(10, 0)
	out["in_war"] = false
	_panel.show_war(_state(WarRules.PREP, {}, out))
	check(page.lines().has(OnlineText.REASONS["not_in_war"]), "one who came later is not in it")
	await _war_shot(where, "prep-not-in-war")

	var battle := _war(10, 7)
	_panel.show_war(_state(WarRules.BATTLE, {}, battle))
	check(_words_of(page.list()).count(WarPage.ATTACK) == 9 and page.row_button("foe1").disabled and page.row_button("foe1").text == WarPage.ATTACKED, "each can be attacked but the one that was")
	await _war_shot(where, "battle")
	page.set_looking("foe2")
	var hit := battle.duplicate(true)
	hit["theirs"]["roster"][2]["hit"] = true
	_panel.show_war(_state(WarRules.BATTLE, {}, hit))
	page.set_looking("")
	check(page.row_button("foe2").text == WarPage.ATTACKED and page.row_button("foe2").disabled, "a base attacked while it was looked at cannot be pressed after")
	for left: Array in [[2, true, "2 attacks left"], [1, true, "1 attack left"], [0, true, "No attacks left"], [2, false, "You're not in this war"]]:
		_panel.show_war(_state(WarRules.BATTLE, {}, battle.merged({"attacks_left": left[0], "in_war": left[1]}, true)))
		check(page.lines().has(left[2]) and _words_of(page.list()).has(WarPage.ATTACK) == (left[0] > 0 and left[1]), str(page.lines()))
	_panel.show_war(_state(WarRules.BATTLE, {}, battle.merged({"attacks_left": 0}, true)))
	await _war_shot(where, "battle-none-left")
	_panel.show_war(_state(WarRules.BATTLE, {}, battle))
	await _tap(page.list_button(Show.TEAM))
	await _war_shot(where, "team")
	await _tap(page.list_button(Show.DEFENSES))
	asked.clear()
	await _tap(page.row_button("against0"))
	check(asked == [["replay", "against0"]] and page.row_button("against2") == null and AlliancePanel.texts(page.list().rows()[2]).has(BattleLogRow.OLDER_RULES)
		and not AlliancePanel.texts(page.list().rows()[3]).has(BattleLogRow.OLDER_RULES), "a defense by today's rules is shown again, and no other: %s" % str(asked))
	await _war_shot(where, "defenses")
	_panel.show_war(_state(WarRules.COUNTING, {}, battle))
	check(page.lines().has(OnlineText.REASONS["not_in_war"]) == false and page.lines().has(WarPage.PHASES["counting"][1]), "the last battles: %s" % str(page.lines()))
	await _tap(page.list_button(Show.ENEMIES))
	check(not _words_of(page.list()).has(WarPage.ATTACK), "with nothing to attack")
	await _war_shot(where, "counting")

	var reward := {"metal": 24_000, "crystal": 24_000, "antimatter": 400}
	for end: Array in [["won", reward], ["lost", {"metal": 1200, "crystal": 1200}], ["drawn", {}]]:
		_panel.show_war(_state(WarRules.ENDED, {}, _war(10, 7, end[0]).merged({"war_id": "war-" + end[0], "result": end[0], "reward": end[1]}, true)))
		check(page.lines().has(WarPage.RESULTS[end[0]][0]) and page.lines().has(WarPage.NO_REWARD if end[1].is_empty() else WarPage.REWARD), "over: %s" % str(page.lines()))
		await _war_shot(where, end[0])
	check(page.new_button().visible, "an officer can start the next")
	await _tap(page.new_button())
	check(page.start_button().is_visible_in_tree() and page.back_button().visible, "from the sizes")
	await _war_shot(where, "new")
	await _tap(page.back_button())
	check(page.lines().has(WarPage.RESULTS["drawn"][0]), "and back")
	_stand(AllianceRules.OFFICER, 4)
	await _tap(page.new_button())
	check(page.lines() == PackedStringArray([WarPage.TOO_FEW % 5, WarPage.BACK]), "with too few members only how many it takes, and the way back: %s" % str(page.lines()))
	await _war_shot(where, "new-too-few")
	await _tap(page.back_button())
	check(page.lines().has(WarPage.RESULTS["drawn"][0]), "which leads back")
	_stand(AllianceRules.OFFICER, 23)
	await _tap(page.new_button())
	_stand(AllianceRules.PLAIN, 23)
	check(page.lines().has(WarPage.RESULTS["drawn"][0]), "one who may no more start any is back at the result too")
	check(not page.new_button().visible, "which a member cannot")

	await _questions(battle)
	await _fullest_war(where)
	_panel._go(Page.WAR)
	_panel.set_standing("me", {}, [])
	check(_panel.page() == Page.FIND and not _panel.tab_button(Page.WAR).visible and not page.is_visible_in_tree(), "out of the alliance, its war goes with it")
	_panel.show_war({})
	_panel.queue_free()
	_panel = own


## What leaving, putting somebody out and disbanding say with a war on.
func _questions(war: Dictionary) -> void:
	_panel.show_war(_state(WarRules.BATTLE, {}, war))
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().ends_with(AlliancePanel.LEAVE_IN_WAR), _panel.confirm_words())
	_panel.show_war(_state(WarRules.ENDED, {}, war.merged({"result": "won"}, true)))
	check(_panel.confirm_words() == "", "the question goes with the war")
	_stand(AllianceRules.LEADER, 10)
	_panel.show_war(_state(WarRules.PREP, {}, war))
	await _tap(_panel.tab_button(Page.MEMBERS))
	await _tap(_member_row())
	await _tap(_member_button(2))
	check(_panel.confirm_words().ends_with(AlliancePanel.KICK_IN_WAR), _panel.confirm_words())
	await _tap(_panel.decline_button())
	_stand(AllianceRules.LEADER, 1)
	await _tap(_panel.leave_button())
	check(_panel.confirm_words().ends_with(AlliancePanel.DISBAND_IN_WAR), _panel.confirm_words())
	await _tap(_panel.decline_button())
	# Past the battle the war is decided by its score, so disbanding is not said to lose it.
	_panel.show_war(_state(WarRules.COUNTING, {}, war))
	await _tap(_panel.leave_button())
	check(not _panel.confirm_words().ends_with(AlliancePanel.DISBAND_IN_WAR), "no word of losing a war that is being counted: " + _panel.confirm_words())
	await _tap(_panel.decline_button())


## Thirty a side with the longest names and the largest numbers, and what they cost; the tabs with their longest counts; and an
## alliance's record.
func _fullest_war(where: String) -> void:
	_stand(AllianceRules.LEADER, 50, {"won": 128, "lost": 104, "drawn": 12}, 50)
	_panel.show_chat([] as Array[Dictionary], 120, true)
	var war := _war(30, 60)
	for side: String in ["mine", "theirs"]:
		war[side]["name"] = "W".repeat(int(_main.catalog.online["alliance"]["name_max"]))
		war[side]["stars"] = 90
		war[side]["destruction"] = 3000
		for base: Dictionary in war[side]["roster"]:
			base.merge({"name": "W".repeat(40), "stars": 3, "destruction": 100, "attacks": 2, "earned": 6, "cc": 10, "hit": false}, true)
	_attacked_one([war["mine"], war["theirs"]], true)
	for defense: Dictionary in war["defenses"]:
		defense.merge({"name": "W".repeat(40), "stars": 3, "destruction": 100}, true)
	war["attacks_left"] = 1
	_panel._go(Page.WAR)
	var state := _state(WarRules.BATTLE, {}, war)
	var started := Time.get_ticks_usec()
	_panel.show_war(state)
	say("a side of thirty is built in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	started = Time.get_ticks_usec()
	_panel.show_war(state.duplicate(true))
	say("and shown the same again in %.1f ms" % ((Time.get_ticks_usec() - started) / 1000.0))
	var page := _panel.war()
	check(page.list().rows().size() == 30, "thirty")
	await frames(4)
	check(_panel.card().size.is_equal_approx(AlliancePanel.SIZE), "and the card its size: %s" % _panel.card().size)
	await _war_shot(where, "tabs-widest")
	await _drag(page.list().get_global_rect().get_center() + Vector2(0, 100), Vector2(0, -20), 10)
	await frames(20)
	check(page.list().scroller().scroll_vertical > 50, "a drag on the rows scrolls them, to %d" % page.list().scroller().scroll_vertical)
	page.list().scroller().scroll_vertical = 100_000
	await _war_shot(where, "fullest-foot")
	await _tap(page.list_button(Show.TEAM))
	check(page.list().scroller().scroll_vertical == 0, "another list begins at its top")
	await _war_shot(where, "fullest-team")
	await _tap(page.list_button(Show.DEFENSES))
	await _war_shot(where, "fullest-defenses")
	war["reward"] = {"metal": 1_140_000, "crystal": 1_140_000, "antimatter": 20_400}
	war["result"] = "won"
	_panel.show_war(_state(WarRules.ENDED, {}, war))
	await _war_shot(where, "fullest-won")
	await _tap(_panel.tab_button(Page.MEMBERS))
	await _war_shot(where, "profile")


## _shot, and no word on the page but a name is cut.
func _war_shot(where: String, name: String) -> void:
	await _shot(where, name)
	var cut := PackedStringArray()
	for node: Node in _panel.war().find_children("*", "Label", true, false):
		var words := node as Label
		if words.is_visible_in_tree() and words.get_theme_font("font").get_multiline_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				words.get_theme_font_size("font_size")).x > words.size.x + 0.5 and words.autowrap_mode == TextServer.AUTOWRAP_OFF:
			cut.append(words.text)
	var wrong := Array(cut).filter(func(words: String) -> bool: return not words.begins_with("WWW"))
	check(wrong.is_empty(), "%s: nothing is cut but a name %s" % [name, str(wrong)])


# --- States ---------------------------------------------------------------------------

const HOURS_4 := 14_400


## The player in the alliance as `role`, of `members`, with its `record` of wars once there is one.
func _stand(role: int, members: int, record: Dictionary = {}, asking: int = 0) -> void:
	var alliance := _alliance("a0", "The Night Foxes", true, members, 0).merged({"max_members": 50}, true)
	_panel.set_standing("me", alliance.merged({"role": role}), [])
	var view := _view(alliance, members, asking, role)
	if not record.is_empty():
		view["wars"] = record
	_panel.show_view(view)


func _state(phase: String, more: Dictionary = {}, war: Dictionary = {}) -> Dictionary:
	return {"phase": phase, "mark": phase, "record": {"won": 0, "lost": 0, "drawn": 0}, "size": 0, "since": 0, "war": war}.merged(more, true)


## A war of `size` a side with the first `fought` bases of each attacked, going the player's way or as `result` says; the player
## is the fourth of theirs and has attacked the second of the enemies, but in a draw nobody, so that it pays them nothing.
func _war(size: int, fought: int, result: String = WarRules.WON) -> Dictionary:
	var sides := []
	var scores := []
	var shift: Array = {WarRules.WON: [1, 0], WarRules.LOST: [0, 1], WarRules.DRAWN: [0, 0]}[result]
	for i: int in 2:
		var roster := []
		var stars := 0
		var destruction := 0
		for k: int in size:
			var is_hit := k < fought
			var base := {"user_id": ("u%d" if i == 0 else "foe%d") % k, "name": (FRIENDS if i == 0 else FOES)[k % 10], "cc": maxi(1, 9 - k * 8 / size), "points": 1900 - 30 * k,
				"stars": [2, 3, 1, 3, 0][(k + shift[i]) % 5] if is_hit else 0, "destruction": [71, 100, 54, 100, 38][(k + shift[i]) % 5] if is_hit else 0,
				"attacks": [2, 1, 1][k % 3] if is_hit else 0, "earned": [5, 3, 1][k % 3] if is_hit else 0, "hit": i == 1 and k == 1 and is_hit and result != WarRules.DRAWN}
			if i == 0 and k == mini(3, size - 1):
				base.merge({"user_id": "me", "name": "You"}, true)
			stars += int(base["stars"])
			destruction += int(base["destruction"])
			roster.append(base)
		sides.append({"alliance_id": "a%d" % i, "name": ["The Night Foxes", "Comet Chasers"][i], "emblem": {"shape": i * 7, "color": i * 4}, "stars": 0,
			"destruction": 0, "roster": roster})
		scores.append({"stars": stars, "destruction": destruction})
	# A side's score is what was won off the other's bases.
	for i: int in 2:
		(sides[i] as Dictionary).merge(scores[1 - i], true)
	_attacked_one(sides, fought > 0 and result != WarRules.DRAWN)
	var defenses := []
	for k: int in mini(3, fought) if fought < 60 else 120:
		defenses.append({"attack_id": "against%d" % k, "name": FOES[(k + 4) % 10], "stars": [2, 0, 3][k % 3], "destruction": [64, 31, 100][k % 3],
			"at": now() - 700 - 9000 * k, "battle_rules": "older" if k % 3 == 2 else _main.battle_rules})
	if fought < 60 and fought > 3:
		# Nobody deployed: nothing to replay, and nothing to say of it.
		defenses.append({"attack_id": "against3", "name": FOES[0], "stars": 0, "destruction": 0, "at": now() - 40_000, "battle_rules": ""})
	return {"war_id": "war-%d" % size, "size": size, "battle_at": now() + HOURS_4, "ends_at": now() + HOURS_4 + 66_600, "mine": sides[0], "theirs": sides[1],
		"attacks": 2, "attacks_left": 1, "in_war": true, "result": "", "reward": {}, "defenses": defenses}


## The player's own row: one attack used and the stars it earned, or none.
static func _attacked_one(sides: Array, has_attacked: bool) -> void:
	for base: Dictionary in sides[0]["roster"]:
		if base["user_id"] == "me":
			base.merge({"attacks": int(has_attacked), "earned": int(sides[1]["roster"][1]["stars"]) if has_attacked else 0}, true)


static func _words_of(list: AllianceList) -> Array:
	return list.find_children("*", "Button", true, false).map(func(button: Node) -> String: return (button as Button).text)


## Taps `button` once what was changed last is laid out.
func _tap(button: Button) -> void:
	await frames(2)
	await super._tap(button)
