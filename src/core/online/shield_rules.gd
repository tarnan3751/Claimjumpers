class_name ShieldRules
extends RefCounted
## A player's shield (docs/reference/online-rules.md), over online.json's `shield`: while it lasts
## nobody can attack them. A shield is the unix time it ends (`shield_until`), over once `now`
## reaches it. Pure logic, like all of src/core.


## The shield, in seconds, that a defense earns by the attacker's stars; 0 without a star. Stars
## outside 0 to 3 count as the nearest.
static func shield_after(catalog: Catalog, stars: int) -> int:
	return int(catalog.online["shield"]["stars_seconds"][clampi(stars, 0, 3)])


## When a shield ends after its player begins an attack at `now`: attack_cost_seconds sooner, but
## not before `now`. One that is already over stays as it is.
static func after_attacking(catalog: Catalog, shield_until: int, now: int) -> int:
	if shield_until <= now:
		return shield_until
	return maxi(now, shield_until - int(catalog.online["shield"]["attack_cost_seconds"]))


## When a new player's shield ends.
static func new_player_until(catalog: Catalog, now: int) -> int:
	return now + int(catalog.online["shield"]["new_player_seconds"])
