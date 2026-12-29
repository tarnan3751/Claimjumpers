extends TestCase
## The battle rules' stamp (BattleSim.rules_stamp): it changes with everything the sim reads and
## with nothing else.

const Fixtures := preload("res://test/support/fixtures.gd")

## The numbers a battle does not read, by the key they stand under. A number under any other key
## must change the stamp, so a new field of the data is either hashed or listed here.
const NOT_READ := ["cost", "build_seconds", "requires_cc", "max_count", "builders", "capacity",
	"producer_level", "housing", "train_seconds", "train_cost", "research_cost", "research_seconds",
	"requires_lab", "make_seconds", "make_cost", "requires_foundry", "start"]

var _rules: Dictionary
var _buildings: Dictionary
var _units: Dictionary
var _abilities: Dictionary


func before_each() -> void:
	_rules = _read(Fixtures.RULES)
	_buildings = _read(Fixtures.BUILDINGS)
	_units = _read(Fixtures.UNITS)
	_units.merge(_read(Fixtures.BATTLE_UNITS))
	_abilities = _read(Fixtures.ABILITIES)


func test_the_same_data_gives_the_same_stamp() -> void:
	var stamp := _stamp()
	assert_eq(stamp, _stamp())
	assert_true(stamp.begins_with("%d-" % BattleSim.RULES_VERSION), stamp)
	assert_eq(stamp.length(), str(BattleSim.RULES_VERSION).length() + 17)
	assert_eq(BattleSim.rules_stamp(_catalog(true)), stamp, "the dev cheats change prices and times only")


func test_every_number_a_battle_reads_changes_it() -> void:
	var stamp := _stamp()
	var counts := {"read": 0, "not read": 0}
	for data: Dictionary in [_rules, _buildings, _units, _abilities]:
		_change_each(data, "", false, stamp, counts)
	assert_eq(_stamp(), stamp, "each number was put back")
	assert_true(counts["read"] > 150 and counts["not read"] > 100, str(counts))


func test_what_is_not_a_number_changes_it_too() -> void:
	_check_change("a target", _buildings["turret"], "targets", "both")
	_check_change("hidden", _buildings["sentry"], "hidden", false)
	_check_change("a class", _buildings["mine"], "category", "army")
	_check_change("the wall", _rules["battle"], "wall", "academy")
	_check_change("where a garrison is", _rules["battle"]["garrison"], "building", "lab")
	_check_change("a unit's class", _units["melee"], "class", "air")
	_check_change("what a unit hits", _units["melee"], "targets", "both")
	_check_change("a preference", _units["melee"], "prefers", "wall")
	_check_change("a self-destruction", _units["breaker"], "self_destruct", false)
	_check_change("an effect", _abilities["burst"], "effect", "swarm")


func test_names_do_not_change_it() -> void:
	var stamp := _stamp()
	_buildings["turret"]["name"] = "Gun"
	_units["melee"]["crew"] = "human"
	_rules["resources"][0]["color"] = "ffffff"
	assert_eq(_stamp(), stamp)


func test_the_order_of_the_abilities_changes_it() -> void:
	# An ability's place is in the state hash; a unit's or a building type's is not.
	var stamp := _stamp()
	_units = _reversed(_units)
	_buildings = _reversed(_buildings)
	assert_eq(_stamp(), stamp)
	_abilities = _reversed(_abilities)
	assert_true(_stamp() != stamp)


## Adds one to each number under `node` in turn and checks the stamp, putting it back after.
func _change_each(node: Variant, path: String, ignored: bool, stamp: String, counts: Dictionary) -> void:
	var keys: Array = node.keys() if typeof(node) == TYPE_DICTIONARY else range((node as Array).size())
	for key: Variant in keys:
		var value: Variant = node[key]
		var where := "%s/%s" % [path, key]
		var skip := ignored or NOT_READ.has(key)
		if typeof(value) == TYPE_DICTIONARY or typeof(value) == TYPE_ARRAY:
			_change_each(value, where, skip, stamp, counts)
		elif typeof(value) == TYPE_FLOAT:
			node[key] = value + 1.0
			assert_eq(_stamp() == stamp, skip, "%s: the stamp stays only when a battle does not read it" % where)
			node[key] = value
			counts["not read" if skip else "read"] += 1


func _check_change(what: String, node: Dictionary, key: String, value: Variant) -> void:
	var stamp := _stamp()
	var before: Variant = node[key]
	node[key] = value
	assert_true(_stamp() != stamp, what)
	node[key] = before


func _stamp() -> String:
	return BattleSim.rules_stamp(_catalog())


func _catalog(cheats: bool = false) -> Catalog:
	var catalog := Catalog.from_json(JSON.stringify(_rules, "", false), JSON.stringify(_buildings, "", false),
		JSON.stringify(_units, "", false), JSON.stringify(_abilities, "", false))
	if cheats:
		catalog.apply_dev_cheats()
	return catalog


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _reversed(data: Dictionary) -> Dictionary:
	var keys := data.keys()
	keys.reverse()
	var other := {}
	for key: Variant in keys:
		other[key] = data[key]
	return other
