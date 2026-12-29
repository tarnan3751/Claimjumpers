class_name BaseSnapshot
extends RefCounted
## What the online rules take from a base (docs/reference/online-rules.md): the sim's defender, what
## a scout may see of it, the player's public card, the stored form of a save and the bounds an
## uploaded one must keep. Pure logic, like all of src/core.


## The base as BattleSim's defender: {"buildings": [{"id", "type", "level", "cell": [x, y]}, ...] in
## id order, "resources": {resource: int}}. A building under first construction is listed at level
## 0, which the battle's layout leaves out; one being upgraded is at the level it has. The reinforcements that defend it
## are not told here, since scouts are shown this (garrison_of).
static func defender_of(state: BaseState) -> Dictionary:
	var ids := state.buildings.keys()
	ids.sort()
	var buildings := []
	for id: int in ids:
		var building: BuildingState = state.buildings[id]
		buildings.append({"id": id, "type": building.type, "level": building.level,
			"cell": [building.cell.x, building.cell.y]})
	var stored := {}
	for res: String in state.catalog.resources:
		stored[res] = state.resources[res]
	return {"buildings": buildings, "resources": stored}


## The reinforcements that defend the base, as BattleSim's `defender.garrison`: {"units": {unit: count}, "unit_levels":
## {unit: level}}, all that are held but those `committed` to another battle ({unit: count}), at the base's own levels.
## {} for none, or when the catalog has no garrisons. Types in sorted order and BattleSim.MAX_GARRISON units at the most,
## so what a base holds never makes a battle that is refused.
static func garrison_of(state: BaseState, committed: Dictionary) -> Dictionary:
	if state.catalog.garrison.is_empty():
		return {}
	var names := state.reinforcements.keys()
	names.sort()
	var units := {}
	var levels := {}
	var room := BattleSim.MAX_GARRISON
	for unit: String in names:
		var count := mini(state.reinforcements[unit] - int(committed.get(unit, 0)), room)
		if count > 0:
			units[unit] = count
			levels[unit] = state.unit_level(unit)
			room -= count
	return {"units": units, "unit_levels": levels} if not units.is_empty() else {}


## `defender` without the buildings an attacker finds only in the battle (Catalog.is_hidden): what
## may be shown of a target before the attack begins. A copy.
static func scouted(catalog: Catalog, defender: Dictionary) -> Dictionary:
	var shown := []
	for entry: Dictionary in defender["buildings"]:
		if not catalog.is_hidden(str(entry["type"])):
			shown.append(entry.duplicate(true))
	return {"buildings": shown, "resources": (defender["resources"] as Dictionary).duplicate()}


## A player's public card, the `player` object; `alliance` is what it shows of theirs (AllianceRules), {} for
## none, when it has no such key.
static func card_of(state: BaseState, user_id: String, player_name: String, points: int,
		alliance: Dictionary = {}) -> Dictionary:
	var card := {"user_id": user_id, "name": player_name, "cc": state.cc_level(), "points": points,
		"tier": LeagueRules.tier_of(state.catalog, points)}
	if not alliance.is_empty():
		card["alliance"] = alliance
	return card


## The `base` object of an uploaded save that check_save passed, written out anew by BaseState, so a
## key at the top that the game does not know never reaches the store.
static func stored(catalog: Catalog, save: Dictionary, rev: int, device: String) -> Dictionary:
	return stored_state(BaseState.from_dict(catalog, _without_raids(save)), rev, device)


## The `base` object of a base: its save (BaseState.to_dict) without the raids, whose battles are
## large and nobody else's business, plus the object's revision, the sequence number of the last
## event in it and the device that wrote it. BaseState.from_dict loads it as it is.
static func stored_state(state: BaseState, rev: int, device: String) -> Dictionary:
	var base := state.to_dict()
	base.erase("raids")
	base["rev"] = rev
	base["seq"] = state.online_seq
	base["device"] = device
	return base


## "" for an uploaded save that some play could have led to, else why it is not one: the save's shape,
## its buildings on the field and within the counts and levels its Command Center allows, no more
## stored than fits, and the army and the abilities, queued ones included, within their room. It
## says nothing about how the base came by any of it. The shape is checked first, in full, so a
## save from anywhere can be handed to it. It never walks a value to an unknown depth: the raids,
## the one part with nested battles in it, are left out unread, as `stored` leaves them.
##
## A save passes only if `stored` keeps all of it: what BaseState writes back must be what came in,
## but for keys at the top that it does not know, so nothing is dropped, clamped or mended unseen.
##
## A base that passes is one BattleVerify takes as a defender. The bound on the stores is what keeps
## it inside the battle's arithmetic: the sim multiplies a store by loot_pct and by the buildings'
## storage in 64 bits, which a capacity is far inside and an unbounded amount (about 2e17) is not.
static func check_save(catalog: Catalog, save: Dictionary) -> String:
	var problem := _check_shape(save)
	if problem != "":
		return problem
	problem = _check_buildings(catalog, save.get("buildings"), int(save["next_id"]))
	if problem != "":
		return problem
	var state := BaseState.from_dict(catalog, _without_raids(save))
	for res: String in catalog.resources:
		if state.resources[res] > mini(state.capacity(res), BattleVerify.MAX_STORED):
			return "more %s than the storage holds" % res
	if state.housing_used() + state.housing_queued() > state.housing_capacity():
		return "a larger army than the housing holds"
	if state.stock_total() + state.making_queued() > state.foundry_capacity():
		return "more abilities than the stock holds"
	var written := state.to_dict()
	for key: String in written:
		# The field's size is the catalog's, whatever the save says of it, and the raids are not kept.
		if not key in ["grid", "raids"] and not _is_kept(save.get(key), written[key]):
			return "%s is not as the game writes it" % key
	return ""


## The units a save or a stored base says others have given it, {unit: count}, without what the catalog does not
## have and what is no count: as BaseState loads them, from whatever is there.
static func lent(catalog: Catalog, base: Dictionary) -> Dictionary[String, int]:
	var known: Dictionary[String, int] = {}
	var held: Variant = base.get("reinforcements")
	if typeof(held) == TYPE_DICTIONARY:
		for unit: Variant in held:
			if catalog.has_unit(str(unit)) and BaseState.bounded_whole(held[unit]) > 0:
				known[str(unit)] = BaseState.bounded_whole(held[unit])
	return known


## "" for an upload that claims the reinforcements the `stored` base has, else why it is refused. Only for one at
## the stored base's event number: events alone change them, so there the two agree, and nowhere else need they.
static func check_lent(catalog: Catalog, save: Dictionary, stored: Dictionary) -> String:
	return "" if lent(catalog, save) == lent(catalog, stored) else "reinforcements are not the ones it was given"


## Whether `written`, a value of BaseState.to_dict, is what the save held. It goes as deep as
## `written` does, a few levels, and no deeper into `saved`.
static func _is_kept(saved: Variant, written: Variant) -> bool:
	match typeof(written):
		TYPE_DICTIONARY:
			if typeof(saved) != TYPE_DICTIONARY or (saved as Dictionary).size() != (written as Dictionary).size():
				return false
			for key: Variant in written:
				if not (saved as Dictionary).has(key) or not _is_kept(saved[key], written[key]):
					return false
			return true
		TYPE_ARRAY:
			if typeof(saved) != TYPE_ARRAY or (saved as Array).size() != (written as Array).size():
				return false
			for i: int in (written as Array).size():
				if not _is_kept(saved[i], written[i]):
					return false
			return true
		TYPE_INT:
			return typeof(saved) in [TYPE_INT, TYPE_FLOAT] and saved == written
	return typeof(saved) == typeof(written) and saved == written


static func _check_shape(save: Dictionary) -> String:
	if BaseState.bounded_whole(save.get("version")) != BaseState.SAVE_VERSION:
		return "version must be %d" % BaseState.SAVE_VERSION
	for key: String in ["now", "next_id"]:
		if BaseState.bounded_whole(save.get(key)) < 0:
			return "%s must be a whole number" % key
	for key: String in ["resources", "remainders", "army", "reinforcements", "unit_levels"]:
		if not _is_amounts(save.get(key)):
			return "%s must be an object of whole numbers" % key
	# What is left of a unit once the whole ones are paid out (BaseState._accumulate).
	for res: Variant in save["remainders"]:
		if int(save["remainders"][res]) >= BaseState.SECONDS_PER_HOUR:
			return "remainders must be below %d" % BaseState.SECONDS_PER_HOUR
	for key: String in ["research", "sector", "abilities", "online"]:
		if typeof(save.get(key)) != TYPE_DICTIONARY:
			return "%s must be an object" % key
	var research: Dictionary = save["research"]
	if not research.is_empty() and BaseState.bounded_whole(research.get("done_at")) < 0:
		return "research.done_at must be a whole number"
	if typeof(research.get("unit", "")) != TYPE_STRING or typeof(research.get("ability", "")) != TYPE_STRING:
		return "research must name a unit or an ability"
	var sector: Dictionary = save["sector"]
	for key: String in ["seed", "epoch", "cc"]:
		if BaseState.bounded_whole(sector.get(key)) < 0:
			return "sector.%s must be a whole number" % key
	# Below 0 on a base whose clock was set back (BaseState.rebase_clock).
	var last_scan: Variant = sector.get("last_scan")
	if not typeof(last_scan) in [TYPE_INT, TYPE_FLOAT] or BaseState.bounded_whole(absf(last_scan)) < 0 \
			or not _is_amounts(sector.get("capacity")):
		return "sector needs a last_scan and a capacity"
	if not _is_wholes(sector.get("cleared")):
		return "sector.cleared must be a list of whole numbers"
	var abilities: Dictionary = save["abilities"]
	if not _is_amounts(abilities.get("stock")) or not _is_amounts(abilities.get("levels")):
		return "abilities needs a stock and levels of whole numbers"
	if not _is_queues(save.get("training")) or not _is_queues(abilities.get("making")):
		return "training and abilities.making must be lists of queues"
	var online: Dictionary = save["online"]
	if typeof(online.get("account")) != TYPE_STRING or BaseState.bounded_whole(online.get("seq")) < 0:
		return "online needs an account and a seq"
	return ""


static func _check_buildings(catalog: Catalog, entries: Variant, next_id: int) -> String:
	if typeof(entries) != TYPE_ARRAY:
		return "buildings must be a list"
	if next_id > BattleVerify.MAX_ID:
		return "next_id must be at most %d" % BattleVerify.MAX_ID
	# Every building's whole footprint, one still at level 0 included: the battle's layout leaves
	# those out, and BaseState.from_dict drops whatever comes second to a cell. An id or a cell is
	# bounded before the grid takes it, since past 32 bits it wraps onto a valid one.
	var taken := BaseGrid.new(catalog.grid_size.x, catalog.grid_size.y)
	var seen: Dictionary[int, bool] = {}
	for entry: Variant in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			return "a building must be an object"
		var id := BaseState.bounded_whole(entry.get("id"))
		if id < 1 or id >= next_id or seen.has(id):
			return "a building's id must be its own, from 1 to below next_id"
		seen[id] = true
		var type: Variant = entry.get("type")
		if typeof(type) != TYPE_STRING or not catalog.has_type(type):
			return "building %d has an unknown type" % id
		var level := BaseState.bounded_whole(entry.get("level"))
		if level < 0 or level > catalog.max_level(type):
			return "building %d has no such level" % id
		var cell: Variant = entry.get("cell")
		if typeof(cell) != TYPE_ARRAY or (cell as Array).size() != 2:
			return "building %d needs a cell [x, y]" % id
		var x := BaseState.bounded_whole(cell[0])
		var y := BaseState.bounded_whole(cell[1])
		var size := catalog.size_of(type)
		if x < 0 or y < 0 or x >= catalog.grid_size.x or y >= catalog.grid_size.y \
				or not taken.is_free(Vector2i(x, y), size):
			return "building %d is off the field or over another" % id
		taken.occupy(id, Vector2i(x, y), size)
	var cc := 0
	var counts: Dictionary[String, int] = {}
	for entry: Dictionary in entries:
		var type := str(entry["type"])
		counts[type] = counts.get(type, 0) + 1
		if type == Catalog.HQ_TYPE:
			cc = int(entry["level"])
	if cc < 1:
		return "no Command Center"
	for type: String in counts:
		if counts[type] > catalog.max_count(type, cc):
			return "%d %s at Command Center %d" % [counts[type], type, cc]
	for entry: Dictionary in entries:
		var type := str(entry["type"])
		var level := int(entry["level"])
		var target := BaseState.bounded_whole(entry.get("target_level"))
		if target < maxi(level, 1) or target > mini(level + 1, catalog.max_level(type)) \
				or BaseState.bounded_whole(entry.get("finish_at")) < 0:
			return "building %d is not being built to a next level" % int(entry["id"])
		if int(catalog.level_stats(type, target).get("requires_cc", 1)) > cc:
			return "%s level %d at Command Center %d" % [type, target, cc]
	return ""


static func _is_amounts(value: Variant) -> bool:
	if typeof(value) != TYPE_DICTIONARY:
		return false
	var amounts: Dictionary = value
	for key: Variant in amounts:
		if BaseState.bounded_whole(amounts[key]) < 0:
			return false
	return true


static func _is_wholes(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	for number: Variant in value:
		if BaseState.bounded_whole(number) < 0:
			return false
	return true


static func _is_queues(value: Variant) -> bool:
	if typeof(value) != TYPE_ARRAY:
		return false
	for entry: Variant in value:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var queue: Dictionary = entry
		if typeof(queue.get("units")) != TYPE_ARRAY or not _is_wholes(queue.get("paid_levels")):
			return false
		for unit: Variant in queue["units"]:
			if typeof(unit) != TYPE_STRING:
				return false
		for key: String in ["building", "done_at", "left"]:
			if BaseState.bounded_whole(queue.get(key)) < 0:
				return false
	return true


static func _without_raids(save: Dictionary) -> Dictionary:
	var trimmed := save.duplicate()
	trimmed.erase("raids")
	return trimmed
