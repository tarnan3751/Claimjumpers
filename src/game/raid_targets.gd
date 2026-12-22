class_name RaidTargets
extends RefCounted
## The raid targets of a base (docs/reference/hud.md, **Raid targets**): the list the raid screen
## draws, which does not know where its entries come from. Today the one provider is the sector:
## a target per field, an outpost, in field-index order, from its summary (OutpostGenerator.summary,
## no layout). A pure static function of the catalog and the state, with no node access.
##
## Each target has its place in the planetary system, random per scan and the same for the same
## sector and epoch (place_all), scattered freely: an angle anywhere round the home planet and a
## distance from a wide range its band pulls on only softly (DISTANCES, before the stretch: easy
## tends nearer, hard further, the ranges overlapping), so a system may be lopsided, pair planets
## or leave a wide gap, and no two scans share a silhouette; the plane is stretched STRETCH along x,
## the screen's width, so the system suits a landscape screen, and the angle is the one the
## stretched place shows. A target's radius is its planet's
## (PlanetModels.target_radius, from its seed). Planets are spaced by their reach, the circle their
## rings and moons stay inside (HOME_REACH, PlanetModels.target_reach): every planet's reach lies at
## least GAP from every other's and from the home planet's.
##
## The draws are SeededRng's, never randf, so one build always gives the same system; the places
## themselves are floats (cos, sin, the gaps' lengths), not bit for bit the same on every platform.
## That is harmless, as a place is presentation and never saved: a server would send the places, or
## take the client's, rather than reproduce them.

## The home planet's radius, in world units, and its reach: how far its built ring and satellites
## go from its centre (the planet models use the same numbers).
const HOME_RADIUS := 1.2
const HOME_REACH := 1.92
## No target's centre distance plus its reach lies beyond it, before the stretch; after it, every
## target's reach lies inside the ellipse of semi-axes STRETCH * SYSTEM_RADIUS along x and
## SYSTEM_RADIUS along y (|x| <= 13.58, |y| <= 9.7). Only a sector too full for it goes past it,
## once its planets have shrunk to the smallest size (place_all).
const SYSTEM_RADIUS := 9.7
## Every outpost's owner, as the cards have always shown it.
const OUTPOST_OWNER := "Rival colony"
## A colony's name, two parts drawn from its field's seed (colony_name): a first and a second, 400
## names in all, in the frontier's bright tone, made up.
const NAME_FIRST := ["Brisk", "Cobalt", "Dusty", "Ember", "Fizz", "Gusty", "Hatch", "Jubal", "Krag", "Lumen",
	"Marrow", "Nova", "Pike", "Quill", "Rook", "Sable", "Tango", "Vesper", "Wick", "Zephyr"]
const NAME_SECOND := ["Ridge", "Gulch", "Reach", "Bluff", "Hollow", "Crater", "Mesa", "Spur", "Basin", "Crag",
	"Drift", "Flats", "Gap", "Hold", "Landing", "Point", "Rest", "Station", "Haven", "Rise"]
const NAME_SALT := 0x0C010E5
## The plane's stretch along x.
const STRETCH := 1.4
## The least room between two planets' reaches, the home planet's included.
const GAP := 0.25
## By band, the range a planet's centre distance from the home planet's is drawn from, before the
## stretch (its far end held to what keeps its reach inside SYSTEM_RADIUS); a band not listed (a
## player's, later) takes ANY_DISTANCE. They overlap widely: near or far hints at the band, no more.
const DISTANCES := {"easy": Vector2(3.0, 6.0), "even": Vector2(3.4, 6.8), "hard": Vector2(4.2, 7.6)}
const ANY_DISTANCE := Vector2(3.0, 7.6)
## The random draws a planet gets before the search (place_all); the search's steps round the
## circle and across a range; and how far apart the rings past the system's edge are, when nothing
## inside it is left.
const TRIES := 40
const SEARCH_ANGLES := 72
const SEARCH_STEPS := 8
const OVERFLOW_STEP := 1.0
## Mixed with the sector's seed, the epoch and a target's place in the list into its stream.
const PLACE_SALT := 0x51A7E75


## The targets of `state`'s sector, a fresh list each call: an outpost per field, in field-index
## order, each named (colony_name, a name another target of the list already has stepped on to the
## next free one) and placed (place_all); none for a catalog with no expedition.
static func of(catalog: Catalog, state: BaseState) -> Array[RaidTarget]:
	var targets: Array[RaidTarget] = []
	var sector := state.sector
	var names: Dictionary[String, bool] = {}
	for index: int in sector.field_count(catalog):
		var summary := OutpostGenerator.summary(catalog, sector, index)
		var target := RaidTarget.new()
		target.id = "o:%d:%d:%d" % [sector.sector_seed, sector.epoch, index]
		target.kind = RaidTarget.OUTPOST
		target.index = index
		target.owner = OUTPOST_OWNER
		target.band = str(summary["band"])
		target.cc = int(summary["cc"])
		var loot: Dictionary = summary["loot"]
		for res: String in loot:
			target.loot[res] = int(loot[res])
		target.seed = int(summary["seed"])
		var shift := 0
		target.name = colony_name(target.seed)
		while names.has(target.name) and shift < NAME_FIRST.size() * NAME_SECOND.size():
			shift += 1
			target.name = colony_name(target.seed, shift)
		names[target.name] = true
		target.cleared = sector.is_cleared(index)
		targets.append(target)
	place_all(targets, sector.sector_seed, sector.epoch)
	return targets


## A colony's name from its field's seed, a pure function: one of the NAME_FIRST by NAME_SECOND
## names drawn from the seed, or, `shift` on, the name that many after it in their order (the last
## wrapping to the first).
static func colony_name(seed_value: int, shift: int = 0) -> String:
	var rng := SeededRng.new(Sector.mix(NAME_SALT, seed_value))
	var count := NAME_FIRST.size() * NAME_SECOND.size()
	var pick := (rng.range_int(0, count - 1) + shift) % count
	return "%s %s" % [NAME_FIRST[pick / NAME_SECOND.size()], NAME_SECOND[pick % NAME_SECOND.size()]]


## Sets every target's place and radius from the sector's seed and the epoch: the same inputs
## always give the same system, and another epoch another. Each target's radius is its planet's
## (PlanetModels.target_radius) and its reach its planet's (PlanetModels.target_reach); the targets
## are placed widest reach first (ties by list order), so the big ones find room before the small
## fill in. Target i draws from its own stream (seed, epoch, i): up to TRIES places, an angle
## anywhere and a distance in its band's range, the first kept whose reach holds GAP from the home
## planet's and every placed planet's and stays inside SYSTEM_RADIUS (_fits). With none, a search:
## its range in SEARCH_STEPS distances by SEARCH_ANGLES angles from a drawn angle round, then the
## whole of ANY_DISTANCE, then both again at the smallest size (PlanetModels.TARGET_SIZES.x); then
## rings OVERFLOW_STEP apart past ANY_DISTANCE's far end with the bound let go, until one has room,
## so placing always ends (the camera frames the planets where they are). Measured (the raid_targets
## scenario): four to eight fields, and twelve, always fit inside the bound at their own size.
static func place_all(targets: Array[RaidTarget], sector_seed: int, epoch: int) -> void:
	var count := targets.size()
	if count == 0:
		return
	var system_seed := Sector.mix(Sector.mix(PLACE_SALT, sector_seed), epoch)
	var reaches := PackedFloat32Array()
	var order: Array[int] = []
	for i: int in count:
		var target := targets[i]
		target.radius = PlanetModels.target_radius(target.seed)
		reaches.append(PlanetModels.target_reach(target.seed, target.radius))
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return reaches[a] > reaches[b] or (reaches[a] == reaches[b] and a < b))
	var placed := PackedByteArray()
	placed.resize(count)
	for i: int in order:
		var target := targets[i]
		var rng := SeededRng.new(Sector.mix(system_seed, i))
		var span: Vector2 = DISTANCES.get(target.band, ANY_DISTANCE)
		var start := _unit(rng) * TAU
		var fits := false
		for attempt: int in TRIES:
			var far := maxf(span.x, minf(span.y, SYSTEM_RADIUS - reaches[i]))
			target.place = _at(lerpf(span.x, far, _unit(rng)), _unit(rng) * TAU)
			if _fits(targets, reaches, placed, i, true):
				fits = true
				break
		if not fits:
			fits = _search(targets, reaches, placed, i, span, start, true) \
				or _search(targets, reaches, placed, i, ANY_DISTANCE, start, true)
		if not fits:
			target.radius = PlanetModels.TARGET_SIZES.x
			reaches[i] = PlanetModels.target_reach(target.seed, target.radius)
			fits = _search(targets, reaches, placed, i, span, start, true) \
				or _search(targets, reaches, placed, i, ANY_DISTANCE, start, true)
		var beyond := ANY_DISTANCE.y
		while not fits:
			beyond += OVERFLOW_STEP
			fits = _search(targets, reaches, placed, i, Vector2(beyond, beyond), start, false)
		placed[i] = 1


## The first place across `span` (SEARCH_STEPS distances, its near end first) and round the circle
## (SEARCH_ANGLES angles from `start`) where target i fits (_fits, `bounded` as given); false, the
## place left as it was, for none.
static func _search(targets: Array[RaidTarget], reaches: PackedFloat32Array, placed: PackedByteArray, i: int,
		span: Vector2, start: float, bounded: bool) -> bool:
	var target := targets[i]
	var before := target.place
	for step: int in SEARCH_STEPS:
		var distance := lerpf(span.x, span.y, float(step) / (SEARCH_STEPS - 1))
		for k: int in SEARCH_ANGLES:
			target.place = _at(distance, start + TAU * k / SEARCH_ANGLES)
			if _fits(targets, reaches, placed, i, bounded):
				return true
	target.place = before
	return false


## A place on the stretched plane at `angle` from the home planet as the screen shows it,
## `distance` from the home planet's centre before the stretch.
static func _at(distance: float, angle: float) -> Vector2:
	var along := Vector2(cos(angle) / STRETCH, sin(angle)).normalized() * distance
	return Vector2(along.x * STRETCH, along.y)


## Whether target i's reach (reaches[i]) lies at least GAP from the home planet's and from every
## placed target's, and, `bounded`, its centre distance before the stretch plus its reach within
## SYSTEM_RADIUS, so the reach lies inside the system's ellipse after it.
static func _fits(targets: Array[RaidTarget], reaches: PackedFloat32Array, placed: PackedByteArray, i: int,
		bounded: bool) -> bool:
	var target := targets[i]
	var reach := reaches[i]
	if bounded and Vector2(target.place.x / STRETCH, target.place.y).length() + reach > SYSTEM_RADIUS:
		return false
	if target.place.length() - HOME_REACH - reach < GAP:
		return false
	for j: int in targets.size():
		if placed[j] == 1 and target.place.distance_to(targets[j].place) - reach - reaches[j] < GAP:
			return false
	return true


## A draw in [0, 1).
static func _unit(rng: SeededRng) -> float:
	return float(rng.next_u32()) / 4294967296.0
