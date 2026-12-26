class_name BattleVerify
extends RefCounted
## Verifying a battle by running it again (docs/reference/battle.md, **Verifying a battle**): what
## a server does with an attack a player sends, instead of believing the result claimed for it.
## Pure logic: it reads no clock and keeps nothing between calls, and it only reads the catalog, so
## it may run on a worker thread beside another battle.
##
## The setup is BattleSim's, its commands included, and the claim is BattleSim.result()'s. Either
## may come straight from JSON, whose numbers all parse as floats: run() makes the whole ones ints
## in copies of its own, so the answer is the same for a setup of ints and for that setup after a
## JSON round trip, and the caller's dictionaries are left as they were.
##
## Both come from elsewhere, so they are looked over before anything goes through them recursively
## (_is_readable): JSON nested a few hundred deep would otherwise overflow a worker thread's stack
## and end the process. The defender's numbers are held to what the sim's arithmetic carries
## (_is_sound_defender).
##
## Whether the attacker owned the army, and whether the defender is the base attacked, are the
## caller's to check: a setup says what was fought, not what was allowed.

## The commands are not a list of objects with whole ticks in order.
const ERR_BAD_COMMANDS := "bad_commands"
## The setup is nested too deep or has a number out of range, or BattleSim refuses its attacker,
## defender or seed (BattleSim.setup_error), the limits on units and abilities included.
const ERR_BAD_SETUP := "bad_setup"
## More commands than the units and the abilities brought and one surrender.
const ERR_TOO_MANY_COMMANDS := "too_many_commands"
## The battle did not take every command as it was sent.
const ERR_COMMAND_REJECTED := "command_rejected"

## The deepest a setup or a claim may nest. A setup nests five deep (setup, defender, buildings,
## building, cell); the rest is room for keys the sim ignores.
const MAX_DEPTH := 8
## The largest whole number a JSON float holds that no other whole number shares, 2^53 - 1: 2^53 + 1
## rounds to 2^53, so past this a setup of ints and its JSON round trip could get two answers.
const MAX_NUMBER := 9007199254740991
## The most of a resource a defender may store. The sim's largest product is
## stored * loot_pct / 100 * weight, at most MAX_STORED * weight since loot_pct is at most 100, and
## a weight is one building's storage of the resource plus an hour's production of it. So 64 bits
## (9.2e18) hold it up to a weight of 9.2e9, where the shipped data's largest is 800,000; and the
## largest base stores under four million of a resource.
const MAX_STORED := 1000000000
## The largest building id: the layout and its grid keep ids in 32 bits.
const MAX_ID := 0x7FFFFFFF

## The parts of a result a claim is held to.
const CLAIMED := ["hash", "loot", "stars", "destruction", "ticks", "deployed"]


## Runs the setup to its end: {"result": Dictionary, "matches": bool, "refused": String}.
## `result` is the run's own, which stands whatever was claimed; `matches` is whether the claim
## agrees with it on every part in CLAIMED (its other keys are not read, and a claim that cannot be
## read is one that does not agree: it never decides the result); `refused` is "" or an ERR_* code
## when the setup cannot be honoured, and then `result` is empty and `matches` false. A list of
## commands cut short is a battle like any other: it runs on to its end with what was deployed.
static func run(catalog: Catalog, setup: Dictionary, claimed: Dictionary) -> Dictionary:
	# Longer than any battle's: refused before the list is read. What was brought is checked below.
	var sent: Variant = setup.get("commands")
	if typeof(sent) == TYPE_ARRAY \
			and (sent as Array).size() > BattleSim.MAX_UNITS + BattleSim.MAX_ABILITIES + 1:
		return _refusal(ERR_TOO_MANY_COMMANDS)
	if not _is_readable(setup):
		return _refusal(ERR_BAD_SETUP)
	var whole: Dictionary = Catalog.ints(setup)
	if not _are_commands(whole.get("commands")):
		return _refusal(ERR_BAD_COMMANDS)
	var commands: Array = whole["commands"]
	if not _is_sound_defender(catalog, whole.get("defender", {})):
		return _refusal(ERR_BAD_SETUP)
	var sim := BattleSim.create(catalog, whole)
	if sim.setup_error != "":
		return _refusal(ERR_BAD_SETUP)
	if commands.size() > sim.army.left_total() + sim.abilities.left_total() + 1:
		return _refusal(ERR_TOO_MANY_COMMANDS)
	sim.run_to_end()
	var result := sim.result()
	if not _took_all(commands, result["commands"]):
		return _refusal(ERR_COMMAND_REJECTED)
	var claim := _part(claimed, CLAIMED)
	return {"result": result, "refused": "",
		"matches": _is_readable(claim) and Catalog.ints(claim) == _part(result, CLAIMED)}


static func _refusal(code: String) -> Dictionary:
	return {"result": {}, "matches": false, "refused": code}


## Whether `value` can be converted and compared safely: nested no deeper than MAX_DEPTH, every
## number finite and no larger than MAX_NUMBER (an int() of a float past 64 bits may differ from one
## processor to another). Walks with a stack of its own, never recursing.
static func _is_readable(value: Variant) -> bool:
	var waiting := [value]
	var depths: Array[int] = [1]
	while not waiting.is_empty():
		var next: Variant = waiting.pop_back()
		var depth: int = depths.pop_back()
		var inside: Array = []
		match typeof(next):
			TYPE_INT:
				var number: int = next
				if number > MAX_NUMBER or number < -MAX_NUMBER:
					return false
				continue
			TYPE_FLOAT:
				var real: float = next
				if not is_finite(real) or absf(real) > float(MAX_NUMBER):
					return false
				continue
			TYPE_DICTIONARY:
				inside = (next as Dictionary).values()
			TYPE_ARRAY:
				inside = next
			_:
				continue
		if depth > MAX_DEPTH:
			return false
		for item: Variant in inside:
			waiting.append(item)
			depths.append(depth + 1)
	return true


## Whether the defender's numbers fit the sim's: the stored amounts whole and at most MAX_STORED,
## each building's id at most MAX_ID and its cell in the grid (a larger one would wrap round to
## another). The rest is the sim's to refuse.
static func _is_sound_defender(catalog: Catalog, defender: Variant) -> bool:
	if typeof(defender) != TYPE_DICTIONARY:
		return false
	var stored: Variant = (defender as Dictionary).get("resources", {})
	var buildings: Variant = (defender as Dictionary).get("buildings", [])
	if typeof(stored) != TYPE_DICTIONARY or typeof(buildings) != TYPE_ARRAY:
		return false
	for res: String in catalog.resources:
		var amount := BattleMath.whole((stored as Dictionary).get(res, 0))
		if amount < 0 or amount > MAX_STORED:
			return false
	for entry: Variant in buildings:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var building: Dictionary = entry
		if BattleMath.whole(building.get("id")) > MAX_ID or typeof(building.get("cell")) != TYPE_ARRAY:
			return false
		var cell: Array = building["cell"]
		if cell.size() != 2:
			return false
		var x := BattleMath.whole(cell[0])
		var y := BattleMath.whole(cell[1])
		if x < 0 or y < 0 or x >= catalog.grid_size.x or y >= catalog.grid_size.y:
			return false
	return true


static func _are_commands(commands: Variant) -> bool:
	if typeof(commands) != TYPE_ARRAY:
		return false
	var last := 0
	for command: Variant in commands:
		if typeof(command) != TYPE_DICTIONARY:
			return false
		var tick := BattleMath.whole((command as Dictionary).get("tick"))
		if tick < last:
			return false
		last = tick
	return true


## Whether the battle's log is the list sent: every command, each as it was sent (keys the sim does
## not log are ignored).
static func _took_all(commands: Array, accepted: Array) -> bool:
	if accepted.size() != commands.size():
		return false
	for i: int in commands.size():
		var logged: Dictionary = accepted[i]
		if _part(commands[i], logged.keys()) != logged:
			return false
	return true


## The entries of `data` under `keys`, null where it has none.
static func _part(data: Dictionary, keys: Array) -> Dictionary:
	var part := {}
	for key: Variant in keys:
		part[key] = data.get(key)
	return part
