extends TestCase
## League points, tiers and the win bonus (docs/reference/online-rules.md), on the fixture's online
## rules: 30 a win, 20 a loss, one more or less per 10 points of gap up to 10; 40, 70, 100% by
## stars; tier 2 from 600 points.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_points_at_equal_points_scale_by_stars() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(LeagueRules.points_for(catalog, 500, 500, 0), -20)
	assert_eq(LeagueRules.points_for(catalog, 500, 500, 1), 12)
	assert_eq(LeagueRules.points_for(catalog, 500, 500, 2), 21)
	assert_eq(LeagueRules.points_for(catalog, 500, 500, 3), 30)


func test_stars_out_of_range_count_as_the_nearest() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(LeagueRules.points_for(catalog, 500, 500, 7), 30)
	assert_eq(LeagueRules.points_for(catalog, 500, 500, -1), -20)
	assert_eq(LeagueRules.bonus(catalog, 1, 7, {"metal": 1000})["metal"], 100)
	assert_eq(LeagueRules.bonus(catalog, 1, -1, {"metal": 1000})["metal"], 0)


func test_points_shift_with_the_gap() -> void:
	var catalog := Fixtures.online_catalog()
	# [defender - attacker, three stars, no star]
	for row: Array in [[9, 30, -20], [-9, 30, -20], [10, 31, -19], [-10, 29, -21], [100, 40, -10], [-100, 20, -30],
			[5000, 40, -10], [-5000, 20, -30]]:
		assert_eq(LeagueRules.points_for(catalog, 6000, 6000 + int(row[0]), 3), row[1], "win at %d" % row[0])
		assert_eq(LeagueRules.points_for(catalog, 6000, 6000 + int(row[0]), 0), row[2], "loss at %d" % row[0])


func test_points_never_fall_below_zero_and_only_move() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(LeagueRules.points_for(catalog, 0, 0, 0), 0)
	assert_eq(LeagueRules.points_for(catalog, 0, 0, 3), 0)
	assert_eq(LeagueRules.points_for(catalog, 5, 5, 0), -5, "no more than the loser has")
	assert_eq(LeagueRules.points_for(catalog, 5, 5, 3), 5)
	for attacker: int in [0, 1, 19, 20, 21, 30, 31, 500, 9999]:
		for defender: int in [0, 1, 19, 20, 21, 30, 31, 500, 9999]:
			for stars: int in 4:
				var change := LeagueRules.points_for(catalog, attacker, defender, stars)
				assert_true(attacker + change >= 0 and defender - change >= 0, "%d against %d, %d stars: %d" % [
					attacker, defender, stars, change])
				assert_true(change <= 0 if stars == 0 else change >= 0)


## With the shift as large as a defeat's cost, failed attacks lift a defender no higher than the raider's points and
## the gap at which a defeat costs nothing.
func test_what_defenses_gain_dies_out_with_the_gap() -> void:
	var catalog := Fixtures.online_catalog(func(online: Dictionary) -> void: online["league"]["max_shift"] = 20)
	assert_eq(LeagueRules.points_for(catalog, 500, 699, 0), -1)
	assert_eq(LeagueRules.points_for(catalog, 500, 700, 0), 0)
	for raider: int in [0, 7, 500, 1300]:
		for defender: int in range(0, 2000):
			var after := defender - LeagueRules.points_for(catalog, raider, defender, 0)
			assert_true(after <= maxi(defender, raider + 200), "%d against %d ends at %d" % [raider, defender, after])
	# A week of raids on a base nobody beats, by the three nearest it.
	var raiders := [700, 900, 1000, 1200, 1300]
	var points := 1000
	for raid: int in 1000:
		raiders.sort()
		var loss := LeagueRules.points_for(catalog, raiders[-1 - raid % 3], points, 0)
		raiders[-1 - raid % 3] += loss
		points -= loss
	assert_true(points <= 1500, "%d" % points)
	assert_eq(raiders.reduce(func(sum: int, each: int) -> int: return sum + each, points), 6100, "points only moved")


func test_tiers() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(LeagueRules.tier_of(catalog, 0), 1)
	assert_eq(LeagueRules.tier_of(catalog, 599), 1)
	assert_eq(LeagueRules.tier_of(catalog, 600), 2)
	assert_eq(LeagueRules.tier_of(catalog, 100000), 2)
	assert_eq([-1, 0, 1, 2, 3].map(func(tier: int) -> String: return LeagueRules.name_of(catalog, tier)), ["Low", "Low", "Low", "High", "High"])
	assert_eq([0, 599, 600, 9999].map(func(points: int) -> int: return LeagueRules.next_at(catalog, points)), [600, 600, 0, 0])


func test_the_bonus_is_a_share_of_the_capacity() -> void:
	var catalog := Fixtures.online_catalog()
	var capacity := {"metal": 2000, "crystal": 1005, "antimatter": 0}
	assert_eq(LeagueRules.bonus(catalog, 1, 3, capacity),
		{"metal": 200, "crystal": 100, "antimatter": 0} as Dictionary[String, int])
	assert_eq(LeagueRules.bonus(catalog, 2, 1, capacity),
		{"metal": 160, "crystal": 80, "antimatter": 0} as Dictionary[String, int])
	assert_eq(LeagueRules.bonus(catalog, 2, 0, capacity),
		{"metal": 0, "crystal": 0, "antimatter": 0} as Dictionary[String, int])


func test_the_board() -> void:
	var catalog := Fixtures.online_catalog(func(online: Dictionary) -> void: online["matchmaking"]["min_cc"] = 2)
	var cards := []
	for i: int in 30:
		cards.append({"user_id": "u%02d" % i, "name": "N%d" % i, "cc": 2, "points": 1000 - i / 2, "tier": 2})
	cards.append({"user_id": "low", "name": "LOW", "cc": 1, "points": 5000, "tier": 2})
	var ids := func(rows: Array) -> Array: return rows.map(func(row: Dictionary) -> String: return "%d %s" % [row["rank"], row["user_id"]])
	var board := LeagueRules.board(catalog, cards, "u10", 4, 2)
	assert_eq(ids.call(board["top"]), ["1 u01", "2 u00", "3 u03", "4 u02"], "the higher id of two first, and nobody of a low level")
	assert_eq(ids.call(board["around"]), ["10 u08", "11 u11", "12 u10", "13 u13", "14 u12"])
	assert_eq(board["me"], {"user_id": "u10", "name": "N10", "cc": 2, "points": 995, "tier": 2, "rank": 12})
	assert_eq(ids.call(LeagueRules.board(catalog, cards, "u01", 4, 2)["around"]), ["1 u01", "2 u00", "3 u03", "4 u02", "5 u05"])
	assert_eq(ids.call(LeagueRules.board(catalog, cards, "u28", 4, 2)["around"]), ["26 u24", "27 u27", "28 u26", "29 u29", "30 u28"])
	for nobody: String in ["low", "stranger"]:
		var seen := LeagueRules.board(catalog, cards, nobody, 4, 2)
		assert_eq([seen["top"], seen["around"], seen["me"]], [board["top"], [], {}])
	assert_eq(LeagueRules.board(catalog, [], "u10", 4, 2), {"top": [], "around": [], "me": {}})
	assert_eq(ids.call(LeagueRules.board(catalog, cards.slice(0, 2), "u00", 4, 2)["around"]), ["1 u01", "2 u00"])
	var turned: Array = JSON.parse_string(JSON.stringify(cards))
	turned.reverse()
	assert_eq(JSON.stringify(LeagueRules.board(catalog, turned, "u10", 4, 2)), JSON.stringify(board), "whatever the order, and from JSON")
	assert_false(cards[0].has("rank"), "the cards are not changed")
