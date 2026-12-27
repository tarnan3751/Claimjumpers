extends TestCase
## Who a player can attack (docs/reference/online-rules.md), on the fixture's online rules: one
## Command Center level either way, 100 points and 50 at a time wider, two targets, 10 s unseen.

const Fixtures := preload("res://test/support/fixtures.gd")
const NOW := 10000


func test_each_reason_a_player_cannot_be_attacked() -> void:
	var catalog := Fixtures.online_catalog()
	assert_eq(Matchmaking.check_guard(catalog, _guard({}), NOW), "")
	assert_eq(Matchmaking.check_guard(catalog, _guard({"shield_until": NOW + 1}), NOW), Matchmaking.ERR_SHIELDED)
	assert_eq(Matchmaking.check_guard(catalog, _guard({"shield_until": NOW}), NOW), "", "over")
	assert_eq(Matchmaking.check_guard(catalog, _guard({"lock": _lock(NOW + 1)}), NOW), Matchmaking.ERR_LOCKED)
	assert_eq(Matchmaking.check_guard(catalog, _guard({"lock": _lock(NOW)}), NOW), "", "expired")
	assert_eq(Matchmaking.check_guard(catalog, _guard({"last_seen": NOW - 9}), NOW), Matchmaking.ERR_SEEN)
	assert_eq(Matchmaking.check_guard(catalog, _guard({"last_seen": NOW - 10}), NOW), "")


func test_the_levels_that_can_meet() -> void:
	var catalog := Fixtures.online_catalog(func(online: Dictionary) -> void:
		online["matchmaking"]["min_cc"] = 2)
	assert_eq(Matchmaking.check_levels(catalog, 1, 2), BaseState.ERR_CC_LEVEL)
	assert_eq(Matchmaking.check_levels(catalog, 2, 1), Matchmaking.ERR_LEVELS, "below the least")
	assert_eq(Matchmaking.check_levels(catalog, 5, 4), "")
	assert_eq(Matchmaking.check_levels(catalog, 5, 6), "")
	assert_eq(Matchmaking.check_levels(catalog, 5, 3), Matchmaking.ERR_LEVELS)
	assert_eq(Matchmaking.check_levels(catalog, 5, 7), Matchmaking.ERR_LEVELS)


func test_only_players_who_can_be_attacked_are_offered() -> void:
	var catalog := Fixtures.online_catalog()
	var cards := [_card("me", 5, 500), _card("shielded", 5, 500), _card("locked", 5, 500), _card("seen", 5, 500),
		_card("high", 7, 500), _card("low", 3, 500), _card("recent", 5, 500), _card("unguarded", 5, 500),
		_card("open", 6, 500)]
	var guards := _guards(cards)
	guards["shielded"]["shield_until"] = NOW + 5
	guards["locked"]["lock"] = _lock(NOW + 5)
	guards["seen"]["last_seen"] = NOW
	guards.erase("unguarded")
	for seed_value: int in 20:
		assert_eq(_ids(Matchmaking.pick(catalog, cards[0], cards, guards, ["recent"], seed_value, NOW)), ["open"])
	assert_eq(Matchmaking.pick(catalog, cards[0], [], {}, [], 1, NOW), [] as Array[Dictionary])


func test_the_window_widens_only_as_far_as_it_must() -> void:
	var catalog := Fixtures.online_catalog()
	var me := _card("me", 5, 1000)
	# Two within 100: nobody further is ever drawn.
	var near := [_card("a", 5, 900), _card("b", 5, 1100), _card("c", 5, 1101)]
	# One within 100, so 150: b and c, but not d at 151.
	var wider := [_card("a", 5, 950), _card("b", 5, 1101), _card("c", 5, 850), _card("d", 5, 1151)]
	var drawn := {}
	for seed_value: int in 60:
		var ids := _ids(Matchmaking.pick(catalog, me, near, _guards(near), [], seed_value, NOW))
		ids.sort()
		assert_eq(ids, ["a", "b"])
		for id: String in _ids(Matchmaking.pick(catalog, me, wider, _guards(wider), [], seed_value, NOW)):
			drawn[id] = true
	var seen := drawn.keys()
	seen.sort()
	assert_eq(seen, ["a", "b", "c"])
	var far := [_card("a", 5, 9000)]
	assert_eq(_ids(Matchmaking.pick(catalog, me, far, _guards(far), [], 1, NOW)), ["a"], "all there are")


func test_the_same_inputs_give_the_same_picks_whatever_their_order() -> void:
	var catalog := Fixtures.online_catalog()
	var cards := []
	for i: int in 30:
		cards.append(_card("p%02d" % i, 5, 480 + i))
	var guards := _guards(cards)
	var backwards := cards.duplicate()
	backwards.reverse()
	var sets := {}
	for seed_value: int in 50:
		var picked := Matchmaking.pick(catalog, _card("me", 5, 500), cards, guards, ["p03", "p04"], seed_value, NOW)
		assert_eq(picked.size(), 2)
		assert_true(picked[0]["user_id"] != picked[1]["user_id"])
		var text := JSON.stringify(picked)
		assert_eq(JSON.stringify(Matchmaking.pick(catalog, _card("me", 5, 500), backwards, _guards(backwards),
			["p04", "p03"], seed_value, NOW)), text)
		var parsed: Array = JSON.parse_string(JSON.stringify([_card("me", 5, 500), cards, guards]))
		assert_eq(JSON.stringify(Matchmaking.pick(catalog, parsed[0], parsed[1], parsed[2], ["p03", "p04"],
			seed_value, NOW)), text, "through JSON")
		sets[text] = true
	assert_true(sets.size() > 40, "seeds one apart draw different sets: %d" % sets.size())


func test_a_player_listed_twice_is_offered_once() -> void:
	var catalog := Fixtures.online_catalog()
	var cards := [_card("a", 5, 500), _card("a", 5, 520), _card("a", 5, 500), _card("b", 5, 500)]
	var backwards := cards.duplicate()
	backwards.reverse()
	for seed_value: int in 40:
		var picked := Matchmaking.pick(catalog, _card("me", 5, 500), cards, _guards(cards), [], seed_value, NOW)
		var ids := _ids(picked)
		ids.sort()
		assert_eq(ids, ["a", "b"])
		assert_eq(JSON.stringify(Matchmaking.pick(catalog, _card("me", 5, 500), backwards, _guards(cards), [],
			seed_value, NOW)), JSON.stringify(picked), "the same card of a, whatever the order")


func test_the_draw_leans_to_nobody() -> void:
	var catalog := Fixtures.online_catalog()
	var cards := []
	for i: int in 8:
		cards.append(_card("p%d" % i, 5, 500))
	var guards := _guards(cards)
	var counts := {}
	for seed_value: int in 4000:
		for id: String in _ids(Matchmaking.pick(catalog, _card("me", 5, 500), cards, guards, [], seed_value, NOW)):
			counts[id] = int(counts.get(id, 0)) + 1
	for id: String in counts:
		assert_true(absi(int(counts[id]) - 1000) < 150, "%s drawn %d times of about 1000" % [id, counts[id]])


func test_when_a_new_set_is_free() -> void:
	var catalog := Fixtures.online_catalog()
	var left := func(change: Dictionary, now: int) -> int:
		return Matchmaking.refresh_seconds_left(catalog, {"offered_at": NOW, "attacked_at": 0, "fought": false,
			"targets": ["bob"]}.merged(change, true), now)
	assert_eq(Matchmaking.refresh_seconds_left(catalog, {}, NOW), 0, "none offered yet")
	assert_eq(left.call({"offered_at": 0}, NOW), 0)
	assert_eq(left.call({}, NOW), 100)
	assert_eq(left.call({}, NOW + 99), 1)
	assert_eq(left.call({}, NOW + 500), 0)
	assert_eq(left.call({"attacked_at": NOW + 20}, NOW + 30), 70, "an attack begun from it earns nothing yet")
	assert_eq(left.call({"attacked_at": NOW + 20, "fought": true}, NOW + 30), 0, "one that was fought does")


func _card(id: String, cc: int, points: int) -> Dictionary:
	return {"user_id": id, "name": id, "cc": cc, "points": points, "tier": 1}


func _guard(change: Dictionary) -> Dictionary:
	var guard := {"user_id": "x", "shield_until": 0, "last_seen": 0, "device": "", "lock": {}, "attacking": {}}
	guard.merge(change, true)
	return guard


func _guards(cards: Array) -> Dictionary:
	var guards := {}
	for card: Dictionary in cards:
		guards[card["user_id"]] = _guard({"user_id": card["user_id"]})
	return guards


func _lock(until: int) -> Dictionary:
	return {"attacker": "y", "attack_id": "z", "until": until}


func _ids(cards: Array[Dictionary]) -> Array:
	var ids := []
	for card: Dictionary in cards:
		ids.append(card["user_id"])
	return ids


## The fixture's set stands 400 s, and a free one comes after 100.
func test_only_the_offered_can_be_scouted_or_attacked() -> void:
	var catalog := Fixtures.online_catalog()
	var offers := {"user_id": "ann", "offered_at": 1000, "attacked_at": 0, "targets": ["bob", "cat"]}
	var check := func(target: String, now: int) -> String: return Matchmaking.check_offered(catalog, offers, target, now)
	for target: String in ["bob", "cat"]:
		assert_eq(check.call(target, 1000), "", target)
		assert_eq(check.call(target, 1399), "", "to the end of its time, long after a free set is due")
		assert_eq(check.call(target, 1400), Matchmaking.ERR_NOT_OFFERED, "lapsed")
	for target: String in ["dan", "ann", ""]:
		assert_eq(check.call(target, 1000), Matchmaking.ERR_NOT_OFFERED, target)
	# An attack uses the whole set up: in the very second it was offered too, and from a time before it by a
	# clock set back meanwhile.
	for attacked_at: int in [1000, 1010, 500, 1]:
		offers["attacked_at"] = attacked_at
		for target: String in ["bob", "cat"]:
			assert_eq(check.call(target, 1011), Matchmaking.ERR_NOT_OFFERED, "used up")
	offers = {}
	assert_eq(check.call("bob", 1000), Matchmaking.ERR_NOT_OFFERED, "nothing offered yet")
	offers = {"user_id": "ann", "offered_at": 1000, "attacked_at": 0, "targets": [3, null]}
	assert_eq(check.call("bob", 1000), Matchmaking.ERR_NOT_OFFERED)


func test_a_set_is_over() -> void:
	var catalog := Fixtures.online_catalog()
	for case: Array in [[{}, true], [{"offered_at": 0, "attacked_at": 0, "targets": []}, true],
			[{"offered_at": 1000, "attacked_at": 0, "targets": ["bob"]}, false],
			[{"offered_at": 1000.0, "attacked_at": 1000.0, "targets": ["bob"]}, true],
			[{"offered_at": 1000, "attacked_at": 400, "targets": ["bob"]}, true],
			[{"offered_at": 601, "attacked_at": 0, "targets": ["bob"]}, false],
			[{"offered_at": 600, "attacked_at": 0, "targets": ["bob"]}, true]]:
		assert_eq(Matchmaking.is_offer_over(catalog, case[0], 1000), case[1], str(case[0]))


func test_who_raids_a_player() -> void:
	var catalog := Fixtures.online_catalog(func(online: Dictionary) -> void:
		online["matchmaking"]["min_cc"] = 2)
	var me := _card("me", 5, 500)
	var cards := [me, _card("a", 4, 590), _card("b", 6, 410), _card("c", 5, 601), _card("high", 7, 500), _card("low", 3, 500)]
	var backwards := cards.duplicate()
	backwards.reverse()
	var drawn := {}
	for seed_value: int in 60:
		var raider := Matchmaking.raider(catalog, me, 5, cards, seed_value)
		assert_eq(Matchmaking.raider(catalog, me, 5, backwards, seed_value), raider, "whatever their order")
		drawn[raider["user_id"]] = true
	var seen := drawn.keys()
	seen.sort()
	assert_eq(seen, ["a", "b"], "one level either way, and the two within 100 points are enough")
	assert_eq(Matchmaking.raider(catalog, me, 1, cards + [_card("two", 2, 500)], 1), {}, "nobody raids below the least level")
	assert_eq(Matchmaking.raider(catalog, me, 5, [me], 1), {}, "nor oneself")
