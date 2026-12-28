extends HarnessScenario
## The players on the system map (docs/reference/hud.md, **Players**): their places among the
## outposts, their planets, their labels and their sheet, on the game's Template base. The players are
## cards made here and their bases a generated outpost's, its hidden buildings left out, so nothing of
## the online game is needed.
##
## The merge, for SEEDS sector seeds at each of EPOCHS epochs, each system with none, one and three
## players of varied Command Centers: every outpost's place, radius and look (its planet's inputs) the
## same with them as without; every player placed (how many shrank logged) with RaidTargets.GAP round
## every reach, inside the system's bound; the same cards in another order the same list; every
## player's hue out of the home planet's violet and theirs alone, whoever else is there. Then cards and
## bases as a network may send them, whole and not, and the sheet's line for every code of the rules.
##
## Their planets: at every Command Center level and PLANET_SEEDS seeds each, within
## Builders.PLAYER_TRIANGLES, two draws, and their reach within PlanetModels.player_reach; the cost
## logged.
##
## The map, open: three players arrive among the outposts without one outpost moving, its planet being
## built again or the sky's far features moving, each on a planet and a label of their own, a long name
## cut short; no label over another. One selected asks for their scout once and waits, Attack disabled;
## an answer for another player changes nothing; answered, the sheet shows the loot, the counts, the
## plan and the league and points, every part inside it, and Attack emits the player's id and nothing of
## an outpost's. Tapped again, no second scout. What is under its first construction is not shown.
## Another, whose scout fails, shows why with no Attack, with no code as well; selected again they are
## scouted again; a base that is not whole fails the scout and a good one after it shows. An outpost
## selected after them shows its own parts. The cards replaced while a player who stays is selected
## keep their sheet; replaced without them close it; none left, the system is as it was. An answer
## given at once, inside the request, is taken; players leaving as a scan comes, the change-over ends.
## After many changes no finished tween is kept. No label lies across a player's orbit but their own.
## Six cards show three players. Over LABEL_SYSTEMS scans
## with three players, every one has a label. On a notched safe
## area the sheet holds whole, ready and failed.
##
## The scene's budget, on the heaviest of HEAVY_SCANS scans by their planets' triangles: without
## players and with three at Command Center 10; rendered, the heaviest HEAVY_SHOWN drawn. Rendered
## too: shots of the whole system, players' planets at six levels beside an outpost's and alone, players
## arriving and leaving, and each state of the sheet.

const SECTOR_SEED := 20261222
const SEEDS := 200
const EPOCHS := 5
const PLANET_SEEDS := 40
## The system scene's budget beyond the HUD's own (docs/reference/hud.md, **Known cost**): its
## primitives without players and with up to three, and its draw calls either way.
const SCENE_PRIMITIVES := 30000
const PLAYERS_PRIMITIVES := 36000
const SCENE_DRAWS := 40
## The systems whose labels are looked at with players in them.
const LABEL_SYSTEMS := 12
## The scans searched for the heaviest, and how many of those are drawn.
const HEAVY_SCANS := 1500
const HEAVY_SHOWN := 3
const EPSILON := 0.0001
const NOTCH := Vector4i(48, 44, 48, 34)
const LONG_NAME := "Admiral Bartholomew Wigglesworth III"

var _asked: PackedStringArray = PackedStringArray()
var _attacked: PackedStringArray = PackedStringArray()
var _fields_attacked: int = 0


func run(main: MainScript) -> void:
	leave_online(main)
	# The scenario answers for the bases.
	main.system_map.scout_requested.disconnect(main._on_scout_requested)
	main.hud.template_button().pressed.emit()
	await frames(2)
	_check_merge(main.catalog, main.state)
	_check_cards(main.catalog, main.state)
	_check_defenders(main.catalog, main.state)
	_check_codes()
	_check_planets()
	await _check_map(main)


func _card(id: String, name: String, cc: int, points: int, tier: int) -> Dictionary:
	return {"user_id": id, "name": name, "cc": cc, "points": points, "tier": tier}


func _check_merge(catalog: Catalog, game: BaseState) -> void:
	var state := BaseState.from_dict(catalog, game.to_dict())
	var systems := 0
	var moved := 0
	var crowded := 0
	var unlike := 0
	var violet := 0
	var shrunk := 0
	var left_out := 0
	var players := 0
	var recoloured := 0
	var hues: Dictionary[int, bool] = {}
	for s: int in SEEDS:
		state.sector.sector_seed = Sector.mix(Sector.SEED_SALT, 1798000000 + s * 7919)
		for epoch: int in EPOCHS:
			state.sector.epoch = epoch
			var plain := RaidTargets.of(catalog, state)
			for count: int in [0, 1, 3]:
				systems += 1
				var cards: Array[Dictionary] = []
				for k: int in count:
					cards.append(_card("user-%d-%d-%d" % [s, epoch, k], "P%d" % k, 1 + (s + k) % 10, 1000 + 37 * k, 1))
				var merged := RaidTargets.merge(catalog, RaidTargets.of(catalog, state), cards)
				for i: int in plain.size():
					var a := plain[i]
					var b := merged[i]
					if a.id != b.id or a.place != b.place or a.radius != b.radius or a.seed != b.seed or a.band != b.band \
							or a.cleared != b.cleared or a.name != b.name:
						moved += 1
				var there := merged.size() - plain.size()
				players += there
				left_out += count - there
				for i: int in range(plain.size(), merged.size()):
					var player := merged[i]
					if player.radius != RaidTargets.PLAYER_RADII.x:
						shrunk += 1
					if player.hue > PlanetModels.Builders.HOME_HUES.x and player.hue < PlanetModels.Builders.HOME_HUES.y:
						violet += 1
					var alone := RaidTargets.merge(catalog, [] as Array[RaidTarget], [cards[i - plain.size()]])
					recoloured += 0 if alone.size() == 1 and alone[0].hue == player.hue and alone[0].id == player.id else 1
					hues[int(player.hue * 20.0)] = true
				if not _apart(merged):
					crowded += 1
				cards.reverse()
				var again := RaidTargets.merge(catalog, RaidTargets.of(catalog, state), cards)
				for i: int in merged.size():
					if again.size() != merged.size() or again[i].id != merged[i].id or again[i].place != merged[i].place \
							or again[i].radius != merged[i].radius or again[i].hue != merged[i].hue:
						unlike += 1
						break
	check(moved == 0, "%d systems with 0, 1 and 3 players: every outpost as it is without them (%d are not)" % [systems, moved])
	check(crowded == 0, "every reach %.2f apart and inside the bound (%d systems are not)" % [RaidTargets.GAP, crowded])
	check(unlike == 0, "the same cards in another order give the same system (%d do not)" % unlike)
	check(violet == 0, "no player's hue in the home planet's violet (%d are)" % violet)
	check(left_out == 0, "every one of up to three players has a place (%d of %d left out)" % [left_out, players + left_out])
	check(recoloured == 0, "a player's hue is theirs alone, whatever the scan and whoever else is there (%d changed)" % recoloured)
	say("players: %d placed, %d at the smaller size, their hues in %d of the wheel's twentieths" % [players, shrunk, hues.size()])


## Cards as a network may send them: junk skipped and the rest shown, the outposts always there; more
## than MAX_PLAYERS cut after sorting; one planet a user id; a name on one line. None raises.
func _check_cards(catalog: Catalog, state: BaseState) -> void:
	var outposts := RaidTargets.of(catalog, state)
	var good := _card("good", "Good", 5, 1000, 2)
	var junk := [{"name": "x"}, {}, null, 7, "card", [], NAN]
	for key: String in good:
		var missing := good.duplicate()
		missing.erase(key)
		junk.append(missing)
		for bad: Variant in [null, [], {}, "", -1, 1.5, INF, NAN, 1e300, true]:
			var wrong := good.duplicate()
			wrong[key] = bad
			junk.append(wrong)
	junk.append(_card("low", "Low", 0, 1000, 2))
	for past: Array in [["cc", catalog.max_cc_level() + 1], ["cc", 99], ["cc", 9007199254740991], ["tier", 0],
			["tier", RaidTargets.MOST_TIER + 1], ["tier", 9007199254740991], ["points", RaidTargets.MOST_POINTS + 1],
			["points", 9007199254740991]]:
		var beyond := good.duplicate()
		beyond[past[0]] = past[1]
		junk.append(beyond)
	junk.append(_card("blank", " \n\t ", 5, 1000, 2))
	var alone := 0
	for card: Variant in junk:
		alone += 0 if RaidTargets.merge(catalog, outposts, [card]).size() == outposts.size() else 1
	var merged := RaidTargets.merge(catalog, outposts, junk + [good])
	check(alone == 0 and merged.size() == outposts.size() + 1 and merged[-1].id == "p:good",
		"%d cards that are not whole are skipped (%d are not), the outposts and a whole one shown" % [junk.size(), alone])
	for cards: Variant in [null, 3, "cards", {}, [[]]]:
		check(RaidTargets.merge(catalog, outposts, cards).size() == outposts.size(), "%s for the cards shows the outposts" % [cards])
	var from_json: Variant = JSON.parse_string(JSON.stringify([good]))
	check(RaidTargets.whole_cards(catalog, from_json) == RaidTargets.whole_cards(catalog, [good]), "a card fresh from JSON is the same card")
	var nine := []
	for k: int in 9:
		nine.append(_card("m%d" % k, "M", 5, 1000, 1))
	var forward := RaidTargets.whole_cards(catalog, nine)
	nine.reverse()
	check(forward.size() == RaidTargets.MAX_PLAYERS and forward == RaidTargets.whole_cards(catalog, nine) and forward[0]["user_id"] == "m0",
		"nine cards show the same %d players in either order" % forward.size())
	var twins := [_card("twin", "Two", 5, 1000, 1), good, _card("twin", "One", 6, 1100, 1)]
	var one := RaidTargets.whole_cards(catalog, twins)
	twins.reverse()
	check(one.size() == 2 and one == RaidTargets.whole_cards(catalog, twins), "two cards of one player show one, the same in either order")
	var broken: Dictionary = RaidTargets.whole_cards(catalog, [_card("b", "Line\nBreak\t\u2028\u202e!", 5, 1000, 1)])[0]
	check(broken["name"] == "LineBreak!", "a name is drawn on one line ('%s')" % broken["name"])


## A scouted base as a network may send it: anything not whole gives {} and no loot, a building under
## its first construction is kept and holds nothing. None raises.
func _check_defenders(catalog: Catalog, state: BaseState) -> void:
	var good := BaseSnapshot.scouted(catalog, OutpostGenerator.generate(catalog, state, 0)["defender"])
	check(RaidTargets.whole_defender(catalog, good)["buildings"].size() == good["buildings"].size()
		and RaidTargets.whole_defender(catalog, JSON.parse_string(JSON.stringify(good))) == RaidTargets.whole_defender(catalog, good),
		"a whole base is whole, fresh from JSON too")
	var junk := _bad_defenders(good)
	var taken := 0
	for defender: Variant in junk:
		var loot := RaidTargets.loot_of(catalog, defender)
		taken += 0 if RaidTargets.whole_defender(catalog, defender).is_empty() and loot.values().max() == 0 else 1
	check(taken == 0, "%d bases that are not whole are refused, with no loot (%d are not)" % [junk.size(), taken])


func _bad_defenders(good: Dictionary) -> Array:
	var hq := {"id": 1, "type": Catalog.HQ_TYPE, "level": 0, "cell": [20, 20]}
	var junk := [{"buildings": [hq], "resources": good["resources"]}, null, 3, "base", [], {}, {"buildings": good["buildings"]}, {"resources": good["resources"]}]
	for bad: Variant in [null, 3, "x", {}, []]:
		junk.append({"buildings": bad, "resources": good["resources"]})
	for bad: Variant in [null, 3, "x", []]:
		junk.append({"buildings": good["buildings"], "resources": bad})
	for bad: Variant in [null, "x", -1, 1.5, [], NAN, INF]:
		junk.append({"buildings": good["buildings"], "resources": {"metal": bad}})
	for bad: Variant in [null, 3, "x", [], {}]:
		junk.append({"buildings": good["buildings"] + [bad], "resources": good["resources"]})
	var values := {"id": [null, "x", -1, []], "type": [null, 3, "no_such_type", []], "level": [null, "x", -1, 99, 1.5, []],
		"cell": [null, 3, [], [1], [1, 2, 3], ["a", "b"], [-1, 0], [48, 0], [1e300, 0], {}]}
	for key: String in values:
		for bad: Variant in values[key]:
			var building: Dictionary = good["buildings"][0].duplicate(true)
			building[key] = bad
			junk.append({"buildings": [building], "resources": good["resources"]})
		var missing: Dictionary = good["buildings"][0].duplicate(true)
		missing.erase(key)
		junk.append({"buildings": [missing], "resources": good["resources"]})
	return junk


## Every code a rule of the online game can give has its line on the sheet.
func _check_codes() -> void:
	var without := PackedStringArray()
	var codes := 1
	for rules: GDScript in [AttackRules, Matchmaking, RevengeRules, OnlineApi]:
		var constants := rules.get_script_constant_map()
		for name: String in constants:
			if name.begins_with("ERR_"):
				codes += 1
				if not OnlineText.REASONS.has(constants[name]):
					without.append(constants[name])
	if not OnlineText.REASONS.has(BaseState.ERR_CC_LEVEL):
		without.append(BaseState.ERR_CC_LEVEL)
	check(without.is_empty() and codes > 10, "each of the %d codes of the online rules has its line (%s have none)" % [codes, without])


func _apart(targets: Array[RaidTarget]) -> bool:
	for i: int in targets.size():
		var a := targets[i]
		if a.place.length() - RaidTargets.HOME_REACH - a.reach() < RaidTargets.GAP - EPSILON:
			return false
		if Vector2(a.place.x / RaidTargets.STRETCH, a.place.y).length() + a.reach() > RaidTargets.SYSTEM_RADIUS + EPSILON:
			return false
		for j: int in i:
			if a.place.distance_to(targets[j].place) - a.reach() - targets[j].reach() < RaidTargets.GAP - EPSILON:
				return false
	return true


func _check_planets() -> void:
	var most := PackedStringArray()
	var over := 0
	var draws_over := 0
	var past := 0
	for cc: int in range(1, 11):
		var top := 0
		for k: int in PLANET_SEEDS:
			var radius := RaidTargets.PLAYER_RADII.x if k % 2 == 0 else RaidTargets.PLAYER_RADII.y
			var data := PlanetModels.player_data(Sector.mix(cc, k), radius, cc, float(k) / PLANET_SEEDS)
			var triangles := 0
			var draws := 0
			for arrays: Array in [data.opaque, data.colony, data.holo, data.outline]:
				if arrays.is_empty() or (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).is_empty():
					continue
				draws += 1
				if not is_same(arrays, data.outline):
					triangles += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			top = maxi(top, triangles)
			over += 1 if triangles > PlanetModels.Builders.PLAYER_TRIANGLES else 0
			draws_over += 1 if draws > 2 else 0
			past += 1 if data.reach > PlanetModels.player_reach(radius) + EPSILON else 0
		most.append("CC %d %d" % [cc, top])
	check(over == 0 and draws_over == 0, "a player's planet within %d triangles and 2 draws: %s" % [PlanetModels.Builders.PLAYER_TRIANGLES, ", ".join(most)])
	check(past == 0, "a player's planet within its reach (%d past it)" % past)


func _check_map(main: MainScript) -> void:
	var map: SystemMap = main.system_map
	var catalog: Catalog = main.catalog
	main.state.sector.sector_seed = SECTOR_SEED
	map.instant = true
	map.scout_requested.connect(func(id: String) -> void: _asked.append(id))
	map.player_attack_pressed.connect(func(id: String) -> void: _attacked.append(id))
	map.attack_pressed.connect(func(_index: int, _field: Dictionary) -> void: _fields_attacked += 1)
	main.open_system_map()
	await _settle(main)
	var outposts := map.view().targets.duplicate()
	var planets := map.view().planets.duplicate()
	var count := outposts.size()
	_say_cost(main, "no players")
	await screenshot("whole-outposts")

	var cards: Array[Dictionary] = [_card("u-nova", "Nova_Kai", 10, 2140, 5), _card("u-long", LONG_NAME, 7, 1385, 3),
		_card("u-bo", "Bo", 4, 1000, 1)]
	var sky := _sky(map)
	map.set_player_cards(cards)
	await strip("arrive", 8, 80)
	await _settle(main)
	_check_outposts(map, outposts, planets, "three players arrived")
	check(map.view().targets.size() == count + 3 and map.planet_count() == count + 4, "a planet and a place each for three players")
	var shown := 0
	for k: int in range(count + 1, count + 4):
		var target := map.view().targets[k - 1]
		check(target.kind == RaidTarget.PLAYER and target.index == -1 and target.id.begins_with("p:")
			and _body_of(map.view().planets[k - 1]).get_surface_count() == 1,
			"target %d is a player on a player's planet (%s)" % [k - 1, target.id])
		var lines := map.label_lines(k)
		check(lines[0] == target.name.to_upper() and lines[1] == "CC %d · %s" % [target.cc, LeagueRules.name_of(catalog, target.tier)]
			and lines[2] == "0 skulls" and lines[3] == Format.amount(target.points), "their label says so (%s)" % [lines])
		check(map.label(k).size.x <= SystemMap.NEAR_NAME + 60.0, "%s: the label is %.0f px wide" % [target.name, map.label(k).size.x])
		shown += 1 if map.label_shown(k) else 0
	check(shown == 3, "every player's label shows at the whole system (%d of 3)" % shown)
	check(_sky(map) == sky, "the sky's far features stay where the scan put them")
	_check_labels(map, "three players")
	await screenshot("whole-players")
	_say_cost(main, "three players (Command Centers 4, 7 and 10)")

	# A player with the longest name: waiting, answered, attacked.
	var defenders: Array[Dictionary] = []
	for index: int in [0, count - 1]:
		defenders.append(BaseSnapshot.scouted(catalog, OutpostGenerator.generate(catalog, main.state, index)["defender"]))
	var sheet := map.sheet()
	var long := _find(map, "p:u-long")
	map.select(long)
	await _settle(main)
	check(_asked == PackedStringArray(["p:u-long"]), "selecting a player asks for their scout once (%s)" % [_asked])
	check(sheet.is_waiting() and sheet.attack_button().visible and sheet.attack_button().disabled
		and sheet.loot_line().is_visible_in_tree() and sheet.loot_line().text == TargetSheet.SCOUTING,
		"the sheet waits: '%s', Attack disabled" % sheet.loot_line().text)
	_check_sheet(map, "waiting")
	await screenshot("sheet-waiting")
	map.set_scouted("p:u-bo", defenders[0])
	map.set_scout_failed("p:u-nova", "target_online")
	check(sheet.is_waiting() and map.selected_field().is_empty(), "an answer for another player changes nothing")
	map.set_scouted("p:u-long", defenders[1])
	await _settle(main)
	var loot := RaidTargets.loot_of(catalog, defenders[1])
	# The sim's own count: every building's share of each resource, before any falls.
	var sim := BattleSim.create(catalog, {"seed": 1, "attacker": {"army": {"ranger": 1}, "unit_levels": {}},
		"defender": defenders[1], "commands": []})
	var counted := {}
	for r: int in catalog.resources.size():
		var total := 0
		for share: int in sim._loot_share[r]:
			total += share
		counted[catalog.resources[r]] = total
	check(sim.setup_error == "" and counted == Dictionary(loot), "the loot is what the sim counts: %s, %s '%s'" % [loot, counted,
		sim.setup_error])
	check(sheet.target().loot == loot and loot.values().max() > 0 and not sheet.loot_line().is_visible_in_tree(),
		"the loot is the scouted base's (%s)" % loot)
	var tiles := sheet.tile_texts()
	check(not sheet.is_waiting() and not sheet.attack_button().disabled and sheet.minimap().drawn() > 0
		and tiles[0].to_int() > 0 and tiles[6] == "1,385" and tiles[7] == "League points", "the sheet shows the base (%s)" % [tiles])
	check((sheet.band_tag().visible or sheet.minimap().band_text() == LeagueRules.name_of(catalog, 3).to_upper()), "the league stands where a band does")
	_check_sheet(map, "ready")
	await screenshot("sheet-ready")
	map.select(long)
	check(_asked.size() == 1 and not sheet.is_waiting(), "tapped again, the base shown stands")
	sheet.attack_button().pressed.emit()
	check(_attacked == PackedStringArray(["p:u-long"]) and _fields_attacked == 0 and map.is_open(),
		"Attack says whom (%s) and no outpost" % [_attacked])

	await _check_unbuilt(main, map, defenders[1])

	# A scout that fails, and one asked again.
	map.select(_find(map, "p:u-nova"))
	map.set_scout_failed("p:u-nova", "target_shielded")
	await _settle(main)
	check(sheet.has_failed() and not sheet.attack_button().visible and sheet.cleared_line().is_visible_in_tree()
		and sheet.cleared_line().text == "PLAYER IS SHIELDED", "a failed scout says why, no Attack ('%s')" % sheet.cleared_line().text)
	_check_sheet(map, "failed")
	await screenshot("sheet-failed")
	map.select(_find(map, "p:u-nova"))
	check(_asked == PackedStringArray(["p:u-long", "p:u-nova", "p:u-nova"]) and sheet.is_waiting() and sheet.attack_button().visible,
		"selected again they are scouted again")
	map.set_scout_failed("p:u-nova", "no_such_code")
	check(sheet.cleared_line().text == TargetSheet.SCOUT_FAILED, "a code with no words of its own says '%s'" % sheet.cleared_line().text)

	map.select(_find(map, "p:u-nova"))
	for id: Variant in [null, 7, [], {}]:
		map.set_scout_failed(id, null)
		map.set_scouted(id, null)
	check(sheet.is_waiting(), "an answer for what is no player's id changes nothing")
	var unread := 0
	for reason: Variant in [null, 7, [], {}, &"target_online"]:
		map.set_scout_failed("p:u-nova", reason)
		unread += 0 if sheet.has_failed() and sheet.cleared_line().text == TargetSheet.SCOUT_FAILED else 1
	check(unread == 0, "a reason that is no string fails the scout with the general line (%d do not)" % unread)
	map.select(_find(map, "p:u-nova"))
	map.set_scout_failed("p:u-nova", "")
	cards[2]["points"] = 1001
	map.set_player_cards(cards)
	check(sheet.has_failed() and not sheet.attack_button().visible, "a failure with no code is still one after the cards change")
	var stuck := 0
	var junk := _bad_defenders(defenders[0])
	for bad: Variant in junk:
		map.select(_find(map, "p:u-nova"))
		map.set_scouted("p:u-nova", bad)
		var refused := sheet.has_failed() and not sheet.attack_button().visible
		map.set_scouted("p:u-nova", defenders[0])
		stuck += 0 if refused and not sheet.has_failed() and sheet.attack_button().visible and not sheet.attack_button().disabled else 1
		map.deselect()
	check(stuck == 0, "%d bases that are not whole fail the scout, and a good one after still shows (%d do not)" % [junk.size(), stuck])
	cards[2]["points"] = 1000
	map.set_player_cards(cards)
	_asked.resize(3)

	# An outpost after a player: its own parts again.
	map.select(0)
	while sheet.is_waiting():
		await frames(1)
	check(_asked.size() == 3 and sheet.attack_button().visible and not sheet.cleared_line().visible
		and sheet.tile_texts()[7].begins_with("Unprotected"), "an outpost's sheet has its own parts, and no scout")
	sheet.attack_button().pressed.emit()
	check(_fields_attacked == 1 and _attacked.size() == 1, "an outpost's Attack is as it was")

	# The cards replaced, the map open: the selected player staying, then going.
	map.select(_find(map, "p:u-bo"))
	# The targets made anew while the scout is out (here by the sector's capacity, put back after).
	main.state.sector.capacity["metal"] += 1
	map.refresh(main.state)
	map.set_scouted("p:u-bo", defenders[0])
	check(sheet.target().loot == RaidTargets.loot_of(catalog, defenders[0]) and not sheet.loot_line().is_visible_in_tree(),
		"the targets made anew while a scout is out, its answer still fills the sheet")
	main.state.sector.capacity["metal"] -= 1
	map.refresh(main.state)
	await _settle(main)
	var next: Array[Dictionary] = [_card("u-bo", "Bo", 4, 1030, 1), _card("u-zed", "Zed", 9, 1700, 4), _card("u-ada", "Ada", 5, 1210, 2)]
	map.set_player_cards(next)
	await _settle(main)
	_check_outposts(map, outposts, planets, "the cards replaced")
	check(map.selected() == _find(map, "p:u-bo") and map.is_sheet_open() and not sheet.is_waiting()
		and sheet.tile_texts()[6] == "1,030" and sheet.target().loot == RaidTargets.loot_of(catalog, defenders[0]),
		"the player selected stays, their sheet filled with the new card")
	check(_find(map, "p:u-nova") == -1 and _find(map, "p:u-zed") > 0, "the others left and came")
	await screenshot("cards-replaced-selected")
	next.remove_at(0)
	map.set_player_cards(next)
	await _settle(main)
	check(map.selected() == -1 and not map.is_sheet_open(), "the selected player gone, their sheet closes")
	_check_outposts(map, outposts, planets, "the selected player gone")
	map.set_scouted("p:u-bo", defenders[0])
	check(not map.is_sheet_open() and map.selected_field().is_empty(), "a late answer for them does nothing")
	map.show_whole()
	await _settle(main)
	_check_labels(map, "two players")

	# Six cards show three players; then none: the whole system followed without a cut.
	var six: Array[Dictionary] = []
	for k: int in 6:
		six.append(_card("six-%d" % k, ["Orion", "Vex", "Captain Quasar", "Mimi", "TheRealDustDevil", "Juno"][k], 3 + k, 900 + 210 * k, 1 + k % 6))
	map.set_player_cards(six)
	await _settle(main)
	_check_outposts(map, outposts, planets, "six cards")
	check(map.view().targets.size() == count + 3 and _find(map, "p:six-2") > 0 and _find(map, "p:six-3") == -1 and _view_is_whole(map),
		"six cards show the first three players, the view on the whole system still")
	_check_labels(map, "six cards")
	check(_sky(map) == sky, "the far features still where the scan put them")
	var camera := map.view().camera
	var stood := Vector4(camera.focus.x, camera.focus.y, camera.focus.z, camera.distance)
	map.set_player_cards([])
	check((stood - Vector4(camera.focus.x, camera.focus.y, camera.focus.z, camera.distance)).length() < 0.001
		and camera.is_easing(), "the players gone, the view eases to the whole system from where it stood")
	await strip("leave", 8, 80)
	await _settle(main)
	check(not camera.is_widened(), "and is inside its own limits again")
	_check_outposts(map, outposts, planets, "no players")
	check(map.view().targets.size() == count and _view_is_whole(map), "none left, the system is as it was")
	await screenshot("whole-none", true)

	# Answered inside the request; cards set while the map is closed; a scan with players.
	map.close()
	map.set_player_cards(cards)
	main.open_system_map()
	await _settle(main)
	_check_outposts(map, outposts, planets, "the map closed and opened")
	var at_once := func(id: String) -> void: map.set_scouted(id, defenders[1])
	map.scout_requested.connect(at_once)
	map.select(_find(map, "p:u-nova"))
	check(not sheet.is_waiting() and not sheet.attack_button().disabled, "an answer given inside the request is taken")
	map.scout_requested.disconnect(at_once)
	main.state.sector.epoch += 1
	main.state.changed.emit()
	map.refresh(main.state)
	await _settle(main)
	check(map.selected() == -1 and _find(map, "p:u-nova") > 0, "a scan deselects and keeps the players")
	_check_labels(map, "a scan")
	main.state.sector.epoch -= 1
	main.state.changed.emit()
	map.refresh(main.state)
	await _settle(main)

	# The players leaving as a scan comes: the planets still shrinking out go with the old set.
	map.set_player_cards([])
	main.state.sector.epoch += 1
	main.state.changed.emit()
	map.refresh(main.state)
	map.view().finish_build()
	await wait_seconds(main, 1.0)
	check(not map.view().is_changing(), "players leaving as a scan comes: the change-over ends")
	main.state.sector.epoch -= 1
	main.state.changed.emit()
	map.refresh(main.state)
	await _settle(main)
	await _check_tweens(main, map, cards)
	await _check_every_label(main, map, cards)
	await _check_low_levels(main, map)
	await _check_scene(main, map)
	map.set_player_cards(cards)
	await _settle(main)
	await _check_notch(main, map, cards, defenders[1])
	map.close()


## A base with a turret and a wall under their first construction: the sheet counts and draws what the
## battle lays out, a Command Center and one turret.
func _check_unbuilt(main: MainScript, map: SystemMap, whole: Dictionary) -> void:
	var catalog: Catalog = main.catalog
	var turret := ""
	for type: String in catalog.types():
		if turret == "" and catalog.battle_class(type) == Catalog.CLASS_DEFENSE:
			turret = type
	var defender := {"buildings": [{"id": 1, "type": Catalog.HQ_TYPE, "level": 1, "cell": [20, 20]},
		{"id": 2, "type": turret, "level": 1, "cell": [10, 10]}, {"id": 3, "type": turret, "level": 0, "cell": [30, 30]},
		{"id": 4, "type": catalog.wall_type, "level": 0, "cell": [5, 5]}], "resources": whole["resources"]}
	map.select(_find(map, "p:u-bo"))
	map.set_scouted("p:u-bo", defender)
	var sim := BattleSim.create(catalog, {"seed": 1, "attacker": {"army": {"ranger": 1}, "unit_levels": {}}, "defender": defender,
		"commands": []})
	var tiles := map.sheet().tile_texts()
	check(sim.layout.count == 2 and map.sheet().minimap().drawn() == 2 and map.sheet().minimap().walls_drawn() == 0
		and tiles[0] == "1" and tiles[2] == "0", "what is under its first construction is not shown: %d drawn, %d in the battle (%s)"
		% [map.sheet().minimap().drawn(), sim.layout.count, tiles])
	map.deselect()
	_asked.resize(1)
	await _settle(main)


## The cards changed over and over within one scan: the view keeps no tween that has finished.
func _check_tweens(main: MainScript, map: SystemMap, cards: Array[Dictionary]) -> void:
	for n: int in 20:
		map.set_player_cards(cards if n % 2 == 0 else [])
		# Built now, so the next change finds the planets still popping in.
		map.view().finish_build()
		await wait_seconds(main, 0.1)
	await _settle(main)
	check(map.view()._tweens.is_empty() and map.view()._leaving.is_empty(),
		"after 20 changes of the cards no tween is kept (%d)" % map.view()._tweens.size())


## Over LABEL_SYSTEMS scans, with three players arriving on the open map: no player without a label at
## the whole system.
func _check_every_label(main: MainScript, map: SystemMap, cards: Array[Dictionary]) -> void:
	var kept: int = main.state.sector.epoch
	var bare := PackedStringArray()
	var crossed := 0
	for n: int in LABEL_SYSTEMS:
		map.set_player_cards([])
		main.state.sector.epoch = kept + n
		main.state.changed.emit()
		map.refresh(main.state)
		await _settle(main)
		map.set_player_cards(cards)
		await _settle(main)
		for k: int in map.planet_count():
			crossed += _crossings(map, k)
			if k > 0 and map.view().targets[k - 1].kind == RaidTarget.PLAYER and not map.label_shown(k):
				bare.append("epoch %d %s" % [kept + n, map.view().targets[k - 1].name])
	check(bare.is_empty(), "%d scans with three players: %d players without a label %s" % [LABEL_SYSTEMS, bare.size(), bare])
	check(crossed == 0, "no outpost's or home's label across a player's orbit (%d)" % crossed)
	main.state.sector.epoch = kept
	main.state.changed.emit()
	map.refresh(main.state)
	await _settle(main)


## Player planets whose orbit label `k` lies across, `k` an outpost's or the home planet's, or with
## `every` a player's too, their own planet apart.
func _crossings(map: SystemMap, k: int, every: bool = false) -> int:
	if not map.label_shown(k) or (not every and k > 0 and map.view().targets[k - 1].kind == RaidTarget.PLAYER):
		return 0
	var rect := map.label_rect(k)
	var across := 0
	for j: int in range(1, map.planet_count()):
		if j != k and map.view().targets[j - 1].kind == RaidTarget.PLAYER:
			var centre := map.planet_centre(j)
			across += 1 if centre.distance_to(centre.clamp(rect.position, rect.end)) < map.planet_radius(j) * PlanetModels.PLAYER_ORBIT else 0
	return across


## Two players near each other, the view closing in on them step by step: at none does a label lie
## across a player's orbit but their own.
func _check_neighbours(main: MainScript, map: SystemMap) -> void:
	var a := map.view().targets[_find(map, "p:tier-2")]
	var b := map.view().targets[_find(map, "p:tier-3")]
	var camera := map.view().camera
	var middle := (SystemView.place_of(a) + SystemView.place_of(b)) * 0.5
	var crossed := 0
	for step: int in 8:
		camera.allow(Vector2(middle.x, middle.z), 1.0)
		camera.place(middle, lerpf(map.whole_framing().w * 0.8, camera.min_distance, step / 7.0))
		await _settle(main)
		for k: int in map.planet_count():
			crossed += _crossings(map, k, true)
		if step == 3:
			await screenshot("neighbours")
	check(crossed == 0, "eight nearer views of two players near each other: %d labels across another player's orbit" % crossed)
	camera.drop_allowance()


## Shots of players at the lowest levels, where the colony is least: the whole system and each close
## beside an outpost; then at levels 4 and 7.
func _check_low_levels(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	for ccs: Array in [[1, 2, 3], [4, 7]]:
		var cards: Array[Dictionary] = []
		for cc: int in ccs:
			cards.append(_card("tier-%d" % cc, "Level %d" % cc, cc, 1000, 1))
		map.set_player_cards(cards)
		map.show_whole()
		await _settle(main)
		if ccs[0] == 1:
			await screenshot("whole-levels-1-2-3")
			await _check_neighbours(main, map)
		for cc: int in ccs:
			await _close_view(main, map, "p:tier-%d" % cc, "level-%d" % cc)
	map.show_whole()


## The scene's budget on the heaviest scans of HEAVY_SCANS sector seeds, their planets' triangles
## counted: the home planet at Command Center 10 and the outposts within SCENE_PRIMITIVES, and with
## three players at Command Center 10 within PLAYERS_PRIMITIVES; rendered, the heaviest HEAVY_SHOWN of
## them drawn, their total what was counted (and the sky's quad) and their draw calls within SCENE_DRAWS.
func _check_scene(main: MainScript, map: SystemMap) -> void:
	var catalog: Catalog = main.catalog
	var state := BaseState.from_dict(catalog, main.state.to_dict())
	var cards: Array[Dictionary] = []
	for k: int in 3:
		cards.append(_card("top-%d" % k, "Top %d" % k, 10, 1000, 1))
	var players := 0
	for player: RaidTarget in RaidTargets.merge(catalog, [] as Array[RaidTarget], cards):
		players += _drawn(PlanetModels.player_data(player.seed, player.radius, player.cc, player.hue))
	var home := _drawn(PlanetModels.home_data(10))
	var sets: Array = []
	for n: int in HEAVY_SCANS:
		state.sector.sector_seed = _heavy_seed(n)
		state.sector.epoch = 0
		sets.append(RaidTargets.of(catalog, state))
	# Counted on the worker threads, as the view builds them.
	var totals: Array[int] = []
	totals.resize(HEAVY_SCANS)
	var count := func(n: int) -> void:
		var total := home
		for target: RaidTarget in sets[n]:
			total += _drawn(PlanetModels.target_data(target.seed, target.radius, target.band, target.kind, target.cleared))
		totals[n] = total
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(count, HEAVY_SCANS))
	var scans: Array[Vector2i] = []
	for n: int in HEAVY_SCANS:
		scans.append(Vector2i(totals[n], n))
	scans.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x > b.x)
	check(scans[0].x + 2 <= SCENE_PRIMITIVES, "the heaviest of %d scans without players: %d primitives (budget %d; median %d)"
		% [HEAVY_SCANS, scans[0].x + 2, SCENE_PRIMITIVES, scans[HEAVY_SCANS / 2].x + 2])
	check(scans[0].x + players + 2 <= PLAYERS_PRIMITIVES, "with three players at Command Center 10: %d (budget %d; median %d)"
		% [scans[0].x + players + 2, PLAYERS_PRIMITIVES, scans[HEAVY_SCANS / 2].x + players + 2])
	if harness.headless:
		return
	var kept: Sector = main.state.sector
	var sector := kept.to_dict()
	map.set_player_cards(cards)
	for n: int in HEAVY_SHOWN:
		main.state.sector.sector_seed = _heavy_seed(scans[n].y)
		main.state.sector.epoch = 0
		main.state.changed.emit()
		map.refresh(main.state)
		await _settle(main)
		map.show_whole()
		await _settle(main)
		var cost := _say_cost(main, "%d outposts and three players at Command Center 10" % (map.view().targets.size() - 3))
		check(cost.y == scans[n].x + players + 2 and cost.y <= PLAYERS_PRIMITIVES and cost.x <= SCENE_DRAWS,
			"heavy scan %d: %d primitives, as counted, within %d; %d draw calls within %d" % [n, cost.y, PLAYERS_PRIMITIVES, cost.x,
			SCENE_DRAWS])
		if n == 0:
			say("the worst total %d leaves %d of the budget" % [cost.y, PLAYERS_PRIMITIVES - cost.y])
			await screenshot("whole-level-10")
			await _close_view(main, map, "p:top-0", "level-10")
	main.state.sector = Sector.from_dict(catalog, sector, main.state.now)
	main.state.changed.emit()
	map.refresh(main.state)
	map.show_whole()


## The sector seed of scan `n` of those searched.
func _heavy_seed(n: int) -> int:
	return Sector.mix(Sector.SEED_SALT, 1803000000 + n * 7919)


## The primitives a planet draws: its surfaces' triangles and its outline's.
func _drawn(data: PlanetModels.PlanetData) -> int:
	var total := 0
	for arrays: Array in [data.opaque, data.colony, data.holo, data.outline]:
		if not arrays.is_empty():
			total += (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return total


## Where the sky's far features stand and which they are.
func _sky(map: SystemMap) -> Array:
	var material := SpaceBackdrop.material_of(map.view().backdrop)
	return [material.get_shader_parameter("features"), material.get_shader_parameter("feature_cells")]


## The narrow safe area: the sheet whole, ready and failed.
func _check_notch(main: MainScript, map: SystemMap, cards: Array[Dictionary], defender: Dictionary) -> void:
	var catalog: Catalog = main.catalog
	var root := map.get_parent() as Control
	var kept := Vector4(root.offset_left, root.offset_top, root.offset_right, root.offset_bottom)
	root.offset_left = NOTCH.x
	root.offset_top = NOTCH.y
	root.offset_right = -NOTCH.z
	root.offset_bottom = -NOTCH.w
	await frames(3)
	map.select(_find(map, "p:u-long"))
	map.set_scouted("p:u-long", defender)
	await _settle(main)
	_check_sheet(map, "ready, notched")
	await screenshot("notch-ready")
	# The largest figures a card may say, the name long too.
	map.set_player_cards([_card("top", LONG_NAME, catalog.max_cc_level(), RaidTargets.MOST_POINTS, RaidTargets.MOST_TIER)])
	await _settle(main)
	map.select(_find(map, "p:top"))
	map.set_scouted("p:top", defender)
	await _settle(main)
	_check_sheet(map, "the largest figures, notched")
	await screenshot("notch-largest")
	map.set_player_cards(cards)
	await _settle(main)
	map.select(_find(map, "p:u-nova"))
	map.set_scout_failed("p:u-nova", "target_under_attack")
	await _settle(main)
	_check_sheet(map, "failed, notched")
	await screenshot("notch-failed")
	map.deselect()
	root.offset_left = kept.x
	root.offset_top = kept.y
	root.offset_right = kept.z
	root.offset_bottom = kept.w
	await frames(3)


## The outposts exactly as they were: the same targets at the same places, on the same planet nodes.
func _check_outposts(map: SystemMap, outposts: Array, planets: Array, what: String) -> void:
	var same := map.view().targets.size() >= outposts.size()
	for i: int in mini(outposts.size(), map.view().targets.size()):
		var was: RaidTarget = outposts[i]
		var target := map.view().targets[i]
		same = same and target.id == was.id and target.place == was.place and target.radius == was.radius \
			and map.view().planets[i] == planets[i] and map.view().planets[i].position == SystemView.place_of(was)
	check(same, "%s: every outpost on the planet and the place it had" % what)


## No shown label over another, or off the screen.
func _check_labels(map: SystemMap, what: String) -> void:
	var clashes := 0
	var out := 0
	var shown := 0
	for k: int in map.planet_count():
		if not map.label_shown(k):
			continue
		shown += 1
		out += 0 if map.label_room().grow(1.0).encloses(map.label_rect(k)) else 1
		for j: int in k:
			clashes += 1 if map.label_shown(j) and map.label_rect(j).intersects(map.label_rect(k)) else 0
	check(clashes == 0 and out == 0, "%s: %d of %d labels shown, %d over another, %d out of the room" % [what, shown, map.planet_count(),
		clashes, out])


## Every part of the sheet inside what its scroll shows, its name inside its row.
func _check_sheet(map: SystemMap, what: String) -> void:
	var sheet := map.sheet()
	var scroll := sheet.get_parent() as ScrollContainer
	var room := scroll.get_global_rect().grow(1.0)
	var out := PackedStringArray()
	var parts: Array[Control] = [sheet.name_label(), sheet.loot_line(), sheet.minimap(), sheet.back_button(), sheet.attack_button(),
		sheet.cleared_line(), sheet.band_tag()]
	parts.append_array(sheet._figures)
	for part: Control in parts:
		if part.is_visible_in_tree() and not room.encloses(part.get_global_rect()):
			out.append("%s %s" % [part.get_class(), part.get_global_rect()])
	check(map.is_sheet_open() and out.is_empty() and scroll.get_v_scroll_bar().max_value <= scroll.size.y + 1.0,
		"%s: the sheet lies whole in %s, its minimap %.0f px %s" % [what, room, sheet.minimap().size.x, out])


## A planet's body mesh: one surface with no rival colony on it, two or more with one.
func _body_of(planet: Node3D) -> Mesh:
	return (planet.get_node("Body") as MeshInstance3D).mesh


func _view_is_whole(map: SystemMap) -> bool:
	var at := map.view().camera.heading()
	return (at - map.whole_framing()).length() < 0.02


func _find(map: SystemMap, id: String) -> int:
	for i: int in map.view().targets.size():
		if map.view().targets[i].id == id:
			return i
	return -1


## Player `id`'s planet and the outpost nearest it, framed close together; and the player's alone.
func _close_view(main: MainScript, map: SystemMap, id: String, name: String) -> void:
	if harness.headless:
		return
	var camera := map.view().camera
	var player := map.view().targets[_find(map, id)]
	var nearest: RaidTarget = null
	for target: RaidTarget in map.view().targets:
		if target.kind == RaidTarget.OUTPOST and (nearest == null
				or target.place.distance_to(player.place) < nearest.place.distance_to(player.place)):
			nearest = target
	var framed := camera.fit(PackedVector3Array([SystemView.place_of(player), SystemView.place_of(nearest)]),
		PackedFloat32Array([player.reach(), nearest.reach()]), map.room(false), main.get_viewport().get_visible_rect().size, 60.0)
	camera.place(Vector3(framed.x, 0.0, framed.z), framed.w)
	await _settle(main)
	await screenshot(name)
	camera.allow(player.place, 1.0)
	camera.place(SystemView.place_of(player), camera.distance_filling(player.radius, 0.5))
	await _settle(main)
	await screenshot(name + "-alone")
	camera.drop_allowance()


## Until the camera rests, the planets are in and the labels have stopped.
func _settle(main: MainScript) -> void:
	await frames(2)
	while main.system_map.view().is_changing() or main.system_map.view().camera.is_easing():
		await frames(1)
	await wait_seconds(main, 1.1)


## Rendered, what the viewport draws now, the HUD apart: draw calls and primitives.
func _say_cost(main: MainScript, what: String) -> Vector2i:
	if harness.headless:
		return Vector2i.ZERO
	var viewport := main.get_viewport().get_viewport_rid()
	var cost := Vector2i(RenderingServer.viewport_get_render_info(viewport, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME), RenderingServer.viewport_get_render_info(viewport,
		RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
	say("the scene with %s: %d draw calls, %d primitives" % [what, cost.x, cost.y])
	return cost
