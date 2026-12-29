extends TestCase
## Wars between alliances (docs/reference/online-rules.md, **Wars**): so far, their phases.


func _war(closed_at: int = 0) -> Dictionary:
	return {"war_id": "a war", "matched_at": 100, "battle_at": 1100, "ends_at": 6100, "closed_at": closed_at}


func test_the_phases_at_their_edges() -> void:
	for case: Array in [[100, WarRules.PREP], [1099, WarRules.PREP], [1100, WarRules.BATTLE], [6099, WarRules.BATTLE],
			[6100, WarRules.COUNTING], [1 << 40, WarRules.COUNTING]]:
		assert_eq(WarRules.phase(_war(), case[0]), case[1], "at %d" % case[0])
	assert_eq(WarRules.phase(_war(6100), 6100), WarRules.ENDED)
	assert_eq(WarRules.phase(_war(300), 400), WarRules.ENDED, "a disbanded side ends it before its battle")


func test_the_phases_through_json() -> void:
	var read: Dictionary = JSON.parse_string(JSON.stringify(_war()))
	assert_eq(WarRules.phase(read, 1100), WarRules.BATTLE, "every number a float")
