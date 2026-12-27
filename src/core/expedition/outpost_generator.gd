class_name OutpostGenerator
extends RefCounted
## Lays out a rival outpost on an expedition field (docs/reference/expeditions.md). Pure logic,
## like all of src/core: no clock, integers only, and one SeededRng per field, seeded from the
## sector's seed, the epoch and the field's index (Sector.field_seed_of), so the same inputs give
## the same layout, byte for byte, on every device and on the server.
##
## The field's band (Sector.band_of: the bands in order, each its epoch's count of fields) sets the
## outpost's Command Center (the player's plus cc_offset, clamped), its counts (density_pct of each
## type's max_count at that level, wall_pct of the wall's, rounded half up) and levels (the highest
## that level allows, plus level_offset, never below 1). The layout is a design (OutpostDesigns):
## the field's card of its band's design deck (design_deck), every footprint at least `margin`
## cells from the edge so a deploy zone exists on every side:
##   the defences meant for inside, the support first, then by range, longest first; the band's
##     forward_pct of them, the shortest-ranged, set forward of the walls instead;
##   the design's plan, the first its walls afford: the drawn design's drawn variant, then the
##     first of its variants the walls afford, with defences moved forward one at a time, then the
##     compact one (always split) with storages, then defences, left out
##     of its sizing one at a time; with none, one ring round the Command Center and the storages,
##     as walls allow;
##   the walls: each hull with the band's gaps (the horseshoe's mouth left open), the core room's
##     and the design's other essential lines, then its optional lines and extras whole while the
##     walls last;
##   inside: the Command Center in the core room, the core defences (the support and the two
##     longest-ranged not air-only) beside it, the air-only defences round the whole base (dealt to
##     a twin's two compounds in turn), one defence in each of the bastions' pods, the storages round
##     the core (the twin's in compound B), the middle and outer defences on their tracks (never
##     from a slot in the core room); no defence shares an edge or a corner with
##     another, so one with no room goes forward, and a storage with none to the belt;
##   forward: the forward defences on a track two cells outside the walls, kept from every other
##     defence the same way;
##   the belt: the deposits with their hazards, the army and other buildings and the collectors,
##     mixed, each at its own slot round the walls, staggered along and out;
##   traps: one on each gap, the rest on the cells a search like the sim's ground path search
##     says attacks walk most, the air traps beside the defences farthest out (_traps).
## A building of the belt with no room near its slot is searched for again without spacing, then
## over the whole field, and dropped (counted in `dropped`) only when none is left; every search
## visits each cell once, so generation always ends.
##
## The outpost's resources are sized so that the battle's loot (loot_pct of what is stored) is the
## band's target: loot_pct of the player's capacity at the scan, for each resource some building
## of the outpost holds.

## The version of the layout written in code, the designs' (OutpostDesigns) and the sector's rules
## (Sector) included. It goes up by one whenever a pinned output of the generator in the tests changes:
## a raid kept by its field's inputs is then laid out as another field, and rules_stamp says so.
const GENERATOR_VERSION: int = 1

## What the generator reads of rules.expedition and of each of its bands (their ids and design
## weights apart), for rules_stamp.
const _RULES_FIELDS := ["margin", "jitter", "spacing", "wall_gap_cells", "slack_pct", "fields_min", "fields_max"]
const _BAND_FIELDS := ["fields_min", "fields_max", "cc_offset", "level_offset", "density_pct", "loot_pct",
	"wall_gaps", "deposits", "hazards", "wall_pct", "forward_pct"]
## And of a building's level.
const _LEVEL_FIELDS := ["requires_cc", "range_cells", "throw_cells"]

const ROLE_HQ := 0
const ROLE_STORAGE := 1
const ROLE_COLLECTOR := 2
const ROLE_OTHER := 3
const ROLE_DEFENSE := 4
const ROLE_TRAP := 5
const ROLE_WALL := 6
const ROLE_COUNT := 7

const NO_CELL := Vector2i(-1, -1)
## _reserved: a gap's or the mouth's cell (only a trap may take it), or an optional wall line's,
## kept free until the rooms are filled.
const GAP := 1
## How many of an outpost's defences, as a percent, its walls may push forward beyond the band's
## forward_pct before the drawn design gives way to the compact one.
const EXTRA_FORWARD_PCT := 15
## Below this many fitting designs, the compact joins a band's deck.
const MIN_FITTING := 3
const LINE := 2
## Mixed with Sector.field_seed_of(seed, epoch, band index) to seed a band's design deck: the band's
## index stands in a field's place, and the salt keeps the deck's stream apart from every field's.
const DECK_SALT := 0x0DEC4B5E
## Traps go inside the walls or at most this many cells outside them, at least TRAP_APART cells
## from one another on the paths.
const TRAP_REACH := 3
const TRAP_APART := 2
## How far round its slot a building outside the walls looks for room with spacing, before it
## packs without (a crowded belt would else search the whole field for each).
const PLACE_REACH := 6
## The trap search's cost of a cell not reached.
const UNREACHED := 1 << 30
## The eight steps of the trap search: the orthogonal four, then the diagonal four.
const STEP_X: Array[int] = [1, -1, 0, 0, 1, 1, -1, -1]
const STEP_Y: Array[int] = [0, 0, 1, -1, 1, -1, 1, -1]

var _catalog: Catalog
var _rng: SeededRng
var _grid: BaseGrid
## The cells every footprint must stay in: the field less the margin.
var _box: Rect2i
## By building id: 1 for a wall or a trap, which spacing ignores.
var _soft: PackedByteArray = PackedByteArray([0])
## By building id: 1 for a defence (hazards included).
var _defence: PackedByteArray = PackedByteArray([0])
## By building id: 1 for a wall.
var _is_wall: PackedByteArray = PackedByteArray([0])
## While true, spacing keeps a footprint clear of defences only (inside the walls, where the rest
## packs tight); else of every building but walls and traps.
var _among_defences: bool = false
## The smallest footprint size a search has failed for, by zone ([area, hole, spacing]): the field
## only fills, so a zone with no room for a size never has room for it or a larger one again.
var _full: Dictionary = {}
## By cell (y * width + x): GAP for a wall gap or the mouth, which only a trap may take; LINE for an
## optional wall line's cell, kept free until the rooms are filled.
var _reserved: PackedByteArray = PackedByteArray()
var _buildings: Array[Dictionary] = []
var _next_id: int = 1
var _dropped: int = 0
var _spacing: int = 0
var _gap_cells: int = 1
var _slack: int = 100
## The walls left after the hulls, the essential lines and the extras, for the optional lines.
var _walls_left: int = 0
## By design: the first variant that fits the outpost's walls (0 for none), as _fitting found.
var _fit_variant: Dictionary = {}
## Each hull's ring as _build laid it, for _rings.
var _hull_rings: Array = []
## The area the belt needs, with the slack, for the designs to leave it.
var _belt_need: int = 0
## While true, every footprint keeps out of _hulls_out (_outside_of).
var _outside: bool = false
var _hulls_out: Array[Rect2i] = []
## The deposits' and the hazards' ids, as the belt placed them.
var _deposit_ids: Array = []
var _hazard_ids: Array = []
## The spiral's rotation (0-3) and mirror (0-1), drawn once per field.
var _turn: int = 0
var _mirror: int = 0


## Which rules a field is laid out by: GENERATOR_VERSION, a dash and a hash of the data the generator
## reads, "1-0123456789abcdef", as BattleSim.rules_stamp names a battle's. The same inputs lay out the
## same field only under the same stamp. Only what the generator reads is hashed, so a change of
## prices, times or names (the dev cheats' included) keeps the stamp; a field it comes to read is
## added here. Bands, types and resources go in the catalog's order, which the layout depends on.
static func rules_stamp(catalog: Catalog) -> String:
	var read := [catalog.grid_size.x, catalog.grid_size.y, catalog.wall_cost_units,
		BattleSim.whole_values(catalog.expedition, _RULES_FIELDS)]
	for band: Dictionary in catalog.expedition_bands():
		read.append_array([str(band["id"]), BattleSim.whole_values(band, _BAND_FIELDS),
			BattleSim.whole_values(band["designs"], Catalog.OUTPOST_DESIGNS)])
	for res: String in catalog.resources:
		read.append_array([res, catalog.loot_pct(res)])
	for type: String in catalog.types():
		read.append_array([type, catalog.battle_class(type), catalog.size_of(type), catalog.targets_of(type)])
		for cc: int in range(1, catalog.max_cc_level() + 1):
			read.append(catalog.max_count(type, cc))
		for level: int in range(1, catalog.max_level(type) + 1):
			var stats := catalog.level_stats(type, level)
			var storage: Dictionary = stats.get("storage", {})
			read.append_array([BattleSim.whole_values(stats, _LEVEL_FIELDS), storage.is_empty(),
				BattleSim.whole_values(storage, catalog.resources),
				BattleSim.whole_values(stats.get("produces", {}), catalog.resources)])
	return "%d-%s" % [GENERATOR_VERSION, JSON.stringify(read).sha256_text().left(16)]


## The field `index` of the state's sector; {} for an index that is not a field.
static func generate(catalog: Catalog, state: BaseState, index: int) -> Dictionary:
	var sector := state.sector
	return generate_field(catalog, sector.sector_seed, sector.epoch, index, sector.cc, sector.capacity)


## One field from its inputs:
##   {"seed", "index", "band", "cc",
##    "defender": {"buildings": [{"id", "type", "level", "cell": [x, y]}...], "resources": {res: n}},
##    "loot": {res: n}, "deposits": [id...], "hazards": [id...],
##    "rings": [{"rect": [x, y, width, height], "gaps": [[x, y]...]}...], "dropped": n}
## `defender` is BattleSim's setup shape; `seed` is the battle's seed. {} for an index that is not
## a field.
static func generate_field(catalog: Catalog, sector_seed: int, epoch: int, index: int,
		player_cc: int, capacity: Dictionary[String, int]) -> Dictionary:
	var band := Sector.band_of(catalog, sector_seed, epoch, index)
	if band.is_empty():
		return {}
	# The field's place in its band (fields are numbered in band order) picks its card of the
	# band's design deck, so the fields of one band in a scan are different designs.
	var counts := Sector.band_counts_of(catalog, sector_seed, epoch)
	var first := 0
	var band_index := 0
	while index >= first + counts[band_index]:
		first += counts[band_index]
		band_index += 1
	var deck := design_deck(band, Sector.mix(Sector.field_seed_of(sector_seed, epoch, band_index), DECK_SALT))
	var generator := OutpostGenerator.new()
	return generator._generate(catalog, Sector.field_seed_of(sector_seed, epoch, index), index, band,
		player_cc, capacity, deck, index - first)


## A band's design deck for a scan: each design as many times as its weight, in
## Catalog.OUTPOST_DESIGNS order, shuffled with a SeededRng of `deck_seed` (the band's:
## Sector.mix(Sector.field_seed_of(seed, epoch, band index), DECK_SALT), from the sector's seed and
## the epoch alone). Field k of the band takes card k of those whose design fits.
static func design_deck(band: Dictionary, deck_seed: int) -> Array[String]:
	var deck: Array[String] = []
	var weights: Dictionary = band["designs"]
	for design: String in Catalog.OUTPOST_DESIGNS:
		for n: int in int(weights.get(design, 0)):
			deck.append(design)
	var rng := SeededRng.new(deck_seed)
	for i: int in range(deck.size() - 1, 0, -1):
		var j := rng.range_int(0, i)
		var swap := deck[i]
		deck[i] = deck[j]
		deck[j] = swap
	return deck


## The BattleSim setup for a field and an army, with no commands yet; `abilities` (ability: count)
## and `ability_levels` are the abilities the attacker brings and their levels, none by default.
static func battle_setup(field: Dictionary, army: Dictionary, unit_levels: Dictionary,
		abilities: Dictionary = {}, ability_levels: Dictionary = {}) -> Dictionary:
	var defender: Dictionary = field["defender"]
	return {
		"seed": field["seed"],
		"attacker": {"army": army.duplicate(), "unit_levels": unit_levels.duplicate(),
			"abilities": abilities.duplicate(), "ability_levels": ability_levels.duplicate()},
		"defender": defender.duplicate(true),
		"commands": [],
	}


## What the sector map shows of a field without laying it out:
## {"index", "band", "cc", "loot": {res: n}, "seed"}; {} for an index that is not a field.
static func summary(catalog: Catalog, sector: Sector, index: int) -> Dictionary:
	var band := sector.band(catalog, index)
	if band.is_empty():
		return {}
	var cc := outpost_cc(catalog, band, sector.cc)
	var counts := plan(catalog, band, cc)
	var held := PackedStringArray()
	for type: String in counts:
		if counts[type] > 0:
			held.append_array(_held(catalog, type, outpost_level(catalog, band, type, cc)))
	return {"index": index, "band": str(band["id"]), "cc": cc,
		"loot": loot_targets(catalog, band, sector.capacity, held), "seed": sector.field_seed(index)}


static func outpost_cc(catalog: Catalog, band: Dictionary, player_cc: int) -> int:
	return clampi(player_cc + int(band["cc_offset"]), 1, maxi(1, catalog.max_cc_level()))


## Each type's count at the outpost's Command Center level, in catalog order: one Command Center,
## and density_pct of every other type's max_count, rounded half up.
static func plan(catalog: Catalog, band: Dictionary, cc: int) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for type: String in catalog.types():
		var allowed := catalog.max_count(type, cc)
		var share: int = band["wall_pct"] if catalog.battle_class(type) == Catalog.CLASS_WALL else band["density_pct"]
		if type == Catalog.HQ_TYPE:
			counts[type] = mini(1, allowed)
		else:
			counts[type] = mini(allowed, (allowed * share + 50) / 100)
	return counts


## The highest level the outpost's Command Center allows the type, plus the band's level_offset,
## never below 1.
static func outpost_level(catalog: Catalog, band: Dictionary, type: String, cc: int) -> int:
	var best := 1
	for level: int in range(1, catalog.max_level(type) + 1):
		if int(catalog.level_stats(type, level).get("requires_cc", 1)) <= cc:
			best = level
	return maxi(1, best + int(band["level_offset"]))


## The loot target of each resource: the band's loot_pct of the player's capacity, for a resource
## the outpost holds (`held`) and a raid can take; 0 otherwise.
static func loot_targets(catalog: Catalog, band: Dictionary, capacity: Dictionary[String, int],
		held: PackedStringArray) -> Dictionary[String, int]:
	var targets: Dictionary[String, int] = {}
	var share: int = band["loot_pct"]
	for res: String in catalog.resources:
		var target := 0
		if held.has(res) and catalog.loot_pct(res) > 0:
			target = int(capacity.get(res, 0)) * share / 100
		targets[res] = target
	return targets


# --- Internals -----------------------------------------------------------------

func _generate(catalog: Catalog, field_seed: int, index: int, band: Dictionary, player_cc: int,
		capacity: Dictionary[String, int], deck: Array[String], rank: int) -> Dictionary:
	_catalog = catalog
	_rng = SeededRng.new(field_seed)
	_grid = BaseGrid.new(catalog.grid_size.x, catalog.grid_size.y)
	_reserved.resize(catalog.grid_size.x * catalog.grid_size.y)
	_reserved.fill(0)
	var rules := catalog.expedition
	var margin: int = rules["margin"]
	_box = Rect2i(margin, margin, catalog.grid_size.x - 2 * margin, catalog.grid_size.y - 2 * margin)
	_spacing = rules["spacing"]
	_gap_cells = rules["wall_gap_cells"]
	_slack = rules["slack_pct"]
	var jitter: int = rules["jitter"]
	var gaps: int = band["wall_gaps"]
	var cc := outpost_cc(catalog, band, player_cc)

	# The roster by role, each a list of [type, level] in catalog order.
	var counts := plan(catalog, band, cc)
	var roles: Array[Array] = []
	for r: int in ROLE_COUNT:
		roles.append([])
	var walls := 0
	var wall_type := ""
	var wall_level := 1
	for type: String in counts:
		var level := outpost_level(catalog, band, type, cc)
		var role := _role(type, level)
		if role == ROLE_WALL:
			walls += counts[type]
			wall_type = type
			wall_level = level
			continue
		for n: int in counts[type]:
			roles[role].append([type, level])

	# Deposits come out of the storages: the type with the most copies left each time, its last.
	var deposits: Array = []
	for n: int in int(band["deposits"]):
		var pick := _most_copies(roles[ROLE_STORAGE])
		if pick < 0:
			break
		deposits.append(roles[ROLE_STORAGE][pick])
		roles[ROLE_STORAGE].remove_at(pick)

	# The designs that fit, judged on the roster in catalog order, before any draw, so every field
	# of a band at a level judges alike.
	var designs := _fitting(deck, roles, deposits, int(band["hazards"]) * deposits.size(), int(band["forward_pct"]),
		walls, gaps)

	# The shuffles; hazards are the first defences after theirs.
	_shuffle(roles[ROLE_STORAGE])
	_shuffle(roles[ROLE_OTHER])
	_shuffle(roles[ROLE_DEFENSE])
	_shuffle(roles[ROLE_COLLECTOR])
	var hazards: Array = []
	for n: int in mini(int(band["hazards"]) * deposits.size(), roles[ROLE_DEFENSE].size()):
		hazards.append(roles[ROLE_DEFENSE].pop_front())

	# The defences meant for inside, most needed first (the support, then by range, longest
	# first); the band's forward share comes off the end, the shortest-ranged.
	var inner := _by_need(roles[ROLE_DEFENSE])
	var forward: Array = []
	var forward_count := (inner.size() * int(band["forward_pct"]) + 50) / 100
	for n: int in forward_count:
		forward.push_front(inner.pop_back())
	var depths := _depths(inner)
	_belt_need = 0
	for entry: Array in roles[ROLE_OTHER] + roles[ROLE_COLLECTOR] + deposits + hazards + forward:
		var size := catalog.size_of(str(entry[0])) + _spacing
		_belt_need += size * size * _slack / 100
	var hq: Array = roles[ROLE_HQ]
	var cc_size := catalog.size_of(str(hq[0][0])) if not hq.is_empty() else 0

	# The design: the field's card of the band's deck less the designs that do not fit, so the
	# fields of a band stay different designs; then its turn, mirror and centre.
	var drawn := designs[rank % designs.size()] if not designs.is_empty() else "fort"
	_turn = _rng.range_int(0, 3)
	_mirror = _rng.range_int(0, 1)
	var centre := catalog.grid_size / 2 + Vector2i(_rng.range_int(-jitter, jitter), _rng.range_int(-jitter, jitter))
	# The variants: the drawn design's, then the compact's, both drawn every time.
	var variant := _rng.range_int(1, OutpostDesigns.VARIANTS)
	var compact_variant := _rng.range_int(1, OutpostDesigns.VARIANTS)

	# The first plan the walls can afford: the drawn design's drawn variant, then the first of its
	# variants that fitted the deck, with the defences moved forward one at a time, the
	# shortest-ranged first, at most EXTRA_FORWARD_PCT of all the defences beyond the band's share;
	# then the compact one's variants the same way, from its drawn one (the design's when the
	# compact is the drawn design) round; then the compact one's first, sized to the contents with its rooms, the
	# storages left out of its sizing one at a time first (the last of their order; they still try
	# the rooms), then the defences, as far; then that with as many defences moved as it takes.
	var built: OutpostDesigns.Plan = null
	var stores: Array = _largest_first(roles[ROLE_STORAGE])
	var least := maxi(0, inner.size() - ((inner.size() + forward.size()) * EXTRA_FORWARD_PCT + 99) / 100)
	# The forward bound: the band's share and EXTRA_FORWARD_PCT of all the defences beyond it.
	var forward_limit := forward.size() + inner.size() - least
	var fallback := int(_fit_variant.get(drawn, 1))
	var attempts: Array[Array] = []
	var first_compact := variant if drawn == "compact" else compact_variant
	if drawn != "compact":
		attempts.append_array([[drawn, variant, least, false], [drawn, maxi(1, fallback), least, false]])
	for n: int in OutpostDesigns.VARIANTS:
		attempts.append(["compact", (first_compact - 1 + n) % OutpostDesigns.VARIANTS + 1, least, false])
	attempts.append_array([["compact", 1, least, true], ["compact", 1, 0, true]])
	# Each plan the walls afford is laid out whole, and kept only if it holds: no storage outside
	# the walls (but where the compact sheds them), no more defences forward than the bound (but in
	# the last resort), and the belt and the forward defences all outside every hull; else the
	# field is laid out afresh, the same draws again, with the next.
	var start := _rng.state
	var all_inner := inner
	var all_forward := forward
	var rings: Array = []
	var bound := Rect2i()
	for attempt: Array in attempts:
		var design: String = attempt[0]
		var shed := stores.size() if bool(attempt[3]) else 0
		for step: int in shed + all_inner.size() + 1:
			var s_kept := stores.size() - mini(step, shed)
			var k := all_inner.size() - maxi(0, step - shed)
			if k < int(attempt[2]):
				break
			var tried := OutpostDesigns.make(design, int(attempt[1]), _box, centre, _turn, _mirror,
				_needs(cc_size, all_inner, depths, k, stores.slice(0, s_kept)))
			if tried == null or _wall_cost(tried, gaps) > walls:
				continue
			_reset(start)
			inner = all_inner.slice(0, k)
			forward = all_forward + all_inner.slice(k)
			rings = []
			var moved_out: Array = []
			bound = _build(tried, gaps, walls, wall_type, wall_level, rings)
			_inside(tried, inner, depths, roles[ROLE_HQ], stores, forward, moved_out)
			_lines(tried, wall_type, wall_level)
			_rings(tried, rings)
			var holds := (shed > 0 or moved_out.is_empty()) and (int(attempt[2]) == 0 or forward.size() <= forward_limit) \
				and _rooms_hold(tried, [] as Array[Vector2i])
			_outside_of(tried.hulls + ([tried.court.grow(1)] if tried.court.has_area() else []))
			if holds and _forward(_by_need(forward), bound) \
					and _belt(roles, moved_out, deposits, hazards, int(band["hazards"]), bound):
				built = tried
			break
		if built != null:
			break
	var design_name := "ring"
	var built_variant := 1
	if built != null:
		design_name = built.design
		built_variant = built.variant
	else:
		_reset(start)
		rings = []
		var moved_out: Array = []
		bound = _ring_compound(roles[ROLE_HQ], roles[ROLE_STORAGE], gaps, walls, wall_type, wall_level,
			centre, rings, moved_out)
		_outside_of([bound] as Array[Rect2i])
		_forward(_by_need(all_forward + all_inner), bound)
		_belt(roles, moved_out, deposits, hazards, int(band["hazards"]), bound)
	_outside = false

	_traps(roles[ROLE_TRAP], rings, bound, built.court if built != null else Rect2i())

	# The loot, from what the outpost holds.
	var held := PackedStringArray()
	for building: Dictionary in _buildings:
		for res: String in _held(catalog, str(building["type"]), int(building["level"])):
			if not held.has(res):
				held.append(res)
	var loot := loot_targets(catalog, band, capacity, held)
	var stored := {}
	for res: String in catalog.resources:
		var pct := catalog.loot_pct(res)
		stored[res] = (loot[res] * 100 + pct - 1) / pct if loot[res] > 0 else 0
	var loot_data := {}
	for res: String in loot:
		loot_data[res] = loot[res]
	return {
		"seed": field_seed,
		"index": index,
		"band": str(band["id"]),
		"cc": cc,
		"design": design_name,
		"variant": built_variant,
		"court": _cell_rect(built.court) if built != null else [],
		"defender": {"buildings": _buildings, "resources": stored},
		"loot": loot_data,
		"deposits": _deposit_ids,
		"hazards": _hazard_ids,
		"rings": rings,
		"dropped": _dropped,
	}


## Starts the layout afresh: an empty field, every search's memory cleared, the draws from `state`.
func _reset(state: int) -> void:
	_rng.state = state
	_grid = BaseGrid.new(_catalog.grid_size.x, _catalog.grid_size.y)
	_reserved.fill(0)
	_soft = PackedByteArray([0])
	_defence = PackedByteArray([0])
	_is_wall = PackedByteArray([0])
	_among_defences = false
	_outside = false
	_full = {}
	_buildings = []
	_next_id = 1
	_dropped = 0
	_walls_left = 0
	_hull_rings = []
	_deposit_ids = []
	_hazard_ids = []


## From now on every footprint keeps out of `hulls` (walls included): the forward defences and the
## belt stand outside the walls, never in a hull, a pod or a court (the twin's corridor between
## its compounds).
func _outside_of(hulls: Array) -> void:
	_hulls_out.assign(hulls)
	_outside = true


## The belt: the deposits with their hazards, the army and other buildings and the collectors
## round the walls, and `moved_out` (the storages no room held). Whether every one found room
## outside the hulls.
func _belt(roles: Array[Array], moved_out: Array, deposits: Array, hazards: Array, per_deposit: int,
		bound: Rect2i) -> bool:
	var held_rect := bound.grow(1)
	var outside := _interleave(roles[ROLE_OTHER], roles[ROLE_COLLECTOR])
	outside.append_array(moved_out)
	var is_deposit: Array[bool] = []
	for entry: Variant in outside:
		is_deposit.append(false)
	for entry: Array in deposits:
		var at := _rng.range_int(0, outside.size())
		outside.insert(at, entry)
		is_deposit.insert(at, true)
	var slots := _belt_slots(bound, outside.size())
	var placed := true
	var next_hazard := 0
	for i: int in outside.size():
		if not is_deposit[i]:
			continue
		var id := _place_at(outside[i], slots[i], _box, held_rect)
		if id == 0:
			placed = false
			continue
		_deposit_ids.append(id)
		var at := _centre_of(id)
		for n: int in per_deposit:
			if next_hazard >= hazards.size():
				break
			var hazard: Array = hazards[next_hazard]
			next_hazard += 1
			var hazard_id := _place_defence(hazard, at, _box, held_rect)
			if hazard_id != 0:
				_hazard_ids.append(hazard_id)
			else:
				placed = false
	for n: int in range(next_hazard, hazards.size()):
		var hazard_id := _place_defence(hazards[n], bound.position, _box, held_rect)
		if hazard_id != 0:
			_hazard_ids.append(hazard_id)
		else:
			placed = false
	# The rest by size, largest first, each at its own slot, so the large find room.
	var order := PackedInt64Array()
	for i: int in outside.size():
		if not is_deposit[i]:
			order.append(-_catalog.size_of(str(outside[i][0])) * outside.size() + i)
	order.sort()
	for key: int in order:
		var i := posmod(key, outside.size())
		if _place_at(outside[i], slots[i], _box, held_rect) == 0:
			placed = false
	return placed


## The deck's cards whose design fits the outpost and its walls (some variant, the first that does
## kept in _fit_variant, with as many defences forward as the plan may move: the twin needs room for two compounds, the bastions
## defences for two pods, the citadel walls for three rings), in
## deck order, judged on the roster in catalog order: the defences less `hazards` from the front
## and the band's forward share from the end, with the room the belt needs.
func _fitting(deck: Array[String], roles: Array[Array], deposits: Array, hazards: int, forward_pct: int,
		walls: int, gaps: int) -> Array[String]:
	var fitting: Array[String] = []
	var defences: Array = roles[ROLE_DEFENSE].slice(mini(hazards, roles[ROLE_DEFENSE].size()))
	var inner := _by_need(defences)
	var forward_count := (inner.size() * forward_pct + 50) / 100
	var outside: Array = roles[ROLE_OTHER] + roles[ROLE_COLLECTOR] + deposits \
		+ roles[ROLE_DEFENSE].slice(0, hazards) + inner.slice(inner.size() - forward_count)
	inner = inner.slice(0, inner.size() - forward_count)
	_belt_need = 0
	for entry: Array in outside:
		var size := _catalog.size_of(str(entry[0])) + _spacing
		_belt_need += size * size * _slack / 100
	var hq: Array = roles[ROLE_HQ]
	var cc_size := _catalog.size_of(str(hq[0][0])) if not hq.is_empty() else 0
	# Judged with as many defences forward as the plan ladder may move (EXTRA_FORWARD_PCT).
	var least := maxi(0, inner.size() - ((inner.size() + forward_count) * EXTRA_FORWARD_PCT + 99) / 100)
	var needs := _needs(cc_size, inner, _depths(inner), least, roles[ROLE_STORAGE])
	for design: String in deck:
		if not _fit_variant.has(design):
			_fit_variant[design] = 0
			for variant: int in range(1, OutpostDesigns.VARIANTS + 1):
				var plan := OutpostDesigns.make(design, variant, _box, _catalog.grid_size / 2, 0, 0, needs)
				if plan != null and _wall_cost(plan, gaps) <= walls:
					_fit_variant[design] = variant
					break
		if int(_fit_variant[design]) > 0:
			fitting.append(design)
	# Where few designs fit (the low levels), the compact joins the deck, so its fields vary.
	if fitting.size() < MIN_FITTING:
		fitting.append("compact")
	return fitting


## The defences in the order a design keeps them inside: the support first (a defence that
## targets nothing: the shield), then by range, longest first, ties in their shuffled order.
func _by_need(entries: Array) -> Array:
	var keys := PackedInt64Array()
	var count := entries.size()
	for i: int in count:
		var support := 0 if _targets(entries[i]) == "" else 1
		keys.append((support * 1000 - _range_of(entries[i])) * count + i)
	keys.sort()
	var sorted: Array = []
	for key: int in keys:
		sorted.append(entries[posmod(key, count)])
	return sorted


## Each inner defence's depth (in _by_need order): 0 in the core room (the support and the two
## longest-ranged that are not air-only), 1 in the middle (the first half of the rest), 2 by the
## hull.
func _depths(inner: Array) -> PackedInt32Array:
	var depths := PackedInt32Array()
	depths.resize(inner.size())
	var core := 0
	var rest: Array[int] = []
	for i: int in inner.size():
		if _targets(inner[i]) == "":
			depths[i] = 0
		elif core < 2 and _targets(inner[i]) != "air":
			depths[i] = 0
			core += 1
		else:
			rest.append(i)
	for n: int in rest.size():
		depths[rest[n]] = 1 if n < (rest.size() + 1) / 2 else 2
	return depths


## What a design must hold with the first `kept` inner defences inside: areas with the slack,
## defences with their spacing; for the twin, the defences dealt to A and B in turn, the core's to A.
func _needs(cc_size: int, inner: Array, depths: PackedInt32Array, kept: int, storages: Array) -> OutpostDesigns.Needs:
	var needs := OutpostDesigns.Needs.new()
	needs.cc = cc_size
	needs.belt = _belt_need
	var core := cc_size * cc_size
	var support := 0
	var a := core
	var b := 0
	var dealt := 0
	var rest := 0
	for i: int in kept:
		var size := _catalog.size_of(str(inner[i][0]))
		var area := (size + 2 * _spacing) * (size + 2 * _spacing)
		if depths[i] == 0:
			core += area
			a += area
			needs.largest = maxi(needs.largest, size)
			if _targets(inner[i]) == "":
				support += area
				needs.support_largest = maxi(needs.support_largest, size)
		else:
			rest += area
			needs.pods += 1
			needs.pod_largest = maxi(needs.pod_largest, size)
			if dealt % 2 == 0:
				a += area
			else:
				b += area
			dealt += 1
	var stored := 0
	needs.stores = storages.size()
	for entry: Array in storages:
		var size := _catalog.size_of(str(entry[0]))
		stored += size * size
	needs.core = core * _slack / 100
	needs.support = (cc_size * cc_size + support) * _slack / 100
	needs.inner = (core + rest + stored) * _slack / 100
	needs.a = a * _slack / 100
	needs.b = (b + stored) * _slack / 100
	needs.storages = stored * _slack / 100
	return needs


## The walls a plan needs before its optional ones: its hulls less their gaps and mouth, and its
## essential segments.
func _wall_cost(built: OutpostDesigns.Plan, gaps: int) -> int:
	var cells: Dictionary[Vector2i, bool] = {}
	for hull: Rect2i in built.hulls:
		for step: int in 2 * (hull.size.x + hull.size.y) - 4:
			cells[_border_cell(hull, step)] = true
	for cell: Vector2i in built.mouth:
		cells.erase(cell)
	for list: Array[Array] in [built.essential, built.deferred]:
		for segment: Array in list:
			for cell: Vector2i in segment:
				cells[cell] = true
	var gapped := 0
	for takes: bool in built.hull_gaps:
		if takes:
			gapped += 1
	return maxi(0, cells.size() - gapped * gaps * _gap_cells)


## Lays the plan's walls: each hull with its gaps (and the mouth left open), the essential
## segments, then the extras whole while the walls last; the optional segments' cells are reserved
## (LINE) for _lines, after the rooms are filled. Keeps each hull's ring for _rings. Returns the
## hulls' bounding rect; the walls left in _walls_left.
func _build(built: OutpostDesigns.Plan, gaps: int, walls: int, wall_type: String, wall_level: int,
		rings: Array) -> Rect2i:
	var lines: Dictionary[Vector2i, bool] = {}
	for list: Array[Array] in [built.essential, built.deferred, built.optional, built.extras]:
		for segment: Array in list:
			for cell: Vector2i in segment:
				lines[cell] = true
	for cell: Vector2i in built.mouth:
		_reserved[cell.y * _grid.width + cell.x] = GAP
	var hull_rings: Array = []
	var left := walls
	for h: int in built.hulls.size():
		left = _hull(built.hulls[h], gaps if built.hull_gaps[h] else 0, left, wall_type, wall_level, built,
			lines, hull_rings)
	for segment: Array in built.essential:
		left = _segment(segment, left, wall_type, wall_level, true)
	for segment: Array in built.extras:
		left = _segment(segment, left, wall_type, wall_level, false)
	# The deferred and optional lines wait until the rooms are filled (_lines); their cells are
	# kept free.
	for segment: Array in built.deferred + built.optional:
		for cell: Vector2i in segment:
			if _box.has_point(cell) and _grid.occupant_at(cell) == 0 and _reserved[cell.y * _grid.width + cell.x] == 0:
				_reserved[cell.y * _grid.width + cell.x] = LINE
	_walls_left = left
	_hull_rings = hull_rings
	var bound := built.hulls[0]
	for hull: Rect2i in built.hulls:
		bound = bound.merge(hull)
	return bound


## The deferred and optional wall lines, in the design's order, once the rooms are filled: each laid whole while
## the walls last, and only when every closed room it leaves inside the hulls holds a building (the
## court apart), so no room stands empty; then the cells of the lines not laid are free.
func _lines(built: OutpostDesigns.Plan, wall_type: String, wall_level: int) -> void:
	for segment: Array in built.deferred + built.optional:
		var new_cells: Array[Vector2i] = []
		var fits := true
		for cell: Vector2i in segment:
			var id := _grid.occupant_at(cell)
			if id != 0 and _is_wall[id] == 1:
				continue
			if id != 0 or not _box.has_point(cell):
				fits = false
				break
			new_cells.append(cell)
		if not fits or new_cells.size() > _walls_left or not _rooms_hold(built, new_cells):
			continue
		for cell: Vector2i in new_cells:
			_reserved[cell.y * _grid.width + cell.x] = 0
			_add([wall_type, wall_level], cell)
			_walls_left -= 1
	for segment: Array in built.deferred + built.optional:
		for cell: Vector2i in segment:
			if _box.has_point(cell) and _reserved[cell.y * _grid.width + cell.x] == LINE:
				_reserved[cell.y * _grid.width + cell.x] = 0


## The rings, once every line stands: the core room when its four sides are walls, then each hull.
func _rings(built: OutpostDesigns.Plan, rings: Array) -> void:
	var closed := built.core.has_area()
	for step: int in 2 * (built.core.size.x + built.core.size.y) - 4:
		var cell := _border_cell(built.core, step)
		if not closed:
			break
		var id := _grid.occupant_at(cell)
		closed = id != 0 and _is_wall[id] == 1
	if closed:
		rings.append({"rect": [built.core.position.x, built.core.position.y, built.core.size.x,
			built.core.size.y], "gaps": []})
	rings.append_array(_hull_rings)


## Whether every closed room inside the hulls, with `extra` cells walled too, holds a building
## (the court apart): each region of the hulls' insides bounded by walls, flooded orthogonally.
func _rooms_hold(built: OutpostDesigns.Plan, extra: Array[Vector2i]) -> bool:
	var width := _grid.width
	var seen := PackedByteArray()
	seen.resize(width * _grid.height)
	for cell: Vector2i in extra:
		seen[cell.y * width + cell.x] = 1
	# The regions to flood: with `extra`, only those beside its cells, the rest being as they were
	# (an empty room elsewhere fails the plan's own check once the lines stand); else every one.
	var starts: Array[Vector2i] = []
	if extra.is_empty():
		for hull: Rect2i in built.hulls:
			var inside := hull.grow(-1)
			for y: int in range(inside.position.y, inside.end.y):
				for x: int in range(inside.position.x, inside.end.x):
					starts.append(Vector2i(x, y))
	else:
		for cell: Vector2i in extra:
			for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				starts.append(cell + step)
	for start: Vector2i in starts:
		var inside := _interior_of(built, start)
		if not inside.has_area():
			continue
		var at := start.y * width + start.x
		var id := _grid.occupant_at(start)
		if seen[at] == 1 or (id != 0 and _is_wall[id] == 1):
			continue
		var holds := false
		var court := built.court.has_point(start)
		var queue: Array[Vector2i] = [start]
		seen[at] = 1
		var head := 0
		while head < queue.size():
			var cell := queue[head]
			head += 1
			var occupant := _grid.occupant_at(cell)
			if occupant != 0 and _soft[occupant] == 0:
				holds = true
			for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				var next := cell + step
				if not inside.has_point(next):
					continue
				var next_at := next.y * width + next.x
				var next_id := _grid.occupant_at(next)
				if seen[next_at] == 1 or (next_id != 0 and _is_wall[next_id] == 1):
					continue
				seen[next_at] = 1
				queue.append(next)
		if not holds and not court:
			return false
	return true


## The inside of the first hull holding `cell` inside its walls; empty for none.
static func _interior_of(built: OutpostDesigns.Plan, cell: Vector2i) -> Rect2i:
	for hull: Rect2i in built.hulls:
		if hull.grow(-1).has_point(cell):
			return hull.grow(-1)
	return Rect2i()


## A hull's walls, clockwise from a drawn cell, with `gaps` runs of _gap_cells evenly spaced,
## each slid along to the first place clear of the corners, the inner wall lines, the core room
## and the mouth. Records the ring; returns the walls left.
func _hull(rect: Rect2i, gaps: int, walls: int, wall_type: String, wall_level: int,
		built: OutpostDesigns.Plan, lines: Dictionary[Vector2i, bool], rings: Array) -> int:
	var perimeter := 2 * (rect.size.x + rect.size.y) - 4
	var start := _rng.range_int(0, perimeter - 1)
	var open := PackedByteArray()
	open.resize(perimeter)
	open.fill(0)
	var gap_cells: Array = []
	for g: int in gaps:
		var at := (start + g * perimeter / gaps) % perimeter
		for slide: int in perimeter:
			var from := (at + slide) % perimeter
			if _gap_fits(rect, from, built, lines, open):
				at = from
				break
		gap_cells.append(_cell_list(_border_cell(rect, (at + _gap_cells / 2) % perimeter)))
		for n: int in _gap_cells:
			open[(at + n) % perimeter] = 1
			var gap_cell := _border_cell(rect, (at + n) % perimeter)
			_reserved[gap_cell.y * _grid.width + gap_cell.x] = GAP
	for i: int in perimeter:
		var step := (start + i) % perimeter
		if open[step] == 1 or walls <= 0:
			continue
		var cell := _border_cell(rect, step)
		if built.mouth.has(cell):
			continue
		if _grid.is_free(cell, 1):
			_add([wall_type, wall_level], cell)
			walls -= 1
	var ring := {"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y], "gaps": gap_cells}
	if not built.mouth.is_empty() and rect.encloses(Rect2i(built.mouth[0], Vector2i.ONE)):
		ring["mouth"] = _cell_list(built.mouth[built.mouth.size() / 2])
	rings.append(ring)
	return walls


## Whether a gap of _gap_cells can open at `step` of the hull: on no corner, inner wall line,
## mouth or open run already, and not by the core room (nor in line with it, where the plan keeps
## its gaps off the core).
func _gap_fits(rect: Rect2i, step: int, built: OutpostDesigns.Plan, lines: Dictionary[Vector2i, bool],
		open: PackedByteArray) -> bool:
	var perimeter := open.size()
	var near_core := built.core.grow(1)
	for n: int in range(-1, _gap_cells + 1):
		var at := posmod(step + n, perimeter)
		var cell := _border_cell(rect, at)
		var inside_run := n >= 0 and n < _gap_cells
		if open[at] == 1 or built.mouth.has(cell):
			return false
		if not inside_run:
			continue
		if lines.has(cell) or built.mouth.has(cell) or near_core.has_point(cell):
			return false
		if built.gaps_off_core and (built.core.position.x <= cell.x and cell.x < built.core.end.x
				or built.core.position.y <= cell.y and cell.y < built.core.end.y):
			return false
		var corner := (cell.x == rect.position.x or cell.x == rect.end.x - 1) \
			and (cell.y == rect.position.y or cell.y == rect.end.y - 1)
		if corner:
			return false
	return true


## A wall segment's cells not yet walls; laid when `must` or when the walls left cover it and
## every cell is free in the box. Returns the walls left.
func _segment(segment: Array, walls: int, wall_type: String, wall_level: int, must: bool) -> int:
	var new_cells: Array[Vector2i] = []
	for cell: Vector2i in segment:
		var id := _grid.occupant_at(cell) if _box.has_point(cell) else -1
		if id > 0 and _soft[id] == 1:
			continue
		if id != 0 or _reserved[cell.y * _grid.width + cell.x] == GAP:
			if must:
				continue
			return walls
		new_cells.append(cell)
	if not must and new_cells.size() > walls:
		return walls
	for cell: Vector2i in new_cells:
		if walls <= 0:
			break
		_add([wall_type, wall_level], cell)
		walls -= 1
	return walls


## The buildings inside a built plan: the Command Center at its place, the core defences in the
## core room, the air-only defences spread round the whole base (across both of a twin's
## compounds), the middle defences on their track, the storages round the core (the twin's in
## compound B), packed tight, then the outer defences on theirs. Defences keep `spacing` from one
## another: one that finds no room so joins `forward`; a storage that finds none joins `belt`.
func _inside(built: OutpostDesigns.Plan, inner: Array, depths: PackedInt32Array, hq: Array,
		storages: Array, forward: Array, belt: Array) -> void:
	var interiors: Array[Rect2i] = []
	for hull: Rect2i in built.hulls:
		interiors.append(hull.grow(-1))
	for entry: Array in hq:
		var size := _catalog.size_of(str(entry[0]))
		if _fits(built.cc_cell, size, interiors[0], built.court, 0):
			_add(entry, built.cc_cell)
		else:
			_place_anywhere(entry, built.cc_cell)
	var twin := built.deal > 1
	# The pods first: one middle or outer defence each, the shortest-ranged first, in its own hull.
	var taken := {}
	var pod := 0
	for i: int in range(inner.size() - 1, -1, -1):
		if pod >= built.pods:
			break
		if depths[i] > 0:
			taken[i] = true
			_among_defences = true
			var hull := built.hulls[1 + pod].grow(-1)
			if not _place_in(inner[i], hull.get_center(), [hull], Rect2i(), _spacing):
				forward.append(inner[i])
			_among_defences = false
			pod += 1
	# Then the rooms that must each hold one (the pinwheel's spokes): one middle or outer defence
	# each, the shortest-ranged first, in the room's largest cell.
	var room := 0
	for i: int in range(inner.size() - 1, -1, -1):
		if room >= built.fill.size():
			break
		if depths[i] > 0 and not taken.has(i):
			taken[i] = true
			_among_defences = true
			var area := built.fill[room]
			if not _place_in(inner[i], area.get_center(), [area], built.court, _spacing):
				forward.append(inner[i])
			_among_defences = false
			room += 1
	# By hull and depth, the air-only apart: the core's to hull 0; the twin deals the rest to A and
	# B in turn.
	var groups: Array[Array] = [[], [], [], [], [], []]
	var air: Array = []
	var dealt := 0
	for i: int in inner.size():
		if taken.has(i):
			continue
		if depths[i] > 0 and _targets(inner[i]) == "air":
			air.append(inner[i])
			continue
		var depth := depths[i]
		if built.small_core and depth == 0 and _targets(inner[i]) != "":
			depth = 1
		var hull := 0
		if twin and depths[i] > 0:
			hull = dealt % 2
			dealt += 1
		groups[hull * 3 + depth].append(inner[i])
	_among_defences = true
	var core_area := Rect2i((built.tracks[0][0] as Rect2i).position, (built.tracks[0][0] as Rect2i).size)
	_inside_group(groups[0], built.tracks[0][0], [core_area, interiors[0]], built.court, _spacing, forward)
	# The air-only defences spread round the whole base: dealt in turn to a twin's two compounds,
	# each at slots spread round its hull.
	var airs: Array[Array] = [[], []]
	for i: int in air.size():
		airs[i % built.deal].append(air[i])
	for hull: int in built.deal:
		_inside_group(airs[hull], built.hulls[hull].grow(-2), [interiors[hull]] + interiors, built.court,
			_spacing, forward)
	# The middle and outer defences and the storages take no slot in the core room (a core in a
	# corner of its hull has its middle track run through it).
	for hull: int in built.deal:
		_inside_group(groups[hull * 3 + 1], built.tracks[hull][1], [interiors[hull]], built.court,
			_spacing, forward, built.core)
	_among_defences = false
	var store_hull := 1 if twin else 0
	if built.vault.has_area():
		_inside_group(_largest_first(storages), built.vault, [built.vault] + interiors, built.court, 0, belt)
	else:
		_inside_group(_largest_first(storages), built.tracks[store_hull][0 if twin else 1],
			[interiors[store_hull]] + interiors, built.court, 0, belt, Rect2i() if twin else built.core)
	_among_defences = true
	for hull: int in built.deal:
		_inside_group(groups[hull * 3 + 2], built.tracks[hull][2], [interiors[hull]], built.court,
			_spacing, forward, built.core)
	_among_defences = false


## Places `entries` at slots spread along the border of `track` (but inside `avoid`), each at the
## first spiral cell from its slot in the first of `areas` with room, clear of `hole`, with
## `spacing`; the rest join `overflow`.
func _inside_group(entries: Array, track: Rect2i, areas: Array, hole: Rect2i, spacing: int,
		overflow: Array, avoid: Rect2i = Rect2i()) -> void:
	var slots := _slots(track, entries.size(), avoid)
	for i: int in entries.size():
		if not _place_in(entries[i], slots[i], areas, hole, spacing):
			overflow.append(entries[i])


## The entry at the first spiral cell from `slot` in the first of `areas` with room, clear of
## `hole`, with `spacing`; whether it found one.
func _place_in(entry: Array, slot: Vector2i, areas: Array, hole: Rect2i, spacing: int) -> bool:
	var size := _catalog.size_of(str(entry[0]))
	for area: Rect2i in areas:
		var cell := _spiral(slot, size, area, hole, spacing)
		if cell != NO_CELL:
			_add(entry, cell)
			return true
	return false


## A defence outside the walls at the first spiral cell from `slot` in `area`, clear of `hole`,
## `spacing` from every other defence; then anywhere in the box so; then packed anywhere (a box
## with no room left for the spacing). Its id, 0 when dropped.
func _place_defence(entry: Array, slot: Vector2i, area: Rect2i, hole: Rect2i) -> int:
	var size := _catalog.size_of(str(entry[0]))
	_among_defences = true
	var cell := _spiral(slot, size, area, hole, _spacing)
	if cell == NO_CELL:
		cell = _spiral(slot, size, _box, Rect2i(), _spacing)
	_among_defences = false
	return _add(entry, cell) if cell != NO_CELL else _place_anywhere(entry, slot)


## The forward defences, spread along the track two cells outside the walls, kept `spacing` from
## every other defence (_place_defence); whether every one found room.
func _forward(entries: Array, bound: Rect2i) -> bool:
	var ordered := _interleave_air(entries)
	var slots := _slots(bound.grow(2), ordered.size())
	var placed := true
	for i: int in ordered.size():
		if _place_defence(ordered[i], slots[i], _box, bound.grow(1)) == 0:
			placed = false
	return placed


## The fallback with no design the walls afford: the Command Center and the storages packed in a
## compound, one ring round it (gapped, and open where the walls run out). Members the ring
## cannot close round join `belt`. Returns the ring's rect.
func _ring_compound(hq: Array, storages: Array, gaps: int, walls: int, wall_type: String,
		wall_level: int, centre: Vector2i, rings: Array, belt: Array) -> Rect2i:
	var hq_size := 0
	if not hq.is_empty():
		hq_size = _catalog.size_of(str(hq[0][0]))
	var members: Array = storages.duplicate()
	var side := _compound_side(members, hq_size, _slack)
	while not members.is_empty() and _ring_walls(side, gaps) > walls:
		belt.push_front(members.pop_back())
		side = _compound_side(members, hq_size, _slack)
	side = mini(side, mini(_box.size.x, _box.size.y) - 2)
	var corner := centre - Vector2i(side / 2 + 1, side / 2 + 1)
	corner = corner.clamp(_box.position, _box.end - Vector2i(side + 2, side + 2))
	var ring := Rect2i(corner, Vector2i(side + 2, side + 2))
	var compound := ring.grow(-1)
	var compound_centre := compound.position + compound.size / 2
	for entry: Array in hq:
		var cell := compound.position + (compound.size - Vector2i(hq_size, hq_size)) / 2
		if _fits(cell, hq_size, compound, Rect2i(), 0):
			_add(entry, cell)
		else:
			_place_anywhere(entry, compound_centre)
	for entry: Array in _largest_first(members):
		var cell := _spiral(compound_centre, _catalog.size_of(str(entry[0])), compound, Rect2i(), 0)
		if cell == NO_CELL:
			belt.append(entry)
		else:
			_add(entry, cell)
	_ring(ring, gaps, walls, wall_type, wall_level, rings)
	return ring


## The belt's slots round `bound`: one each, spread evenly round from a drawn start, each moved
## along by a drawn third of the pitch at most and out to a drawn 2 to 4 cells, so they stagger.
func _belt_slots(bound: Rect2i, count: int) -> Array[Vector2i]:
	var slots: Array[Vector2i] = []
	if count == 0:
		return slots
	var start := _rng.range_int(0, 999)
	var swing := 333 / count
	for i: int in count:
		var track := bound.grow(_rng.range_int(2, 4))
		var at := posmod(start + i * 1000 / count + _rng.range_int(-swing, swing), 1000)
		var perimeter := maxi(1, 2 * (track.size.x + track.size.y) - 4)
		slots.append(_border_cell(track, at * perimeter / 1000))
	return slots


## `a` and `b` merged so each list's entries are spread evenly through the whole.
static func _interleave(a: Array, b: Array) -> Array:
	var merged: Array = []
	var i := 0
	var j := 0
	var total := a.size() + b.size()
	for n: int in total:
		# Take from `a` while it is behind its share of the first n + 1.
		if j >= b.size() or (i < a.size() and i * total < (n + 1) * a.size() and i * b.size() <= j * a.size()):
			merged.append(a[i])
			i += 1
		else:
			merged.append(b[j])
			j += 1
	return merged


## The entries with the air-only defences spread evenly among the rest, each part in its order.
func _interleave_air(entries: Array) -> Array:
	var air: Array = []
	var rest: Array = []
	for entry: Array in entries:
		if _targets(entry) == "air":
			air.append(entry)
		else:
			rest.append(entry)
	return _interleave(air, rest)


func _targets(entry: Array) -> String:
	return _catalog.targets_of(str(entry[0]))


## A type's role at a level, from its battle class and the level's stats.
func _role(type: String, level: int) -> int:
	match _catalog.battle_class(type):
		Catalog.CLASS_HQ:
			return ROLE_HQ
		Catalog.CLASS_WALL:
			return ROLE_WALL
		Catalog.CLASS_TRAP:
			return ROLE_TRAP
		Catalog.CLASS_DEFENSE:
			return ROLE_DEFENSE
		Catalog.CLASS_RESOURCE:
			var storage: Dictionary = _catalog.level_stats(type, level).get("storage", {})
			return ROLE_STORAGE if not storage.is_empty() else ROLE_COLLECTOR
	return ROLE_OTHER


## The resources a type stores or produces at a level, as the battle's loot counts them: none for
## a wall or a trap, which hold no loot share.
static func _held(catalog: Catalog, type: String, level: int) -> PackedStringArray:
	var found := PackedStringArray()
	var battle_class := catalog.battle_class(type)
	if battle_class == Catalog.CLASS_WALL or battle_class == Catalog.CLASS_TRAP:
		return found
	var stats := catalog.level_stats(type, level)
	for field: String in ["storage", "produces"]:
		var amounts: Dictionary = stats.get(field, {})
		for res: Variant in amounts:
			if int(amounts[res]) > 0:
				found.append(str(res))
	return found


## The index of the last copy of the type with the most copies in `entries` (ties to the type
## first in the list); -1 when it is empty.
func _most_copies(entries: Array) -> int:
	var copies: Dictionary[String, int] = {}
	var first: PackedStringArray = PackedStringArray()
	for entry: Array in entries:
		var type: String = entry[0]
		if not copies.has(type):
			copies[type] = 0
			first.append(type)
		copies[type] += 1
	var best := ""
	for type: String in first:
		if best == "" or copies[type] > copies[best]:
			best = type
	for i: int in range(entries.size() - 1, -1, -1):
		if str(entries[i][0]) == best:
			return i
	return -1


## The entries by footprint size, largest first, in their order within a size.
func _largest_first(entries: Array) -> Array:
	var keys := PackedInt64Array()
	var count := entries.size()
	for i: int in count:
		keys.append(-_catalog.size_of(str(entries[i][0])) * count + i)
	keys.sort()
	var sorted: Array = []
	for key: int in keys:
		sorted.append(entries[posmod(key, count)])
	return sorted


## Fisher-Yates with the field's generator, one draw per entry after the first.
func _shuffle(entries: Array) -> void:
	for i: int in range(entries.size() - 1, 0, -1):
		var j := _rng.range_int(0, i)
		var swap: Variant = entries[i]
		entries[i] = entries[j]
		entries[j] = swap


## The side of the square compound that holds the Command Center and `members`, with slack.
func _compound_side(members: Array, hq_size: int, slack: int) -> int:
	var area := hq_size * hq_size
	for entry: Array in members:
		var size := _catalog.size_of(str(entry[0]))
		area += size * size
	var side := BattleMath.isqrt(area * slack / 100)
	if side * side < area * slack / 100:
		side += 1
	return maxi(side, hq_size + 2)


## The walls a ring round a square of `side` takes, less its gaps.
func _ring_walls(side: int, gaps: int) -> int:
	return maxi(0, 4 * side + 4 - gaps * _gap_cells)


func _range_of(entry: Array) -> int:
	return int(_catalog.level_stats(str(entry[0]), int(entry[1])).get("range_cells", 0))


## Walls along the border of `rect`, clockwise from a drawn cell, with `gaps` runs of
## _gap_cells left open, evenly spaced; when the walls run out, the rest is open. Records the ring
## and returns the walls left.
func _ring(rect: Rect2i, gaps: int, walls: int, wall_type: String, wall_level: int, rings: Array) -> int:
	var perimeter := 2 * (rect.size.x + rect.size.y) - 4
	if rect.size.x < 2 or rect.size.y < 2:
		return walls
	var start := _rng.range_int(0, perimeter - 1)
	var open := PackedByteArray()
	open.resize(perimeter)
	open.fill(0)
	var gap_cells: Array = []
	for g: int in gaps:
		var at := (start + g * perimeter / gaps) % perimeter
		gap_cells.append(_cell_list(_border_cell(rect, (at + _gap_cells / 2) % perimeter)))
		for n: int in _gap_cells:
			open[(at + n) % perimeter] = 1
			var gap_cell := _border_cell(rect, (at + n) % perimeter)
			_reserved[gap_cell.y * _grid.width + gap_cell.x] = GAP
	for i: int in perimeter:
		var step := (start + i) % perimeter
		if open[step] == 1:
			continue
		if walls <= 0:
			break
		var cell := _border_cell(rect, step)
		if _grid.is_free(cell, 1):
			_add([wall_type, wall_level], cell)
			walls -= 1
	rings.append({"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y], "gaps": gap_cells})
	return walls


## The cell `step` along the border of `rect`, clockwise from its top-left corner.
static func _border_cell(rect: Rect2i, step: int) -> Vector2i:
	var w := rect.size.x
	var h := rect.size.y
	if step < w - 1:
		return rect.position + Vector2i(step, 0)
	step -= w - 1
	if step < h - 1:
		return rect.position + Vector2i(w - 1, step)
	step -= h - 1
	if step < w - 1:
		return rect.position + Vector2i(w - 1 - step, h - 1)
	step -= w - 1
	return rect.position + Vector2i(0, h - 1 - step)


## `count` cells spread evenly along the border of `track`, from a drawn start (no draw for none),
## those of its border cells inside `avoid` passed over (unless all are).
func _slots(track: Rect2i, count: int, avoid: Rect2i = Rect2i()) -> Array[Vector2i]:
	var slots: Array[Vector2i] = []
	if count == 0:
		return slots
	var perimeter := maxi(1, 2 * (track.size.x + track.size.y) - 4)
	var cells: Array[Vector2i] = []
	if avoid.has_area():
		for step: int in perimeter:
			var cell := _border_cell(track, step)
			if not avoid.has_point(cell):
				cells.append(cell)
	if cells.is_empty():
		var start := _rng.range_int(0, perimeter - 1)
		for i: int in count:
			slots.append(_border_cell(track, (start + i * perimeter / count) % perimeter))
		return slots
	var from := _rng.range_int(0, cells.size() - 1)
	for i: int in count:
		slots.append(cells[(from + i * cells.size() / count) % cells.size()])
	return slots


## The entry at the first spiral cell from `slot` inside `area`, outside `hole`, with spacing within
## PLACE_REACH rings of it, then without spacing anywhere in the area; else anywhere. Its id, 0
## when dropped.
func _place_at(entry: Array, slot: Vector2i, area: Rect2i, hole: Rect2i) -> int:
	var size := _catalog.size_of(str(entry[0]))
	var cell := _spiral(slot, size, area, hole, _spacing, PLACE_REACH)
	if cell == NO_CELL and _spacing > 0:
		cell = _spiral(slot, size, area, hole, 0)
	return _add(entry, cell) if cell != NO_CELL else _place_anywhere(entry, slot)


## Traps where the attack walks (docs/reference/expeditions.md, **Traps**). A search like the
## sim's ground path search (an orthogonal step 10, a diagonal 14 with no corner cut, a wall
## cell wall_cost_units / 100 more, buildings closed) runs back from the cells beside every
## building inside the walls; from a start every second cell round the margin box, a walk down
## its costs, the lowest neighbour each step (ties to the lowest cell), adds one to the heat of
## each cell it crosses. Then, on the hottest free cells (ties to the lowest cell) inside the
## walls or within TRAP_REACH cells of them: a 1x1 ground trap on each gap, throwers first (a court
## with no larger trap taking one after the first gap's); the
## larger ground traps in the court (the horseshoe's or the courtyard's; from its middle out), else inside the walls; the
## throwers just outside them; the other ground traps anywhere on the paths, each at least
## TRAP_APART cells from another trap; the air traps beside the defences farthest out, one a
## defence in turn. A trap that finds no such cell takes a drawn
## free cell inside the walls, then anywhere.
func _traps(traps: Array, rings: Array, bound: Rect2i, court: Rect2i) -> void:
	var heat := _heat(bound)
	var near := bound.grow(TRAP_REACH).intersection(Rect2i(0, 0, _grid.width, _grid.height))
	# The hottest cells first: one int key each (heat descending, then cell), the same everywhere.
	var cells_total := _grid.width * _grid.height
	var keys := PackedInt64Array()
	for y: int in range(near.position.y, near.end.y):
		for x: int in range(near.position.x, near.end.x):
			var at := y * _grid.width + x
			if heat[at] > 0:
				keys.append(-int(heat[at]) * cells_total + at)
	keys.sort()
	var hottest: Array[Vector2i] = []
	for key: int in keys:
		var at := posmod(key, cells_total)
		hottest.append(Vector2i(at % _grid.width, at / _grid.width))
	var ground: Array = []
	var air: Array = []
	for entry: Array in traps:
		if _catalog.targets_of(str(entry[0])) == "air":
			air.append(entry)
		else:
			ground.append(entry)
	var placed: Array[Vector2i] = []
	var left: Array = []
	# The gaps: 1x1 ground traps, the throwers first.
	var small: Array = []
	for entry: Array in ground:
		if _catalog.size_of(str(entry[0])) == 1:
			small.append(entry)
		else:
			left.append(entry)
	small = _throwers_first(small)
	# A court with no larger trap for it takes a 1x1 one after the first gap's, before the other
	# gaps: the court is where the design means attackers to stand.
	var court_waits := court.has_area() and left.is_empty()
	var gapped := 0
	for ring: Dictionary in rings:
		for gap: Variant in ring["gaps"]:
			var cell := Vector2i(int(gap[0]), int(gap[1]))
			if court_waits and gapped >= 1 and not small.is_empty():
				_court_trap(small.pop_back(), court, placed)
				court_waits = false
			if small.is_empty():
				break
			if _grid.is_free(cell, 1):
				_add(small.pop_front(), cell)
				placed.append(cell)
				gapped += 1
	if court_waits and not small.is_empty():
		_court_trap(small.pop_back(), court, placed)
	# The larger inside the walls, the throwers just outside them, the rest on the paths.
	var larger := _largest_first(left)
	left = []
	for entry: Array in larger:
		if court.has_area():
			var cell := _spiral(court.get_center(), _catalog.size_of(str(entry[0])), court, Rect2i(), 0)
			if cell != NO_CELL:
				_add(entry, cell)
				placed.append(cell)
				continue
		if not _trap_on(entry, hottest, bound.grow(-1), Rect2i(), placed):
			left.append(entry)
	for entry: Array in small:
		var throws := _throws(entry)
		if not (throws and _trap_on(entry, hottest, near, bound, placed)):
			left.append(entry)
	for entry: Array in left:
		if not _trap_on(entry, hottest, near, Rect2i(), placed):
			_trap_anywhere(entry, bound)
	# The air traps beside the defences farthest from the middle, one a defence in turn.
	var centre := bound.get_center()
	var by_reach := PackedInt64Array()
	for building: Dictionary in _buildings:
		if _defence[int(building["id"])] == 1:
			var at := _centre_of(int(building["id"]))
			var d := (at - centre).length_squared()
			by_reach.append(-d * 4096 + int(building["id"]))
	by_reach.sort()
	var turn := 0
	for entry: Array in air:
		var done := false
		for n: int in by_reach.size():
			var id := posmod(by_reach[(turn + n) % by_reach.size()], 4096)
			var at := _centre_of(id)
			var out := Vector2i(signi(at.x - centre.x), signi(at.y - centre.y))
			var size := _catalog.size_of(str(_buildings[id - 1]["type"]))
			var cell := _spiral(at + out * (size / 2 + 1), 1, Rect2i(at - Vector2i(size, size), Vector2i(2 * size + 1, 2 * size + 1)),
				Rect2i(), 0)
			if cell != NO_CELL:
				_add(entry, cell)
				placed.append(cell)
				turn = (turn + n + 1) % by_reach.size()
				done = true
				break
		if not done:
			_trap_anywhere(entry, bound)


## A trap in `court` at the first spiral cell from its middle; else on the paths (_trap_on).
func _court_trap(entry: Array, court: Rect2i, placed: Array[Vector2i]) -> void:
	var cell := _spiral(court.get_center(), _catalog.size_of(str(entry[0])), court, Rect2i(), 0)
	if cell != NO_CELL:
		_add(entry, cell)
		placed.append(cell)
	else:
		_trap_anywhere(entry, court)


## Places a trap on the hottest of `hottest` where its footprint fits inside `area`, clear of
## `hole` and at least TRAP_APART from every trap `placed`; whether it found one.
func _trap_on(entry: Array, hottest: Array[Vector2i], area: Rect2i, hole: Rect2i, placed: Array[Vector2i]) -> bool:
	var size := _catalog.size_of(str(entry[0]))
	for cell: Vector2i in hottest:
		if not _fits(cell, size, area, hole, 0):
			continue
		var apart := true
		for other: Vector2i in placed:
			if absi(other.x - cell.x) < TRAP_APART + size - 1 and absi(other.y - cell.y) < TRAP_APART + size - 1:
				apart = false
				break
		if apart:
			_add(entry, cell)
			placed.append(cell)
			return true
	return false


## The fallback: a drawn free cell inside the walls, else anywhere.
func _trap_anywhere(entry: Array, bound: Rect2i) -> void:
	var size := _catalog.size_of(str(entry[0]))
	var cells: Array[Vector2i] = []
	for y: int in range(bound.position.y, bound.end.y - size + 1):
		for x: int in range(bound.position.x, bound.end.x - size + 1):
			if _fits(Vector2i(x, y), size, bound, Rect2i(), 0):
				cells.append(Vector2i(x, y))
	if cells.is_empty():
		_place_anywhere(entry, bound.position)
	else:
		_add(entry, cells[_rng.range_int(0, cells.size() - 1)])


func _throws(entry: Array) -> bool:
	return int(_catalog.level_stats(str(entry[0]), int(entry[1])).get("throw_cells", 0)) > 0


## The entries with the throwers first, each part in its order.
func _throwers_first(entries: Array) -> Array:
	var first: Array = []
	var rest: Array = []
	for entry: Array in entries:
		if _throws(entry):
			first.append(entry)
		else:
			rest.append(entry)
	return first + rest


## Each cell's heat: how many walks from the margin box's border to the buildings inside the
## walls cross it.
func _heat(bound: Rect2i) -> PackedInt32Array:
	var width := _grid.width
	var total := width * _grid.height
	# 0 free (a trap's cell, a gap and the mouth included), 1 wall, 2 closed.
	var kind := PackedByteArray()
	kind.resize(total)
	for building: Dictionary in _buildings:
		var cell: Array = building["cell"]
		var size := _catalog.size_of(str(building["type"]))
		var role := 1 if _role(str(building["type"]), int(building["level"])) == ROLE_WALL else 2
		if _role(str(building["type"]), int(building["level"])) == ROLE_TRAP:
			continue
		for y: int in range(int(cell[1]), int(cell[1]) + size):
			for x: int in range(int(cell[0]), int(cell[0]) + size):
				kind[y * width + x] = role
	var dist := PackedInt32Array()
	dist.resize(total)
	dist.fill(UNREACHED)
	var wall_cost := _catalog.wall_cost_units / 100
	var buckets: Array[PackedInt32Array] = []
	var span := 15 + wall_cost
	for b: int in span:
		buckets.append(PackedInt32Array())
	var pending := 0
	# The sources: the free cells beside a building inside the walls.
	var inside := bound.grow(-1)
	for building: Dictionary in _buildings:
		var role := _role(str(building["type"]), int(building["level"]))
		if role == ROLE_WALL or role == ROLE_TRAP:
			continue
		var footprint := Rect2i(Vector2i(int(building["cell"][0]), int(building["cell"][1])),
			Vector2i.ONE * _catalog.size_of(str(building["type"])))
		if not inside.encloses(footprint):
			continue
		var ring := footprint.grow(1)
		for y: int in range(ring.position.y, ring.end.y):
			for x: int in range(ring.position.x, ring.end.x):
				var at := y * width + x
				if kind[at] == 0 and dist[at] != 0:
					dist[at] = 0
					buckets[0].append(at)
					pending += 1
	var d := 0
	while pending > 0:
		var bucket := buckets[d % span]
		buckets[d % span] = PackedInt32Array()
		for k: int in bucket.size():
			var at := bucket[k]
			pending -= 1
			if dist[at] != d:
				continue
			var x := at % width
			var y := at / width
			for step: int in 8:
				var nx: int = x + STEP_X[step]
				var ny: int = y + STEP_Y[step]
				if nx < 0 or ny < 0 or nx >= width or ny >= _grid.height:
					continue
				var next := ny * width + nx
				if kind[next] == 2:
					continue
				if step >= 4 and (kind[y * width + nx] != 0 or kind[ny * width + x] != 0):
					continue
				# A walker going from `next` to `at` enters `at`: a wall there costs more.
				var cost := d + (14 if step >= 4 else 10) + (wall_cost if kind[at] == 1 else 0)
				if cost < dist[next]:
					dist[next] = cost
					buckets[cost % span].append(next)
					pending += 1
		d += 1
	var heat := PackedInt32Array()
	heat.resize(total)
	var border := _box.grow(1)
	var perimeter := 2 * (border.size.x + border.size.y) - 4
	for s: int in range(0, perimeter, 2):
		var at_cell := _border_cell(border, s)
		var at := at_cell.y * width + at_cell.x
		if dist[at] == UNREACHED:
			continue
		while dist[at] > 0:
			var x := at % width
			var y := at / width
			var best := -1
			for step: int in 8:
				var nx: int = x + STEP_X[step]
				var ny: int = y + STEP_Y[step]
				if nx < 0 or ny < 0 or nx >= width or ny >= _grid.height:
					continue
				var next := ny * width + nx
				if kind[next] == 2 or dist[next] >= dist[at]:
					continue
				if step >= 4 and (kind[y * width + nx] != 0 or kind[ny * width + x] != 0):
					continue
				if best < 0 or dist[next] < dist[best] or (dist[next] == dist[best] and next < best):
					best = next
			if best < 0:
				break
			at = best
			heat[at] += 1
	return heat


## The first cell, spiralling out from `anchor`, where a footprint of `size` centred there is
## inside `area`, clear of `hole` and free with `spacing`; NO_CELL when none is. Each ring of the
## spiral is walked in the field's drawn turn and mirror; every cell is visited once. `limit`, when
## not -1, stops it that many rings out (a search cut short says nothing of the zone's room).
func _spiral(anchor: Vector2i, size: int, area: Rect2i, hole: Rect2i, spacing: int, limit: int = -1) -> Vector2i:
	var zone := [area, hole, spacing, _among_defences, _outside]
	if _full.has(zone) and size >= int(_full[zone]):
		return NO_CELL
	var origin := anchor - Vector2i(size / 2, size / 2)
	var reach := 0
	for corner: Vector2i in [area.position, area.end, Vector2i(area.position.x, area.end.y),
			Vector2i(area.end.x, area.position.y)]:
		reach = maxi(reach, maxi(absi(corner.x - origin.x), absi(corner.y - origin.y)))
	if limit >= 0 and limit < reach:
		reach = limit
		zone = []
	for r: int in reach + 1:
		var steps := maxi(1, 8 * r)
		for step: int in steps:
			var offset := _ring_offset(r, step)
			var cell := origin + _oriented(offset)
			if _fits(cell, size, area, hole, spacing):
				return cell
	if not zone.is_empty():
		_full[zone] = size
	return NO_CELL


## Step `step` of the square ring at distance r, clockwise from its top-left corner.
static func _ring_offset(r: int, step: int) -> Vector2i:
	if r == 0:
		return Vector2i.ZERO
	var side := 2 * r
	if step < side:
		return Vector2i(-r + step, -r)
	step -= side
	if step < side:
		return Vector2i(r, -r + step)
	step -= side
	if step < side:
		return Vector2i(r - step, r)
	step -= side
	return Vector2i(-r, r - step)


func _oriented(offset: Vector2i) -> Vector2i:
	if _mirror == 1:
		offset.x = -offset.x
	for n: int in _turn:
		offset = Vector2i(-offset.y, offset.x)
	return offset


## Whether a footprint at `cell` lies in `area` and the box, clear of `hole`, on free cells, with
## no building but walls and traps within `spacing` of it (no defence, while _among_defences).
func _fits(cell: Vector2i, size: int, area: Rect2i, hole: Rect2i, spacing: int) -> bool:
	var footprint := Rect2i(cell, Vector2i(size, size))
	if not area.encloses(footprint) or not _box.encloses(footprint):
		return false
	if hole.has_area() and hole.intersects(footprint):
		return false
	if _outside:
		for hull: Rect2i in _hulls_out:
			if hull.intersects(footprint):
				return false
	if not _grid.is_free(cell, size):
		return false
	for y: int in range(cell.y, cell.y + size):
		for x: int in range(cell.x, cell.x + size):
			if _reserved[y * _grid.width + x] != 0:
				return false
	if spacing <= 0:
		return true
	for y: int in range(cell.y - spacing, cell.y + size + spacing):
		for x: int in range(cell.x - spacing, cell.x + size + spacing):
			var id := _grid.occupant_at(Vector2i(x, y))
			if id != 0 and _soft[id] == 0 and (not _among_defences or _defence[id] == 1):
				return false
	return true


## The fallback: the first spiral cell from `anchor` anywhere in the box, with no spacing; the
## entry is dropped when there is none. Returns its id, 0 when dropped.
func _place_anywhere(entry: Array, anchor: Vector2i) -> int:
	var cell := _spiral(anchor, _catalog.size_of(str(entry[0])), _box, Rect2i(), 0)
	if cell == NO_CELL:
		_dropped += 1
		return 0
	return _add(entry, cell)


func _add(entry: Array, cell: Vector2i) -> int:
	var type: String = entry[0]
	var level: int = entry[1]
	var id := _next_id
	_next_id += 1
	_grid.occupy(id, cell, _catalog.size_of(type))
	var role := _role(type, level)
	_soft.append(1 if role == ROLE_WALL or role == ROLE_TRAP else 0)
	_defence.append(1 if role == ROLE_DEFENSE else 0)
	_is_wall.append(1 if role == ROLE_WALL else 0)
	_buildings.append({"id": id, "type": type, "level": level, "cell": [cell.x, cell.y]})
	return id


func _centre_of(id: int) -> Vector2i:
	var building: Dictionary = _buildings[id - 1]
	var cell: Array = building["cell"]
	var size := _catalog.size_of(str(building["type"]))
	return Vector2i(int(cell[0]) + size / 2, int(cell[1]) + size / 2)


## A rectangle as [x, y, width, height]; [] for an empty one.
static func _cell_rect(rect: Rect2i) -> Array:
	return [rect.position.x, rect.position.y, rect.size.x, rect.size.y] if rect.has_area() else []


static func _cell_list(cell: Vector2i) -> Array:
	return [cell.x, cell.y]
