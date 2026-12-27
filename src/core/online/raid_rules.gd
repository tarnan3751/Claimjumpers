class_name RaidRules
extends RefCounted
## The raids of simulated players on a player who is away (docs/reference/online-rules.md, **Raids by
## simulated players**), over online.json's `raids`: when each falls. Pure logic, like all of src/core.
##
## A player's time away is an `away` object: {"user_id", "from": when they were last seen, "to": when they
## were seen again, "fought": the raids fought so far, "ended_at": when the last of them ended, 0 for
## none}. It is made as they come back (absence) and gone once its raids are fought. Everything about a
## raid follows from it, the player's guard and base and a seed, so working the same raid out twice
## gives the same one.

## No raid (falls_at).
const NEVER := -1
## Mixed with a raid's seed for its time.
const TIME_SALT := 0x71E4A9D3


## The time away of the player `guard` belongs to, seen again at `now`; {} when it is too short for any
## raid.
static func absence(catalog: Catalog, guard: Dictionary, now: int) -> Dictionary:
	var from := int(guard["last_seen"])
	if now - from < int(catalog.online["raids"]["wait_seconds"]) + catalog.battle_seconds:
		return {}
	return {"user_id": guard["user_id"], "from": from, "to": now, "fought": 0, "ended_at": 0}


## When the next raid of `away` begins, NEVER for no more: wait_seconds after the player was last seen or
## the last raid ended, once no shield stands, and up to spread_seconds later, drawn from `seed_value`; not
## before `stands_at`, the time the stored base is at, since what has happened to it stays. There is none
## past per_absence, none that could not be over before the player is back, and none while an attack on
## them is open, whose battle was frozen before it.
static func falls_at(catalog: Catalog, away: Dictionary, guard: Dictionary, stands_at: int, seed_value: int) -> int:
	var rules: Dictionary = catalog.online["raids"]
	var to := int(away["to"])
	var lock: Dictionary = guard["lock"]
	if int(away["fought"]) >= int(rules["per_absence"]) or not lock.is_empty() and int(lock["until"]) > to:
		return NEVER
	var after := maxi(int(away["from"]), int(away["ended_at"])) + int(rules["wait_seconds"])
	var rng := SeededRng.new(Sector.mix(TIME_SALT, seed_value))
	var at := maxi(maxi(after, int(guard["shield_until"])), stands_at) + rng.range_int(0, int(rules["spread_seconds"]))
	return at if at + catalog.battle_seconds <= to else NEVER
