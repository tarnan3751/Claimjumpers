extends TestCase
## The outpost generator (docs/reference/expeditions.md) on the expedition fixture catalog, and,
## as a data check, on the shipped data.

const Fixtures := preload("res://test/support/fixtures.gd")

var catalog: Catalog


func before_each() -> void:
	catalog = Fixtures.expedition_catalog()


func test_the_same_inputs_give_the_same_field() -> void:
	var first := JSON.stringify(_field(4, 5))
	assert_eq(JSON.stringify(_field(4, 5)), first)
	assert_true(JSON.stringify(_field(5, 5)) != first, "another index differs")
	var capacity := _capacity(5)
	assert_true(JSON.stringify(OutpostGenerator.generate_field(catalog, 7, 1, 4, 5, capacity)) != first,
		"another epoch differs")
	assert_true(JSON.stringify(OutpostGenerator.generate_field(catalog, 8, 0, 4, 5, capacity)) != first,
		"another sector seed differs")


func test_the_field_seed_is_the_sectors() -> void:
	var field := _field(2, 3)
	assert_eq(field["seed"], Sector.field_seed_of(7, 0, 2))
	assert_eq(field["index"], 2)
	assert_eq(field["band"], "even")


func test_an_index_that_is_not_a_field_gives_nothing() -> void:
	assert_eq(_field(6, 3), {})
	assert_eq(_field(-1, 3), {})
	var sector := Sector.new()
	assert_eq(OutpostGenerator.summary(catalog, sector, 6), {})


func test_each_epoch_lays_out_its_own_count_of_fields() -> void:
	# The shipped shape: five to seven fields, one to three a band.
	var ranged := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		rules["expedition"]["fields_min"] = 5
		rules["expedition"]["fields_max"] = 7
		for band: Dictionary in rules["expedition"]["bands"]:
			band["fields_min"] = 1
			band["fields_max"] = 3)
	var sector := Sector.new()
	sector.sector_seed = 30401781
	sector.snapshot(4, _capacity(4))
	var counts: Dictionary[int, bool] = {}
	for epoch: int in 10:
		sector.epoch = epoch
		var count := sector.field_count(ranged)
		counts[count] = true
		for index: int in ranged.expedition_max_fields() + 1:
			var field := OutpostGenerator.generate_field(ranged, 30401781, epoch, index, 4, _capacity(4))
			var summary := OutpostGenerator.summary(ranged, sector, index)
			var label := "epoch %d field %d of %d" % [epoch, index, count]
			assert_eq(field.is_empty(), index >= count, label)
			assert_eq(summary.is_empty(), index >= count, label)
			if index < count:
				assert_eq(field["band"], str(sector.band(ranged, index)["id"]), label)
				assert_eq(summary["band"], field["band"], label)
				assert_eq(field["seed"], Sector.field_seed_of(30401781, epoch, index), label + ": the seed as ever")
	assert_true(counts.size() > 1, "the count varies by epoch: %s" % counts)


func test_every_band_at_every_level_is_a_valid_outpost() -> void:
	for cc: int in range(1, 11):
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			_check_valid(catalog, field, "cc %d field %d" % [cc, index])
			assert_eq(field["dropped"], 0, "cc %d field %d drops nothing" % [cc, index])
			_check_counts_and_levels(field, cc, "cc %d field %d" % [cc, index])


func test_the_outpost_level_follows_the_band_and_is_clamped() -> void:
	var expected := {1: [1, 1, 2], 5: [4, 5, 6], 10: [9, 10, 10]}
	for cc: int in expected:
		var levels: Array = expected[cc]
		for band: int in 3:
			assert_eq(_field(band * 2, cc)["cc"], levels[band], "player cc %d, band %d" % [cc, band])


func test_hulls_have_the_bands_gaps_and_the_rooms_are_closed() -> void:
	for cc: int in range(2, 11):
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			var band := Sector.band_of(catalog, 7, 0, index)
			var rings: Array = field["rings"]
			assert_true(not rings.is_empty(), "cc %d field %d has a ring" % [cc, index])
			var walls := _wall_cells(catalog, field)
			for ring: Dictionary in rings:
				var label := "cc %d field %d (%s) ring %s" % [cc, index, field["design"], ring["rect"]]
				var expected := 0
				if _is_hull(ring, rings):
					expected = int(band["wall_gaps"]) + (1 if ring.has("mouth") else 0)
				assert_eq(_open_runs(ring, walls), expected, label)
				for gap: Variant in ring["gaps"]:
					assert_false(walls.has(Vector2i(int(gap[0]), int(gap[1]))), "%s: gap %s is open" % [label, gap])


func test_no_building_inside_the_walls_is_reached_but_through_a_gap() -> void:
	# Close every hull's gaps: then nothing inside is reached from the field's edge, so the
	# rooms, the core and the horseshoe's court have no accidental openings.
	for cc: int in [3, 5, 7, 10]:
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			_check_sealed(catalog, field, true, "cc %d field %d (%s)" % [cc, index, field["design"]])


func test_every_design_lays_out_a_valid_outpost_at_every_level() -> void:
	for design: String in Catalog.OUTPOST_DESIGNS:
		var built := 0
		for forced: Catalog in [_forced({design: 1}), _roomy({design: 1})]:
			for cc: int in range(1, 11):
				for index: int in Sector.field_count_of(forced, 7, 0):
					var field := OutpostGenerator.generate_field(forced, 7, 0, index, cc, _capacity(cc))
					var label := "%s at cc %d field %d" % [design, cc, index]
					_check_valid(forced, field, label)
					assert_eq(field["dropped"], 0, label + " drops nothing")
					_check_counts_and_levels(field, cc, label, forced)
					var fallbacks: Array = [design, "compact", "ring"]
					assert_true(fallbacks.has(field["design"]), "%s: built %s" % [label, field["design"]])
					_check_held(forced, field, label)
					if field["design"] == design:
						built += 1
						_check_sealed(forced, field, true, label)
		assert_true(built > 0, "%s is built at some level" % design)


func test_every_design_draws_each_of_its_variants() -> void:
	for design: String in Catalog.OUTPOST_DESIGNS:
		var forced := _roomy({design: 1})
		var seen := {}
		for seed_value: int in range(1, 16):
			for cc: int in [6, 10]:
				for index: int in Sector.field_count_of(forced, seed_value, 0):
					var field := OutpostGenerator.generate_field(forced, seed_value, 0, index, cc, _capacity(cc))
					if field["design"] == design:
						seen[field["variant"]] = true
		for variant: int in range(1, OutpostDesigns.VARIANTS + 1):
			assert_true(seen.has(variant), "%s builds variant %d: %s" % [design, variant, seen])


func test_the_compact_varies_at_the_low_levels() -> void:
	var walled := _forced({"fort": 1})
	var seen := {}
	for seed_value: int in range(1, 31):
		for cc: int in range(1, 6):
			for index: int in Sector.field_count_of(walled, seed_value, 0):
				var field := OutpostGenerator.generate_field(walled, seed_value, 0, index, cc, _capacity(cc))
				if field["design"] == "compact":
					seen[field["variant"]] = true
	assert_eq(seen.size(), OutpostDesigns.VARIANTS, "every compact variant: %s" % seen)


func test_the_design_is_drawn_by_the_bands_weights() -> void:
	var weighted := _forced({"fort": 1, "keep": 1})
	var seen := {}
	for seed_value: int in range(1, 31):
		seen[OutpostGenerator.generate_field(weighted, seed_value, 0, 4, 10, _capacity(10))["design"]] = true
	assert_true(seen.has("fort") and seen.has("keep"), "both weighted designs drawn: %s" % seen)
	assert_false(seen.has("horseshoe") or seen.has("twin"), "no design of weight 0: %s" % seen)


func test_the_fields_of_a_band_are_different_designs() -> void:
	# Two fields a band in the fixture, every design weighed alike: each band's deck deals them
	# two different cards, whichever the sector and the epoch.
	for seed_value: int in range(1, 11):
		for epoch: int in 2:
			for first: int in [0, 2, 4]:
				var a := OutpostGenerator.generate_field(catalog, seed_value, epoch, first, 10, _capacity(10))
				var b := OutpostGenerator.generate_field(catalog, seed_value, epoch, first + 1, 10, _capacity(10))
				var label := "seed %d epoch %d fields %d and %d" % [seed_value, epoch, first, first + 1]
				assert_true(a["design"] != b["design"] or a["design"] == "compact", "%s: %s and %s" % [
					label, a["design"], b["design"]])


func test_a_field_alone_is_the_field_among_all_in_any_order() -> void:
	# The deck is the band's, from the sector's seed and the epoch alone: a field laid out by
	# itself is the one laid out among the others, whichever order they come in (OutpostLayouts
	# lays them out on worker threads in any order).
	for seed_value: int in [7, 30401781]:
		var count := Sector.field_count_of(catalog, seed_value, 1)
		var alone := {}
		for index: int in count:
			alone[index] = JSON.stringify(OutpostGenerator.generate_field(catalog, seed_value, 1, index, 9, _capacity(9)))
		for index: int in range(count - 1, -1, -1):
			for other: int in count:
				OutpostGenerator.generate_field(catalog, seed_value, 1, other, 9, _capacity(9))
			assert_eq(JSON.stringify(OutpostGenerator.generate_field(catalog, seed_value, 1, index, 9, _capacity(9))),
				alone[index], "seed %d field %d" % [seed_value, index])


func test_a_design_deck_holds_each_design_by_its_weight() -> void:
	var band := {"designs": {"fort": 2, "keep": 1, "twin": 0}}
	var deck := OutpostGenerator.design_deck(band, 12345)
	deck.sort()
	assert_eq(deck, ["fort", "fort", "keep"] as Array[String])
	assert_eq(OutpostGenerator.design_deck(band, 12345), OutpostGenerator.design_deck(band, 12345), "the same seed, the same deck")


func test_a_fort_is_compartmented_round_its_core() -> void:
	# A light roster, so the fixture's walls reach the radial lines.
	var forced := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		for band: Dictionary in rules["expedition"]["bands"]:
			band["designs"] = {"fort": 1}
			band["wall_pct"] = 100
			band["density_pct"] = 40)
	var field := OutpostGenerator.generate_field(forced, 7, 0, 4, 10, _capacity(10))
	assert_eq(field["design"], "fort")
	var rings: Array = field["rings"]
	assert_eq(rings.size(), 2, "the core room and the hull")
	var hull := _rect_of(rings[1])
	var rooms := _regions(forced, field, hull.grow(-1))
	assert_true(rooms >= 3, "the core and rooms round it: %d" % rooms)
	var core := _rect_of(rings[0])
	for building: Dictionary in _buildings(field):
		if building["type"] == Catalog.HQ_TYPE:
			assert_true(core.grow(-1).encloses(_footprint(forced, building)), "the Command Center in the core")


func test_the_command_center_and_the_storages_stand_inside_the_walls() -> void:
	for cc: int in [4, 6, 8, 10]:
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			if field["design"] == "ring":
				continue
			var deposits: Array = field["deposits"]
			for building: Dictionary in _buildings(field):
				var type: String = building["type"]
				var stats := catalog.level_stats(type, int(building["level"]))
				var stores := type == Catalog.HQ_TYPE or (catalog.battle_class(type) == Catalog.CLASS_RESOURCE
					and stats.has("storage"))
				if stores and not deposits.has(building["id"]):
					assert_true(_inside_walls(catalog, field, building), "cc %d field %d: %s %d inside" % [
						cc, index, type, building["id"]])


func test_the_forward_share_sets_defences_outside_the_walls() -> void:
	# A design whose walls run short moves defences forward too, so the share is a floor.
	var inside := {}
	for share: int in [0, 50, 100]:
		var forward := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
			for band: Dictionary in rules["expedition"]["bands"]:
				band["forward_pct"] = share
				band["wall_pct"] = 100
				band["designs"] = {"fort": 1})
		var field := OutpostGenerator.generate_field(forward, 7, 0, 4, 10, _capacity(10))
		var hazards: Array = field["hazards"]
		var count := 0
		var defences := 0
		for building: Dictionary in _buildings(field):
			if forward.battle_class(str(building["type"])) != Catalog.CLASS_DEFENSE or hazards.has(building["id"]):
				continue
			defences += 1
			if _inside_walls(forward, field, building):
				count += 1
		assert_true(defences > 3, "the field has defences")
		inside[share] = count
	assert_eq(inside[100], 0, "all forward: %s" % inside)
	assert_true(inside[0] > inside[50] and inside[50] > 0, "fewer inside as the share grows: %s" % inside)


func test_air_defences_are_spread_round_the_core() -> void:
	var field := OutpostGenerator.generate_field(_forced({"fort": 1}), 7, 0, 4, 9, _capacity(9))
	var core := _rect_of((field["rings"] as Array)[0])
	var centre := core.get_center()
	var quadrants := {}
	for building: Dictionary in _buildings(field):
		if catalog.targets_of(str(building["type"])) == "air" and catalog.battle_class(str(building["type"])) == Catalog.CLASS_DEFENSE:
			var at := _footprint(catalog, building).get_center()
			quadrants[Vector2i(signi(at.x - centre.x), signi(at.y - centre.y))] = true
	assert_true(quadrants.size() >= 2, "air cover on two sides at least: %s" % quadrants)


func test_air_defences_spread_over_every_design_and_both_of_a_twins_compounds() -> void:
	for design: String in Catalog.OUTPOST_DESIGNS:
		var forced := _forced({design: 1})
		for seed_value: int in range(1, 6):
			for index: int in Sector.field_count_of(forced, seed_value, 0):
				var field := OutpostGenerator.generate_field(forced, seed_value, 0, index, 10, _capacity(10))
				var hulls := _hulls(field)
				var centre := _bound(field).get_center()
				var quadrants := {}
				var compounds := {}
				var air := 0
				for building: Dictionary in _buildings(field):
					var type: String = building["type"]
					if catalog.targets_of(type) != "air" or catalog.battle_class(type) != Catalog.CLASS_DEFENSE \
							or not _inside_walls(forced, field, building):
						continue
					air += 1
					var at := _footprint(forced, building).get_center()
					quadrants[Vector2i(signi(at.x - centre.x), signi(at.y - centre.y))] = true
					for h: int in hulls.size():
						if hulls[h].encloses(_footprint(forced, building)):
							compounds[h] = true
				var label := "%s seed %d field %d (%s): %d air" % [design, seed_value, index, field["design"], air]
				if air >= 2:
					assert_true(quadrants.size() >= 2, "%s, on two sides at least: %s" % [label, quadrants])
					assert_eq(compounds.size(), hulls.size(), label + ", in every compound")


func test_no_two_defences_touch() -> void:
	# Not an edge or a corner between any two defences, inside the walls or out.
	for cc: int in range(1, 11):
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			var defences: Array[Rect2i] = []
			for building: Dictionary in _buildings(field):
				if catalog.battle_class(str(building["type"])) == Catalog.CLASS_DEFENSE:
					defences.append(_footprint(catalog, building))
			for i: int in defences.size():
				for j: int in range(i + 1, defences.size()):
					assert_false(defences[i].grow(1).intersects(defences[j]), "cc %d field %d: defences at %s and %s touch" % [
						cc, index, defences[i].position, defences[j].position])


func test_a_walled_outpost_has_the_core_room_and_another() -> void:
	# Every design and the compact fallback hold buildings in two closed rooms at least; only the
	# ring, where the walls are too few for a hull and a line, has one.
	for cc: int in range(1, 11):
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			if field["design"] == "ring":
				continue
			var rooms := _rooms_holding(catalog, field)
			assert_true(rooms >= 2, "cc %d field %d (%s): %d rooms hold buildings" % [cc, index, field["design"], rooms])


func test_the_defences_outside_stay_near_the_forward_share() -> void:
	# With the walls a design needs, the share of a field's defences outside the walls (hazards
	# apart) is at most the band's forward share and EXTRA_FORWARD_PCT more, give or take a
	# defence's rounding.
	var walled := _forced({"fort": 1, "keep": 1, "horseshoe": 1, "twin": 1})
	for cc: int in range(3, 11):
		for index: int in Sector.field_count_of(walled, 7, 0):
			var field := OutpostGenerator.generate_field(walled, 7, 0, index, cc, _capacity(cc))
			if field["design"] == "ring":
				continue
			var band := Sector.band_of(walled, 7, 0, index)
			var hazards: Array = field["hazards"]
			var defences := 0
			var outside := 0
			for building: Dictionary in _buildings(field):
				if walled.battle_class(str(building["type"])) != Catalog.CLASS_DEFENSE or hazards.has(building["id"]):
					continue
				defences += 1
				if not _inside_walls(walled, field, building):
					outside += 1
			var bound := (defences * (int(band["forward_pct"]) + OutpostGenerator.EXTRA_FORWARD_PCT) + 99) / 100 + 1
			assert_true(outside <= bound, "cc %d field %d (%s): %d of %d defences outside, at most %d" % [
				cc, index, field["design"], outside, defences, bound])


func test_the_core_room_is_a_ring_once_its_lines_stand() -> void:
	# The core room is listed first, inside its hull, whenever its four sides stand: the compact's
	# too, whose line is laid with the rooms filled.
	for walled: Catalog in [catalog, _forced({"fort": 1, "keep": 1, "horseshoe": 1, "twin": 1})]:
		for cc: int in range(2, 11):
			for index: int in Sector.field_count_of(walled, 7, 0):
				var field := OutpostGenerator.generate_field(walled, 7, 0, index, cc, _capacity(cc))
				var design: String = field["design"]
				if design == "ring" or design == "twin":
					continue
				var rings: Array = field["rings"]
				var label := "cc %d field %d (%s/%d)" % [cc, index, design, field["variant"]]
				if design == "compact":
					# A compact's core is closed only when every line round it stands.
					assert_true(rings.size() <= 2, label + ": the core room and the hull at most")
				else:
					assert_eq(rings.size(), 2, label + ": the core room and the hull")
				if rings.size() == 2:
					assert_true(_rect_of(rings[1]).encloses(_rect_of(rings[0])), label + ": the core inside the hull")


func test_a_citadel_holds_its_defences_between_closed_rings() -> void:
	var walled := _roomy({"citadel": 1})
	var checked := 0
	for seed_value: int in range(1, 9):
		for index: int in Sector.field_count_of(walled, seed_value, 0):
			var field := OutpostGenerator.generate_field(walled, seed_value, 0, index, 10, _capacity(10))
			if field["design"] != "citadel":
				continue
			checked += 1
			var label := "seed %d field %d (citadel/%d)" % [seed_value, index, field["variant"]]
			var hull := _hulls(field)[0]
			# The core room, the inner ring and the outer ring at least, each holding buildings.
			assert_true(_rooms_holding(walled, field) >= 3, label + ": three rooms or more")
			var inside := 0
			for building: Dictionary in _buildings(field):
				if walled.battle_class(str(building["type"])) == Catalog.CLASS_DEFENSE \
						and hull.grow(-1).encloses(_footprint(walled, building)):
					inside += 1
			assert_true(inside > 0, label + ": defences inside its rings")
	assert_true(checked > 0, "citadels were built")


func test_the_bastions_pods_hold_a_defence_each() -> void:
	var walled := _roomy({"bastions": 1})
	var checked := 0
	for seed_value: int in range(1, 9):
		for index: int in Sector.field_count_of(walled, seed_value, 0):
			var field := OutpostGenerator.generate_field(walled, seed_value, 0, index, 10, _capacity(10))
			if field["design"] != "bastions":
				continue
			checked += 1
			var label := "seed %d field %d (bastions/%d)" % [seed_value, index, field["variant"]]
			var hulls := _hulls(field)
			assert_true(hulls.size() >= 3, label + ": a body and two pods at least")
			var walls := _wall_cells(walled, field)
			for h: int in range(1, hulls.size()):
				var held: Array[String] = []
				for building: Dictionary in _buildings(field):
					var battle_class := walled.battle_class(str(building["type"]))
					if battle_class != Catalog.CLASS_WALL and battle_class != Catalog.CLASS_TRAP \
							and hulls[h].grow(-1).encloses(_footprint(walled, building)):
						held.append(battle_class)
				assert_eq(held, [Catalog.CLASS_DEFENSE] as Array[String], "%s: pod %d holds one defence" % [label, h])
				for ring: Dictionary in field["rings"]:
					if _rect_of(ring) == hulls[h]:
						assert_eq(_open_runs(ring, walls), 0, "%s: pod %d closed" % [label, h])
	assert_true(checked > 0, "bastions were built")


func test_a_courtyards_court_holds_nothing_but_traps() -> void:
	var walled := _roomy({"courtyard": 1})
	var checked := 0
	for seed_value: int in range(1, 9):
		for index: int in Sector.field_count_of(walled, seed_value, 0):
			var field := OutpostGenerator.generate_field(walled, seed_value, 0, index, 10, _capacity(10))
			if field["design"] != "courtyard":
				continue
			checked += 1
			var court: Array = field["court"]
			assert_false(court.is_empty(), "a courtyard has a court")
			var rect := Rect2i(int(court[0]), int(court[1]), int(court[2]), int(court[3]))
			for building: Dictionary in _buildings(field):
				if rect.intersects(_footprint(walled, building)):
					assert_eq(walled.battle_class(str(building["type"])), Catalog.CLASS_TRAP,
						"seed %d field %d: only traps in the court" % [seed_value, index])
	assert_true(checked > 0, "courtyards were built")


func test_a_pinwheel_has_no_straight_lane_to_its_command_center() -> void:
	# Every straight line in from the field's edge to the Command Center crosses two wall lines at
	# least: the spokes stand and no gap lines up with the core.
	var walled := _roomy({"pinwheel": 1})
	var checked := 0
	for seed_value: int in range(1, 9):
		for cc: int in [6, 8, 10]:
			for index: int in Sector.field_count_of(walled, seed_value, 0):
				var field := OutpostGenerator.generate_field(walled, seed_value, 0, index, cc, _capacity(cc))
				if field["design"] != "pinwheel":
					continue
				checked += 1
				var lanes := _lanes(walled, field)
				assert_true(lanes.min() >= 2, "seed %d cc %d field %d (pinwheel/%d): lanes %s" % [seed_value, cc,
					index, field["variant"], lanes])
	assert_true(checked > 0, "pinwheels were built")


func test_a_citadel_holds_its_command_center_three_lines_in_from_three_sides() -> void:
	var walled := _roomy({"citadel": 1})
	var checked := 0
	for seed_value: int in range(1, 9):
		for index: int in Sector.field_count_of(walled, seed_value, 0):
			var field := OutpostGenerator.generate_field(walled, seed_value, 0, index, 10, _capacity(10))
			if field["design"] != "citadel":
				continue
			checked += 1
			var deep := 0
			for lane: int in _lanes(walled, field):
				if lane >= 3:
					deep += 1
			assert_true(deep >= 3, "seed %d field %d (citadel/%d): lanes %s" % [seed_value, index, field["variant"],
				_lanes(walled, field)])
	assert_true(checked > 0, "citadels were built")


func test_no_room_stands_empty() -> void:
	# Every closed room inside the walls holds a building, but a court.
	var weights := {}
	for design: String in Catalog.OUTPOST_DESIGNS:
		weights[design] = 1
	var catalogs: Array[Catalog] = [catalog, _forced(weights), _roomy(weights)]
	for n: int in catalogs.size():
		var walled := catalogs[n]
		for cc: int in range(1, 11):
			for index: int in Sector.field_count_of(walled, 7, 0):
				var field := OutpostGenerator.generate_field(walled, 7, 0, index, cc, _capacity(cc))
				assert_eq(_empty_rooms(walled, field), 0, "catalog %d cc %d field %d (%s/%d)" % [n, cc, index,
					field["design"], field["variant"]])


func test_the_walls_are_the_bands_wall_share() -> void:
	var share := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		rules["expedition"]["bands"][1]["wall_pct"] = 50)
	var band := Sector.band_of(share, 7, 0, 2)
	var counts := OutpostGenerator.plan(share, band, 6)
	assert_eq(counts["wall"], (share.max_count("wall", 6) * 50 + 50) / 100, "walls by wall_pct")
	assert_eq(counts["turret"], (share.max_count("turret", 6) * 80 + 50) / 100, "the rest by density_pct")


func test_the_belt_goes_all_the_way_round() -> void:
	for cc: int in [5, 7, 10]:
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			var bound := _bound(field)
			var sides := [0, 0, 0, 0]
			for building: Dictionary in _buildings(field):
				var battle_class := catalog.battle_class(str(building["type"]))
				if battle_class != Catalog.CLASS_RESOURCE and battle_class != Catalog.CLASS_OTHER:
					continue
				var footprint := _footprint(catalog, building)
				if footprint.end.y <= bound.position.y:
					sides[0] += 1
				if footprint.position.x >= bound.end.x:
					sides[1] += 1
				if footprint.position.y >= bound.end.y:
					sides[2] += 1
				if footprint.end.x <= bound.position.x:
					sides[3] += 1
			assert_false(sides.has(0), "cc %d field %d (%s): the belt on every side %s" % [cc, index,
				field["design"], sides])


func test_a_twin_that_does_not_fit_is_not_drawn() -> void:
	var small := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		rules["grid"] = {"width": 20, "height": 20}
		rules["expedition"]["margin"] = 2
		rules["start"]["buildings"] = []
		for band: Dictionary in rules["expedition"]["bands"]:
			band["designs"] = {"twin": 1})
	for index: int in Sector.field_count_of(small, 7, 0):
		var field := OutpostGenerator.generate_field(small, 7, 0, index, 10, _capacity(10))
		assert_true(field["design"] != "twin", "field %d: %s" % [index, field["design"]])
		_check_valid(small, field, "small field %d" % index)


func test_the_designs_are_pinned() -> void:
	# The golden layout: each field's design, its Command Center's cell and its hull. A change
	# here changes every outpost: a tier A change (CLAUDE.md).
	var expected := GOLDEN
	var got := []
	var weights := {}
	for design: String in Catalog.OUTPOST_DESIGNS:
		weights[design] = 1
	var walled := _roomy(weights)
	for index: int in Sector.field_count_of(walled, 7, 0):
		var field := OutpostGenerator.generate_field(walled, 7, 0, index, 10, _capacity(10))
		var cell: Array = []
		for building: Dictionary in _buildings(field):
			if building["type"] == Catalog.HQ_TYPE:
				cell = building["cell"]
		var rings: Array = field["rings"]
		got.append([field["design"], field["variant"], cell, (rings[rings.size() - 1] as Dictionary)["rect"]])
	assert_eq(JSON.stringify(got), JSON.stringify(expected))


func test_a_ring_short_of_walls_is_left_open_rather_than_overlapping() -> void:
	# Easy at Command Center 1: 18 walls, and the ring round a 3x3 Command Center needs 20.
	var field := _field(0, 1)
	_check_valid(catalog, field, "easy at cc 1")
	var rings: Array = field["rings"]
	assert_eq(rings.size(), 1)
	assert_true(_open_runs(rings[0], _wall_cells(catalog, field)) >= 2, "still open at its gaps")


func test_deposits_and_hazards_stand_outside_the_walls() -> void:
	for cc: int in [3, 6, 10]:
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			var band := Sector.band_of(catalog, 7, 0, index)
			var deposits: Array = field["deposits"]
			var hazards: Array = field["hazards"]
			assert_eq(deposits.size(), int(band["deposits"]), "cc %d field %d deposits" % [cc, index])
			assert_eq(hazards.size(), int(band["deposits"]) * int(band["hazards"]),
				"cc %d field %d hazards" % [cc, index])
			for building: Dictionary in _buildings(field):
				var id: int = building["id"]
				if not deposits.has(id) and not hazards.has(id):
					continue
				var type: String = building["type"]
				var label := "cc %d field %d %s %d" % [cc, index, type, id]
				var storage: Dictionary = catalog.level_stats(type, int(building["level"])).get("storage", {})
				if deposits.has(id):
					assert_true(not storage.is_empty(), "%s is a storage" % label)
				else:
					assert_eq(catalog.battle_class(type), Catalog.CLASS_DEFENSE, "%s is a defence" % label)
				for hull: Rect2i in _hulls(field):
					assert_false(hull.intersects(_footprint(catalog, building)), "%s is outside the walls" % label)


func test_traps_stand_on_the_gaps_by_the_walls_and_by_the_defences() -> void:
	for cc: int in [6, 10]:
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			var label := "cc %d field %d (%s)" % [cc, index, field["design"]]
			var bound := _bound(field)
			var gaps: Array = []
			for ring: Dictionary in field["rings"]:
				gaps.append_array(ring["gaps"])
			var defences: Array[Rect2i] = []
			for building: Dictionary in _buildings(field):
				if catalog.battle_class(str(building["type"])) == Catalog.CLASS_DEFENSE:
					defences.append(_footprint(catalog, building))
			var on_gaps := 0
			var small_ground := 0
			for building: Dictionary in _buildings(field):
				var type: String = building["type"]
				if catalog.battle_class(type) != Catalog.CLASS_TRAP:
					continue
				if catalog.targets_of(type) != "air" and catalog.size_of(type) == 1:
					small_ground += 1
				var footprint := _footprint(catalog, building)
				if catalog.targets_of(type) == "air":
					assert_false(gaps.has(building["cell"]), "%s: no air trap on a gap" % label)
					var beside := false
					for defence: Rect2i in defences:
						beside = beside or defence.grow(2).encloses(footprint)
					assert_true(beside, "%s: air trap %d beside a defence" % [label, building["id"]])
				else:
					assert_true(bound.grow(3).encloses(footprint), "%s: trap %d by the walls" % [label, building["id"]])
					if gaps.has(building["cell"]):
						on_gaps += 1
			assert_eq(on_gaps, mini(gaps.size(), small_ground), label + ": a 1x1 ground trap on each gap")


func test_the_horseshoes_court_is_trapped() -> void:
	var forced := _forced({"horseshoe": 1})
	for index: int in [2, 3, 4, 5]:
		var field := OutpostGenerator.generate_field(forced, 7, 0, index, 10, _capacity(10))
		if field["design"] != "horseshoe":
			continue
		var hull: Dictionary = (field["rings"] as Array)[(field["rings"] as Array).size() - 1]
		var mouth := Vector2i(int(hull["mouth"][0]), int(hull["mouth"][1]))
		var near := 0
		for building: Dictionary in _buildings(field):
			if catalog.battle_class(str(building["type"])) == Catalog.CLASS_TRAP:
				var at := _footprint(catalog, building).get_center()
				if absi(at.x - mouth.x) <= 6 and absi(at.y - mouth.y) <= 6:
					near += 1
		assert_true(near >= 2, "field %d: traps behind the mouth: %d" % [index, near])


func test_the_loot_is_what_a_full_raid_takes() -> void:
	for cc: int in [1, 4, 10]:
		var capacity := _capacity(cc)
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := _field(index, cc)
			var band := Sector.band_of(catalog, 7, 0, index)
			var defender: Dictionary = field["defender"]
			var stored: Dictionary = defender["resources"]
			var loot: Dictionary = field["loot"]
			for res: String in catalog.resources:
				var label := "cc %d field %d %s" % [cc, index, res]
				assert_eq(int(stored[res]) * catalog.loot_pct(res) / 100, loot[res], label)
				if _holds(field, res):
					assert_eq(loot[res], capacity[res] * int(band["loot_pct"]) / 100, label)
				else:
					assert_eq(loot[res], 0, label + " (nothing holds it)")


func test_no_capacity_or_no_holder_gives_no_loot() -> void:
	# A player with no antimatter storage; and an outpost at Command Center 1, which holds none.
	var capacity: Dictionary[String, int] = {"metal": 4000, "crystal": 4000, "antimatter": 0}
	var field := OutpostGenerator.generate_field(catalog, 7, 0, 4, 9, capacity)
	assert_true(_holds(field, "antimatter"), "a Command Center 10 outpost holds antimatter")
	assert_eq(field["loot"]["antimatter"], 0)
	assert_eq(field["defender"]["resources"]["antimatter"], 0)
	capacity["antimatter"] = 1000
	field = OutpostGenerator.generate_field(catalog, 7, 0, 0, 1, capacity)
	assert_false(_holds(field, "antimatter"))
	assert_eq(field["loot"], {"metal": 600, "crystal": 600, "antimatter": 0})
	assert_eq(field["defender"]["resources"]["antimatter"], 0)


func test_the_summary_agrees_with_the_field() -> void:
	var sector := Sector.new()
	sector.sector_seed = 7
	sector.snapshot(6, _capacity(6))
	for index: int in Sector.field_count_of(catalog, 7, 0):
		var field := _field(index, 6)
		var summary := OutpostGenerator.summary(catalog, sector, index)
		assert_eq(summary["band"], field["band"], "field %d" % index)
		assert_eq(summary["cc"], field["cc"], "field %d" % index)
		assert_eq(summary["loot"], field["loot"], "field %d" % index)
		assert_eq(summary["seed"], field["seed"], "field %d" % index)


func test_walls_and_traps_hold_no_loot_in_the_summary_or_the_field() -> void:
	# The fixture's walls store antimatter; at these levels at most the Command Center else does.
	var sector := Sector.new()
	sector.sector_seed = 7
	var capacity: Dictionary[String, int] = {"metal": 4000, "crystal": 4000, "antimatter": 500}
	for cc: int in [1, 2]:
		sector.snapshot(cc, capacity)
		for index: int in Sector.field_count_of(catalog, 7, 0):
			var field := OutpostGenerator.generate_field(catalog, 7, 0, index, cc, capacity)
			var summary := OutpostGenerator.summary(catalog, sector, index)
			assert_eq(summary["loot"], field["loot"], "cc %d field %d" % [cc, index])
			if not _holds(field, "antimatter"):
				assert_eq(field["loot"]["antimatter"], 0, "cc %d field %d: the walls hold none" % [cc, index])


func test_a_field_sets_up_a_battle() -> void:
	var field := _field(4, 7)
	var setup := OutpostGenerator.battle_setup(field, {"melee": 3}, {"melee": 2})
	assert_eq(setup["seed"], field["seed"])
	assert_eq(setup["commands"], [])
	var sim := BattleSim.create(catalog, setup)
	assert_eq(sim.setup_error, "")
	assert_true(sim.is_deploy_cell(Vector2i(0, 0)), "the corner is in the deploy zone")
	assert_true(sim.is_deploy_cell(Vector2i(20, 1)), "so is the top edge's middle")


func test_a_battle_setup_carries_the_abilities_brought() -> void:
	var field := _field(4, 7)
	var none := OutpostGenerator.battle_setup(field, {"melee": 3}, {"melee": 2})
	assert_eq(none["attacker"]["abilities"], {}, "none brought by default")
	assert_eq(none["attacker"]["ability_levels"], {})
	var stock := {"strike": 2, "swarm": 1}
	var levels := {"strike": 2}
	var setup := OutpostGenerator.battle_setup(field, {"melee": 3}, {"melee": 2}, stock, levels)
	assert_eq(setup["attacker"]["abilities"], {"strike": 2, "swarm": 1})
	assert_eq(setup["attacker"]["ability_levels"], {"strike": 2})
	stock["strike"] = 0
	levels["strike"] = 1
	assert_eq(setup["attacker"]["abilities"]["strike"], 2, "a copy: the caller's stock can change after")
	assert_eq(setup["attacker"]["ability_levels"]["strike"], 2)
	var sim := BattleSim.create(Fixtures.battle_catalog(), OutpostGenerator.battle_setup(
		{"seed": 3, "defender": Fixtures.battle_setup([["command_center", 10, 10]], {})["defender"]},
		{"melee": 1}, {}, {"strike": 1}, {"strike": 2}))
	assert_eq(sim.setup_error, "", "the sim takes the abilities brought")
	assert_eq(sim.left_to_use("strike"), 1)


func test_a_crowded_field_still_ends_and_stays_valid() -> void:
	# The fixture roster at Command Center 10 on a 20x20 field: not everything fits.
	var small := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		rules["grid"] = {"width": 20, "height": 20}
		rules["expedition"]["margin"] = 2
		rules["start"]["buildings"] = [])
	assert_eq(small.load_error, "")
	var field := OutpostGenerator.generate_field(small, 7, 0, 5, 10, _capacity(10))
	_check_valid(small, field, "crowded")
	var band := Sector.band_of(small, 7, 0, 5)
	var planned := 0
	var counts := OutpostGenerator.plan(small, band, 10)
	for type: String in counts:
		planned += counts[type]
	var placed := _buildings(field).size()
	assert_true(field["dropped"] > 0, "some buildings are dropped")
	assert_true(placed + int(field["dropped"]) <= planned, "placed and dropped are the plan at most")


func test_shipped_data_lays_out_every_field() -> void:
	# The data check: every band at every Command Center level fits the shipped field with nothing
	# dropped, hard closed.
	var shipped := Catalog.load_default()
	assert_eq(shipped.load_error, "")
	var capacity: Dictionary[String, int] = {"metal": 100000, "crystal": 100000, "antimatter": 1000}
	for cc: int in range(1, shipped.max_cc_level() + 1):
		for index: int in Sector.field_count_of(shipped, 11, 0):
			var field := OutpostGenerator.generate_field(shipped, 11, 0, index, cc, capacity)
			var label := "shipped cc %d field %d" % [cc, index]
			_check_valid(shipped, field, label)
			assert_eq(field["dropped"], 0, label + " drops nothing")
			if str(field["band"]) == "hard":
				_check_sealed(shipped, field, false, label + " (%s) closed" % field["design"])


func test_shipped_fields_keep_the_belt_out_and_the_storages_in() -> void:
	# The data check: on the shipped data, where the box is crowded, no belt building or forward
	# defence stands in a hull, a pod or a court, every storage but the deposits is inside, the
	# defences forward stay within the bound and every court is trapped (_check_held), on a slice
	# of the levels the walled designs reach; tools/gen_outposts.gd --sweep checks them wide.
	var shipped := Catalog.load_default()
	for cc: int in range(5, 7):
		var capacity := _capacity(cc)
		for seed_value: int in range(1, 11):
			for index: int in Sector.field_count_of(shipped, seed_value, 0):
				var field := OutpostGenerator.generate_field(shipped, seed_value, 0, index, cc, capacity)
				_check_held(shipped, field, "shipped cc %d seed %d field %d (%s/%d)" % [cc, seed_value, index,
					field["design"], field["variant"]], seed_value)


# --- Helpers -------------------------------------------------------------------

## Fixture seed 7's six fields at Command Center 10 on the roomy catalog, every design weighed
## alike: [design, variant, Command Center cell, hull rect].
const GOLDEN := [
	["keep", 1, [27, 8], [16, 7, 19, 19]],
	["fort", 2, [26, 21], [15, 16, 19, 19]],
	["citadel", 3, [21, 27], [12, 15, 24, 20]],
	["pinwheel", 3, [17, 27], [12, 12, 23, 23]],
	["twin", 3, [32, 16], [15, 26, 14, 11]],
	["horseshoe", 4, [26, 23], [15, 12, 20, 25]],
]


## The expedition catalog with every band weighing the designs as `designs`, and every wall of the
## level built, so the fixture's few walls afford the designs; `density` its bands' density_pct
## when given (a lighter roster the walls reach round).
func _forced(designs: Dictionary, density: int = -1) -> Catalog:
	return Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		for band: Dictionary in rules["expedition"]["bands"]:
			band["designs"] = designs.duplicate()
			band["wall_pct"] = 100
			if density >= 0:
				band["density_pct"] = density)


## A roomy expedition catalog for the designs that need a large field and many walls (the citadel's
## three rings, the bastions' pods): the shipped 48x48 field, three times the fixture's walls, every
## band weighing the designs as `designs` and building every wall.
func _roomy(designs: Dictionary) -> Catalog:
	return Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		rules["grid"] = {"width": 48, "height": 48}
		for band: Dictionary in rules["expedition"]["bands"]:
			band["designs"] = designs.duplicate()
			band["wall_pct"] = 100,
		func(buildings: Dictionary) -> void:
			var counts: Array = buildings["wall"]["max_count"]
			for n: int in counts.size():
				counts[n] = int(counts[n]) * 3)


func _rect_of(ring: Dictionary) -> Rect2i:
	var rect: Array = ring["rect"]
	return Rect2i(int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3]))


## A ring no other ring encloses: a hull, not a core room.
func _is_hull(ring: Dictionary, rings: Array) -> bool:
	for other: Dictionary in rings:
		if other != ring and _rect_of(other).encloses(_rect_of(ring)):
			return false
	return true


func _hulls(field: Dictionary) -> Array[Rect2i]:
	var hulls: Array[Rect2i] = []
	var rings: Array = field["rings"]
	for ring: Dictionary in rings:
		if _is_hull(ring, rings):
			hulls.append(_rect_of(ring))
	return hulls


func _bound(field: Dictionary) -> Rect2i:
	var hulls := _hulls(field)
	var bound := hulls[0]
	for hull: Rect2i in hulls:
		bound = bound.merge(hull)
	return bound


func _inside_walls(on: Catalog, field: Dictionary, building: Dictionary) -> bool:
	for hull: Rect2i in _hulls(field):
		if hull.grow(-1).encloses(_footprint(on, building)):
			return true
	return false


## Nothing inside the walls (but walls and traps) is reached from the field's corner over free cells, with
## every hull's gaps closed when `close_gaps` (the horseshoe's mouth stays open).
func _check_sealed(on: Catalog, field: Dictionary, close_gaps: bool, label: String) -> void:
	var size := on.grid_size
	var blocked := PackedByteArray()
	blocked.resize(size.x * size.y)
	for building: Dictionary in _buildings(field):
		if on.battle_class(str(building["type"])) == Catalog.CLASS_TRAP:
			continue
		var footprint := _footprint(on, building)
		for y: int in range(footprint.position.y, footprint.end.y):
			for x: int in range(footprint.position.x, footprint.end.x):
				blocked[y * size.x + x] = 1
	var rings: Array = field["rings"]
	if close_gaps:
		for ring: Dictionary in rings:
			if not _is_hull(ring, rings):
				continue
			# Every border cell but the open run through the mouth.
			var border := _border(ring)
			var keep_open := {}
			if ring.has("mouth"):
				var at := border.find(Vector2i(int(ring["mouth"][0]), int(ring["mouth"][1])))
				for direction: int in [1, -1]:
					var i := at
					while blocked[border[posmod(i, border.size())].y * size.x + border[posmod(i, border.size())].x] == 0:
						keep_open[border[posmod(i, border.size())]] = true
						i += direction
						if absi(i - at) > border.size():
							break
			for cell: Vector2i in border:
				if not keep_open.has(cell):
					blocked[cell.y * size.x + cell.x] = 1
	var reached := _flood(size, blocked, Vector2i.ZERO)
	for building: Dictionary in _buildings(field):
		var battle_class := on.battle_class(str(building["type"]))
		if battle_class == Catalog.CLASS_TRAP or battle_class == Catalog.CLASS_WALL \
				or not _inside_walls(on, field, building):
			continue
		var footprint := _footprint(on, building).grow(1)
		var touched := false
		for y: int in range(footprint.position.y, footprint.end.y):
			for x: int in range(footprint.position.x, footprint.end.x):
				if x >= 0 and y >= 0 and x < size.x and y < size.y and reached[y * size.x + x] == 1:
					touched = true
		assert_false(touched, "%s: %s %d is reached from outside" % [label, building["type"], building["id"]])


## The cells reached from `from` over unblocked cells, stepping orthogonally.
func _flood(size: Vector2i, blocked: PackedByteArray, from: Vector2i) -> PackedByteArray:
	var reached := PackedByteArray()
	reached.resize(size.x * size.y)
	var queue: Array[Vector2i] = [from]
	reached[from.y * size.x + from.x] = 1
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var next := cell + step
			if next.x < 0 or next.y < 0 or next.x >= size.x or next.y >= size.y:
				continue
			var at := next.y * size.x + next.x
			if blocked[at] == 1 or reached[at] == 1:
				continue
			reached[at] = 1
			queue.append(next)
	return reached


## The wall-bounded regions inside the hulls that hold no building (but walls and traps), a court
## (the field's `court`, or the region by a mouth) apart.
func _empty_rooms(on: Catalog, field: Dictionary) -> int:
	var size := on.grid_size
	var built := {}
	for building: Dictionary in _buildings(field):
		var battle_class := on.battle_class(str(building["type"]))
		if battle_class == Catalog.CLASS_WALL or battle_class == Catalog.CLASS_TRAP:
			continue
		var footprint := _footprint(on, building)
		for y: int in range(footprint.position.y, footprint.end.y):
			for x: int in range(footprint.position.x, footprint.end.x):
				built[Vector2i(x, y)] = true
	var mouths: Array[Vector2i] = []
	for ring: Dictionary in field["rings"]:
		if ring.has("mouth"):
			mouths.append(Vector2i(int(ring["mouth"][0]), int(ring["mouth"][1])))
	var court_rect: Array = field["court"]
	var court_of := Rect2i() if court_rect.is_empty() else Rect2i(int(court_rect[0]), int(court_rect[1]),
		int(court_rect[2]), int(court_rect[3]))
	var empty := 0
	for hull: Rect2i in _hulls(field):
		var area := hull.grow(-1)
		var blocked := PackedByteArray()
		blocked.resize(size.x * size.y)
		blocked.fill(1)
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				blocked[y * size.x + x] = 0
		for cell: Vector2i in _wall_cells(on, field):
			blocked[cell.y * size.x + cell.x] = 1
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				if blocked[y * size.x + x] == 1:
					continue
				var reached := _flood(size, blocked, Vector2i(x, y))
				var holds := false
				var court := false
				for i: int in reached.size():
					if reached[i] == 1:
						blocked[i] = 1
						var cell := Vector2i(i % size.x, i / size.x)
						if built.has(cell):
							holds = true
						for mouth: Vector2i in mouths:
							if absi(mouth.x - cell.x) + absi(mouth.y - cell.y) <= 1:
								court = true
				if not holds and not court and not court_of.has_point(Vector2i(x, y)):
					empty += 1
	return empty


## The wall-bounded regions inside the hulls that hold a building (not a wall or a trap).
func _rooms_holding(on: Catalog, field: Dictionary) -> int:
	var size := on.grid_size
	var built := {}
	for building: Dictionary in _buildings(field):
		var battle_class := on.battle_class(str(building["type"]))
		if battle_class == Catalog.CLASS_WALL or battle_class == Catalog.CLASS_TRAP:
			continue
		var footprint := _footprint(on, building)
		for y: int in range(footprint.position.y, footprint.end.y):
			for x: int in range(footprint.position.x, footprint.end.x):
				built[Vector2i(x, y)] = true
	var rooms := 0
	for hull: Rect2i in _hulls(field):
		var area := hull.grow(-1)
		var blocked := PackedByteArray()
		blocked.resize(size.x * size.y)
		blocked.fill(1)
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				blocked[y * size.x + x] = 0
		for cell: Vector2i in _wall_cells(on, field):
			blocked[cell.y * size.x + cell.x] = 1
		for y: int in range(area.position.y, area.end.y):
			for x: int in range(area.position.x, area.end.x):
				if blocked[y * size.x + x] == 1:
					continue
				var reached := _flood(size, blocked, Vector2i(x, y))
				var holds := false
				for i: int in reached.size():
					if reached[i] == 1:
						blocked[i] = 1
						if built.has(Vector2i(i % size.x, i / size.x)):
							holds = true
				if holds:
					rooms += 1
	return rooms


## The wall-bounded regions of free and built cells in `area`.
func _regions(on: Catalog, field: Dictionary, area: Rect2i) -> int:
	var size := on.grid_size
	var blocked := PackedByteArray()
	blocked.resize(size.x * size.y)
	blocked.fill(1)
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			blocked[y * size.x + x] = 0
	for cell: Vector2i in _wall_cells(on, field):
		blocked[cell.y * size.x + cell.x] = 1
	var regions := 0
	for y: int in range(area.position.y, area.end.y):
		for x: int in range(area.position.x, area.end.x):
			if blocked[y * size.x + x] == 1:
				continue
			regions += 1
			var reached := _flood(size, blocked, Vector2i(x, y))
			for i: int in reached.size():
				if reached[i] == 1:
					blocked[i] = 1
	return regions

func _field(index: int, cc: int) -> Dictionary:
	return OutpostGenerator.generate_field(catalog, 7, 0, index, cc, _capacity(cc))


## A capacity that grows with the level and stores antimatter from level 4.
func _capacity(cc: int) -> Dictionary[String, int]:
	return {"metal": 2000 * cc, "crystal": 2000 * cc, "antimatter": 100 * cc if cc >= 4 else 0}


func _buildings(field: Dictionary) -> Array:
	var defender: Dictionary = field["defender"]
	return defender["buildings"]


func _footprint(on: Catalog, building: Dictionary) -> Rect2i:
	var cell: Array = building["cell"]
	var size := on.size_of(str(building["type"]))
	return Rect2i(int(cell[0]), int(cell[1]), size, size)


## No overlap, every footprint inside the margin, ids 1..n in order, and a battle sets up.
func _check_valid(on: Catalog, field: Dictionary, label: String) -> void:
	var margin: int = on.expedition["margin"]
	var box := Rect2i(margin, margin, on.grid_size.x - 2 * margin, on.grid_size.y - 2 * margin)
	var grid := BaseGrid.new(on.grid_size.x, on.grid_size.y)
	var expected_id := 1
	for building: Dictionary in _buildings(field):
		var footprint := _footprint(on, building)
		var id: int = building["id"]
		assert_eq(id, expected_id, label + ": ids in order")
		expected_id += 1
		assert_true(box.encloses(footprint), "%s: %s %d inside the margin" % [label, building["type"], id])
		assert_true(grid.is_free(footprint.position, footprint.size.x), "%s: %s %d overlaps nothing" % [
			label, building["type"], id])
		grid.occupy(id, footprint.position, footprint.size.x)
	var sim := BattleSim.create(on, OutpostGenerator.battle_setup(field, {}, {}))
	assert_eq(sim.setup_error, "", label + ": a battle sets up")


## Counts within max_count at the outpost's level, and every level the band's.
func _check_counts_and_levels(field: Dictionary, player_cc: int, label: String, on: Catalog = null) -> void:
	if on == null:
		on = catalog
	var band := Sector.band_of(on, 7, 0, int(field["index"]))
	var cc := clampi(player_cc + int(band["cc_offset"]), 1, 10)
	assert_eq(field["cc"], cc, label)
	var counts := {}
	for building: Dictionary in _buildings(field):
		var type: String = building["type"]
		counts[type] = int(counts.get(type, 0)) + 1
		var top := 0
		for level: int in range(1, on.max_level(type) + 1):
			if int(on.level_stats(type, level).get("requires_cc", 1)) <= cc:
				top = level
		assert_eq(building["level"], maxi(1, top + int(band["level_offset"])), "%s: %s level" % [label, type])
	for type: String in counts:
		assert_true(int(counts[type]) <= on.max_count(type, cc), "%s: %s count" % [label, type])
	assert_eq(counts.get(Catalog.HQ_TYPE, 0), 1, label + ": one Command Center")


## By side (top, right, bottom, left): the fewest wall cells a straight line in from the field's
## edge crosses to reach the Command Center's footprint.
func _lanes(on: Catalog, field: Dictionary) -> Array[int]:
	var walls := _wall_cells(on, field)
	var hq := Rect2i()
	for building: Dictionary in _buildings(field):
		if building["type"] == Catalog.HQ_TYPE:
			hq = _footprint(on, building)
	var size := on.grid_size
	var lanes: Array[int] = [1 << 20, 1 << 20, 1 << 20, 1 << 20]
	for x: int in range(hq.position.x, hq.end.x):
		var top := 0
		for y: int in hq.position.y:
			top += 1 if walls.has(Vector2i(x, y)) else 0
		var bottom := 0
		for y: int in range(hq.end.y, size.y):
			bottom += 1 if walls.has(Vector2i(x, y)) else 0
		lanes[0] = mini(lanes[0], top)
		lanes[2] = mini(lanes[2], bottom)
	for y: int in range(hq.position.y, hq.end.y):
		var left := 0
		for x: int in hq.position.x:
			left += 1 if walls.has(Vector2i(x, y)) else 0
		var right := 0
		for x: int in range(hq.end.x, size.x):
			right += 1 if walls.has(Vector2i(x, y)) else 0
		lanes[3] = mini(lanes[3], left)
		lanes[1] = mini(lanes[1], right)
	return lanes


## The belt and the forward defences stand outside every hull, pod and court; every storage but
## the deposits inside a hull (the ring fallback apart); no more defences outside than the band's
## share and EXTRA_FORWARD_PCT of them beyond it (hazards apart; the compact fallback apart); a
## court holds a ground trap where the outpost has two or more.
func _check_held(on: Catalog, field: Dictionary, label: String, seed_value: int = 7) -> void:
	if field["design"] == "ring":
		return
	var hulls := _hulls(field)
	var walled: Array[Rect2i] = []
	for ring: Dictionary in field["rings"]:
		walled.append(_rect_of(ring))
	var court_list: Array = field["court"]
	if not court_list.is_empty():
		walled.append(Rect2i(int(court_list[0]), int(court_list[1]), int(court_list[2]), int(court_list[3])).grow(1))
	var deposits: Array = field["deposits"]
	var hazards: Array = field["hazards"]
	var defences := 0
	var outside := 0
	var ground := 0
	var court_traps := 0
	for building: Dictionary in _buildings(field):
		var type: String = building["type"]
		var battle_class := on.battle_class(type)
		if battle_class == Catalog.CLASS_TRAP and on.targets_of(type) != "air":
			ground += 1
			if court_list.size() == 4 and walled[walled.size() - 1].grow(-1).intersects(_footprint(on, building)):
				court_traps += 1
		if battle_class == Catalog.CLASS_WALL or battle_class == Catalog.CLASS_TRAP or type == Catalog.HQ_TYPE:
			continue
		var rect := _footprint(on, building)
		var inside := false
		for hull: Rect2i in hulls:
			if hull.grow(-1).encloses(rect):
				inside = true
		var in_walls := false
		for area: Rect2i in walled:
			if area.intersects(rect):
				in_walls = true
		var storage := battle_class == Catalog.CLASS_RESOURCE \
			and on.level_stats(type, int(building["level"])).has("storage")
		if battle_class == Catalog.CLASS_DEFENSE and not hazards.has(building["id"]):
			defences += 1
			if not inside:
				outside += 1
				assert_false(in_walls, "%s: forward %s %s clear of the walls" % [label, type, rect])
		elif storage and not deposits.has(building["id"]):
			assert_true(inside, "%s: storage %s %s inside" % [label, type, rect])
		else:
			assert_false(in_walls, "%s: belt %s %s outside every hull and court" % [label, type, rect])
	if court_list.size() == 4 and ground >= 2:
		assert_true(court_traps > 0, "%s: a trap in the court" % label)
	if field["design"] != "compact":
		var band := Sector.band_of(on, seed_value, 0, int(field["index"]))
		var share: int = band["forward_pct"]
		var bound := (defences * share + 50) / 100 + (defences * OutpostGenerator.EXTRA_FORWARD_PCT + 99) / 100
		assert_true(outside <= bound, "%s: %d of %d defences outside, at most %d" % [label, outside, defences, bound])


func _wall_cells(on: Catalog, field: Dictionary) -> Dictionary:
	var walls := {}
	for building: Dictionary in _buildings(field):
		if on.battle_class(str(building["type"])) == Catalog.CLASS_WALL:
			var cell: Array = building["cell"]
			walls[Vector2i(int(cell[0]), int(cell[1]))] = true
	return walls


## A ring's border cells, clockwise from its top-left corner.
func _border(ring: Dictionary) -> Array[Vector2i]:
	var rect: Array = ring["rect"]
	var x0: int = rect[0]
	var y0: int = rect[1]
	var x1: int = x0 + int(rect[2]) - 1
	var y1: int = y0 + int(rect[3]) - 1
	var border: Array[Vector2i] = []
	for x: int in range(x0, x1):
		border.append(Vector2i(x, y0))
	for y: int in range(y0, y1):
		border.append(Vector2i(x1, y))
	for x: int in range(x1, x0, -1):
		border.append(Vector2i(x, y1))
	for y: int in range(y1, y0, -1):
		border.append(Vector2i(x0, y))
	return border


## The runs of non-wall cells round a ring's border.
func _open_runs(ring: Dictionary, walls: Dictionary) -> int:
	var border := _border(ring)
	var runs := 0
	for i: int in border.size():
		var open := not walls.has(border[i])
		var before_open := not walls.has(border[i - 1])
		if open and not before_open:
			runs += 1
	if runs == 0 and not walls.has(border[0]):
		runs = 1
	return runs


## Whether a building of the field, not a wall or a trap, stores or produces `res`.
func _holds(field: Dictionary, res: String) -> bool:
	for building: Dictionary in _buildings(field):
		var battle_class := catalog.battle_class(str(building["type"]))
		if battle_class == Catalog.CLASS_WALL or battle_class == Catalog.CLASS_TRAP:
			continue
		var stats := catalog.level_stats(str(building["type"]), int(building["level"]))
		for key: String in ["storage", "produces"]:
			var amounts: Dictionary = stats.get(key, {})
			if int(amounts.get(res, 0)) > 0:
				return true
	return false
