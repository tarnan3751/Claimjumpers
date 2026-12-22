class_name RaidTargets
extends RefCounted
## The raid targets of a base (docs/reference/hud.md, **Raid targets**): the list the raid screen
## draws, which does not know where its entries come from. Today the one provider is the sector:
## a target per field, an outpost, in field-index order, from its summary (OutpostGenerator.summary,
## no layout). A pure static function of the catalog and the state, with no node access.
##
## Each target has its place in the planetary system, random per scan and the same for the same
## sector and epoch (place_all): its band sets how far it lies from the home planet's centre (RINGS,
## before the stretch), at an angle on the screen spread round the home planet, a slot of the circle
## each in an order shuffled per epoch with a jitter inside it, so six never bunch on one side; the
## plane is stretched STRETCH along x, the screen's width, so the system suits a landscape screen,
## and the angle is the one the stretched place shows. Planets are spaced by their reach, the
## circle their rings and moons stay inside (HOME_REACH, TARGET_REACH times the radius): every
## planet's reach lies at least GAP from every other's and from the home planet's.
##
## The draws are SeededRng's, never randf, so one build always gives the same system; the places
## themselves are floats (cos, sin, the gaps' lengths), not bit for bit the same on every platform.
## That is harmless, as a place is presentation and never saved: a server would send the places, or
## take the client's, rather than reproduce them.

## The home planet's radius, in world units, and its reach: how far its built ring and satellites
## go from its centre (the planet models use the same numbers).
const HOME_RADIUS := 1.2
const HOME_REACH := 1.92
## A target planet's reach, its rings and moons included, as a share of its radius.
const TARGET_REACH := 1.35
## No target's centre distance plus its reach lies beyond it, before the stretch; after it, every
## target's reach lies inside the ellipse of semi-axes STRETCH * SYSTEM_RADIUS along x and
## SYSTEM_RADIUS along y (|x| <= 13.58, |y| <= 9.7): the hard ring's outer edge with room past it
## for a target's reach of up to 2.75 world units. Only a sector too full for its rings goes past
## it (place_all).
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
## The plane's stretch along x, after the rings.
const STRETCH := 1.4
## The least room between two planets' reaches, the home planet's included.
const GAP := 0.25
## A target planet's radius, drawn between these.
const RADIUS_MIN := 0.55
const RADIUS_MAX := 0.95
## By band, how far a planet's centre lies from the home planet's, before the stretch; a band not
## listed (a player's, later) takes ANY_RING.
const RINGS := {"easy": Vector2(3.4, 4.6), "even": Vector2(4.7, 5.7), "hard": Vector2(5.8, 6.9)}
const ANY_RING := Vector2(3.4, 6.9)
## A slot's share of its angle the jitter keeps a planet in, either side kept clear.
const JITTER := Vector2(0.15, 0.85)
## The random draws a planet gets in its band's ring and slot before the search (place_all); the
## search's steps round the circle and across a ring; and how far apart the rings past the system's
## edge are, when nothing inside it is left.
const TRIES := 24
const SEARCH_ANGLES := 72
const SEARCH_STEPS := 6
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
	for index: int in catalog.expedition_field_count():
		var summary := OutpostGenerator.summary(catalog, sector, index)
		var target := RaidTarget.new()
		target.id = "o:%d:%d" % [sector.epoch, index]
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


## Sets every target's place and radius, in list order, from the sector's seed and the epoch: the
## same inputs always give the same system, and another epoch another. Target i draws from its own
## stream (seed, epoch, i): its radius, then up to TRIES places in its band's ring and its slot of
## the circle (the slots shuffled by the system's stream, at an angle the system's stream turns);
## the first whose gaps hold to the planets placed before it is kept. With none, a search: the ring
## in SEARCH_STEPS distances by SEARCH_ANGLES angles from its slot round, then the whole of
## ANY_RING, then both again at RADIUS_MIN; then rings OVERFLOW_STEP apart past ANY_RING's edge,
## until one has room, so placing always ends. Measured (the raid_targets scenario): six fields
## always land in their band's ring; twelve keep their rings; at 48 more than half leave them,
## and at 72 some go past SYSTEM_RADIUS.
static func place_all(targets: Array[RaidTarget], sector_seed: int, epoch: int) -> void:
	var count := targets.size()
	if count == 0:
		return
	var system_seed := Sector.mix(Sector.mix(PLACE_SALT, sector_seed), epoch)
	var system := SeededRng.new(system_seed)
	var turn := _unit(system) * TAU
	var slots := PackedInt32Array()
	for i: int in count:
		slots.append(i)
	for i: int in range(count - 1, 0, -1):
		var j := system.range_int(0, i)
		var swap := slots[i]
		slots[i] = slots[j]
		slots[j] = swap
	var slot_angle := TAU / count
	for i: int in count:
		var target := targets[i]
		var rng := SeededRng.new(Sector.mix(system_seed, i))
		var ring: Vector2 = RINGS.get(target.band, ANY_RING)
		var start := turn + slots[i] * slot_angle
		target.radius = lerpf(RADIUS_MIN, RADIUS_MAX, _unit(rng))
		var placed := false
		for attempt: int in TRIES:
			var distance := lerpf(ring.x, ring.y, _unit(rng))
			var angle := start + lerpf(JITTER.x, JITTER.y, _unit(rng)) * slot_angle
			target.place = _at(distance, angle)
			if _fits(targets, i):
				placed = true
				break
		if not placed:
			placed = _search(targets, i, ring, start) or _search(targets, i, ANY_RING, start)
		if not placed:
			target.radius = RADIUS_MIN
			placed = _search(targets, i, ring, start) or _search(targets, i, ANY_RING, start)
		var beyond := ANY_RING.y
		while not placed:
			beyond += OVERFLOW_STEP
			placed = _search(targets, i, Vector2(beyond, beyond), start)


## The first place across `ring` (SEARCH_STEPS distances, its inner edge first) and round the
## circle (SEARCH_ANGLES angles from `start`) where target i's gaps hold; false, the place left as
## it was, for none.
static func _search(targets: Array[RaidTarget], i: int, ring: Vector2, start: float) -> bool:
	var target := targets[i]
	var before := target.place
	for step: int in SEARCH_STEPS:
		var distance := lerpf(ring.x, ring.y, float(step) / (SEARCH_STEPS - 1))
		for k: int in SEARCH_ANGLES:
			target.place = _at(distance, start + TAU * k / SEARCH_ANGLES)
			if _fits(targets, i):
				return true
	target.place = before
	return false


## A place on the stretched plane at `angle` from the home planet as the screen shows it,
## `distance` from the home planet's centre before the stretch.
static func _at(distance: float, angle: float) -> Vector2:
	var along := Vector2(cos(angle) / STRETCH, sin(angle)).normalized() * distance
	return Vector2(along.x * STRETCH, along.y)


## Whether target i's reach lies at least GAP from the home planet's and from every target's
## before it in the list.
static func _fits(targets: Array[RaidTarget], i: int) -> bool:
	var target := targets[i]
	var reach := target.radius * TARGET_REACH
	if target.place.length() - HOME_REACH - reach < GAP:
		return false
	for j: int in i:
		var other := targets[j]
		if target.place.distance_to(other.place) - reach - other.radius * TARGET_REACH < GAP:
			return false
	return true


## A draw in [0, 1).
static func _unit(rng: SeededRng) -> float:
	return float(rng.next_u32()) / 4294967296.0
