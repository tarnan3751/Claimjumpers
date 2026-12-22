extends TestCase
## A base's sector (docs/reference/expeditions.md): its seeds and its save shape.

const Fixtures := preload("res://test/support/fixtures.gd")


func test_the_sector_seed_comes_from_the_creation_time() -> void:
	assert_eq(Sector.seed_from_time(1700000000), Sector.seed_from_time(1700000000))
	assert_true(Sector.seed_from_time(1700000000) != Sector.seed_from_time(1700000001))
	assert_eq(Sector.seed_from_time(0), Sector.mix(Sector.SEED_SALT, 0))
	var seed_value := Sector.seed_from_time(-5)
	assert_true(seed_value >= 0 and seed_value <= 0xFFFFFFFF, "a 32-bit seed even from a negative time")


func test_every_field_has_its_own_seed() -> void:
	var sector := Sector.new()
	sector.sector_seed = 99
	var seeds := {}
	for index: int in 6:
		seeds[sector.field_seed(index)] = true
	sector.epoch = 1
	for index: int in 6:
		seeds[sector.field_seed(index)] = true
	assert_eq(seeds.size(), 12)
	assert_eq(sector.field_seed(3), Sector.field_seed_of(99, 1, 3))


func test_the_bands_cover_the_fields_in_order() -> void:
	var catalog := Fixtures.expedition_catalog()
	var sector := Sector.new()
	sector.sector_seed = 99
	sector.epoch = 2
	assert_eq(sector.field_count(catalog), 6)
	assert_eq(Sector.field_count_of(catalog, 99, 2), 6)
	var bands := PackedStringArray()
	for index: int in 6:
		bands.append(str(sector.band(catalog, index)["id"]))
	assert_eq(bands, PackedStringArray(["easy", "easy", "even", "even", "hard", "hard"]))
	assert_true(sector.band(catalog, 6).is_empty(), "no band past the last field")
	assert_true(sector.band(catalog, -1).is_empty(), "no band before the first")
	assert_eq(sector.band(catalog, 4)["cc_offset"], 1)
	assert_eq(Sector.field_count_of(Fixtures.catalog(), 99, 2), 0, "no fields without rules.expedition")


## The shipped shape (data/rules.json) on the fixture: five to seven fields, one to three a band.
const SHIPPED := [Vector2i(5, 7), [[1, 3], [1, 3], [1, 3]]]


func test_known_counts_pin_the_rule() -> void:
	var catalog := _shaped(SHIPPED)
	var cases := {[99, 2]: [1, 3, 2], [30401781, 2]: [1, 3, 3], [123456789, 0]: [2, 1, 2], [7, 0]: [1, 2, 3]}
	for key: Array in cases:
		var counts := Array(Sector.band_counts_of(catalog, key[0], key[1]))
		assert_eq(counts, cases[key], "seed %d epoch %d" % key)
		var total: int = (cases[key] as Array).reduce(func(sum: int, n: int) -> int: return sum + n, 0)
		assert_eq(Sector.field_count_of(catalog, key[0], key[1]), total)
		for b: int in 3:
			assert_eq(Sector.band_fields_of(catalog, key[0], key[1], b), counts[b])
	assert_eq(Sector.band_counts_of(catalog, 99, 2), Sector.band_counts_of(catalog, 99, 2), "the same again")


func test_the_shipped_shape_gives_five_to_seven_and_every_band_one_to_three() -> void:
	var catalog := _shaped(SHIPPED)
	var totals: Dictionary[int, int] = {}
	var sums := [0, 0, 0]
	var mixes: Dictionary[Vector3i, int] = {}
	var pairs := 0
	var agree := 0
	for i: int in 100:
		var seed_value := Sector.seed_from_time(1798000000 + i * 7919)
		var last := -1
		for epoch: int in 30:
			var counts := Sector.band_counts_of(catalog, seed_value, epoch)
			var total := counts[0] + counts[1] + counts[2]
			assert_eq(total, Sector.field_count_of(catalog, seed_value, epoch))
			for b: int in 3:
				assert_true(counts[b] >= 1 and counts[b] <= 3, "band %d has %d" % [b, counts[b]])
				sums[b] += counts[b]
			totals[total] = totals.get(total, 0) + 1
			mixes[Vector3i(counts[0], counts[1], counts[2])] = 1
			if last >= 0:
				pairs += 1
				agree += 1 if total == last else 0
			last = total
	assert_eq(totals.size(), 3, "only 5 to 7: %s" % totals)
	for total: int in range(5, 8):
		var share: float = 100.0 * totals.get(total, 0) / 3000.0
		assert_true(absf(share - 100.0 / 3.0) < 3.0, "%d fields %.1f%% of the time" % [total, share])
	for b: int in 3:
		assert_true(absf(sums[b] / 3000.0 - 2.0) < 0.05, "band %d averages %.3f" % [b, sums[b] / 3000.0])
	# Every mix of one to three a band adding up to five, six or seven: 6 + 7 + 6.
	assert_eq(mixes.size(), 19, "every mix occurs: %s" % [mixes.keys()])
	var agreement := 100.0 * agree / pairs
	assert_true(agreement > 25.0 and agreement < 42.0, "one epoch's total and the next's agree %.1f%%" % agreement)


## A band that fills up passes the rest on: six fields dealt over bands of 0-4, 0-1 and 0-4.
func test_a_full_band_passes_its_fields_on() -> void:
	var catalog := _shaped([Vector2i(6, 6), [[0, 4], [0, 1], [0, 4]]])
	var absent := 0
	var easy: Dictionary[int, bool] = {}
	for epoch: int in 200:
		var counts := Sector.band_counts_of(catalog, 99, epoch)
		assert_eq(counts[0] + counts[1] + counts[2], 6)
		assert_true(counts[1] <= 1 and counts[0] <= 4 and counts[2] <= 4, "epoch %d: %s" % [epoch, counts])
		easy[counts[0]] = true
		if counts[1] == 0:
			absent += 1
			assert_eq(str(Sector.band_of(catalog, 99, epoch, counts[0])["id"]), "hard", "epoch %d skips even" % epoch)
	assert_true(absent > 0 and absent < 200, "even absent in %d of 200 epochs" % absent)
	assert_eq(easy.size(), 4, "easy takes 1 to 4 (hard and even hold five at most): %s" % [easy.keys()])


func test_the_bands_cover_a_varying_count_in_order() -> void:
	var catalog := _shaped(SHIPPED)
	var sector := Sector.new()
	for epoch: int in 20:
		sector.sector_seed = 30401781
		sector.epoch = epoch
		var count := sector.field_count(catalog)
		var tally := [0, 0, 0]
		var last := 0
		for index: int in count:
			var place := catalog.expedition_bands().find(sector.band(catalog, index))
			assert_true(place >= last, "epoch %d field %d: the bands run in order" % [epoch, index])
			last = place
			tally[place] += 1
		for b: int in 3:
			assert_eq(tally[b], Sector.band_fields_of(catalog, 30401781, epoch, b), "epoch %d band %d" % [epoch, b])
		assert_true(sector.band(catalog, count).is_empty(), "epoch %d: no band at the count" % epoch)
		assert_true(sector.band(catalog, -1).is_empty())


func test_cleared_fields_stay_sorted_and_unique() -> void:
	var sector := Sector.new()
	sector.clear_field(4)
	sector.clear_field(1)
	sector.clear_field(4)
	assert_eq(sector.cleared, PackedInt32Array([1, 4]))
	assert_true(sector.is_cleared(1))
	assert_false(sector.is_cleared(2))


func test_a_sector_round_trips() -> void:
	var catalog := Fixtures.expedition_catalog()
	var sector := Sector.new()
	sector.sector_seed = 1234
	sector.epoch = 3
	sector.last_scan = 500
	sector.clear_field(5)
	sector.clear_field(0)
	sector.snapshot(4, {"metal": 9000, "crystal": 8000, "antimatter": 400})
	var saved := sector.to_dict()
	assert_eq(saved, {"seed": 1234, "epoch": 3, "cleared": [0, 5], "last_scan": 500, "cc": 4,
		"capacity": {"metal": 9000, "crystal": 8000, "antimatter": 400}})
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(saved))
	assert_eq(Sector.from_dict(catalog, parsed, 500).to_dict(), saved)


func test_a_dirty_sector_is_cleaned_on_load() -> void:
	var catalog := Fixtures.expedition_catalog()
	var sector := Sector.from_dict(catalog, {"seed": 5, "epoch": -2, "cleared": [7, 2, 2, -1, 1],
		"cc": 40, "capacity": {"metal": 100, "gold": 5, "crystal": -3}, "last_scan": 800}, 600)
	assert_eq(sector.epoch, 0)
	assert_eq(sector.cleared, PackedInt32Array([1, 2]))
	assert_eq(sector.cc, 10)
	assert_eq(sector.capacity, {"metal": 100, "crystal": 0, "antimatter": 0})
	assert_eq(sector.last_scan, 600, "a last scan ahead of now is brought back to now")
	assert_eq(Sector.from_dict(catalog, {"last_scan": 400}, 600).last_scan, 400, "one behind is kept")


func test_cleared_entries_that_are_not_field_indices_are_dropped() -> void:
	var catalog := Fixtures.expedition_catalog()
	var sector := Sector.from_dict(catalog, {"cleared": ["x", 0.5, -1, 99, 2]}, 0)
	assert_eq(sector.cleared, PackedInt32Array([2]))
	var parsed: Dictionary = JSON.parse_string('{"cleared": [3.0, 1]}')
	assert_eq(Sector.from_dict(catalog, parsed, 0).cleared, PackedInt32Array([1, 3]), "JSON floats that are whole count")


# --- The base's sector -----------------------------------------------------------

func test_a_new_base_seeds_its_sector_from_its_creation_time() -> void:
	var state := _base(1000)
	assert_eq(state.sector.sector_seed, Sector.seed_from_time(1000))
	assert_eq(state.sector.epoch, 0)
	assert_eq(state.sector.cleared, PackedInt32Array())
	assert_eq(state.sector.cc, 1)
	assert_eq(state.sector.capacity, {"metal": 1000, "crystal": 1000, "antimatter": 0})
	assert_eq(_base(1000).sector.to_dict(), state.sector.to_dict(), "the same time, the same sector")
	assert_true(_base(1001).sector.sector_seed != state.sector.sector_seed)


func test_the_first_scan_is_free_then_the_cooldown_holds() -> void:
	var state := _base(1000)
	assert_eq(state.scan_seconds_left(), 0)
	assert_eq(state.check_scan(), "")
	assert_eq(state.apply({"op": "scan"}, 1000), "")
	assert_eq(state.sector.epoch, 1)
	assert_eq(state.sector.last_scan, 1000)
	state.advance_to(1010)
	assert_eq(state.scan_seconds_left(), 50)
	assert_eq(state.check_scan(), BaseState.ERR_SCAN_COOLDOWN)
	var before := JSON.stringify(state.to_dict())
	assert_eq(state.apply({"op": "scan"}, 1010), BaseState.ERR_SCAN_COOLDOWN)
	assert_eq(JSON.stringify(state.to_dict()), before, "a refused scan changes nothing")
	state.advance_to(1059)
	assert_eq(state.scan_seconds_left(), 1)
	assert_eq(state.apply({"op": "scan"}, 1060), "")
	assert_eq(state.sector.epoch, 2)
	assert_eq(state.scan_seconds_left(), 60)


func test_a_scan_starts_new_fields_against_the_base_as_it_is() -> void:
	var state := _base(1000)
	state.sector.clear_field(2)
	var seeds_before: Array = []
	for field: Dictionary in state.sector_fields():
		seeds_before.append(field["seed"])
	# A silo built since: the capacity grows, but the fields keep the old snapshot until a scan.
	assert_eq(state.apply({"op": "place", "type": "silo", "cell": [1, 1]}, 1000), "")
	state.advance_to(1000)
	assert_eq(state.capacity("metal"), 3000)
	assert_eq(state.sector.capacity["metal"], 1000)
	assert_eq(state.apply({"op": "scan"}, 1000), "")
	assert_eq(state.sector.cleared, PackedInt32Array(), "nothing cleared in a new epoch")
	assert_eq(state.sector.capacity["metal"], 3000)
	var fields := state.sector_fields()
	for index: int in fields.size():
		assert_true(fields[index]["seed"] != seeds_before[index], "field %d has a new seed" % index)


func test_sector_fields_describe_every_field() -> void:
	var state := _base(1000)
	state.sector.clear_field(3)
	var fields := state.sector_fields()
	assert_eq(fields.size(), 6)
	var bands := PackedStringArray()
	var levels: Array[int] = []
	for index: int in fields.size():
		var field: Dictionary = fields[index]
		assert_eq(field["index"], index)
		assert_eq(field["cleared"], index == 3)
		assert_eq(field["seed"], state.sector.field_seed(index))
		bands.append(str(field["band"]))
		levels.append(int(field["cc"]))
	assert_eq(bands, PackedStringArray(["easy", "easy", "even", "even", "hard", "hard"]))
	assert_eq(levels, [1, 1, 1, 1, 2, 2] as Array[int], "easy clamped at 1, hard one up")
	# Loot: 15%, 25% and 40% of 1000 metal and crystal; no antimatter storage, so none.
	assert_eq(fields[0]["loot"], {"metal": 150, "crystal": 150, "antimatter": 0})
	assert_eq(fields[2]["loot"], {"metal": 250, "crystal": 250, "antimatter": 0})
	assert_eq(fields[4]["loot"], {"metal": 400, "crystal": 400, "antimatter": 0})


func test_generate_reads_the_sector() -> void:
	var state := _base(1000)
	var field := OutpostGenerator.generate(state.catalog, state, 4)
	var direct := OutpostGenerator.generate_field(state.catalog, state.sector.sector_seed, 0, 4, 1,
		state.sector.capacity)
	assert_eq(JSON.stringify(field), JSON.stringify(direct))
	assert_eq(OutpostGenerator.generate(state.catalog, state, 6), {})


func test_the_sector_round_trips_through_the_save() -> void:
	var state := _base(1000)
	state.apply({"op": "scan"}, 1000)
	state.sector.clear_field(1)
	var json := JSON.stringify(state.to_dict())
	var restored := BaseState.from_dict(state.catalog, JSON.parse_string(json))
	assert_eq(JSON.stringify(restored.to_dict()), json)
	assert_eq(restored.sector.epoch, 1)
	assert_eq(restored.sector.cleared, PackedInt32Array([1]))


func test_a_last_scan_ahead_of_the_saved_time_is_brought_back() -> void:
	# A clock set back after a scan: the cooldown runs from the save's now, not from the future.
	var state := _base(1000)
	state.apply({"op": "scan"}, 1000)
	var data := state.to_dict()
	data["sector"]["last_scan"] = 900000
	var loaded := BaseState.from_dict(state.catalog, data)
	assert_eq(loaded.sector.last_scan, 1000)
	assert_eq(loaded.scan_seconds_left(), 60)


func test_a_version_4_save_migrates_its_sector_from_its_now() -> void:
	var data := _base(1000).to_dict()
	data["version"] = 4
	data["now"] = 5000
	data.erase("sector")
	var state := BaseState.from_dict(Fixtures.expedition_catalog(), data)
	assert_eq(state.sector.sector_seed, Sector.seed_from_time(5000))
	assert_eq(state.sector.epoch, 0)
	assert_eq(state.sector.cc, 1)
	assert_eq(state.sector.capacity["metal"], 1000)
	assert_eq(state.to_dict()["version"], 6)
	data.erase("now")
	assert_eq(BaseState.from_dict(Fixtures.expedition_catalog(), data).sector.sector_seed, Sector.seed_from_time(0))


## A version 6 save, made by the code before the count varied (an expedition base at epoch 2 with
## its six fields cleared), loads under five fields of one or two a band: epoch 2 of its seed now
## has easy one, even two, hard two, so the sixth cleared entry is dropped, and it saves and loads
## again the same.
func test_a_version_6_save_from_before_the_ranges_loads() -> void:
	var saved := '{"abilities":{"levels":{},"making":[],"stock":{}},"army":{},"buildings":[{"cell":[18,18],"finish_at":0,"id":1,"level":1,"target_level":1,"type":"command_center"},{"cell":[22,18],"finish_at":0,"id":2,"level":1,"target_level":1,"type":"drone_bay"}],"grid":{"height":40,"width":40},"next_id":3,"now":1798000200,"raids":[],"remainders":{"antimatter":0,"crystal":0,"metal":0},"research":{},"resources":{"antimatter":0,"crystal":500,"metal":500},"sector":{"capacity":{"antimatter":0,"crystal":1000,"metal":1000},"cc":1,"cleared":[0,1,2,3,4,5],"epoch":2,"last_scan":1798000200,"seed":30401781},"training":[],"unit_levels":{},"version":6}'
	var data: Dictionary = JSON.parse_string(saved)
	var same := BaseState.from_dict(Fixtures.expedition_catalog(), data)
	assert_eq(same.sector.cleared, PackedInt32Array([0, 1, 2, 3, 4, 5]), "six fields, as before, with two a band")
	var catalog := _shaped([Vector2i(5, 5), [[1, 2], [1, 2], [1, 2]]])
	var state := BaseState.from_dict(catalog, JSON.parse_string(saved))
	assert_eq(state.sector.sector_seed, 30401781)
	assert_eq(state.sector.epoch, 2)
	assert_eq(state.sector.field_count(catalog), 5)
	assert_eq(state.sector.cleared, PackedInt32Array([0, 1, 2, 3, 4]), "the entry past the count is dropped")
	var fields := state.sector_fields()
	var bands := PackedStringArray()
	for field: Dictionary in fields:
		bands.append(str(field["band"]))
		assert_true(field["cleared"])
	assert_eq(bands, PackedStringArray(["easy", "even", "even", "hard", "hard"]))
	var json := JSON.stringify(state.to_dict())
	assert_eq(JSON.stringify(BaseState.from_dict(catalog, JSON.parse_string(json)).to_dict()), json)


func test_a_catalog_without_expeditions_has_no_fields_and_still_scans() -> void:
	var state := Fixtures.new_base(0)
	assert_eq(state.sector_fields(), [] as Array[Dictionary])
	assert_eq(state.apply({"op": "scan"}, 10), "")
	assert_eq(state.apply({"op": "scan"}, 10), "", "no cooldown without the rules")


func _base(time: int) -> BaseState:
	return BaseState.create_new(Fixtures.expedition_catalog(), time)


## The expedition fixture catalog with the epoch's fields_min and fields_max from `shape[0]` and
## each band's from `shape[1]`.
func _shaped(shape: Array) -> Catalog:
	var total: Vector2i = shape[0]
	var ranges: Array = shape[1]
	var catalog := Fixtures.expedition_catalog(func(rules: Dictionary) -> void:
		rules["expedition"]["fields_min"] = total.x
		rules["expedition"]["fields_max"] = total.y
		for b: int in ranges.size():
			var band: Dictionary = rules["expedition"]["bands"][b]
			band["fields_min"] = ranges[b][0]
			band["fields_max"] = ranges[b][1])
	assert_eq(catalog.load_error, "")
	return catalog
