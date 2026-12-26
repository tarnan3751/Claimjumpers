extends TestCase
## The scripted attacks: the whole army and every ability used, legal, in tick order, and the same
## every time.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_every_strategy_uses_everything_legally() -> void:
	var catalog := Fixtures.battle_catalog()
	for strategy: String in ScriptedAttack.STRATEGIES:
		for seed_value: int in range(1, 9):
			var where := "%s, seed %d" % [strategy, seed_value]
			var setup := _setup()
			setup["commands"] = ScriptedAttack.commands(catalog, setup, strategy, seed_value)
			var result := BattleSim.run(catalog, setup)
			assert_eq(result.get("commands", []).size(), 13, where + ": none refused")
			assert_eq(result.get("deployed"), {"drone": 2, "gunner": 4, "hunter": 3}, where)
			assert_eq(result.get("abilities_used"), {"burst": 1, "strike": 2, "swarm": 1}, where)


func test_the_same_seed_gives_the_same_attack() -> void:
	var catalog := Fixtures.battle_catalog()
	for strategy: String in ScriptedAttack.STRATEGIES:
		var setup := _setup()
		var first := ScriptedAttack.commands(catalog, setup, strategy, 5)
		assert_eq(setup, _setup(), "the setup is left as it was")
		setup["commands"] = first
		assert_eq(ScriptedAttack.commands(catalog, setup, strategy, 5), first, strategy)
		assert_true(ScriptedAttack.commands(catalog, setup, strategy, 6) != first, strategy + ": another seed")


func test_abilities_do_not_change_the_deploys() -> void:
	var catalog := Fixtures.battle_catalog()
	var with := ScriptedAttack.commands(catalog, _setup(), "edge", 3)
	var setup := _setup()
	setup["attacker"].erase("abilities")
	var without := ScriptedAttack.commands(catalog, setup, "edge", 3)
	assert_eq(with.filter(func(command: Dictionary) -> bool: return command["op"] == "deploy"), without)


func test_waves_send_the_tanks_first() -> void:
	# The hunter (hull 1000) is the only tank.
	for command: Dictionary in ScriptedAttack.commands(Fixtures.battle_catalog(), _setup(), "waves", 2):
		if command["op"] == "deploy":
			var tick: int = command["tick"]
			assert_eq(tick < ScriptedAttack.WAVE_GAP_TICKS, command["unit"] == "hunter", str(command))


func test_a_level_that_is_not_a_number_is_level_1() -> void:
	# As the sim takes it.
	var catalog := Fixtures.battle_catalog()
	var setup := _setup()
	var drawn := ScriptedAttack.commands(catalog, setup, "waves", 2)
	for level: Variant in [{}, [], null, "two", 1.5, -3]:
		setup["attacker"]["unit_levels"] = {"hunter": level, "gunner": level}
		assert_eq(ScriptedAttack.commands(catalog, setup, "waves", 2), drawn, str(level))


func test_no_attack_without_a_strategy_a_setup_or_a_cell() -> void:
	var catalog := Fixtures.battle_catalog()
	assert_eq(ScriptedAttack.commands(catalog, _setup(), "tunnel", 1), [])
	assert_eq(ScriptedAttack.commands(catalog, Fixtures.battle_setup([], {"ghost": 1}), "edge", 1), [])
	# A 2x2 Command Center covers the whole of a 2x2 field.
	assert_eq(ScriptedAttack.commands(Fixtures.battle_catalog(Vector2i(2, 2)),
		Fixtures.battle_setup([["command_center", 0, 0]], {"melee": 1}), "random", 1), [])


func _setup() -> Dictionary:
	var setup := Fixtures.battle_setup([["command_center", 9, 9], ["turret", 6, 6], ["tower", 13, 13],
		["wall", 5, 5]], {"hunter": 3, "gunner": 4, "drone": 2})
	setup["attacker"]["abilities"] = {"strike": 2, "swarm": 1, "burst": 1}
	return setup
