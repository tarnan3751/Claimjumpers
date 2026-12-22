class_name Sector
extends RefCounted
## A base's sector (docs/reference/expeditions.md): the fields an expedition can raid. Pure logic,
## like all of src/core: no clock, integers only.
##
## The fields are derived, never stored: how many an epoch has and the band of each (band_of: the
## bands of rules.expedition in order, easy first) come from the seed and the epoch, and field
## `index` of `epoch` is laid out by OutpostGenerator from field_seed(index), with its band, against the player's
## Command Center level and storage capacity as they were at the epoch's scan (`cc`, `capacity`),
## so a field stays the same however the base grows until the next scan, and the server can lay it
## out again from the save. A field is raided once an epoch: a raid with a star clears it. A scan
## starts the next epoch: new fields, none cleared.

## Mixed with the base's creation time into its sector seed, and with each field's inputs.
const SEED_SALT := 0x5EC7012D
const FIELD_SALT := 0x0F1E1D50
## Mixed with the sector seed and the epoch into an epoch's field count, and with the sector seed,
## a dealt field's place and the epoch into the band it goes to (_hash).
const TOTAL_SALT := 0x070C0A75
const DEAL_SALT := 0x5C0A7C47

var sector_seed: int = 0
## The scans so far; 0 before the first, which is free of the cooldown.
var epoch: int = 0
## The field indices cleared this epoch, sorted.
var cleared: PackedInt32Array = PackedInt32Array()
## Unix time of the last scan; meaningful once epoch > 0.
var last_scan: int = 0
## The player's Command Center level and storage capacity at the epoch's scan.
var cc: int = 1
var capacity: Dictionary[String, int] = {}

const _NONE := {}


## The sector seed of a base created (or first loaded with no sector) at unix time `time`.
static func seed_from_time(time: int) -> int:
	return mix(SEED_SALT, time)


## One 32-bit FNV-1a step per half of `value`: the arithmetic of BattleSim's hash, so every
## device gives the same seeds.
static func mix(h: int, value: int) -> int:
	h = ((h ^ (value & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
	return ((h ^ ((value >> 32) & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF


## The seed of one field: the outpost generator's and its battle's.
static func field_seed_of(sector_seed_value: int, epoch_value: int, index: int) -> int:
	return mix(mix(mix(FIELD_SALT, sector_seed_value), epoch_value), index)


func field_seed(index: int) -> int:
	return field_seed_of(sector_seed, epoch, index)


## How many fields an epoch has: rules.expedition's fields_min plus a hash of the seed and the epoch
## modulo the range's width; 0 without rules.expedition. Integers only, so the same inputs give the
## same count on every device, and no SeededRng stream or field seed moves.
static func field_count_of(catalog: Catalog, sector_seed_value: int, epoch_value: int) -> int:
	var rules := catalog.expedition
	if rules.is_empty():
		return 0
	var least: int = rules["fields_min"]
	return least + _hash(TOTAL_SALT, sector_seed_value, 0, epoch_value) % (int(rules["fields_max"]) - least + 1)


## Each band's count of fields in an epoch, in band order: every band starts at its fields_min, and
## the rest of field_count_of's total is dealt one field at a time, the k-th to the band a hash of
## (seed, k, epoch) picks among those still under their fields_max, in band order. The catalog
## makes sure the minima never pass the total and the maxima always hold it, so every field finds a
## band. A new array each call.
static func band_counts_of(catalog: Catalog, sector_seed_value: int, epoch_value: int) -> PackedInt32Array:
	var bands := catalog.expedition_bands()
	var counts := PackedInt32Array()
	var left := field_count_of(catalog, sector_seed_value, epoch_value)
	for band: Dictionary in bands:
		counts.append(int(band["fields_min"]))
		left -= int(band["fields_min"])
	var room := PackedInt32Array()
	for k: int in left:
		room.clear()
		for b: int in bands.size():
			if counts[b] < int((bands[b] as Dictionary)["fields_max"]):
				room.append(b)
		counts[room[_hash(DEAL_SALT, sector_seed_value, k, epoch_value) % room.size()]] += 1
	return counts


## How many fields band `band_index` (its place in catalog.expedition_bands()) has in an epoch.
static func band_fields_of(catalog: Catalog, sector_seed_value: int, epoch_value: int, band_index: int) -> int:
	return band_counts_of(catalog, sector_seed_value, epoch_value)[band_index]


## The band of field `index` of an epoch (the bands cover its fields in order); the shared empty
## Dictionary for an index that is not one of its fields.
static func band_of(catalog: Catalog, sector_seed_value: int, epoch_value: int, index: int) -> Dictionary:
	if index < 0:
		return _NONE
	var bands := catalog.expedition_bands()
	var counts := band_counts_of(catalog, sector_seed_value, epoch_value)
	var first := 0
	for b: int in bands.size():
		first += counts[b]
		if index < first:
			return bands[b]
	return _NONE


func field_count(catalog: Catalog) -> int:
	return field_count_of(catalog, sector_seed, epoch)


func band(catalog: Catalog, index: int) -> Dictionary:
	return band_of(catalog, sector_seed, epoch, index)


## The high 16 bits of the FNV-1a mix of `salt`, the seed, `index` and the epoch, then `salt` once
## more. Three things in it are load-bearing, each found by simulating the rule over 120,000 epochs.
## FNV-1a's low k bits depend only on its inputs' low k bits, so only the high bits are used: with
## the low ones, an even three-way deal never came out 2/2/2 and a two-way pick flipped every epoch.
## The high bits after the last input still lean on it (one epoch's pick agreed with the next's 62%
## of the time, not 50%), so the salt is mixed in once more. And the index goes in before the epoch:
## after it, the k-th and the next pick of one epoch leaned together and the deal's mixes strayed up
## to 12% from their odds; before it, within 2.4%, as an ideal deal.
static func _hash(salt: int, sector_seed_value: int, index: int, epoch_value: int) -> int:
	return mix(mix(mix(mix(salt, sector_seed_value), index), epoch_value), salt) >> 16


func is_cleared(index: int) -> bool:
	return cleared.has(index)


## Marks a field cleared, keeping the list sorted.
func clear_field(index: int) -> void:
	if cleared.has(index):
		return
	cleared.append(index)
	cleared.sort()


## Records the base the epoch's fields are laid out against.
func snapshot(cc_level: int, capacities: Dictionary[String, int]) -> void:
	cc = cc_level
	capacity = capacities.duplicate()


func to_dict() -> Dictionary:
	var cleared_list := []
	for index: int in cleared:
		cleared_list.append(index)
	var capacity_data := {}
	for res: String in capacity:
		capacity_data[res] = capacity[res]
	return {"seed": sector_seed, "epoch": epoch, "cleared": cleared_list, "last_scan": last_scan,
		"cc": cc, "capacity": capacity_data}


## A sector from to_dict() output (JSON-parsed numbers included), cleaned against the catalog and
## the base's `now`: the level clamped into the Command Center's, cleared entries kept only when
## they are whole field indices, once each and sorted, capacity only for the catalog's resources
## (0 when missing), and the last scan no later than `now`, so a clock set back costs at most one
## cooldown.
static func from_dict(catalog: Catalog, data: Dictionary, now: int) -> Sector:
	var sector := Sector.new()
	sector.sector_seed = int(data.get("seed", 0))
	sector.epoch = maxi(0, int(data.get("epoch", 0)))
	sector.last_scan = mini(int(data.get("last_scan", 0)), now)
	sector.cc = clampi(int(data.get("cc", 1)), 1, maxi(1, catalog.max_cc_level()))
	var cleared_data: Variant = data.get("cleared", [])
	if typeof(cleared_data) == TYPE_ARRAY:
		var count := sector.field_count(catalog)
		for value: Variant in cleared_data:
			var index := BattleMath.whole(value)
			if index >= 0 and index < count:
				sector.clear_field(index)
	var capacity_data: Variant = data.get("capacity", {})
	var capacity_dict: Dictionary = capacity_data if typeof(capacity_data) == TYPE_DICTIONARY else {}
	for res: String in catalog.resources:
		sector.capacity[res] = maxi(0, int(capacity_dict.get(res, 0)))
	return sector
