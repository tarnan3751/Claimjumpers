extends TestCase
## The outpost generator's stamp (OutpostGenerator.rules_stamp): it changes with everything the
## generator reads and with nothing else; and the fields it stands for, pinned whole.

const Fixtures := preload("res://test/support/fixtures.gd")

## The numbers the generator does not read, by the key they stand under. A number under any other key
## of the rules or the buildings must change the stamp, so a new field of the data is either hashed or
## listed here.
const NOT_READ := ["cost", "build_seconds", "hp", "damage", "fire_ms", "builders", "capacity", "splash_units",
	"shell_ms", "shield_hp", "shield_regen", "shield_delay_ms", "hold_ms", "stun_ms", "scan_seconds", "seconds",
	"search_cells", "start"]
## Whole fields as JSON, the first sixteen digits of their SHA-256. PINNED: every field of sector seed
## 7, epoch 0, at each Command Center level, on the fixture's own rules, whose few walls build the
## fallbacks and the smallest designs. PINNED_DESIGNS: for each design, given room (Fixtures.
## roomy_catalog), the first field built of each of its variants at Command Center 6 and at 10; and
## the compact fallback's, at 1 to 5 with every wall built.
const PINNED := "3b3409365f130ad4"
const PINNED_DESIGNS := {
	"fort": "4a837b8fb2247a30", "keep": "5581bd10e72db98c", "horseshoe": "edeec26b1a56e130",
	"twin": "2d79950ee858de9c", "citadel": "491105680c479a62", "pinwheel": "f0feedcc00741501",
	"bastions": "f18c184ca8d42a8f", "courtyard": "a764cbc22c52e8c4", "compact": "c0da5310b8d8a16e",
}
const MOVED := "%s: what the generator lays out moved. If its code changed, kept raids are laid out as other " \
	+ "fields: bump OutpostGenerator.GENERATOR_VERSION and update the pin. If only the fixture data changed, " \
	+ "update the pin alone."

var _rules: Dictionary
var _buildings: Dictionary


func before_each() -> void:
	_rules = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.EXPEDITION_RULES))
	_buildings = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.EXPEDITION_BUILDINGS))
	# Room for each number to go up by one and the rules still to hold.
	_rules["expedition"]["fields_min"] = 5.0
	for band: Dictionary in _rules["expedition"]["bands"]:
		band["fields_min"] = 1.0
		band["fields_max"] = 3.0
		band["level_offset"] = -2.0


func test_the_same_data_gives_the_same_stamp() -> void:
	var stamp := _stamp()
	assert_eq(stamp, _stamp())
	assert_true(stamp.begins_with("%d-" % OutpostGenerator.GENERATOR_VERSION), stamp)
	assert_eq(stamp.length(), str(OutpostGenerator.GENERATOR_VERSION).length() + 17)
	var cheap := _catalog()
	cheap.apply_dev_cheats()
	assert_eq(OutpostGenerator.rules_stamp(cheap), stamp, "the dev cheats change prices and times only")


func test_every_number_the_generator_reads_changes_it() -> void:
	var stamp := _stamp()
	var counts := {"read": 0, "not read": 0}
	for data: Dictionary in [_rules, _buildings]:
		_change_each(data, "", false, stamp, counts)
	assert_eq(_stamp(), stamp, "each number was put back")
	assert_true(counts["read"] > 300 and counts["not read"] > 100, str(counts))


func test_what_is_not_a_number_changes_it_too() -> void:
	_check_change("a target", _buildings["turret"], "targets", "both")
	_check_change("a class", _buildings["mine"], "category", "army")
	_check_change("the wall", _rules["battle"], "wall", "academy")
	_check_change("a band's id", _rules["expedition"]["bands"][0], "id", "gentle")


func test_names_do_not_change_it() -> void:
	var stamp := _stamp()
	_buildings["turret"]["name"] = "Gun"
	_rules["resources"][0]["color"] = "ffffff"
	assert_eq(_stamp(), stamp)


func test_the_order_of_the_bands_and_the_types_changes_it() -> void:
	var stamp := _stamp()
	(_rules["expedition"]["bands"] as Array).reverse()
	assert_true(_stamp() != stamp, "a field's band is by its place")
	(_rules["expedition"]["bands"] as Array).reverse()
	assert_eq(_stamp(), stamp)
	var keys := _buildings.keys()
	keys.reverse()
	var reversed := {}
	for key: Variant in keys:
		reversed[key] = _buildings[key]
	_buildings = reversed
	assert_true(_stamp() != stamp, "the roster is drawn in the types' order")


func test_a_catalog_without_expeditions_has_a_stamp() -> void:
	assert_true(OutpostGenerator.rules_stamp(Fixtures.catalog()).begins_with("%d-" % OutpostGenerator.GENERATOR_VERSION))


func test_a_band_changed_lays_a_kept_field_out_differently_and_says_so() -> void:
	# What the stamp is for: the battle's rules are the same, the field is not.
	var before := Fixtures.expedition_catalog()
	var after := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		for band: Dictionary in rules["expedition"]["bands"]:
			band["density_pct"] = 40)
	var capacity: Dictionary[String, int] = {"metal": 1000, "crystal": 1000}
	assert_true(JSON.stringify(OutpostGenerator.generate_field(before, 7, 0, 0, 5, capacity))
		!= JSON.stringify(OutpostGenerator.generate_field(after, 7, 0, 0, 5, capacity)))
	assert_eq(BattleSim.rules_stamp(after), BattleSim.rules_stamp(before))
	assert_true(OutpostGenerator.rules_stamp(after) != OutpostGenerator.rules_stamp(before))


func test_the_fields_are_pinned_whole() -> void:
	var catalog := Fixtures.expedition_catalog()
	var capacity: Dictionary[String, int] = {"metal": 100000, "crystal": 80000, "antimatter": 3000}
	var fields := []
	for cc: int in range(1, catalog.max_cc_level() + 1):
		for index: int in Sector.field_count_of(catalog, 7, 0):
			fields.append(OutpostGenerator.generate_field(catalog, 7, 0, index, cc, capacity))
	assert_eq(JSON.stringify(fields).sha256_text().left(16), PINNED, MOVED % "the fixture's fields")


func test_every_variant_of_every_design_is_pinned_whole() -> void:
	for design: String in Catalog.OUTPOST_DESIGNS:
		_check_design(design, Fixtures.roomy_catalog({design: 1}), [6, 10])
	# The fallback of a field whose walls do not reach round its design: the fixture's low levels.
	_check_design("compact", Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		for band: Dictionary in rules["expedition"]["bands"]:
			band["designs"] = {"fort": 1}
			band["wall_pct"] = 100), [1, 2, 3, 4, 5])


## The first field built of each variant of `design` on `catalog`, at each of the levels `ccs`, hashed
## against PINNED_DESIGNS; every variant is among them.
func _check_design(design: String, catalog: Catalog, ccs: Array[int]) -> void:
	var first := {}
	var variants := {}
	for cc: int in ccs:
		var capacity: Dictionary[String, int] = {"metal": 2000 * cc, "crystal": 2000 * cc, "antimatter": 100 * cc}
		var seen := 0
		for seed_value: int in range(1, 31):
			for index: int in Sector.field_count_of(catalog, seed_value, 0):
				var field := OutpostGenerator.generate_field(catalog, seed_value, 0, index, cc, capacity)
				var key := "%d:%d" % [cc, field["variant"]]
				if field["design"] == design and not first.has(key):
					first[key] = field
					variants[field["variant"]] = true
					seen += 1
			if seen == OutpostDesigns.VARIANTS:
				break
	assert_eq(variants.size(), OutpostDesigns.VARIANTS, "%s is pinned in every variant: %s" % [design, first.keys()])
	assert_eq(JSON.stringify(first).sha256_text().left(16), PINNED_DESIGNS.get(design), MOVED % design)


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
			var changed := _catalog()
			assert_false(changed.expedition.is_empty(), "%s: the rules still hold" % where)
			assert_eq(OutpostGenerator.rules_stamp(changed) == stamp, skip,
				"%s: the stamp stays only when the generator does not read it" % where)
			node[key] = value
			counts["not read" if skip else "read"] += 1


func _check_change(what: String, node: Dictionary, key: String, value: Variant) -> void:
	var stamp := _stamp()
	var before: Variant = node[key]
	node[key] = value
	assert_true(_stamp() != stamp, what)
	node[key] = before


func _stamp() -> String:
	return OutpostGenerator.rules_stamp(_catalog())


func _catalog() -> Catalog:
	return Catalog.from_json(JSON.stringify(_rules, "", false), JSON.stringify(_buildings, "", false),
		FileAccess.get_file_as_string(Fixtures.UNITS))
