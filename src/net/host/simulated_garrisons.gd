class_name SimulatedGarrisons
extends RefCounted
## The reinforcements that defend a simulated player's base (docs/reference/online.md, **The simulated world**), so a player
## who attacks one meets what they may meet at anybody's. A simulated player holds none: these are worked out as an attack on
## them begins, and as a war freezes their base, from their id and the time alone. So the same are met whenever it is
## asked in one slot of time. Nothing of them is in their own stored base, brought to a raid or taken from anybody; a
## frozen base (`war_base`) has them, as it has those of any player.

## They hold the same all through a slot of time, and some in so many of a hundred slots.
const SLOT_SECONDS := 28800
const HELD_PCT := 50
## How much of their Beacon's room they fill, in percent.
const ROOM_PCT := [40, 100]
const SALT := 0x4E9A13D7

var _catalog: Catalog


func _init(catalog: Catalog) -> void:
	_catalog = catalog


## What the simulated player whose card this is holds in their stored `base` at `at`, as a base's save says it:
## {"reinforcements", "unit_levels"} (units_of). {} for nothing, for a player in no alliance or without a Beacon, and for
## anybody else.
func garrison_of(card: Dictionary, base: Dictionary, at: int) -> Dictionary:
	if not SimulatedWorld.is_simulated(card) or not card.has("alliance"):
		return {}
	var id_seed := Sector.mix(SALT, (card["user_id"] as String).md5_text().left(8).hex_to_int())
	var rng := SeededRng.new(Sector.mix(id_seed, at / SLOT_SECONDS))
	if rng.range_int(0, 99) >= HELD_PCT:
		return {}
	var room := DonationRules.capacity(BaseState.from_dict(_catalog, base)) * rng.range_int(ROOM_PCT[0], ROOM_PCT[1]) / 100
	return units_of(_catalog, int(card["cc"]), room, rng.range_int(0, 1 << 30))


## Reinforcements for `room` of housing, as a base's save says them, of the kinds and at the levels a raider of Command
## Center `cc` brings (RaidRules.army_of), without those that never leave the Beacon to defend it; {} when none fits.
static func units_of(catalog: Catalog, cc: int, room: int, seed_value: int) -> Dictionary:
	var levels: Dictionary = RaidRules.army_of(catalog, cc, seed_value)["unit_levels"]
	for unit: String in levels.keys():
		if catalog.unit_self_destructs(unit):
			levels.erase(unit)
	var units := RaidRules.filled(catalog, room, levels.keys())
	for unit: String in levels:
		if units[unit] == 0:
			units.erase(unit)
	return {"reinforcements": units, "unit_levels": levels} if not units.is_empty() else {}
