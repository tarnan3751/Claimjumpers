class_name BattleGarrison
extends RefCounted
## The units that defend a base in a battle (docs/reference/battle.md, **The garrison**): those others gave the defender,
## which stand in the building rules.battle.garrison names, the Beacon. Pure logic.
##
## A battle has one only when its setup does, so a battle without a garrison runs, and hashes, as if there were no such
## thing. Units are indexed 0..count-1 in the order they come out; a unit's id is BattleSim.GARRISON_IDS + its index + 1.
## The arrays are sized at setup, so a tick allocates nothing but the paths it searches. Only this class writes them.
##
## Its phase (tick) comes after the defenses': a unit comes out when one is due; every unit outside, in id order, walks or
## flies at the attacker it is after, or fires at it; then the ones that want a target or a way get theirs, a few a tick
## and one path search at most, so what a tick costs does not grow with the garrison.

const TICK_MS := 50
## The most targets picked in a tick, each a look at every attacker.
const PICKS := 8

## Per unit type, in sorted order: its id, how many the setup brought and how many have fallen.
var type_names: PackedStringArray = PackedStringArray()
var brought: PackedInt32Array = PackedInt32Array()
var fallen: PackedInt32Array = PackedInt32Array()
## Per unit type: its stats at the defender's level, as BattleArmy has the attacker's; `_t_mask` is what it can hit, of
## BattleLayout.GROUND and AIR.
var _t_class: PackedInt32Array = PackedInt32Array()
var _t_speed: PackedInt32Array = PackedInt32Array()
var _t_hp: PackedInt32Array = PackedInt32Array()
var _t_damage: PackedInt32Array = PackedInt32Array()
var _t_fire_ms: PackedInt32Array = PackedInt32Array()
var _t_reach: PackedInt32Array = PackedInt32Array()
var _t_splash: PackedInt32Array = PackedInt32Array()
var _t_mask: PackedInt32Array = PackedInt32Array()
## The type of each unit that comes out, in order. Those that destroy themselves are not among them: they stay inside.
var _order: PackedInt32Array = PackedInt32Array()

## The units that have come out, and those of them that stand.
var count: int = 0
var alive: int = 0
var unit_type: PackedInt32Array = PackedInt32Array()
## BattleLayout.GROUND or AIR.
var cls: PackedInt32Array = PackedInt32Array()
var x: PackedInt32Array = PackedInt32Array()
var y: PackedInt32Array = PackedInt32Array()
## The last move, not normalized; (0, 0) before the first.
var heading_x: PackedInt32Array = PackedInt32Array()
var heading_y: PackedInt32Array = PackedInt32Array()
var hp: PackedInt32Array = PackedInt32Array()
## BattleArmy's IDLE, WALKING, ATTACKING or DEAD.
var state: PackedInt32Array = PackedInt32Array()
## The attacker it is after, by index, -1 for none.
var target: PackedInt32Array = PackedInt32Array()
var cooldown: PackedInt32Array = PackedInt32Array()
## The tick from which it may look for a target and a way again.
var _think_at: PackedInt32Array = PackedInt32Array()
## Movement in thousandths of a field unit, carried from tick to tick.
var _carry: PackedInt32Array = PackedInt32Array()
var _paths: Array[PackedInt32Array] = []
var _path_pos: PackedInt32Array = PackedInt32Array()
## The box round those outside that stand, as they were at the end of the last tick, for is_near.
var _left: int = 0
var _top: int = 0
var _right: int = 0
var _bottom: int = 0

## The building they come out of, by index, -1 when the layout has none.
var _home: int = -1
## The tick the first was called out, -1 until then, and the attacker that did it.
var _called_at: int = -1
var _called_by: int = -1
## Whose turn to think is next.
var _cursor: int = 0
## Path searches made and the cells they settled, for the tests and the tools.
var searches: int = 0
var settled: int = 0

var _trigger: int = 0
var _interval_ticks: int = 1
var _think_ticks: int = 1
var _splash_pct: int = 0
var _search_cells: int = 0
var _layout: BattleLayout
var _field: BattleField
var _army: BattleArmy
var _width: int = 0
## The path search's buffers, reused: a cell's cost and parent are valid when its stamp is the search's.
var _cost: PackedInt32Array = PackedInt32Array()
var _parent: PackedInt32Array = PackedInt32Array()
var _seen: PackedInt32Array = PackedInt32Array()
var _done: PackedInt32Array = PackedInt32Array()
var _heap: PackedInt64Array = PackedInt64Array()
var _heap_size: int = 0


func _init(layout: BattleLayout, field: BattleField, army: BattleArmy) -> void:
	_layout = layout
	_field = field
	_army = army
	_width = field.width


## Reads the setup's garrison, {"units": {unit: count}, "unit_levels": {unit: level}} (a level is clamped into the unit's
## levels; 1 when left out). Returns "" or why it is refused, a total above BattleSim.MAX_GARRISON included. The types are
## taken in sorted order, as the army's are, whatever order the dictionary holds them in.
func setup(catalog: Catalog, data: Variant) -> String:
	if catalog.garrison.is_empty():
		return "the catalog has no garrison rules"
	if typeof(data) != TYPE_DICTIONARY:
		return "the garrison must be an object"
	var units: Variant = (data as Dictionary).get("units", {})
	var levels: Variant = (data as Dictionary).get("unit_levels", {})
	if typeof(units) != TYPE_DICTIONARY or typeof(levels) != TYPE_DICTIONARY:
		return "the garrison's units and unit_levels must be objects"
	var counts: Dictionary = units
	var level_of: Dictionary = levels
	var names: Array[String] = []
	for unit: Variant in counts:
		names.append(str(unit))
	names.sort()
	var total := 0
	for name: String in names:
		if not catalog.has_unit(name):
			return "the garrison has unknown unit '%s'" % name
		var number := BattleMath.whole(counts[name])
		if number < 0:
			return "the garrison has a bad count of %s" % name
		if number > BattleSim.MAX_GARRISON - total:
			return "the garrison has more than %d units" % BattleSim.MAX_GARRISON
		var level := clampi(BattleMath.whole(level_of.get(name, 1)), 1, catalog.unit_max_level(name))
		_add_type(catalog, name, level, number)
		total += number
	_read_rules(catalog)
	_resize(_order.size())
	return ""


func max_hp(g: int) -> int:
	return _t_hp[unit_type[g]]


## How many of each type have fallen, {unit: count}, those with none left out.
func lost() -> Dictionary:
	var counts := {}
	for t: int in type_names.size():
		if fallen[t] > 0:
			counts[type_names[t]] = fallen[t]
	return counts


## The garrison's phase of tick `now`.
func tick(now: int, combat: BattleCombat, events: BattleEvents) -> void:
	if _home >= 0 and _layout.destroyed[_home] == 0 and count < _order.size():
		_come_out(now, combat, events)
	if alive == 0:
		return
	var first := true
	for g: int in count:
		if state[g] == BattleArmy.DEAD:
			continue
		_act(g, now, events)
		_left = x[g] if first else mini(_left, x[g])
		_top = y[g] if first else mini(_top, y[g])
		_right = x[g] if first else maxi(_right, x[g])
		_bottom = y[g] if first else maxi(_bottom, y[g])
		first = false
	_think(now)


## Whether any unit may be within `reach` of a point: a first look, cheaper than asking for the nearest.
func is_near(px: int, py: int, reach: int) -> bool:
	return px + reach >= _left and px - reach <= _right and py + reach >= _top and py - reach <= _bottom


## Whether unit g stands within `reach` of a point.
func is_in_reach(g: int, px: int, py: int, reach: int) -> bool:
	if state[g] == BattleArmy.DEAD:
		return false
	var dx := x[g] - px
	var dy := y[g] - py
	return dx * dx + dy * dy <= reach * reach


## The standing unit of a class in `mask` nearest a point within `reach`, then the lowest index; -1 for none.
func nearest_unit(px: int, py: int, reach: int, mask: int) -> int:
	var best := -1
	var best_d2 := reach * reach + 1
	for g: int in count:
		if state[g] == BattleArmy.DEAD or (cls[g] & mask) == 0:
			continue
		var dx := x[g] - px
		var dy := y[g] - py
		var d2 := dx * dx + dy * dy
		if d2 < best_d2:
			best = g
			best_d2 = d2
	return best


## An attacker's hit on unit g: its damage, and with `splash` _splash_pct of it to every other unit of a class in `mask`
## within that of g, as a defender's own hit does.
func take_hit(g: int, damage: int, splash: int, mask: int, now: int, events: BattleEvents) -> void:
	var px := x[g]
	var py := y[g]
	damage_unit(g, damage, now, events)
	if splash <= 0:
		return
	for i: int in count:
		if i != g and (cls[i] & mask) != 0 and is_in_reach(i, px, py, splash):
			damage_unit(i, damage * _splash_pct / 100, now, events)


## Takes `amount` off a unit's hull.
func damage_unit(g: int, amount: int, now: int, events: BattleEvents) -> void:
	if state[g] == BattleArmy.DEAD or amount <= 0:
		return
	hp[g] = maxi(0, hp[g] - amount)
	if hp[g] > 0:
		return
	state[g] = BattleArmy.DEAD
	target[g] = -1
	alive -= 1
	fallen[unit_type[g]] += 1
	events.add(BattleEvents.DEATH, 0, BattleSim.GARRISON_IDS + g + 1, x[g], y[g], x[g], y[g], now)


# --- Coming out -------------------------------------------------------------------

## From the first tick an attacker is near the Beacon, one comes out every _interval_ticks while it stands.
func _come_out(now: int, combat: BattleCombat, events: BattleEvents) -> void:
	if _called_at < 0:
		_called_by = combat.nearest_unit(_layout.cx[_home], _layout.cy[_home], _trigger, BattleLayout.GROUND | BattleLayout.AIR)
		if _called_by < 0:
			return
		_called_at = now
	if (now - _called_at) % _interval_ticks != 0:
		return
	var cell := _doorstep()
	if cell < 0:
		return
	var g := count
	var t := _order[g]
	count += 1
	alive += 1
	unit_type[g] = t
	cls[g] = _t_class[t]
	x[g] = BattleMath.center(cell % _width)
	y[g] = BattleMath.center(cell / _width)
	heading_x[g] = 0
	heading_y[g] = 0
	hp[g] = _t_hp[t]
	state[g] = BattleArmy.IDLE
	target[g] = -1
	cooldown[g] = 0
	_think_at[g] = now
	_carry[g] = 0
	_paths[g] = PackedInt32Array()
	_path_pos[g] = 0
	events.add(BattleEvents.SORTIE, _layout.ids[_home], BattleSim.GARRISON_IDS + g + 1, x[g], y[g], x[g], y[g], now)


## The cell next to the Beacon, corners included, that no building stands on and that is nearest the attacker that called
## them, then the lowest; -1 while buildings stand all round it.
func _doorstep() -> int:
	var left := _layout.cell_x[_home] - 1
	var top := _layout.cell_y[_home] - 1
	var side := _layout.sizes[_home] + 2
	var best := -1
	var best_d2 := 0
	for cy: int in range(top, top + side):
		for cx: int in range(left, left + side):
			# Off the field reads as a building, and so does the Beacon itself.
			if _field.kind_at(Vector2i(cx, cy)) == BattleField.BUILDING:
				continue
			var dx := BattleMath.center(cx) - _army.x[_called_by]
			var dy := BattleMath.center(cy) - _army.y[_called_by]
			var d2 := dx * dx + dy * dy
			if best < 0 or d2 < best_d2:
				best = cy * _width + cx
				best_d2 = d2
	return best


# --- Moving and firing --------------------------------------------------------------

## One unit's move or shot this tick. Its target dead, it wants another; its target out of its reach, it goes after it.
func _act(g: int, now: int, events: BattleEvents) -> void:
	if cooldown[g] > 0:
		cooldown[g] -= TICK_MS
	var u := target[g]
	if u < 0:
		return
	if _army.state[u] == BattleArmy.DEAD:
		target[g] = -1
		state[g] = BattleArmy.IDLE
		_think_at[g] = now
		return
	var reach := _t_reach[unit_type[g]]
	var d2 := _dist2(g, u)
	if state[g] == BattleArmy.ATTACKING and d2 > reach * reach:
		state[g] = BattleArmy.WALKING
		_paths[g] = PackedInt32Array()
		_path_pos[g] = 0
		_think_at[g] = mini(_think_at[g], now)
	if state[g] == BattleArmy.WALKING:
		var stop := _standoff(g, u)
		if d2 <= stop * stop:
			state[g] = BattleArmy.ATTACKING
		elif cls[g] == BattleLayout.AIR:
			_fly(g, u, d2, stop)
		else:
			_walk(g, u, now)
	if state[g] == BattleArmy.ATTACKING and cooldown[g] <= 0:
		_fire(g, u, now, events)


## How near a unit goes to attacker u: as far as it reaches, but no farther off than u could answer from, if u can hit
## it. Else a long reach would cost nothing against an army with a short one.
func _standoff(g: int, u: int) -> int:
	var reach := _t_reach[unit_type[g]]
	return mini(reach, _army.reach_of(u)) if _army.can_hit(u, cls[g]) else reach


func _dist2(g: int, u: int) -> int:
	var dx := _army.x[u] - x[g]
	var dy := _army.y[u] - y[g]
	return dx * dx + dy * dy


## The field units it moves this tick, the thousandths carried.
func _step_of(g: int) -> int:
	var carry := _carry[g] + _t_speed[unit_type[g]] * TICK_MS
	_carry[g] = carry % 1000
	return carry / 1000


## Flies an air unit straight at its target, to `stop` from it.
func _fly(g: int, u: int, d2: int, stop: int) -> void:
	var d := BattleMath.isqrt(d2)
	var step := _step_of(g)
	if d - step <= stop:
		step = maxi(0, d - stop)
		state[g] = BattleArmy.ATTACKING
	if d > 0 and step > 0:
		var dx := _army.x[u] - x[g]
		var dy := _army.y[u] - y[g]
		x[g] += dx * step / d
		y[g] += dy * step / d
		heading_x[g] = dx
		heading_y[g] = dy


## Walks a ground unit along its way. At its end it fires if it reaches its target from there, and else, the target
## having moved on or the search having been cut short, it may look for the next stretch at once.
func _walk(g: int, u: int, now: int) -> void:
	var path := _paths[g]
	var pos := _path_pos[g]
	if pos < path.size():
		var budget := _step_of(g)
		while budget > 0 and pos < path.size():
			var dx := BattleMath.center(path[pos] % _width) - x[g]
			var dy := BattleMath.center(path[pos] / _width) - y[g]
			var d := BattleMath.isqrt(dx * dx + dy * dy)
			if d <= budget:
				x[g] += dx
				y[g] += dy
				budget -= d
				pos += 1
			else:
				x[g] += dx * budget / d
				y[g] += dy * budget / d
				budget = 0
			if dx != 0 or dy != 0:
				heading_x[g] = dx
				heading_y[g] = dy
		_path_pos[g] = pos
		if pos < path.size():
			return
		_think_at[g] = now
	var reach := _t_reach[unit_type[g]]
	if _dist2(g, u) <= reach * reach:
		state[g] = BattleArmy.ATTACKING


## A shot at attacker u: its damage, and with splash _splash_pct of it to every other attacker it can hit within its
## splash of u.
func _fire(g: int, u: int, now: int, events: BattleEvents) -> void:
	var t := unit_type[g]
	cooldown[g] += _t_fire_ms[t]
	var px := _army.x[u]
	var py := _army.y[u]
	events.add(BattleEvents.UNIT_FIGHT, BattleSim.GARRISON_IDS + g + 1, u + 1, x[g], y[g], px, py, now)
	_strike(u, _t_damage[t], now, events)
	var splash := _t_splash[t]
	if splash <= 0:
		return
	var beside := _t_damage[t] * _splash_pct / 100
	for v: int in _army.count:
		if v == u or _army.state[v] == BattleArmy.DEAD or (_army.cls[v] & _t_mask[t]) == 0:
			continue
		var dx := _army.x[v] - px
		var dy := _army.y[v] - py
		if dx * dx + dy * dy <= splash * splash:
			_strike(v, beside, now, events)


func _strike(u: int, amount: int, now: int, events: BattleEvents) -> void:
	if _army.damage_unit(u, amount):
		events.add(BattleEvents.DEATH, 0, u + 1, _army.x[u], _army.y[u], _army.x[u], _army.y[u], now)


# --- Targets and ways ----------------------------------------------------------------

## The units not firing whose time it is, from _cursor on, each take the nearest attacker they can hit; a ground one out
## of place gets a way to it too. PICKS of them a tick at most, and none after the first search.
func _think(now: int) -> void:
	var picks := PICKS
	for i: int in count:
		var g := (_cursor + i) % count
		if state[g] == BattleArmy.DEAD or state[g] == BattleArmy.ATTACKING or _think_at[g] > now:
			continue
		if picks == 0:
			_cursor = g
			return
		picks -= 1
		_think_at[g] = now + _think_ticks
		var u := _nearest(g)
		target[g] = u
		state[g] = BattleArmy.WALKING if u >= 0 else BattleArmy.IDLE
		if u < 0 or cls[g] == BattleLayout.AIR:
			continue
		var stop := _standoff(g, u)
		if _dist2(g, u) <= stop * stop:
			continue
		_paths[g] = _way(g, u, stop)
		_path_pos[g] = 0
		_cursor = (g + 1) % count
		return


## The living attacker nearest a unit that it can hit, then the lowest index; -1 for none.
func _nearest(g: int) -> int:
	var mask := _t_mask[unit_type[g]]
	var ux := _army.x
	var uy := _army.y
	var states := _army.state
	var classes := _army.cls
	var px := x[g]
	var py := y[g]
	var best := -1
	var best_d2 := 0
	for u: int in _army.count:
		if states[u] == BattleArmy.DEAD or (classes[u] & mask) == 0:
			continue
		var dx := ux[u] - px
		var dy := uy[u] - py
		var d2 := dx * dx + dy * dy
		if best < 0 or d2 < best_d2:
			best = u
			best_d2 = d2
	return best


## The cells from a unit's own (left out) to the first found, the cheapest way, whose center is within `stop` of attacker
## u: A* with an orthogonal step at 1000 and a diagonal one at 1414. Buildings are closed and their corners are not cut;
## walls are open, being the unit's own side's. It settles _search_cells cells at most and then gives the way to the one
## of them nearest u, so no search is left for the next tick. Ties go by cost, then cell index. A unit that has nowhere
## better than its own cell goes to the center of that one, from where the search has looked, if it can stop there or does
## not reach u from where it stands; else, and once it is there, it has no way to go ([]).
func _way(g: int, u: int, stop: int) -> PackedInt32Array:
	searches += 1
	var stamp := searches
	var kind := _field.kind
	var width := _width
	var height := _field.height
	var cells := width * height
	var tx := _army.x[u]
	var ty := _army.y[u]
	var goal_x := tx / BattleMath.CELL
	var goal_y := ty / BattleMath.CELL
	var start := (y[g] / BattleMath.CELL) * width + x[g] / BattleMath.CELL
	var best := start
	var best_left := _octile(start % width - goal_x, start / width - goal_y)
	_heap_size = 0
	_seen[start] = stamp
	_cost[start] = 0
	_parent[start] = -1
	_push(best_left * cells + start)
	var used := 0
	while _heap_size > 0 and used < _search_cells:
		var cell := _pop() % cells
		if _done[cell] == stamp:
			continue
		_done[cell] = stamp
		used += 1
		var cx := cell % width
		var cy := cell / width
		var dx := BattleMath.center(cx) - tx
		var dy := BattleMath.center(cy) - ty
		if dx * dx + dy * dy <= stop * stop:
			best = cell
			break
		var left := _octile(cx - goal_x, cy - goal_y)
		if left < best_left:
			best = cell
			best_left = left
		for d: int in 8:
			var nx: int = cx + BattlePathing.DX[d]
			var ny: int = cy + BattlePathing.DY[d]
			if nx < 0 or ny < 0 or nx >= width or ny >= height:
				continue
			var next := ny * width + nx
			if kind[next] == BattleField.BUILDING or _done[next] == stamp:
				continue
			var step := BattlePathing.STEP
			if d >= 4:
				if kind[cy * width + nx] == BattleField.BUILDING or kind[ny * width + cx] == BattleField.BUILDING:
					continue
				step = BattlePathing.DIAGONAL
			var next_cost := _cost[cell] + step
			if _seen[next] != stamp or next_cost < _cost[next]:
				_seen[next] = stamp
				_cost[next] = next_cost
				_parent[next] = cell
				_push((next_cost + _octile(nx - goal_x, ny - goal_y)) * cells + next)
	settled += used
	var path := PackedInt32Array()
	if best == start:
		var dx := BattleMath.center(start % width) - tx
		var dy := BattleMath.center(start / width) - ty
		var reach := _t_reach[unit_type[g]]
		var is_there := x[g] - tx == dx and y[g] - ty == dy
		if not is_there and (dx * dx + dy * dy <= stop * stop or _dist2(g, u) > reach * reach):
			path.append(start)
		return path
	var at := best
	while at != start:
		path.append(at)
		at = _parent[at]
	path.reverse()
	return path


## The cost of the way over open ground across so many cells.
static func _octile(dx: int, dy: int) -> int:
	var far := maxi(absi(dx), absi(dy))
	var near := mini(absi(dx), absi(dy))
	return far * BattlePathing.STEP + near * (BattlePathing.DIAGONAL - BattlePathing.STEP)


## A binary min-heap of cost * cells + cell, as BattlePathing's.
func _push(key: int) -> void:
	var i := _heap_size
	_heap_size += 1
	while i > 0:
		var parent := (i - 1) / 2
		if _heap[parent] <= key:
			break
		_heap[i] = _heap[parent]
		i = parent
	_heap[i] = key


func _pop() -> int:
	var top := _heap[0]
	_heap_size -= 1
	var last := _heap[_heap_size]
	var i := 0
	while true:
		var child := i * 2 + 1
		if child >= _heap_size:
			break
		if child + 1 < _heap_size and _heap[child + 1] < _heap[child]:
			child += 1
		if _heap[child] >= last:
			break
		_heap[i] = _heap[child]
		i = child
	_heap[i] = last
	return top


# --- Setting up and hashing -------------------------------------------------------------

func _add_type(catalog: Catalog, name: String, level: int, number: int) -> void:
	var stats := catalog.unit_level_stats(name, level)
	var t := type_names.size()
	type_names.append(name)
	brought.append(number)
	fallen.append(0)
	_t_class.append(BattleArmy.class_mask(catalog, name))
	_t_speed.append(catalog.unit_speed(name))
	_t_hp.append(maxi(1, int(stats.get("hp", 0))))
	_t_damage.append(int(stats.get("damage", 0)))
	_t_fire_ms.append(maxi(TICK_MS, int(stats.get("fire_ms", 0))))
	_t_reach.append(maxi(BattleArmy.MIN_REACH, int(stats.get("range_units", 0))))
	_t_splash.append(catalog.unit_splash(name))
	_t_mask.append(BattleArmy.target_mask(catalog, name))
	if not catalog.unit_self_destructs(name):
		for i: int in number:
			_order.append(t)


func _read_rules(catalog: Catalog) -> void:
	var rules := catalog.garrison
	_trigger = int(rules["trigger_cells"]) * BattleMath.CELL
	_interval_ticks = int(rules["interval_ms"]) / TICK_MS
	_think_ticks = int(rules["think_ms"]) / TICK_MS
	_splash_pct = int(rules["splash_pct"])
	_search_cells = int(rules["search_cells"])
	_home = _layout.types.find(rules["building"])


func _resize(total: int) -> void:
	# Packed arrays are values, so each is resized by name.
	unit_type.resize(total)
	cls.resize(total)
	x.resize(total)
	y.resize(total)
	heading_x.resize(total)
	heading_y.resize(total)
	hp.resize(total)
	state.resize(total)
	target.resize(total)
	cooldown.resize(total)
	_think_at.resize(total)
	_carry.resize(total)
	_path_pos.resize(total)
	_paths.resize(total)
	var cells := _width * _field.height
	_cost.resize(cells)
	_parent.resize(cells)
	_seen.resize(cells)
	_seen.fill(0)
	_done.resize(cells)
	_done.fill(0)
	# A cell is pushed at most once per neighbor that improves it, and only a settled one pushes any.
	_heap.resize(mini(cells, _search_cells) * 8 + 8)


## Mixes everything of the garrison that changes in a battle into a state hash (BattleSim.state_hash), the attackers'
## foes with it, so a battle without one has none of it.
func hash_into(h: int) -> int:
	for value: int in [count, alive, _called_at, _called_by, _cursor]:
		h = BattleMath.mix(h, value)
	for t: int in fallen.size():
		h = BattleMath.mix(h, fallen[t])
	for g: int in count:
		for value: int in [unit_type[g], x[g], y[g], heading_x[g], heading_y[g], hp[g], state[g], target[g], cooldown[g],
				_think_at[g], _carry[g], _path_pos[g]]:
			h = BattleMath.mix(h, value)
		var path := _paths[g]
		h = BattleMath.mix(h, path.size())
		for i: int in path.size():
			h = BattleMath.mix(h, path[i])
	return _army.hash_fight_into(h)
