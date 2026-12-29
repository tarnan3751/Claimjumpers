extends TestCase
## The units that defend a base in a battle (BattleGarrison): what a setup may bring.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_a_setup_without_a_garrison_has_none() -> void:
	var sim := BattleSim.create(Fixtures.battle_catalog(), _setup())
	assert_eq([sim.setup_error, sim.has_garrison(), sim.garrison_count(), sim.garrison_alive()], ["", false, 0, 0])
	sim.run_to_end()
	assert_false(sim.result().has("garrison_lost"))


func test_a_garrison_is_read_and_its_losses_are_told() -> void:
	for data: Dictionary in [_garrison({"melee": 3, "drone": 1}, {"melee": 2}), _garrison({"melee": 3.0}, {"melee": 90}),
			_garrison({}), {}]:
		var sim := BattleSim.create(Fixtures.battle_catalog(), _setup(data))
		assert_eq([sim.setup_error, sim.has_garrison()], ["", true], str(data))
		sim.run_to_end()
		assert_eq(sim.result()["garrison_lost"], {})
		var keys := sim.result().keys()
		var sorted := keys.duplicate()
		sorted.sort()
		assert_eq(keys, sorted, "equal battles give equal text")


func test_a_base_without_the_building_may_bring_one() -> void:
	var setup := Fixtures.battle_setup([["command_center", 9, 9]], {"melee": 1})
	setup["defender"]["garrison"] = _garrison({"melee": 1})
	assert_eq(BattleSim.create(Fixtures.battle_catalog(), setup).setup_error, "")


func test_bad_garrisons_are_refused() -> void:
	var most := BattleSim.MAX_GARRISON
	assert_eq(BattleSim.create(Fixtures.battle_catalog(), _setup(_garrison({"melee": most}))).setup_error, "")
	var cases := {
		"must be an object": [null, 3, [], "melee"],
		"must be objects": [{"units": 3}, {"units": ["melee"]}, {"units": {"melee": 1}, "unit_levels": [2]}],
		"unknown unit 'ghost'": [_garrison({"ghost": 1})],
		"bad count of melee": [_garrison({"melee": -1}), _garrison({"melee": 1.5}), _garrison({"melee": "2"}),
			_garrison({"melee": null})],
		"more than %d units" % most: [_garrison({"melee": most + 1}), _garrison({"gunner": 1, "melee": most}),
			_garrison({"melee": 9007199254740991})],
	}
	for message: String in cases:
		for data: Variant in cases[message]:
			var setup := _setup(data)
			var error := BattleSim.create(Fixtures.battle_catalog(), setup).setup_error
			assert_true(error.contains(message), "%s: %s" % [data, error])
			assert_eq(BattleVerify.run(Fixtures.battle_catalog(), setup, {})["refused"], BattleVerify.ERR_BAD_SETUP, str(data))


func test_a_catalog_without_garrison_rules_refuses_one() -> void:
	var catalog := Fixtures.expedition_catalog()
	assert_true(catalog.garrison.is_empty())
	assert_eq(BattleSim.create(catalog, _setup()).setup_error, "")
	assert_eq(BattleSim.create(catalog, _setup(_garrison({"melee": 1}))).setup_error, "the catalog has no garrison rules")


func test_an_id_says_whose_unit_it_is() -> void:
	assert_true(BattleSim.GARRISON_IDS > BattleSim.MAX_UNITS)


## A Command Center and a hangar, the fixtures' garrison building, attacked by a melee; `garrison` in the defender's part
## unless it is left out.
func _setup(garrison: Variant = false) -> Dictionary:
	var setup := Fixtures.battle_setup([["command_center", 9, 9], ["hangar", 4, 4]], {"melee": 1},
		[Fixtures.deploy(0, "melee", 0, 0)])
	if typeof(garrison) != TYPE_BOOL:
		setup["defender"]["garrison"] = garrison
	return setup


func _garrison(units: Dictionary, levels: Dictionary = {}) -> Dictionary:
	return {"units": units, "unit_levels": levels}
