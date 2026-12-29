extends TestCase
## The units that defend a base in a battle (BattleGarrison): what a setup may bring, when they come out, how they move and
## whom they fight. The fixtures' garrison is in a hangar (2x2), comes out when an attacker is within 5 cells of its
## center, one every 4 ticks, thinks every 20 and searches 100 cells a tick; a splash does half its damage beside its target.

const Fixtures := preload("res://test/support/fixtures.gd")
const FIRST := BattleSim.GARRISON_IDS + 1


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


func test_its_levels_are_clamped() -> void:
	# A melee has two levels, with 100 and 150 of hull.
	for level: Array in [["x", 100], [-4, 100], [0, 100], [1.5, 100], [null, 100], [[2], 100], [2, 150], [2.0, 150], [90, 150]]:
		var sim := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 6, 9)], {"melee": 1}, {},
			{"melee": level[0], "ghost": 3, "gunner": "x"})
		sim.step()
		assert_eq([sim.garrison_count(), sim.unit_max_hp(FIRST)], [1, level[1]], str(level[0]))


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


func test_it_comes_out_one_by_one_when_a_unit_is_near() -> void:
	# The hangar's center is (10, 10); the melee walks in from the west, at a cell a second.
	var sim := _battle([["hangar", 9, 9]], {"melee": 1}, [Fixtures.deploy(0, "melee", 0, 9)], {"gunner": 1, "drone": 2})
	var out: Array[int] = []
	while out.size() < 3 and not sim.is_over():
		var before := sim.garrison_count()
		sim.step()
		assert_true(sim.garrison_count() - before <= 1, "one at a time")
		if sim.garrison_count() > before:
			out.append(sim.tick)
			var id := BattleSim.GARRISON_IDS + sim.garrison_count()
			assert_eq(_events(sim, BattleEvents.SORTIE), [[1, id]])
			if before == 0:
				assert_true(_apart(sim, 1, Vector2i(10000, 10000)) <= 5000, "the melee is near")
				assert_true(_apart(sim, 1, Vector2i(10000, 10000)) > 4900, "and was not a tick ago")
				assert_eq(sim.unit_position(1).y, 9500)
			if before < 2:
				assert_eq([sim.unit_type(id), sim.unit_hp(id), sim.unit_max_hp(id)], ["drone", 50, 50], "types in sorted order")
			else:
				assert_eq(sim.unit_type(id), "gunner")
				assert_eq(sim.unit_position(id), Vector2i(8500, 9500), "at the doorstep nearest the one that called them")
	assert_eq([out[1] - out[0], out[2] - out[0]], [4, 8])
	assert_eq([sim.unit_count(), sim.garrison_count(), sim.garrison_alive()], [1, 3, 3])


func test_nobody_near_brings_nobody_out() -> void:
	# Out of the gunner's reach of the hangar, but the silo it is at is farther than 5 cells from it.
	var sim := _battle([["silo", 2, 9], ["hangar", 15, 9]], {"gunner": 1}, [Fixtures.deploy(0, "gunner", 0, 0)], {"melee": 2})
	for i: int in 200:
		sim.step()
		if sim.is_destroyed(1):
			break
	assert_eq(sim.garrison_count(), 0)


func test_a_fallen_beacon_keeps_what_is_inside() -> void:
	var commands := [{"op": "ability", "tick": 0, "ability": "strike", "cell": [9, 9]},
		{"op": "ability", "tick": 0, "ability": "strike", "cell": [9, 9]}]
	# Two strikes fell the hangar (hull 200) ten ticks in, before a unit is near it.
	var early := _battle([["hangar", 9, 9], ["silo", 1, 1]], {"melee": 1}, commands + [Fixtures.deploy(20, "melee", 9, 5)],
		{"drone": 3}, {"strike": 2})
	early.run_to_end()
	assert_true(early.is_destroyed(1))
	assert_eq([early.garrison_count(), early.result()["garrison_lost"]], [0, {}])
	# Deployed near it at once: three are out by then (ticks 0, 4 and 8), and the two inside stay there.
	var late := _battle([["hangar", 9, 9], ["silo", 1, 1]], {"hunter": 1}, [commands[0], commands[1],
		Fixtures.deploy(0, "hunter", 6, 6)], {"melee": 5}, {"strike": 2})
	for i: int in 60:
		late.step()
	assert_true(late.is_destroyed(1))
	assert_eq(late.garrison_count(), 3)
	assert_true(late.garrison_alive() > 0, "those outside fight on")


func test_units_that_destroy_themselves_stay_in() -> void:
	var sim := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 6, 9)], {"breaker": 3, "melee": 1})
	for i: int in 40:
		sim.step()
	assert_eq([sim.garrison_count(), sim.unit_type(FIRST)], [1, "melee"])


func test_it_walks_over_walls_and_round_buildings() -> void:
	# The hangar in a closed ring of wall with a silo at its west side, and a melee come to the wall from there.
	var buildings := [["hangar", 9, 9], ["silo", 7, 9]]
	for i: int in range(6, 14):
		buildings.append_array([["wall", i, 6], ["wall", i, 13]])
	for i: int in range(7, 13):
		buildings.append_array([["wall", 6, i], ["wall", 13, i]])
	var sim := _battle(buildings, {"melee": 1}, [Fixtures.deploy(0, "melee", 2, 9)], {"melee": 1})
	sim.army._t_damage.fill(0)
	var crossed := false
	while not sim.is_over() and sim.tick < 400:
		sim.step()
		if sim.garrison_count() == 0:
			continue
		var at := sim.unit_position(FIRST) / 1000
		var kind := sim.field.kind_at(at)
		assert_true(kind != BattleField.BUILDING, "never in a building: %s" % at)
		crossed = crossed or kind == BattleField.WALL
		if sim.unit_state(FIRST) == BattleArmy.ATTACKING:
			break
	assert_true(crossed, "over the wall")
	assert_eq(sim.unit_state(FIRST), BattleArmy.ATTACKING)
	for id: int in range(3, buildings.size() + 1):
		assert_eq(sim.building_hp(id), sim.building_max_hp(id), "its own walls stand")


func test_a_way_round_is_found_in_pieces() -> void:
	# A row of silos three times as long as one search sees round.
	var buildings := [["hangar", 9, 10]]
	for i: int in range(2, 18, 2):
		buildings.append(["silo", i, 7])
	var sim := _battle(buildings, {"hunter": 1}, [Fixtures.deploy(0, "hunter", 9, 5)], {"melee": 1})
	while not sim.is_over() and sim.tick < 900 and (sim.garrison_count() == 0 or sim.unit_state(FIRST) != BattleArmy.ATTACKING):
		var settled := sim.garrison.settled
		var searches := sim.garrison.searches
		sim.step()
		assert_true(sim.garrison.settled - settled <= 100 and sim.garrison.searches - searches <= 1)
	assert_eq(sim.unit_state(FIRST), BattleArmy.ATTACKING, "at tick %d" % sim.tick)


func test_one_that_stops_off_center_still_gets_there() -> void:
	# Two attackers that stand still and do nothing. The first dies when the melee is between two cells on its way to it;
	# from the middle of the cell it is then in the melee reaches the second, and from where it is it does not.
	var sim := _battle([["hangar", 9, 9], ["silo", 0, 0]], {"hunter": 1, "gunner": 1}, [Fixtures.deploy(0, "hunter", 6, 6),
		Fixtures.deploy(0, "gunner", 5, 5)], {"melee": 1})
	sim.army._t_speed.fill(0)
	sim.army._t_damage.fill(0)
	while sim.tick < 200:
		if sim.tick == 15:
			sim.army.damage_unit(0, 1000)
		sim.step()
		if sim.unit_hp(2) < 60:
			break
	assert_true(sim.unit_hp(2) < 60, "at %s, %d off" % [sim.unit_position(FIRST), _apart(sim, FIRST, sim.unit_position(2))])


func test_one_shut_in_waits_in_the_middle_of_its_cell() -> void:
	# Buildings all round the cell it is put in: it searches when it thinks, once a second, and not every tick.
	var sim := _battle([["hangar", 9, 9], ["academy", 2, 2], ["academy", 3, 2], ["academy", 4, 2], ["academy", 2, 3],
		["academy", 4, 3], ["academy", 2, 4], ["academy", 3, 4], ["academy", 4, 4]], {"hunter": 1},
		[Fixtures.deploy(0, "hunter", 9, 6)], {"melee": 1})
	sim.army._t_speed.fill(0)
	sim.army._t_damage.fill(0)
	sim.step()
	sim.garrison.x[0] = 3300
	sim.garrison.y[0] = 3700
	sim.garrison._paths[0] = PackedInt32Array()
	for i: int in 40:
		sim.step()
	assert_eq(sim.unit_position(FIRST), Vector2i(3500, 3500))
	var searches := sim.garrison.searches
	for i: int in 100:
		sim.step()
	assert_eq(sim.garrison.searches - searches, 5)


func test_one_shut_in_fires_from_where_it_reaches() -> void:
	# The same cell round a gunner (reach 3000) at its east side, with a hunter 2900 off, 3300 from the middle.
	var sim := _battle([["hangar", 9, 9], ["academy", 2, 2], ["academy", 3, 2], ["academy", 4, 2], ["academy", 2, 3],
		["academy", 4, 3], ["academy", 2, 4], ["academy", 3, 4], ["academy", 4, 4]], {"hunter": 1},
		[Fixtures.deploy(0, "hunter", 9, 6)], {"gunner": 1})
	sim.army._t_speed.fill(0)
	sim.army._t_damage.fill(0)
	sim.step()
	sim.garrison.x[0] = 3900
	sim.garrison.y[0] = 3500
	sim.garrison.target[0] = -1
	sim.garrison.state[0] = BattleArmy.IDLE
	sim.garrison._think_at[0] = 0
	sim.garrison._paths[0] = PackedInt32Array()
	sim.army.x[0] = 6800
	sim.army.y[0] = 3500
	var shots := 0
	for i: int in 400:
		sim.step()
		shots += _events(sim, BattleEvents.UNIT_FIGHT).size()
	assert_eq([shots, sim.unit_position(FIRST)], [40, Vector2i(3900, 3500)])


func test_a_foe_is_a_living_unit() -> void:
	var sim := _battle([["hangar", 9, 9]], {"hunter": 2}, [Fixtures.deploy(0, "hunter", 6, 9)], {"gunner": 2, "breaker": 1})
	assert_eq([sim.unit_foe(0), sim.unit_foe(1), sim.unit_foe(FIRST)], [0, 0, 0], "nobody yet")
	while sim.unit_foe(FIRST) == 0 and sim.tick < 100:
		sim.step()
	assert_eq(sim.unit_foe(FIRST), 1)
	for id: int in [0, 2, 3, BattleSim.GARRISON_IDS, FIRST + sim.garrison_count(), FIRST + 90]:
		assert_eq(sim.unit_foe(id), 0, "%d" % id)
	sim.army.damage_unit(0, 1000)
	assert_eq([sim.garrison.target[0], sim.unit_foe(FIRST)], [0, 0], "dead, and not yet noticed")
	var other := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 8, 7)], {"melee": 1})
	while other.unit_foe(1) == 0 and other.tick < 100:
		other.step()
	assert_eq(other.unit_foe(1), FIRST)
	other.garrison.damage_unit(0, 1000, 0, other.events)
	assert_eq([other.army.foe[0], other.unit_foe(1), other.unit_foe(FIRST)], [0, 0, 0], "the same the other way")


func test_targets_decide_who_fights_whom() -> void:
	# The melee hits the ground only, so with drones alone it stays where it came out; the gunner takes them on.
	var sim := _battle([["hangar", 9, 9]], {"drone": 1}, [Fixtures.deploy(0, "drone", 6, 9)], {"gunner": 1, "melee": 1})
	for i: int in 30:
		sim.step()
	assert_eq([sim.unit_type(FIRST), sim.unit_foe(FIRST), sim.unit_type(FIRST + 1), sim.unit_foe(FIRST + 1)],
		["gunner", 1, "melee", 0])
	assert_eq([sim.unit_state(FIRST + 1), sim.unit_heading(FIRST + 1)], [BattleArmy.IDLE, Vector2i.ZERO])
	assert_eq(sim.unit_target(FIRST), 0, "a building is never a defender's target")
	assert_true(sim.unit_hp(1) < 50)


func test_it_takes_the_nearest_and_then_the_next() -> void:
	var sim := _battle([["hangar", 9, 9]], {"gunner": 1, "hunter": 1}, [Fixtures.deploy(0, "hunter", 9, 6),
		Fixtures.deploy(0, "gunner", 5, 9)], {"drone": 5})
	for i: int in 3:
		sim.step()
	assert_eq(sim.unit_foe(FIRST), 1, "the hunter, 3 cells off")
	var other := _battle([["hangar", 9, 9]], {"gunner": 1, "hunter": 1}, [Fixtures.deploy(0, "gunner", 9, 6),
		Fixtures.deploy(0, "hunter", 5, 9)], {"drone": 5})
	while not other.is_over() and other.unit_state(1) != BattleArmy.DEAD:
		other.step()
	for i: int in 25:
		other.step()
	assert_eq(other.unit_foe(FIRST), 2, "the gunner dead, the hunter")


func test_a_defender_closes_to_where_it_can_be_answered() -> void:
	# A gunner reaches 3000. A hunter answers from 800 and a drone, in the air, from 2000; a breaker
	# answers nobody.
	for against: Array in [["hunter", 800], ["drone", 2000], ["breaker", 3000]]:
		var sim := _battle([["hangar", 9, 9], ["wall", 0, 0]], {against[0]: 1}, [Fixtures.deploy(0, against[0], 9, 5)],
			{"gunner": 1})
		sim.army._t_speed.fill(0)
		sim.army._t_hp.fill(100000)
		var shot := 0
		while shot == 0 and sim.tick < 200:
			sim.step()
			if not _events(sim, BattleEvents.UNIT_FIGHT).is_empty():
				shot = _apart(sim, FIRST, sim.unit_position(1))
		assert_true(shot > 0 and shot <= int(against[1]) and shot > int(against[1]) - 1500, "a %s from %d" % [against[0], shot])


func test_a_splash_does_half_beside_its_target() -> void:
	# A bomber (100, splash 1000, the fixtures' half) on three hunters in one cell and one three cells away.
	var sim := _battle([["hangar", 9, 9]], {"hunter": 4}, [Fixtures.deploy(0, "hunter", 7, 6), Fixtures.deploy(0, "hunter", 7, 6),
		Fixtures.deploy(0, "hunter", 7, 6), Fixtures.deploy(0, "hunter", 15, 6)], {"bomber": 1})
	sim.army._t_speed.fill(0)
	sim.army._t_damage.fill(0)
	sim.step()
	while sim.tick < 200 and sim.unit_hp(1) == 1000:
		sim.step()
	assert_eq([sim.unit_hp(1), sim.unit_hp(2), sim.unit_hp(3), sim.unit_hp(4)], [900, 950, 950, 1000])


func test_traps_and_defenses_ignore_it() -> void:
	# A ring of mines round the hangar, and every gun there is beside it.
	var buildings := [["hangar", 9, 9], ["turret", 12, 9], ["tower", 9, 12], ["mortar", 6, 11], ["well", 12, 12], ["emp", 12, 6],
		["mine", 9, 8], ["mine", 10, 8], ["mine", 8, 8], ["mine", 8, 9], ["mine", 11, 8], ["throw_trap", 9, 7], ["air_mine", 10, 7]]
	var sim := _battle(buildings, {"drone": 1}, [Fixtures.deploy(0, "drone", 9, 5)], {"gunner": 2, "melee": 2})
	sim.army._t_hp.fill(100000)
	sim.army._t_damage.fill(0)
	for i: int in 200:
		sim.step()
	assert_eq([sim.garrison_count(), sim.garrison_alive()], [4, 4])
	for id: int in range(FIRST, FIRST + 4):
		assert_eq(sim.unit_hp(id), sim.unit_max_hp(id), sim.unit_type(id))
	for id: int in [7, 8, 9, 10, 11]:
		assert_false(sim.is_destroyed(id), "a mine under a defender's feet")


func test_an_attacker_turns_and_goes_back() -> void:
	# A hunter walks to the hangar and meets a melee at its door: it stops where it is, kills it, and walks on.
	var sim := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 4, 9)], {"melee": 1})
	while sim.tick < 400 and sim.garrison_count() == 0 or sim.unit_foe(1) == 0 and sim.tick < 400:
		sim.step()
	assert_eq([sim.unit_foe(1), sim.unit_foe(FIRST), sim.unit_state(1), sim.unit_target(1)],
		[FIRST, 1, BattleArmy.ATTACKING, 1], "on the melee, the hangar still its target")
	assert_eq(sim.building_hp(1), 200)
	var at := sim.unit_position(1)
	var hits := 1 if not _events(sim, BattleEvents.UNIT_FIGHT).is_empty() else 0
	while sim.unit_state(FIRST) != BattleArmy.DEAD and sim.tick < 800:
		sim.step()
		assert_eq(sim.unit_position(1), at, "it stands and fights")
		hits += _events(sim, BattleEvents.UNIT_FIGHT).count([1, FIRST])
		if sim.unit_state(FIRST) == BattleArmy.DEAD:
			assert_eq(_events(sim, BattleEvents.DEATH), [[0, FIRST]])
	assert_eq([hits, sim.unit_foe(1), sim.garrison_alive(), sim.garrison_count()], [4, 0, 0, 1], "100 at 30 a hit")
	sim.step()
	assert_eq(sim.unit_state(1), BattleArmy.WALKING)
	assert_true(sim.unit_position(1) != at, "and goes on")
	assert_true(sim.garrison_count() == 1)
	sim.run_to_end()
	assert_true(sim.is_destroyed(1))
	assert_eq(sim.result()["garrison_lost"], {"melee": 1})


func test_a_shot_at_a_defender_is_owed_before_one_at_a_building() -> void:
	# A drone (interval 20 ticks) that has yet to reach the hangar kills a lone melee on its way there, and arrives sooner
	# than it may fire again. A bomber's interval is 60.
	for unit: Array in [["drone", 20], ["bomber", 60]]:
		var sim := _battle([["hangar", 9, 9]], {unit[0]: 1}, [Fixtures.deploy(0, unit[0], 9, 5)], {"melee": 1})
		var shots: Array[int] = []
		var kinds: Array[int] = []
		while kinds.count(BattleEvents.UNIT_HIT) < 2 and sim.tick < 400:
			if sim.garrison_count() == 1 and sim.garrison_alive() == 1:
				sim.garrison.hp[0] = 1
			sim.step()
			for kind: int in [BattleEvents.UNIT_FIGHT, BattleEvents.UNIT_HIT]:
				for hit: Array in _events(sim, kind):
					if hit[0] == 1:
						shots.append(sim.tick)
						kinds.append(kind)
		assert_eq(kinds, [BattleEvents.UNIT_FIGHT, BattleEvents.UNIT_HIT, BattleEvents.UNIT_HIT] as Array[int], unit[0])
		assert_eq([shots[1] - shots[0], shots[2] - shots[1]], [unit[1], unit[1]], unit[0])


func test_killing_the_last_defender_is_all_a_unit_does_that_tick() -> void:
	# The drone is deployed with the hangar in reach on the tick it looks for a foe, so it would fire at both.
	var sim := _battle([["hangar", 9, 9]], {"drone": 1}, [Fixtures.deploy(5, "drone", 8, 7)], {"melee": 1})
	# The melee is called out by hand, before the drone comes.
	sim.garrison._called_at = 0
	sim.garrison._called_by = 0
	sim.step()
	sim.garrison.hp[0] = 1
	var hits := 0
	while sim.garrison_alive() > 0 and sim.tick < 60:
		sim.step()
		hits = _events(sim, BattleEvents.UNIT_FIGHT).count([1, FIRST])
	assert_eq([hits, _events(sim, BattleEvents.UNIT_HIT), sim.building_hp(1)], [1, [], 200], "at tick %d" % sim.tick)
	sim.step()
	assert_eq([sim.unit_foe(1), sim.unit_target(1), sim.building_hp(1)], [0, 1, 200], "back to the hangar")


func test_time_owed_runs_down_on_the_way() -> void:
	# A hunter (interval 40 ticks) kills one melee, walks on for 45 and then has another beside it: it fires on its turn.
	var sim := _battle([["silo", 0, 0], ["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 9, 6)], {"melee": 2})
	sim.garrison._t_speed.fill(0)
	sim.garrison._t_damage.fill(0)
	while sim.garrison_count() < 2:
		sim.step()
	sim.garrison.x[1] = 19500
	sim.garrison.y[1] = 19500
	sim.garrison.x[0] = sim.unit_position(1).x
	sim.garrison.y[0] = sim.unit_position(1).y
	sim.garrison.hp[0] = 1
	while sim.garrison_alive() == 2 and sim.tick < 100:
		sim.step()
	assert_eq(sim.garrison_alive(), 1)
	var at := sim.unit_position(1)
	for i: int in 45:
		sim.step()
	assert_true(sim.unit_position(1) != at, "it walked")
	sim.garrison.x[1] = sim.unit_position(1).x
	sim.garrison.y[1] = sim.unit_position(1).y
	sim.step()
	var waited := 0
	while sim.unit_hp(FIRST + 1) == 100 and waited < 100:
		sim.step()
		waited += 1
	assert_true(waited <= BattleArmy.FOE_TICKS, "%d ticks" % waited)


func test_nobody_fires_faster_for_a_garrison() -> void:
	# In a whole battle, no unit of either side fires twice within its interval when one of the two shots was at a unit.
	var sim := BattleSim.create(Fixtures.battle_catalog(), _rich_setup())
	var last := {}
	var checked := 0
	while not sim.is_over():
		sim.step()
		for i: int in sim.events.count:
			var kind := sim.events.kind[i]
			if kind != BattleEvents.UNIT_HIT and kind != BattleEvents.UNIT_FIGHT:
				continue
			var id := sim.events.source[i]
			var fought := kind == BattleEvents.UNIT_FIGHT
			if last.has(id) and (fought or last[id][1]):
				var level := 2 if id > BattleSim.GARRISON_IDS and sim.unit_type(id) == "melee" else 1
				var interval := int(sim.catalog.unit_level_stats(sim.unit_type(id), level)["fire_ms"]) / 50
				assert_true(sim.tick - int(last[id][0]) >= interval, "%d at %d and %d" % [id, last[id][0], sim.tick])
				checked += 1
			last[id] = [sim.tick, fought]
	assert_true(checked > 20, "%d pairs" % checked)


func test_an_attacker_answers_only_whom_it_can() -> void:
	# A drone over a melee, which hits the ground only; and a breaker, which has eyes for its wall.
	for unit: String in ["melee", "breaker"]:
		var sim := _battle([["hangar", 9, 9], ["wall", 3, 3]], {unit: 1}, [Fixtures.deploy(0, unit, 7, 6)], {"drone": 1})
		sim.army._t_hp.fill(100000)
		sim.army._t_speed.fill(0)
		for i: int in 60:
			sim.step()
			assert_eq(sim.unit_foe(1), 0, unit)
		assert_true(sim.unit_hp(1) < 100000, "the drone is at it")
		assert_eq(sim.unit_hp(FIRST), 50)


func test_a_stunned_attacker_does_not_answer() -> void:
	var sim := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 7, 7)], {"melee": 1})
	sim.step()
	sim.army.stun(0, 100)
	while sim.tick < 99:
		sim.step()
		assert_eq(sim.unit_state(1), BattleArmy.STUNNED)
	assert_eq(sim.unit_hp(FIRST), 100)
	for i: int in 10:
		sim.step()
	assert_true(sim.unit_hp(FIRST) < 100)


func test_an_attackers_splash_does_half_beside_its_target() -> void:
	# A bomber (100, splash 1000) over three hunters at the door; the hangar beside them takes none of it.
	var sim := _battle([["hangar", 9, 9]], {"bomber": 1}, [Fixtures.deploy(0, "bomber", 8, 7)], {"hunter": 3})
	sim.garrison._t_speed.fill(0)
	sim.garrison._t_damage.fill(0)
	sim.army._t_speed.fill(0)
	while sim.garrison_count() < 3:
		sim.step()
	# Held to the door, and the bomber put over them.
	sim.army.x[0] = sim.unit_position(FIRST).x
	sim.army.y[0] = sim.unit_position(FIRST).y
	while sim.unit_hp(FIRST) == 1000 and sim.tick < 200:
		sim.step()
	assert_eq([sim.unit_hp(FIRST), sim.unit_hp(FIRST + 1), sim.unit_hp(FIRST + 2)], [900, 950, 950])
	assert_eq(sim.building_hp(1), 200)


func test_a_strike_hits_and_a_swarm_does_not_heal() -> void:
	# The hunter outside the strike's radius; the strike (100) falls on the door, where the garrison stands.
	var sim := _battle([["hangar", 9, 9]], {"drone": 1}, [Fixtures.deploy(0, "drone", 6, 9),
		{"op": "ability", "tick": 12, "ability": "strike", "cell": [8, 9]},
		{"op": "ability", "tick": 30, "ability": "swarm", "cell": [8, 9]}], {"hunter": 2, "melee": 1}, {"strike": 1, "swarm": 1})
	sim.army._t_hp.fill(100000)
	sim.army._t_speed.fill(0)
	sim.army._t_damage.fill(0)
	while sim.tick < 23:
		sim.step()
	assert_eq([sim.garrison_count(), sim.garrison_alive()], [3, 2], "the melee, with 100, fell")
	assert_eq([sim.unit_hp(FIRST), sim.unit_hp(FIRST + 1), sim.unit_state(FIRST + 2)], [900, 900, BattleArmy.DEAD])
	sim.garrison._t_speed.fill(0)
	while sim.tick < 60:
		sim.step()
	assert_eq(sim.unit_hp(FIRST), 900, "the swarm heals the attacker's alone")
	sim.command({"op": "surrender"})
	assert_eq(sim.result()["garrison_lost"], {"melee": 1})


func test_the_garrison_hash_is_pinned() -> void:
	# Pinned values, as test_battle_sim's: only a change to what a garrison does may move them, under a brief that says
	# so, and BattleSim.RULES_VERSION goes up with it.
	var sim := BattleSim.create(Fixtures.battle_catalog(), _rich_setup())
	var chain := 2166136261
	while not sim.is_over():
		sim.step()
		chain = BattleMath.mix(chain, sim.state_hash())
	assert_true(sim.garrison_alive() < sim.garrison_count(), "some fell")
	assert_eq([sim.tick, sim.state_hash(), chain], [568, 2585192688, 1969860112])


func test_the_battle_ends_with_defenders_standing() -> void:
	var sim := _battle([["hangar", 9, 9]], {"melee": 1}, [Fixtures.deploy(0, "melee", 8, 6)], {"gunner": 20})
	sim.run_to_end()
	assert_true(sim.tick < 400, "the melee fell, and nobody else was left")
	assert_eq([sim.unit_state(1), sim.garrison_alive() > 0, sim.stars()], [BattleArmy.DEAD, true, 0])
	assert_true(sim.garrison_count() < 20, "the rest never came out")


func test_live_replay_and_json_agree_at_every_tick() -> void:
	var catalog := Fixtures.battle_catalog()
	var setup := _rich_setup()
	var sim := BattleSim.create(catalog, setup)
	var hashes: Array[int] = []
	while not sim.is_over():
		sim.step()
		hashes.append(sim.state_hash())
	var result := sim.result()
	assert_true(sim.garrison_count() > 6 and sim.garrison.searches > 5, "it did something: %d out" % sim.garrison_count())
	# From JSON, whose parse sorts the keys and makes every number a float.
	var sent: Dictionary = Catalog.ints(JSON.parse_string(JSON.stringify(setup, "", true)))
	var again := BattleSim.create(catalog, sent)
	var live_setup: Dictionary = setup.duplicate(true)
	live_setup["commands"] = []
	var live := BattleSim.create(catalog, live_setup)
	var next := 0
	for i: int in hashes.size():
		while next < (result["commands"] as Array).size() and int(result["commands"][next]["tick"]) == live.tick:
			assert_eq(live.command(result["commands"][next]), "")
			next += 1
		again.step()
		live.step()
		if again.state_hash() != hashes[i] or live.state_hash() != hashes[i]:
			assert_true(false, "tick %d differs" % i)
			return
	assert_eq(JSON.stringify(again.result()), JSON.stringify(result))
	var answer := BattleVerify.run(catalog, setup.merged({"commands": result["commands"]}, true), result)
	assert_eq([answer["refused"], answer["matches"]], ["", true])


func test_the_garrisons_state_is_in_the_hash() -> void:
	var one := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 6, 9)], {"gunner": 2})
	var two := _battle([["hangar", 9, 9]], {"hunter": 1}, [Fixtures.deploy(0, "hunter", 6, 9)], {"gunner": 2})
	for i: int in 12:
		one.step()
		two.step()
	assert_eq(one.state_hash(), two.state_hash())
	two.garrison.hp[1] -= 1
	assert_true(one.state_hash() != two.state_hash())


func test_no_garrison_is_the_old_battle() -> void:
	# One that never comes out leaves every unit, building and coin as it was; only the hash is another's.
	var setup := _rich_setup()
	setup["defender"].erase("garrison")
	var without := BattleSim.run(Fixtures.battle_catalog(), setup)
	assert_false(without.has("garrison_lost"))
	setup["defender"]["garrison"] = _garrison({"breaker": 5})
	var idle := BattleSim.run(Fixtures.battle_catalog(), setup)
	assert_eq(idle["garrison_lost"], {})
	idle.erase("garrison_lost")
	idle["hash"] = without["hash"]
	assert_eq(JSON.stringify(idle), JSON.stringify(without))


## A walled hangar among defenses, attacked from three sides on the ground and in the air.
func _rich_setup() -> Dictionary:
	var buildings := [["command_center", 9, 9], ["hangar", 5, 9], ["turret", 5, 5], ["tower", 14, 5], ["mortar", 5, 14],
		["silo", 2, 9], ["extractor", 16, 9], ["mine", 9, 3]]
	for y: int in range(7, 13):
		buildings.append(["wall", 4, y])
	var setup := Fixtures.battle_setup(buildings, {"melee": 4, "gunner": 3, "breaker": 2, "hunter": 1, "drone": 3, "bomber": 1},
		[Fixtures.deploy(0, "melee", 0, 9), Fixtures.deploy(0, "melee", 0, 9), Fixtures.deploy(0, "breaker", 0, 8),
		Fixtures.deploy(3, "gunner", 0, 12), Fixtures.deploy(3, "gunner", 0, 12), Fixtures.deploy(10, "hunter", 6, 0),
		Fixtures.deploy(10, "drone", 19, 10), Fixtures.deploy(20, "drone", 0, 10), Fixtures.deploy(20, "bomber", 10, 19),
		Fixtures.deploy(40, "melee", 9, 0), Fixtures.deploy(60, "gunner", 3, 19), Fixtures.deploy(80, "breaker", 0, 6),
		Fixtures.deploy(90, "drone", 8, 0), Fixtures.deploy(120, "melee", 0, 14)], {"metal": 800, "crystal": 600})
	setup["defender"]["garrison"] = _garrison({"melee": 4, "gunner": 3, "drone": 2, "bomber": 1, "hunter": 1}, {"melee": 2})
	return setup


## A battle of `buildings` defended by the units of `garrison` against `army`.
func _battle(buildings: Array, army: Dictionary, commands: Array, garrison: Dictionary, abilities: Dictionary = {},
		levels: Dictionary = {}) -> BattleSim:
	var setup := Fixtures.battle_setup(buildings, army, commands)
	setup["attacker"]["abilities"] = abilities
	setup["defender"]["garrison"] = _garrison(garrison, levels)
	var sim := BattleSim.create(Fixtures.battle_catalog(), setup)
	assert_eq(sim.setup_error, "")
	return sim


## [source, target] of each of the last tick's events of a kind.
func _events(sim: BattleSim, kind: int) -> Array:
	var found := []
	for i: int in sim.events.count:
		if sim.events.kind[i] == kind:
			found.append([sim.events.source[i], sim.events.target[i]])
	return found


func _apart(sim: BattleSim, id: int, from: Vector2i) -> int:
	var d := sim.unit_position(id) - from
	return BattleMath.isqrt(d.x * d.x + d.y * d.y)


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
