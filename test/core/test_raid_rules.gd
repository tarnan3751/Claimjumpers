extends TestCase
## The raids of simulated players on one who is away (docs/reference/online-rules.md, **Raids by simulated
## players**), on the fixture's online rules: a battle of 60 s, a raid 300 s after the player was seen or
## the last raid ended and up to 50 s later, three an absence.

const World := preload("res://test/support/online_world.gd")
const Fixtures := preload("res://test/support/fixtures.gd")
const FROM := 10_000

var catalog: Catalog


func before_each() -> void:
	catalog = World.online_catalog()


func _guard(change: Dictionary = {}) -> Dictionary:
	return {"user_id": "ann", "shield_until": 0, "last_seen": FROM, "device": "d", "lock": {}, "attacking": {}}.merged(change, true)


func _away(change: Dictionary = {}) -> Dictionary:
	return {"user_id": "ann", "from": FROM, "to": FROM + 100_000, "fought": 0, "ended_at": 0}.merged(change, true)


func test_an_absence_is_one_a_raid_fits_in() -> void:
	assert_eq(RaidRules.absence(catalog, _guard(), FROM + 359), {}, "the wait and a battle are 360 s")
	assert_eq(RaidRules.absence(catalog, _guard(), FROM + 360),
		{"user_id": "ann", "from": FROM, "to": FROM + 360, "fought": 0, "ended_at": 0})
	assert_eq(RaidRules.absence(catalog, _guard(), FROM - 5), {}, "a clock set back")


func test_when_a_raid_falls() -> void:
	var times := {}
	for seed_value: int in 500:
		var first := RaidRules.falls_at(catalog, _away(), _guard(), FROM, seed_value)
		assert_true(first >= FROM + 300 and first <= FROM + 350, "the first")
		times[first] = true
		assert_eq(RaidRules.falls_at(catalog, _away(), _guard({"shield_until": FROM + 5000}), FROM, seed_value), first + 4700,
			"once the shield has run out, as much later")
		assert_eq(RaidRules.falls_at(catalog, _away({"fought": 1, "ended_at": FROM + 1000}), _guard(), FROM, seed_value),
			first + 1000, "the next, after a raid that earned no shield")
		assert_eq(RaidRules.falls_at(catalog, _away(), _guard(), FROM + 700, seed_value), first + 400,
			"not before the time the base is at")
		assert_eq(RaidRules.falls_at(catalog, _away({"to": first + 60}), _guard(), FROM, seed_value), first, "just in time")
		assert_eq(RaidRules.falls_at(catalog, _away({"to": first + 59}), _guard(), FROM, seed_value), RaidRules.NEVER,
			"its battle would not be over")
	assert_eq(times.size(), 51, "every second of the spread")
	assert_true(RaidRules.falls_at(catalog, _away({"fought": 2, "ended_at": FROM + 9}), _guard(), FROM, 1) > 0, "a third")
	assert_eq(RaidRules.falls_at(catalog, _away({"fought": 3, "ended_at": FROM + 9}), _guard(), FROM, 1), RaidRules.NEVER)
	assert_eq(RaidRules.falls_at(catalog, _away(), _guard({"shield_until": FROM + 100_000}), FROM, 1), RaidRules.NEVER, "shielded")
	var lock := {"attacker": "bob", "attack_id": "x", "until": FROM + 100_001}
	assert_eq(RaidRules.falls_at(catalog, _away(), _guard({"lock": lock}), FROM, 1), RaidRules.NEVER, "an attack open")
	lock["until"] = FROM + 100_000
	assert_true(RaidRules.falls_at(catalog, _away(), _guard({"lock": lock}), FROM, 1) > 0, "one that is over")
	var plain := Fixtures.online_catalog(func(online: Dictionary) -> void: online["raids"]["per_absence"] = 0)
	assert_eq(RaidRules.falls_at(plain, _away(), _guard(), FROM, 1), RaidRules.NEVER, "none at all")


func test_json_changes_no_time() -> void:
	for seed_value: int in 20:
		assert_eq(RaidRules.falls_at(catalog, _json(_away()), _json(_guard({"shield_until": FROM + 307})), FROM, seed_value),
			RaidRules.falls_at(catalog, _away(), _guard({"shield_until": FROM + 307}), FROM, seed_value))


static func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value))
