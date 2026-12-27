class_name LeagueRules
extends RefCounted
## League points, tiers, the win bonus and the board (docs/reference/online-rules.md): integer tables and
## formulas over online.json's `league`. Pure logic, like all of src/core. Stars outside 0 to 3 count
## as the nearest.


## What the attacker's points change by for an attack with `stars`; the defender's change by the
## negative, so points only move between the two. A win (a star or more) is win_points plus the
## shift, scaled by stars_pct; a defeat costs loss_points less the shift. The shift is one point
## per gap_per_point the defender stands above the attacker, negative below, rounded towards 0, up
## to max_shift either way. Neither side falls below 0, so no more moves than the loser has. Points
## are only added and subtracted; the one product is of three small numbers from the data file.
static func points_for(catalog: Catalog, attacker_points: int, defender_points: int, stars: int) -> int:
	var rules: Dictionary = catalog.online["league"]
	var most: int = rules["max_shift"]
	var shift := clampi((defender_points - attacker_points) / int(rules["gap_per_point"]), -most, most)
	if stars <= 0:
		return -mini(int(rules["loss_points"]) - shift, attacker_points)
	var win := (int(rules["win_points"]) + shift) * int(rules["stars_pct"][mini(stars, 3)]) / 100
	return mini(win, defender_points)


## The tier `points` are in, from 1.
static func tier_of(catalog: Catalog, points: int) -> int:
	var tiers: Array = catalog.online["league"]["tiers"]
	var tier := 1
	for i: int in tiers.size():
		if points >= int(tiers[i]["points"]):
			tier = i + 1
	return tier


## The name of `tier`; one out of range has the nearest's.
static func name_of(catalog: Catalog, tier: int) -> String:
	var tiers: Array = catalog.online["league"]["tiers"]
	return tiers[clampi(tier, 1, tiers.size()) - 1]["name"]


## The points the tier after that of `points` starts at; 0 when there is none after it.
static func next_at(catalog: Catalog, points: int) -> int:
	var tiers: Array = catalog.online["league"]["tiers"]
	var tier := tier_of(catalog, points)
	return int(tiers[tier]["points"]) if tier < tiers.size() else 0


## The win bonus of each resource in `capacity` ({resource: the attacker's own storage}): the
## tier's bonus_pct of it, scaled by stars_pct, rounded down; 0 without a star. The two percents
## multiply to at most 10,000, so the product fits 64 bits for any capacity up to 9e14; a
## capacity is the catalog's storage added up, a few million for a maxed base, never a client's
## number.
static func bonus(catalog: Catalog, tier: int, stars: int, capacity: Dictionary) -> Dictionary[String, int]:
	var rules: Dictionary = catalog.online["league"]
	var percent := int(rules["tiers"][tier - 1]["bonus_pct"]) * int(rules["stars_pct"][clampi(stars, 0, 3)])
	var amounts: Dictionary[String, int] = {}
	for res: Variant in capacity:
		amounts[str(res)] = int(capacity[res]) * percent / 10000
	return amounts


## The league's board as the player `user_id` sees it: {"top": the first `top` players, "around": the player with
## up to `around` before and after them, more on one side where the other runs out, "me": their own row}. A row is
## a card with its "rank", from 1. `cards` are every player's; those below matchmaking's min_cc, who can neither
## attack nor be attacked, are in no place, and one of them who asks gets "around" [] and "me" {}. Most points
## first, and of two with as many the higher user id, whatever order the cards come in.
static func board(catalog: Catalog, cards: Array, user_id: String, top: int, around: int) -> Dictionary:
	var ranked := cards.filter(func(card: Dictionary) -> bool:
		return int(card["cc"]) >= int(catalog.online["matchmaking"]["min_cc"]))
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["points"] > b["points"] or a["points"] == b["points"] and a["user_id"] > b["user_id"])
	var mine := ranked.find_custom(func(card: Dictionary) -> bool: return card["user_id"] == user_id)
	var from := clampi(mine - around, 0, maxi(0, ranked.size() - 2 * around - 1))
	return {"top": _places(ranked, 0, top), "around": _places(ranked, from, 2 * around + 1) if mine >= 0 else [],
		"me": _places(ranked, mine, 1)[0] if mine >= 0 else {}}


static func _places(ranked: Array, from: int, count: int) -> Array:
	var rows := []
	for i: int in range(from, mini(from + count, ranked.size())):
		var row: Dictionary = Catalog.ints(ranked[i])
		row["rank"] = i + 1
		rows.append(row)
	return rows
