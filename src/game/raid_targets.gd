class_name RaidTargets
extends RefCounted
## The raid targets of a base (docs/reference/hud.md, **Raid targets**): the list the raid screen
## draws, which does not know where its entries come from. The sector gives a target per field, an
## outpost, in field-index order, from its summary (OutpostGenerator.summary, no layout): of(), a pure
## static function of the catalog and the state, with no node access. merge() adds the players on
## offer after them, from their public cards, in the room the outposts leave.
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
## player's "") takes ANY_DISTANCE. They overlap widely: near or far hints at the band, no more.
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
## Players: the most shown at once, what the rules offer at a time (online.json's matchmaking `targets`)
## and what the scene's budget covers; a planet's radius and the one it falls back to where that finds
## no room; every player's owner line; what a player's target's id starts with; and what is mixed with a
## user id's hash into its seed.
const MAX_PLAYERS := 3
const PLAYER_RADII := Vector2(0.9, 0.6)
const PLAYER_OWNER := "Player"
const PLAYER_PREFIX := "p:"
const PLAYER_SALT := 0x0B5E77
## A player's hue is drawn from the arc starting at x and y long, which leaves out the home planet's
## violet with room either side.
const HUE_ARC := Vector2(0.87, 0.68)
## The most league points and the highest tier a card may say, far past what play gives (the tiers are
## few and a battle moves tens of points), and still drawn whole on a label and the sheet.
const MOST_POINTS := 999999
const MOST_TIER := 99
## The largest whole number a scouted base may hold: every one up to it is exact in JSON.
const MOST_WHOLE := (1 << 53) - 1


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


## `outposts` (of()'s, left exactly as they are) followed by a target for each player of `cards`
## (whole_cards). A player takes a place in the room the outposts and the players before them leave,
## by the same rules (_place), the draws from the user id alone, so one tends to the same part of the
## system whoever else is there; with none at either of PLAYER_RADII's sizes the player is left out,
## as nothing may stand past the system's edge or nearer than GAP. A player's hue is their user id's
## alone, the same in every scan and beside anyone. Their loot is empty: only a scout tells it.
static func merge(catalog: Catalog, outposts: Array[RaidTarget], cards: Variant) -> Array[RaidTarget]:
	var targets: Array[RaidTarget] = outposts.duplicate()
	var reaches := PackedFloat32Array()
	for outpost: RaidTarget in outposts:
		reaches.append(outpost.reach())
	var placed := PackedByteArray()
	placed.resize(outposts.size())
	placed.fill(1)
	for card: Dictionary in whole_cards(catalog, cards):
		var target := RaidTarget.new()
		var user_id: String = card["user_id"]
		target.id = player_id(user_id)
		target.kind = RaidTarget.PLAYER
		target.name = card["name"]
		target.owner = PLAYER_OWNER
		target.cc = card["cc"]
		target.points = card["points"]
		target.tier = card["tier"]
		target.seed = _player_seed(user_id)
		target.hue = player_hue(user_id)
		target.radius = PLAYER_RADII.x
		targets.append(target)
		reaches.append(target.reach())
		placed.append(0)
		var i := targets.size() - 1
		if not _place(targets, reaches, placed, i, target.seed, PLAYER_RADII.y):
			targets.remove_at(i)
			reaches.remove_at(i)
			placed.remove_at(i)
			continue
		placed[i] = 1
	return targets


## A player's target's id, and the user id in one.
static func player_id(user_id: String) -> String:
	return PLAYER_PREFIX + user_id


static func user_of(target_id: String) -> String:
	return target_id.trim_prefix(PLAYER_PREFIX)


## The hue (0 to 1) of the ground of `user_id`'s planet, on the system map and in a battle on it.
static func player_hue(user_id: String) -> float:
	return fposmod(HUE_ARC.x + _unit(SeededRng.new(Sector.mix(PLACE_SALT, _player_seed(user_id)))) * HUE_ARC.y, 1.0)


static func _player_seed(user_id: String) -> int:
	return Sector.mix(PLAYER_SALT, user_id.hash())


## The players of `cards`, which may be anything a network sent: each whole card (BaseSnapshot.card_of's
## shape: a user id, a name, a Command Center level the catalog has, up to MOST_POINTS points and a tier
## from 1 to MOST_TIER, whole numbers) copied with its numbers ints and its name on one line (one_line),
## in user id order, a user id once, at most MAX_PLAYERS of them, whatever order they came in. Anything
## else is skipped.
static func whole_cards(catalog: Catalog, cards: Variant) -> Array[Dictionary]:
	var whole: Array[Dictionary] = []
	if typeof(cards) != TYPE_ARRAY:
		return whole
	for entry: Variant in cards:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var card: Dictionary = entry
		if typeof(card.get("user_id")) != TYPE_STRING or typeof(card.get("name")) != TYPE_STRING:
			continue
		var kept := {"user_id": card["user_id"], "name": one_line(card["name"]), "cc": _whole(card.get("cc")),
			"points": _whole(card.get("points")), "tier": _whole(card.get("tier"))}
		if kept["user_id"] != "" and kept["name"] != "" and kept["cc"] >= 1 and kept["cc"] <= catalog.max_cc_level() \
				and kept["points"] >= 0 and kept["points"] <= MOST_POINTS and kept["tier"] >= 1 and kept["tier"] <= MOST_TIER:
			whole.append(kept)
	# Two cards of one player by their text, so which is kept does not depend on the order either.
	whole.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["user_id"] < b["user_id"] or (a["user_id"] == b["user_id"] and JSON.stringify(a) < JSON.stringify(b)))
	var offered: Array[Dictionary] = []
	for card: Dictionary in whole:
		if offered.size() < MAX_PLAYERS and (offered.is_empty() or offered[-1]["user_id"] != card["user_id"]):
			offered.append(card)
	return offered


## A scouted base, `defender`, which may be anything a network sent, copied in the sim's shape with its
## numbers ints: {"buildings": [{"id", "type", "level", "cell": [x, y]}, ...], "resources": {res: n}}.
## {} unless every building is one the catalog has, with an id and a level it reaches (0 while under
## its first construction), its cell on the field, and the resources are whole numbers; and unless
## something stands to be fought, a building built that is neither a wall nor a trap.
static func whole_defender(catalog: Catalog, defender: Variant) -> Dictionary:
	if typeof(defender) != TYPE_DICTIONARY:
		return {}
	var listed: Variant = (defender as Dictionary).get("buildings")
	var stored: Variant = (defender as Dictionary).get("resources")
	if typeof(listed) != TYPE_ARRAY or (listed as Array).is_empty() or typeof(stored) != TYPE_DICTIONARY:
		return {}
	var buildings := []
	var standing := false
	for entry: Variant in listed:
		if typeof(entry) != TYPE_DICTIONARY:
			return {}
		var building: Dictionary = entry
		var type: Variant = building.get("type")
		if typeof(type) != TYPE_STRING or not catalog.has_type(type):
			return {}
		var id := _whole(building.get("id"))
		var level := _whole(building.get("level"))
		var cell := BattleMath.cell_from(building.get("cell"))
		if id < 0 or level < 0 or level > catalog.max_level(type) \
				or not Rect2i(Vector2i.ZERO, catalog.grid_size).has_point(cell):
			return {}
		standing = standing or (level > 0 and not catalog.battle_class(type) in [Catalog.CLASS_WALL, Catalog.CLASS_TRAP])
		buildings.append({"id": id, "type": type, "level": level, "cell": [cell.x, cell.y]})
	if not standing:
		return {}
	var resources := {}
	for res: String in catalog.resources:
		resources[res] = _whole((stored as Dictionary).get(res, 0))
		if resources[res] < 0:
			return {}
	return {"buildings": buildings, "resources": resources}


## What a raid on `defender` (the sim's defender) can take: each resource's share of what is stored
## (Catalog.loot_pct) where some building standing holds or makes it, as BattleSim counts it; none of
## anything for a defender that is not whole (whole_defender).
static func loot_of(catalog: Catalog, defender: Variant) -> Dictionary[String, int]:
	var base := whole_defender(catalog, defender)
	var held: Dictionary[String, bool] = {}
	for entry: Dictionary in base.get("buildings", []):
		var type: String = entry["type"]
		var level: int = entry["level"]
		if level < 1 or catalog.battle_class(type) in [Catalog.CLASS_WALL, Catalog.CLASS_TRAP]:
			continue
		var stats := catalog.level_stats(type, level)
		for part: String in ["storage", "produces"]:
			for res: String in stats.get(part, {}):
				held[res] = true
	var loot: Dictionary[String, int] = {}
	for res: String in catalog.resources:
		loot[res] = int(base["resources"][res]) * catalog.loot_pct(res) / 100 if held.has(res) else 0
	return loot


## `value` as an int where it is a whole number from 0 to the largest JSON holds exactly; else -1.
static func _whole(value: Variant) -> int:
	var number := BattleMath.whole(value)
	return number if number <= MOST_WHOLE else -1


## `text` on one line: without its control characters (line breaks and tabs among them), the line and
## paragraph separators and the marks that turn the writing's direction, nor space at its ends.
static func one_line(text: String) -> String:
	var line := ""
	for i: int in text.length():
		var code := text.unicode_at(i)
		if code < 0x20 or (code >= 0x7F and code < 0xA0) or (code >= 0x2028 and code <= 0x202E) \
				or (code >= 0x2066 and code <= 0x2069):
			continue
		line += text[i]
	return line.strip_edges()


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
		reaches.append(target.reach())
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool: return reaches[a] > reaches[b] or (reaches[a] == reaches[b] and a < b))
	var placed := PackedByteArray()
	placed.resize(count)
	for i: int in order:
		var stream := Sector.mix(system_seed, i)
		var fits := _place(targets, reaches, placed, i, stream, PlanetModels.TARGET_SIZES.x)
		var beyond := ANY_DISTANCE.y
		while not fits:
			beyond += OVERFLOW_STEP
			fits = _search(targets, reaches, placed, i, Vector2(beyond, beyond), _start(SeededRng.new(stream)), false)
		placed[i] = 1


## Places target i inside the bound, from the stream seeded `stream`: the draws, then the search, its
## band's range and ANY_DISTANCE, then the search again with its radius (and reaches[i]) `smallest`;
## false for no room.
static func _place(targets: Array[RaidTarget], reaches: PackedFloat32Array, placed: PackedByteArray, i: int,
		stream: int, smallest: float) -> bool:
	var target := targets[i]
	var rng := SeededRng.new(stream)
	var span: Vector2 = DISTANCES.get(target.band, ANY_DISTANCE)
	var start := _start(rng)
	for attempt: int in TRIES:
		var far := maxf(span.x, minf(span.y, SYSTEM_RADIUS - reaches[i]))
		target.place = _at(lerpf(span.x, far, _unit(rng)), _unit(rng) * TAU)
		if _fits(targets, reaches, placed, i, true):
			return true
	if _search(targets, reaches, placed, i, span, start, true) \
			or _search(targets, reaches, placed, i, ANY_DISTANCE, start, true):
		return true
	target.radius = smallest
	reaches[i] = target.reach()
	return _search(targets, reaches, placed, i, span, start, true) \
		or _search(targets, reaches, placed, i, ANY_DISTANCE, start, true)


## The angle a stream's search starts from: its first draw.
static func _start(rng: SeededRng) -> float:
	return _unit(rng) * TAU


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
