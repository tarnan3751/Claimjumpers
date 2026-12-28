extends TestCase
## Shields (docs/reference/online-rules.md), on the fixture's online rules: 100, 200 and 300 s by
## stars, 50 s an attack's cost, 1000 s for a new player.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_a_defense_earns_a_shield_by_stars() -> void:
	var catalog := Fixtures.online_catalog()
	var earned: Array[int] = []
	for stars: int in 4:
		earned.append(ShieldRules.shield_after(catalog, stars))
	assert_eq(earned, [0, 100, 200, 300] as Array[int])
	assert_eq(ShieldRules.shield_after(catalog, -1), 0, "the nearest")
	assert_eq(ShieldRules.shield_after(catalog, 7), 300, "the nearest")


func test_attacking_costs_part_of_a_shield() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(ShieldRules.after_attacking(catalog, 1100, 1000), 1050)
	assert_eq(ShieldRules.after_attacking(catalog, 1050, 1000), 1000)
	assert_eq(ShieldRules.after_attacking(catalog, 1001, 1000), 1000, "not before now")
	assert_eq(ShieldRules.after_attacking(catalog, 1000, 1000), 1000, "already over")
	assert_eq(ShieldRules.after_attacking(catalog, 0, 1000), 0, "never had one")


func test_a_new_player_is_shielded() -> void:
	assert_eq(ShieldRules.new_player_until(Fixtures.online_catalog(), 5000), 6000)
