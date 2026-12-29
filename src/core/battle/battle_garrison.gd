class_name BattleGarrison
extends RefCounted
## The units that defend a base in a battle (docs/reference/battle.md, **The garrison**): those others gave the defender,
## which stand in the building rules.battle.garrison names. Pure logic.
##
## A battle has one only when its setup does, so a battle without a garrison runs, and hashes, as if there were no such
## thing. Units are indexed 0..count-1 in the order they come out; a unit's id is BattleSim.GARRISON_IDS + its index + 1.

## Per unit type, in sorted order: its id, how many the setup brought and how many have fallen.
var type_names: PackedStringArray = PackedStringArray()
var brought: PackedInt32Array = PackedInt32Array()
var fallen: PackedInt32Array = PackedInt32Array()
## The units that have come out, and those of them that stand.
var count: int = 0
var alive: int = 0


## Reads the setup's garrison, {"units": {unit: count}, "unit_levels": {unit: level}}. Returns "" or why it is refused, a
## total above BattleSim.MAX_GARRISON included. The types are taken in sorted order, as the army's are, whatever order the
## dictionary holds them in.
func setup(catalog: Catalog, data: Variant) -> String:
	if catalog.garrison.is_empty():
		return "the catalog has no garrison rules"
	if typeof(data) != TYPE_DICTIONARY:
		return "the garrison must be an object"
	var units: Variant = (data as Dictionary).get("units", {})
	var levels: Variant = (data as Dictionary).get("unit_levels", {})
	if typeof(units) != TYPE_DICTIONARY or typeof(levels) != TYPE_DICTIONARY:
		return "the garrison's units and unit_levels must be objects"
	var counts: Dictionary = units
	var names: Array[String] = []
	for unit: Variant in counts:
		names.append(str(unit))
	names.sort()
	var total := 0
	for name: String in names:
		if not catalog.has_unit(name):
			return "the garrison has unknown unit '%s'" % name
		var number := BattleMath.whole(counts[name])
		if number < 0:
			return "the garrison has a bad count of %s" % name
		if number > BattleSim.MAX_GARRISON - total:
			return "the garrison has more than %d units" % BattleSim.MAX_GARRISON
		type_names.append(name)
		brought.append(number)
		fallen.append(0)
		total += number
	return ""


## How many of each type have fallen, {unit: count}, those with none left out.
func lost() -> Dictionary:
	var counts := {}
	for t: int in type_names.size():
		if fallen[t] > 0:
			counts[type_names[t]] = fallen[t]
	return counts
