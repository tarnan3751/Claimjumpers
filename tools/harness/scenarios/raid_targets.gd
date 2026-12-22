extends HarnessScenario
## The raid targets (docs/reference/hud.md, **Raid targets**) and their places in the planetary
## system, on the real data and on catalogs made from it. For SEEDS sector seeds at each of
## EPOCHS epochs of a copy of the game's base: every target an outpost in field-index order, its id
## "o:<epoch>:<index>", its owner "Rival colony" and its name two parts of the word lists, none
## shared within a system (the names seen and those stepped on from a clash logged); its centre inside its band's ring before the stretch (RaidTargets.RINGS);
## its radius its planet's (PlanetModels.target_radius, or the smallest size where its band's ring
## had no room); every planet's reach (PlanetModels.target_reach, the home planet's HOME_REACH) at least RaidTargets.GAP from every other's and from the home planet's; its centre
## distance plus its reach within SYSTEM_RADIUS before the stretch, and its reach inside the
## system's bound after it (|x| <= STRETCH * SYSTEM_RADIUS, |y| <= SYSTEM_RADIUS); the angles spread on the screen (with six or more
## targets no wedge of WEDGE degrees about the home planet empty, with three or more no half-plane);
## the same inputs giving the same places, and the next epoch others. The worst gap, the bounding
## box, the widest empty angle, how many targets were shrunk and what one call of RaidTargets.of costs are logged. The system map, opened on the game's base, shows each
## target's name, Command Center and band's skulls on its planet's label. A catalog with no expedition gives no
## targets; catalogs of MANY fields still place them all with the gaps held, and say how many went
## outside their band's ring or the system's bound. Headless; no screenshots. main.state is only
## read: the spread runs on a copy.

const SEEDS := 100
const EPOCHS := [0, 1, 7]
## The field counts per band of the crowded catalogs: 12 fields, then 48 and 72, past what the
## bands' rings and the system inside SYSTEM_RADIUS hold.
const MANY := [4, 16, 24]
## The widest empty wedge about the home planet allowed with six targets or more, in degrees.
const WEDGE := 120.0
## Floating point slack on the bounds.
const EPSILON := 0.0001


func run(main: MainScript) -> void:
	var catalog: Catalog = main.catalog
	var state: BaseState = main.state
	check(RaidTargets.STRETCH == 1.4, "the plane's stretch is 1.4 (%s): a change to it is deliberate" % RaidTargets.STRETCH)
	await _check_cards(main, catalog, state)
	var copy := BaseState.from_dict(catalog, state.to_dict())
	_check_spread(catalog, copy)
	_check_empty()
	for per_band: int in MANY:
		_check_crowded(per_band)


## The system map's labels say what the targets say: a label a target, after the home planet's,
## with its name, its owner and Command Center, and its band's skulls.
func _check_cards(main: MainScript, catalog: Catalog, state: BaseState) -> void:
	var map: SystemMap = main.system_map
	map.instant = true
	main.open_system_map()
	await frames(2)
	var targets := RaidTargets.of(catalog, state)
	var skulls := TargetSheet.band_skulls(catalog)
	check(targets.size() == map.view().targets.size() and targets.size() == state.sector.field_count(catalog),
		"a target per field and per planet (%d, %d planets)" % [targets.size(), map.view().targets.size()])
	for i: int in targets.size():
		var target := targets[i]
		var lines := map.label_lines(i + 1)
		check(lines[0] == target.name.to_upper() and lines[1] == "%s · CC %d" % [target.owner, target.cc]
			and lines[2] == "%d skulls" % int(skulls.get(target.band, 0)),
			"label %d shows %s's name, owner, Command Center and band (%s)" % [i + 1, target.id, lines])
	map.close()
	await frames(1)


func _check_spread(catalog: Catalog, state: BaseState) -> void:
	var systems := 0
	var failures := 0
	var worst_gap := INF
	var box := Rect2()
	var widest := 0.0
	var counts: Dictionary[int, int] = {}
	var placed := 0
	var spent := 0
	var names: Dictionary[String, bool] = {}
	var renamed := 0
	var shrunk := 0
	for seed_index: int in SEEDS:
		state.sector.sector_seed = Sector.mix(Sector.SEED_SALT, 1798000000 + seed_index * 7919)
		for epoch: int in EPOCHS:
			state.sector.epoch = epoch
			var count := state.sector.field_count(catalog)
			counts[count] = counts.get(count, 0) + 1
			placed += count
			var started := Time.get_ticks_usec()
			var targets := RaidTargets.of(catalog, state)
			spent += Time.get_ticks_usec() - started
			systems += 1
			var problems := PackedStringArray()
			if targets.size() != count:
				problems.append("%d targets for %d fields" % [targets.size(), count])
			for i: int in targets.size():
				var target := targets[i]
				if target.kind != RaidTarget.OUTPOST or target.index != i or target.id != "o:%d:%d" % [epoch, i]:
					problems.append("target %d is %s %s %d" % [i, target.id, target.kind, target.index])
				if target.owner != RaidTargets.OUTPOST_OWNER or target.name.split(" ").size() != 2 \
						or not RaidTargets.NAME_FIRST.has(target.name.split(" ")[0]) \
						or not RaidTargets.NAME_SECOND.has(target.name.split(" ")[1]):
					problems.append("%s is named %s, %s" % [target.id, target.name, target.owner])
				if i > 0 and targets.slice(0, i).any(func(other: RaidTarget) -> bool: return other.name == target.name):
					problems.append("%s shares its name %s" % [target.id, target.name])
				names[target.name] = true
				if target.name != RaidTargets.colony_name(target.seed):
					renamed += 1
				var ring: Vector2 = RaidTargets.RINGS[target.band]
				var distance := Vector2(target.place.x / RaidTargets.STRETCH, target.place.y).length()
				if distance < ring.x - EPSILON or distance > ring.y + EPSILON:
					problems.append("%s (%s) %.3f from home" % [target.id, target.band, distance])
				if target.radius != PlanetModels.target_radius(target.seed):
					shrunk += 1
					if target.radius != PlanetModels.TARGET_SIZES.x:
						problems.append("%s radius %.3f" % [target.id, target.radius])
				var reach := PlanetModels.target_reach(target.seed, target.radius)
				if distance + reach > RaidTargets.SYSTEM_RADIUS + EPSILON:
					problems.append("%s reaches %.3f from home before the stretch" % [target.id, distance + reach])
				var edge := Rect2(target.place - Vector2.ONE * reach, Vector2.ONE * 2.0 * reach)
				box = edge if box.size == Vector2.ZERO else box.merge(edge)
				if absf(edge.position.x) > RaidTargets.STRETCH * RaidTargets.SYSTEM_RADIUS + EPSILON \
						or absf(edge.end.x) > RaidTargets.STRETCH * RaidTargets.SYSTEM_RADIUS + EPSILON \
						or absf(edge.position.y) > RaidTargets.SYSTEM_RADIUS + EPSILON \
						or absf(edge.end.y) > RaidTargets.SYSTEM_RADIUS + EPSILON:
					problems.append("%s past the system's bound at %s" % [target.id, target.place])
			var gap := _worst_gap(targets)
			worst_gap = minf(worst_gap, gap)
			if gap < RaidTargets.GAP - EPSILON:
				problems.append("a gap of %.3f" % gap)
			var empty := _widest_angle(targets)
			widest = maxf(widest, empty)
			if (count >= 6 and empty >= deg_to_rad(WEDGE)) or (count >= 3 and empty >= PI):
				problems.append("an empty wedge of %.0f degrees" % rad_to_deg(empty))
			var again := RaidTargets.of(catalog, state)
			for i: int in targets.size():
				if again[i].place != targets[i].place or again[i].radius != targets[i].radius:
					problems.append("%s placed again elsewhere" % targets[i].id)
			state.sector.epoch = epoch + 1
			var next := RaidTargets.of(catalog, state)
			var moved := 0
			var both := mini(targets.size(), next.size())
			for i: int in both:
				if next[i].place != targets[i].place:
					moved += 1
			if moved < both:
				problems.append("%d of %d moved by the next epoch" % [moved, both])
			if not problems.is_empty():
				failures += 1
				if failures <= 5:
					say("seed %d epoch %d: %s" % [state.sector.sector_seed, epoch, ", ".join(problems)])
	check(failures == 0, "%d systems (by field count %s) placed in their rings, in range, apart, inside the bound, spread, repeatable and new each epoch (%d failed)"
		% [systems, counts, failures])
	say("placement over %d systems: worst gap %.3f (at least %.2f), bounding box %s to %s, widest empty angle %.0f degrees"
		% [systems, worst_gap, RaidTargets.GAP, box.position, box.end, rad_to_deg(widest)])
	say("radii: %d of %d targets shrunk to the smallest size, their band's ring having no room for their own"
		% [shrunk, placed])
	say("names: %d different over %d targets, %d stepped on from a name another of its system had"
		% [names.size(), placed, renamed])
	say("RaidTargets.of: %.0f us a call on average (%.1f summaries and their places)" % [float(spent) / systems,
		float(placed) / systems])


## A catalog whose rules have no expedition: no targets.
func _check_empty() -> void:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.RULES_PATH))
	rules.erase("expedition")
	var catalog := _catalog_from(rules)
	var state := BaseState.new(catalog)
	check(catalog.expedition_max_fields() == 0 and RaidTargets.of(catalog, state).is_empty(),
		"a catalog with no expedition has no raid targets")


## A catalog of `per_band` fields a band: every one placed, the gaps held.
func _check_crowded(per_band: int) -> void:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.RULES_PATH))
	var expedition: Dictionary = rules["expedition"]
	for band: Variant in expedition["bands"]:
		(band as Dictionary)["fields_min"] = per_band
		(band as Dictionary)["fields_max"] = per_band
	var catalog := _catalog_from(rules)
	var state := BaseState.new(catalog)
	var worst := INF
	var out_of_ring := 0
	var out_of_bound := 0
	var furthest := 0.0
	var placed := 0
	for seed_index: int in 10:
		state.sector.sector_seed = Sector.mix(Sector.SEED_SALT, 1798000000 + seed_index * 104729)
		var targets := RaidTargets.of(catalog, state)
		placed += targets.size()
		worst = minf(worst, _worst_gap(targets))
		for target: RaidTarget in targets:
			var ring: Vector2 = RaidTargets.RINGS[target.band]
			var distance := Vector2(target.place.x / RaidTargets.STRETCH, target.place.y).length()
			var reach := PlanetModels.target_reach(target.seed, target.radius)
			furthest = maxf(furthest, distance + reach)
			if distance < ring.x - EPSILON or distance > ring.y + EPSILON:
				out_of_ring += 1
			if distance + reach > RaidTargets.SYSTEM_RADIUS + EPSILON:
				out_of_bound += 1
	check(catalog.expedition_max_fields() == 3 * per_band and placed == 30 * per_band and worst >= RaidTargets.GAP - EPSILON,
		"%d fields: all placed in 10 systems, the worst gap %.3f" % [3 * per_band, worst])
	say("%d fields: %d of %d outside their band's ring, %d past SYSTEM_RADIUS, the furthest reach %.2f before the stretch"
		% [3 * per_band, out_of_ring, placed, out_of_bound, furthest])


func _catalog_from(rules: Dictionary) -> Catalog:
	return Catalog.from_json(JSON.stringify(rules), FileAccess.get_file_as_string(Catalog.BUILDINGS_PATH),
		FileAccess.get_file_as_string(Catalog.UNITS_PATH), FileAccess.get_file_as_string(Catalog.ABILITIES_PATH))


## The least room between two planets' reaches, the home planet's included.
static func _worst_gap(targets: Array[RaidTarget]) -> float:
	var worst := INF
	for i: int in targets.size():
		var a := targets[i]
		var reach := PlanetModels.target_reach(a.seed, a.radius)
		worst = minf(worst, a.place.length() - RaidTargets.HOME_REACH - reach)
		for j: int in i:
			var b := targets[j]
			worst = minf(worst, a.place.distance_to(b.place) - reach - PlanetModels.target_reach(b.seed, b.radius))
	return worst


## The widest angle round the home planet with no target in it.
static func _widest_angle(targets: Array[RaidTarget]) -> float:
	if targets.is_empty():
		return TAU
	var angles := PackedFloat64Array()
	for target: RaidTarget in targets:
		angles.append(target.place.angle())
	angles.sort()
	var widest := angles[0] + TAU - angles[angles.size() - 1]
	for i: int in range(1, angles.size()):
		widest = maxf(widest, angles[i] - angles[i - 1])
	return widest
