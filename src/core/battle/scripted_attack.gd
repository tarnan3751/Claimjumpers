class_name ScriptedAttack
extends RefCounted
## Attacks played by a script (docs/reference/battle.md, **Scripted attacks**): the commands that
## throw a setup's whole army and its abilities at its defender, for a simulated attacker and for
## the batch battles of tools/sim_battles.gd. Pure logic: the same setup, strategy and seed give
## the same commands, drawn with a SeededRng of its own, apart from the battle's.
##
## The strategies:
##   random     one to four deploy points among the layout's deploy cells;
##   edge       three points on one drawn side of the field;
##   two_edges  two points on each of two drawn sides, the army alternating between them;
##   waves      three points on one drawn side, the tanks (a unit whose hull at its level is
##              TANK_HP or more) first, the rest WAVE_GAP_TICKS later.
## A point on a side is the deploy cell nearest the base along a line in from the field's edge.
##
## The commands are what the script means to do: a battle can end before the last of them, and the
## sim then never takes the rest. The attack to store or to verify is the battle's result's
## `commands`, the ones it accepted.

const STRATEGIES: Array[String] = ["random", "edge", "two_edges", "waves"]
## A unit with this much hull at its level or more is a tank, in the first wave.
const TANK_HP := 150
## Ticks between the two waves' starts (five seconds).
const WAVE_GAP_TICKS := 100


## The commands of an attack on `setup` (BattleSim's; any commands it holds are ignored), in tick
## order: the units, in the army's key order, spread over the strategy's deploy points, each at a
## tick in the first three seconds of its wave; then each ability at a tick from 3 to 8 seconds, a
## swarm on a deploy point, a burst or a strike on a defence. The abilities are drawn after the
## deploys, so bringing some does not change the deploys. Empty when the strategy is unknown, the
## sim refuses the setup or no cell is open to a deploy.
static func commands(catalog: Catalog, setup: Dictionary, strategy: String, seed_value: int) -> Array:
	var bare := setup.duplicate()
	bare["commands"] = []
	var probe := BattleSim.create(catalog, bare)
	if not STRATEGIES.has(strategy) or probe.setup_error != "":
		return []
	var cells: Array[Vector2i] = []
	for y: int in catalog.grid_size.y:
		for x: int in catalog.grid_size.x:
			if probe.is_deploy_cell(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	if cells.is_empty():
		return []
	var defences: Array[Vector2i] = []
	for b: int in probe.layout.count:
		if probe.layout.classes[b] == BattleLayout.DEFENSE:
			defences.append(Vector2i(probe.layout.cell_x[b], probe.layout.cell_y[b]))
	var attacker: Dictionary = setup.get("attacker", {})
	var army: Dictionary = attacker.get("army", {})
	var levels: Dictionary = attacker.get("unit_levels", {})
	var abilities: Dictionary = attacker.get("abilities", {})

	var rng := SeededRng.new(seed_value)
	var points := _points(probe, catalog.grid_size, strategy, cells, rng)
	var by_tick: Array[Array] = []
	by_tick.resize(60 + WAVE_GAP_TICKS + 1)
	for i: int in by_tick.size():
		by_tick[i] = []
	var n := 0
	for unit: String in army:
		var start := 0
		if strategy == "waves" and int(catalog.unit_level_stats(unit, clampi(BattleMath.whole(levels.get(unit, 1)), 1,
				catalog.unit_max_level(unit))).get("hp", 0)) < TANK_HP:
			start = WAVE_GAP_TICKS
		for k: int in int(army[unit]):
			var cell := points[n % points.size()]
			by_tick[start + rng.range_int(0, 59)].append({"op": "deploy", "unit": unit, "cell": [cell.x, cell.y]})
			n += 1
	for ability: String in abilities:
		for k: int in int(abilities[ability]):
			var tick := rng.range_int(60, 160)
			var cell := points[rng.range_int(0, points.size() - 1)]
			if catalog.ability_effect(ability) != Catalog.EFFECT_SWARM and not defences.is_empty():
				cell = defences[rng.range_int(0, defences.size() - 1)]
			by_tick[tick].append({"op": "ability", "ability": ability, "cell": [cell.x, cell.y]})
	var drawn := []
	for tick: int in by_tick.size():
		for command: Dictionary in by_tick[tick]:
			command["tick"] = tick
			drawn.append(command)
	return drawn


## The strategy's deploy points; one drawn among `cells` when no side of the field has any.
static func _points(probe: BattleSim, size: Vector2i, strategy: String, cells: Array[Vector2i],
		rng: SeededRng) -> Array[Vector2i]:
	var points: Array[Vector2i] = []
	if strategy == "random":
		for i: int in rng.range_int(1, 4):
			points.append(cells[rng.range_int(0, cells.size() - 1)])
		return points
	var sides := 2 if strategy == "two_edges" else 1
	var first := rng.range_int(0, 3)
	for s: int in sides:
		var side := (first + s * (1 + rng.range_int(0, 2))) % 4 if s > 0 else first
		var along := rng.range_int(10, size.x - 11)
		for offset: int in ([-4, 4] if sides == 2 else [-6, 0, 6]):
			var point := _side_point(probe, size, side, along + offset)
			if point.x >= 0:
				points.append(point)
	if points.is_empty():
		points.append(cells[rng.range_int(0, cells.size() - 1)])
	return points


## The deploy cell nearest the base on the line `along` in from side `side` (0 top, 1 right,
## 2 bottom, 3 left): the last deploy cell walking in from the edge. (-1, -1) when the edge cell
## is not one.
static func _side_point(probe: BattleSim, size: Vector2i, side: int, along: int) -> Vector2i:
	var span := size.y if side == 1 or side == 3 else size.x
	along = clampi(along, 0, span - 1)
	var found := Vector2i(-1, -1)
	var depth := size.x if side == 1 or side == 3 else size.y
	for d: int in depth:
		var cell: Vector2i
		match side:
			0: cell = Vector2i(along, d)
			1: cell = Vector2i(size.x - 1 - d, along)
			2: cell = Vector2i(along, size.y - 1 - d)
			_: cell = Vector2i(d, along)
		if not probe.is_deploy_cell(cell):
			break
		found = cell
	return found
