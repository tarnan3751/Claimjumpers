extends HarnessScenario
## The raid targets (docs/reference/hud.md, **Raid targets**) and their places in the planetary
## system, on the real data and on catalogs made from it.
##
## The spread, on a copy of the game's base, for SEEDS sector seeds at each of EPOCHS epochs (10,000
## systems of five to seven fields, every count among them), and on catalogs made from the real one
## with exactly FIXED fields an epoch (1,000 systems each, so the code stays general): every target
## an outpost in field-index order, its id "o:<seed>:<epoch>:<index>", its owner "Rival colony" and its name two parts of the word
## lists, none shared within a system (the names seen and those stepped on from a clash logged); its
## radius its planet's (PlanetModels.target_radius, or the smallest size where nothing had room);
## every planet's reach (PlanetModels.target_reach, the home planet's HOME_REACH) at least
## RaidTargets.GAP from every other's and from the home planet's; its centre distance plus its reach
## within SYSTEM_RADIUS before the stretch, so its reach lies inside the system's ellipse after it;
## the same inputs giving the same places, and the next epoch others. The scatter is free, so the
## silhouettes of the real data's systems must vary: the widest empty angle about the home planet
## ranges from under NARROW to over WIDE degrees across them, each side in at least VARIED_SHARE of
## them. Logged for each run:
## the counts, the worst gap, the bounding box, the widest empty angles' spread, each band's mean
## distance (easy nearer, hard further, softly), how many targets left their band's range or
## shrank, and what one call of RaidTargets.of costs.
##
## Then: the system map, opened on the game's base, shows each target's name, Command Center and
## band's skulls on its planet's label; a catalog with no expedition gives no targets; catalogs of
## MANY fields still place them all with the gaps held, saying how many went past the bound; eight
## of the largest planets (the seeds of the widest reach among LARGEST_SEEDS) placed for
## LARGEST_SYSTEMS epochs, saying how many fit inside the bound at their own size, how many shrank
## and how many went past it; another sector at the same epoch and count, on the open map, builds its
## planets anew. Last, SCANS scans of main.state's sector, five to seven fields each,
## opened on the system map: the whole-system framing holds every planet's reach inside the room
## under the header, the planets' sizes on screen logged, whole and the smallest selected; rendered,
## each is shot (`scan-<n>-<count>`) and the pass runs again on a 20:9 window (`wide-scan-…`). main.state's sector is
## put back as it was.

const SEEDS := 500
const EPOCHS := 20
## The fixed counts of the made catalogs' spread, past the real data's five to seven.
const FIXED := [4, 8]
## The field counts of the crowded catalogs: 12, then 48 and 72, past what the system inside
## SYSTEM_RADIUS holds.
const MANY := [12, 48, 72]
## The widest empty angle about the home planet must be under NARROW degrees in some systems and over
## WIDE in others, each in at least VARIED_SHARE of them.
const NARROW := 90.0
const WIDE := 150.0
const VARIED_SHARE := 0.05
## The seeds searched for the widest planets, and the epochs eight of them are placed for.
const LARGEST_SEEDS := 20000
const LARGEST_SYSTEMS := 200
## The scans opened on the map; the pixels a planet's reach may stray past the room; a 20:9 window.
const SCANS := 12
const WIDE_WINDOW := Vector2i(1600, 720)
const ROOM_SLACK := 1.0
## Floating point slack on the bounds.
const EPSILON := 0.0001


func run(main: MainScript) -> void:
	leave_online(main)
	var catalog: Catalog = main.catalog
	var state: BaseState = main.state
	check(RaidTargets.STRETCH == 1.4, "the plane's stretch is 1.4 (%s): a change to it is deliberate" % RaidTargets.STRETCH)
	await _check_cards(main, catalog, state)
	var copy := BaseState.from_dict(catalog, state.to_dict())
	_check_spread(catalog, copy, SEEDS, EPOCHS, [5, 6, 7], true)
	for count: int in FIXED:
		var fixed := _fixed_catalog(count)
		_check_spread(fixed, BaseState.from_dict(fixed, state.to_dict()), 100, 10, [count], false)
	_check_empty()
	for count: int in MANY:
		_check_crowded(count)
	_check_largest()
	await _check_other_sector(main, catalog, state)
	await _check_scans(main, catalog, state)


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


## The spread over `seeds` sector seeds at `epochs` epochs each, every count of `expected` among
## them; the silhouettes judged when `judge`.
func _check_spread(catalog: Catalog, state: BaseState, seeds: int, epochs: int, expected: Array,
		judge: bool) -> void:
	var systems := 0
	var failures := 0
	var worst_gap := INF
	var box := Rect2()
	var counts: Dictionary[int, int] = {}
	var placed := 0
	var spent := 0
	var names: Dictionary[String, bool] = {}
	var renamed := 0
	var shrunk := 0
	var strayed := 0
	var widest := PackedFloat32Array()
	var distance_sums: Dictionary[String, float] = {}
	var band_counts: Dictionary[String, int] = {}
	for seed_index: int in seeds:
		state.sector.sector_seed = Sector.mix(Sector.SEED_SALT, 1798000000 + seed_index * 7919)
		for epoch: int in epochs:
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
				if target.kind != RaidTarget.OUTPOST or target.index != i or target.id != "o:%d:%d:%d" % [state.sector.sector_seed, epoch, i]:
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
				var span: Vector2 = RaidTargets.DISTANCES[target.band]
				var distance := Vector2(target.place.x / RaidTargets.STRETCH, target.place.y).length()
				distance_sums[target.band] = distance_sums.get(target.band, 0.0) + distance
				band_counts[target.band] = band_counts.get(target.band, 0) + 1
				if distance < span.x - EPSILON or distance > span.y + EPSILON:
					strayed += 1
				if target.radius != PlanetModels.target_radius(target.seed):
					shrunk += 1
					if target.radius != PlanetModels.TARGET_SIZES.x:
						problems.append("%s radius %.3f" % [target.id, target.radius])
				var reach := PlanetModels.target_reach(target.seed, target.radius)
				if distance + reach > RaidTargets.SYSTEM_RADIUS + EPSILON:
					problems.append("%s reaches %.3f from home before the stretch" % [target.id, distance + reach])
				var edge := Rect2(target.place - Vector2.ONE * reach, Vector2.ONE * 2.0 * reach)
				box = edge if box.size == Vector2.ZERO else box.merge(edge)
			var gap := _worst_gap(targets)
			worst_gap = minf(worst_gap, gap)
			if gap < RaidTargets.GAP - EPSILON:
				problems.append("a gap of %.3f" % gap)
			widest.append(rad_to_deg(_widest_angle(targets)))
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
	var all_counts := counts.size() == expected.size()
	for count: int in expected:
		all_counts = all_counts and counts.get(count, 0) > 0
	check(systems == seeds * epochs and all_counts, "%d systems, of %s fields: %s" % [systems, expected, counts])
	check(failures == 0, "%d systems of %s fields placed apart, inside the bound, repeatable and new each epoch (%d failed)"
		% [systems, expected, failures])
	say("placement over %d systems: worst gap %.3f (at least %.2f), bounding box %s to %s"
		% [systems, worst_gap, RaidTargets.GAP, box.position, box.end])
	var sorted := widest.duplicate()
	sorted.sort()
	var narrow := 0
	var wide := 0
	for angle: float in sorted:
		narrow += 1 if angle < NARROW else 0
		wide += 1 if angle > WIDE else 0
	if judge:
		check(narrow >= VARIED_SHARE * systems and wide >= VARIED_SHARE * systems,
			"the silhouettes vary: the widest empty angle under %.0f degrees in %d systems and over %.0f in %d of %d"
			% [NARROW, narrow, WIDE, wide, systems])
	say("%s fields, widest empty angle about the home planet: least %.0f, 10%% %.0f, median %.0f, 90%% %.0f, most %.0f degrees"
		% [expected, sorted[0], sorted[sorted.size() / 10], sorted[sorted.size() / 2], sorted[sorted.size() * 9 / 10],
		sorted[sorted.size() - 1]])
	var means := PackedStringArray()
	for band: String in band_counts:
		means.append("%s %.2f" % [band, distance_sums[band] / band_counts[band]])
	say("mean distance from home before the stretch: %s" % ", ".join(means))
	say("radii: %d of %d targets shrunk to the smallest size; %d placed outside their band's range by the search"
		% [shrunk, placed, strayed])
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


## A catalog of `count` fields an epoch: every one placed, the gaps held; how many went past the
## bound logged.
func _check_crowded(count: int) -> void:
	var catalog := _fixed_catalog(count)
	var state := BaseState.new(catalog)
	var worst := INF
	var out_of_bound := 0
	var shrunk := 0
	var furthest := 0.0
	var placed := 0
	for seed_index: int in 10:
		state.sector.sector_seed = Sector.mix(Sector.SEED_SALT, 1798000000 + seed_index * 104729)
		var targets := RaidTargets.of(catalog, state)
		placed += targets.size()
		worst = minf(worst, _worst_gap(targets))
		for target: RaidTarget in targets:
			var distance := Vector2(target.place.x / RaidTargets.STRETCH, target.place.y).length()
			var reach := PlanetModels.target_reach(target.seed, target.radius)
			furthest = maxf(furthest, distance + reach)
			if distance + reach > RaidTargets.SYSTEM_RADIUS + EPSILON:
				out_of_bound += 1
			if target.radius != PlanetModels.target_radius(target.seed):
				shrunk += 1
	check(catalog.expedition_max_fields() == count and placed == 10 * count and worst >= RaidTargets.GAP - EPSILON,
		"%d fields: all placed in 10 systems, the worst gap %.3f" % [count, worst])
	say("%d fields: %d of %d shrunk, %d past SYSTEM_RADIUS, the furthest reach %.2f before the stretch"
		% [count, shrunk, placed, out_of_bound, furthest])


## Eight of the widest planets (the seeds of the widest reach among LARGEST_SEEDS, two easy, three
## even, three hard) placed for LARGEST_SYSTEMS epochs: all placed with the gaps held; how many fit
## inside the bound at their own size, shrank, or went past it, logged.
func _check_largest() -> void:
	var seeds: Array[int] = []
	var reaches: Dictionary[int, float] = {}
	for seed_value: int in range(1, LARGEST_SEEDS + 1):
		reaches[seed_value] = PlanetModels.target_reach(seed_value, PlanetModels.target_radius(seed_value))
		seeds.append(seed_value)
	seeds.sort_custom(func(a: int, b: int) -> bool: return reaches[a] > reaches[b] or (reaches[a] == reaches[b] and a < b))
	seeds = seeds.slice(0, 8)
	var bands := ["easy", "easy", "even", "even", "even", "hard", "hard", "hard"]
	var worst := INF
	var inside := 0
	var shrunk := 0
	var past := 0
	for epoch: int in LARGEST_SYSTEMS:
		var targets: Array[RaidTarget] = []
		for k: int in 8:
			var target := RaidTarget.new()
			target.seed = seeds[k]
			target.band = bands[k]
			targets.append(target)
		RaidTargets.place_all(targets, 1798000000, epoch)
		worst = minf(worst, _worst_gap(targets))
		var bounded := true
		for target: RaidTarget in targets:
			var distance := Vector2(target.place.x / RaidTargets.STRETCH, target.place.y).length()
			if distance + PlanetModels.target_reach(target.seed, target.radius) > RaidTargets.SYSTEM_RADIUS + EPSILON:
				past += 1
				bounded = false
			if target.radius != PlanetModels.target_radius(target.seed):
				shrunk += 1
				bounded = false
		inside += 1 if bounded else 0
	check(worst >= RaidTargets.GAP - EPSILON, "eight of the widest planets placed %d times, the worst gap %.3f"
		% [LARGEST_SYSTEMS, worst])
	say("eight of the widest (reach %.2f to %.2f): %d of %d systems inside the bound at their own size; %d planets shrunk, %d past the bound"
		% [reaches[seeds[7]], reaches[seeds[0]], inside, LARGEST_SYSTEMS, shrunk, past])


## Another sector at the same epoch with the same count (Reset or Template base): the map, open,
## builds the planets anew, their seeds the new targets'; the sector is put back after.
func _check_other_sector(main: MainScript, catalog: Catalog, state: BaseState) -> void:
	var map: SystemMap = main.system_map
	map.instant = true
	var kept := state.sector.to_dict()
	var count := state.sector.field_count(catalog)
	var other := state.sector.sector_seed
	while other == state.sector.sector_seed or Sector.field_count_of(catalog, other, state.sector.epoch) != count:
		other = Sector.mix(Sector.SEED_SALT, other)
	main.open_system_map()
	while map.view().is_changing():
		await frames(1)
	var before := map.view().planets.duplicate()
	state.sector.sector_seed = other
	state.changed.emit()
	map.refresh(state)
	map.view().finish_change()
	while map.view().is_changing():
		await frames(1)
	await frames(2)
	var after := map.view().planets
	var anew := after.size() == count and before.size() == count
	for k: int in mini(after.size(), before.size()):
		anew = anew and after[k] != null and after[k] != before[k]
	var seeds := true
	for k: int in map.view().targets.size():
		seeds = seeds and map.view().targets[k].seed == state.sector.field_seed(k)
	check(anew and seeds, "another sector at epoch %d with %d fields builds its planets anew, its own seeds" % [
		state.sector.epoch, count])
	map.close()
	await frames(2)
	state.sector = Sector.from_dict(catalog, kept, state.now)
	state.changed.emit()
	await frames(1)


## SCANS scans of the game's sector, five to seven fields each (each count SCANS / 3 times), opened
## on the system map: the whole system's framing keeps every planet's reach in the room under the
## header, and the sizes on screen are logged (each target's body across at the whole framing, and the
## smallest selected, framed beside its sheet); shot when rendered, then, rendered, the same on a
## 20:9 window (WIDE_WINDOW). The sector is put back after.
func _check_scans(main: MainScript, catalog: Catalog, state: BaseState) -> void:
	var map: SystemMap = main.system_map
	map.instant = true
	var kept := state.sector.to_dict()
	var picks: Array[Vector2i] = []
	var seen: Dictionary[int, int] = {}
	var seed_value := Sector.mix(Sector.SEED_SALT, 1798123457)
	var epoch := 0
	while picks.size() < SCANS:
		var count := Sector.field_count_of(catalog, seed_value, epoch)
		if seen.get(count, 0) < SCANS / 3:
			seen[count] = seen.get(count, 0) + 1
			picks.append(Vector2i(epoch, count))
		epoch += 1
	var shapes: Array[Vector2i] = [main.get_window().size]
	if not harness.headless:
		shapes.append(WIDE_WINDOW)
	var window := main.get_window().size
	for shape: Vector2i in shapes:
		main.get_window().size = shape
		await frames(4)
		# What the map frames in, the viewport's own size (a headless window's says nothing).
		var seen_size := Vector2i(main.get_viewport().get_visible_rect().size)
		var strays := PackedStringArray()
		var smallest := INF
		var sum := 0.0
		var bodies := 0
		var selected := PackedFloat32Array()
		for n: int in picks.size():
			state.sector.sector_seed = seed_value
			state.sector.epoch = picks[n].x
			state.changed.emit()
			main.open_system_map()
			while map.view().is_changing():
				await frames(1)
			map.show_whole()
			await frames(3)
			var room := map.room(false).grow(ROOM_SLACK)
			check(map.planet_count() == picks[n].y + 1, "scan %d: %d targets and the home planet" % [n, picks[n].y])
			var least := 1
			var across := PackedStringArray()
			for k: int in map.planet_count():
				var reach := map.planet_reach(k)
				var disc := Rect2(map.planet_centre(k) - Vector2.ONE * reach, Vector2.ONE * 2.0 * reach)
				if not room.encloses(disc):
					strays.append("scan %d planet %d at %s" % [n, k, disc])
				if k > 0:
					var body := 2.0 * map.planet_radius(k)
					across.append("%.0f" % body)
					smallest = minf(smallest, body)
					sum += body
					bodies += 1
					if body < 2.0 * map.planet_radius(least):
						least = k
			say("%dx%d scan %d, %d targets: bodies %s px across at the whole framing, the home planet %.0f"
				% [seen_size.x, seen_size.y, n, picks[n].y, ", ".join(across), 2.0 * map.planet_radius(0)])
			if not harness.headless:
				# The labels' fades in done before the shot.
				await wait_seconds(main, 0.6)
			await screenshot("%sscan-%02d-%d" % ["" if shape == shapes[0] else "wide-", n, picks[n].y])
			map.select(least - 1)
			while map.view().camera.is_easing():
				await frames(1)
			await frames(3)
			selected.append(2.0 * map.planet_radius(least))
			map.deselect()
			map.close()
			await frames(2)
		check(strays.is_empty(), "%dx%d: %d scans framed whole, every planet's reach in the room: %s"
			% [seen_size.x, seen_size.y, picks.size(), strays])
		var sorted := selected.duplicate()
		sorted.sort()
		say("%dx%d: target bodies at the whole framing %.0f px across at the least, %.0f on average; the smallest selected %.0f to %.0f px"
			% [seen_size.x, seen_size.y, smallest, sum / bodies, sorted[0], sorted[sorted.size() - 1]])
	main.get_window().size = window
	await frames(4)
	var restored := Sector.from_dict(catalog, kept, state.now)
	state.sector = restored
	state.changed.emit()
	await frames(1)


## The real catalog with exactly `count` fields an epoch, dealt among its bands (one to `count` each).
func _fixed_catalog(count: int) -> Catalog:
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Catalog.RULES_PATH))
	var expedition: Dictionary = rules["expedition"]
	expedition["fields_min"] = count
	expedition["fields_max"] = count
	for band: Variant in expedition["bands"]:
		(band as Dictionary)["fields_min"] = 1
		(band as Dictionary)["fields_max"] = count
	var catalog := _catalog_from(rules)
	check(catalog.load_error == "", "a catalog of %d fields loads: '%s'" % [count, catalog.load_error])
	return catalog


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
