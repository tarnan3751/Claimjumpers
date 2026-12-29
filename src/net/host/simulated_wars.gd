class_name SimulatedWars
extends RefCounted
## The simulated players' part in wars (docs/reference/online.md, **The simulated world**), so there is an alliance to fight
## before there are other people: who answers a search, when a simulated leader begins one, and what the simulated members
## on either side do in the battle.
##
## Nothing runs by itself, and nothing is kept but the wars themselves: each thing is drawn from a seed with the time it falls
## at, and done by the pass before the first call after that time (WarRpcs.around). What a member does in a war follows from the war's
## id, its rosters and its times alone, never from the score or from who looks when, so the same comes of it however often it
## is asked.
##
## An attack on another simulated player's base is no battle: its result is drawn. One on a player's is fought (WarRules.fight),
## so that its player can see it, by the host between requests.
##
## The numbers are the stand-in's and no balance, so they are here and not in data/.

## How long after a search began a simulated alliance answers it, and out of how many of the nearest in strength one is drawn.
const ANSWER_SECONDS := [20, 120]
const NEAREST := 2
## How long a simulated leader with a player in their alliance waits to begin the next search.
const START_SECONDS := [1800, 14400]
## A leader begins none for players who have not been heard from for so long, and none that would have been over for so long by
## now: a year away brings no more wars than these hours have room for, and none that nobody could remember. Whoever comes
## back finds a search begun as they do.
const HOURS_AT_MOST := 72
## In a hundred members, how many attack a first time, and of those a second.
const ATTACKED_PCT := [90, 75]
## When in the battle an attack falls, in thousandths of it, and how far off their own place a member looks for a base.
const FALLS_AT := [20, 970]
const PLACES_OFF := 2
## In a hundred attacks on a base of the attacker's own level, how many end with fewer than 1, 2 and 3 stars, as in the
## league's (SimulatedLeague); a level between the two makes it so much harder or easier, within the bounds.
const FEWER_THAN := SimulatedLeague.FEWER_THAN
const LEVEL_PCT := 10
const BOUNDS := [5, 95]
## The destruction that goes with a number of stars.
const DESTRUCTION := [[10, 49], [50, 74], [50, 99], [100, 100]]
const SALT := 0x57A3C1E9

var _catalog: Catalog


func _init(catalog: Catalog) -> void:
	_catalog = catalog


# --- Finding a war ----------------------------------------------------------------

## The simulated alliance that answers the search of `alliance`, and when: {"alliance_id", "at"}, {} for none by `at`; not
## before `from`. With `now` it answers at once, whatever time was drawn.
func answer(rpcs: WarRpcs, alliance: Dictionary, record: Dictionary, at: int, from: int, now: bool = false) -> Dictionary:
	var search: Dictionary = record["search"]
	var rng := _drawn("answer:%s:%d" % [alliance["alliance_id"], search["at"]])
	var due: int = at if now else int(search["at"]) + rng.range_int(ANSWER_SECONDS[0], ANSWER_SECONDS[1])
	var others := _others(rpcs, alliance, int(search["size"]))
	if others.is_empty():
		return {}
	# One that was in a war until later answers once it is out of it.
	due = maxi(maxi(due, from), others.map(func(other: Dictionary) -> int: return other["free_at"]).min())
	if due > at:
		return {}
	others = others.filter(func(other: Dictionary) -> bool: return other["free_at"] <= due)
	others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var near := absi(a["strength"] - int(search["strength"])) - absi(b["strength"] - int(search["strength"]))
		return near < 0 or near == 0 and a["alliance_id"] < b["alliance_id"])
	return {"alliance_id": others[rng.range_int(0, mini(NEAREST, others.size()) - 1)]["alliance_id"], "at": due}


## The search a simulated leader begins for an alliance with a player in it, who as a plain member could not: {"by", "size",
## "at"}, {} for none by `at`; not before `from`. As soon as there is an opponent for any size, and then the largest.
func start(rpcs: WarRpcs, alliance: Dictionary, record: Dictionary, at: int, from: int) -> Dictionary:
	var members: Array = alliance["members"]
	var leader := leader_of(alliance)
	var player := _first_player(alliance)
	if not SimulatedWorld.is_simulated({"user_id": leader}) or player.is_empty():
		return {}
	var since := maxi(rpcs.free_at(record), int(player["joined_at"]))
	var due := since + _drawn("start:%s:%d" % [alliance["alliance_id"], since]).range_int(START_SECONDS[0], START_SECONDS[1])
	due = maxi(due, from)
	if due > at:
		return {}
	var first := {}
	for size: int in WarRules.sizes_for(_catalog, members.size()):
		var others := _others(rpcs, alliance, size)
		if not others.is_empty():
			var free_at := maxi(due, others.map(func(other: Dictionary) -> int: return other["free_at"]).min())
			if free_at <= at and (first.is_empty() or free_at <= first["at"]):
				first = {"by": leader, "size": size, "at": free_at}
	var rules: Dictionary = _catalog.online["war"]
	var most := HOURS_AT_MOST * 3600
	var lasts: int = ANSWER_SECONDS[1] + int(rules["prep_seconds"]) + int(rules["battle_seconds"])
	if first.is_empty() or first["at"] > rpcs.seen_at(alliance) + most or first["at"] + lasts < at - most:
		return {}
	return first


static func leader_of(alliance: Dictionary) -> String:
	var members: Array = alliance["members"]
	return members[members.find_custom(func(entry: Dictionary) -> bool: return entry["role"] == AllianceRules.LEADER)]["user_id"]


## The simulated alliances that could meet `alliance` in a war of `size`, each {"alliance_id", "strength", "free_at": when its
## last war was over}: of those made for the account it is of, whoever has the members, no player in it and no war on.
func _others(rpcs: WarRpcs, alliance: Dictionary, size: int) -> Array:
	var others := []
	for i: int in SimulatedAlliances.SIZES_PCT.size():
		var other := rpcs.alliance_of(SimulatedAlliances.id_of(_first_player(alliance).get("user_id", ""), i))
		if other.is_empty() or other["alliance_id"] == alliance["alliance_id"] or (other["members"] as Array).size() < size \
				or not _first_player(other).is_empty():
			continue
		var record := rpcs.record_of(other["alliance_id"])
		var war := rpcs.war_of(record)
		if (record["search"] as Dictionary).is_empty() and (war.is_empty() or int(war["closed_at"]) > 0):
			var roster := WarRules.roster_of(_catalog, other, rpcs.cards_of(other), size)
			others.append({"alliance_id": other["alliance_id"], "strength": WarRules.strength_of(_catalog, roster),
				"free_at": rpcs.free_at(record)})
	return others


## The entry of the player who has been in an alliance the longest, {} for one of simulated players alone. It is theirs, for
## all that is drawn: whoever of its players looks, the same comes of it.
static func _first_player(alliance: Dictionary) -> Dictionary:
	var first := {}
	for entry: Dictionary in alliance["members"]:
		if not SimulatedWorld.is_simulated(entry) and (first.is_empty()
				or [int(entry["joined_at"]), entry["user_id"]] < [int(first["joined_at"]), first["user_id"]]):
			first = entry
	return first


# --- The battle ----------------------------------------------------------------------

## The attacks simulated players have made in `war` by `at` and it has not, as WarRules.enter takes them, the earliest
## first. `sides` holds the two alliances as they are, {} for one that is gone: who has been put out attacks no more.
func attacks(war: Dictionary, sides: Array, at: int) -> Array:
	var known := {}
	for entry: Dictionary in war["attacks"]:
		known[entry["attack_id"]] = true
	var made := []
	for side: int in 2:
		var roster: Array = war["sides"][side]["roster"]
		for place: int in roster.size():
			if not SimulatedWorld.is_simulated(roster[place]) or not WarRules.is_fighting(war, sides[side], roster[place]["user_id"]):
				continue
			for entry: Dictionary in _of_member(war, side, place):
				if int(entry["at"]) <= at and not known.has(entry["attack_id"]):
					made.append(entry)
	made.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["at"] < b["at"] or a["at"] == b["at"] and a["attack_id"] < b["attack_id"])
	return made


## All that a member does in the whole of a war.
func _of_member(war: Dictionary, side: int, place: int) -> Array:
	var made := []
	var theirs: Array = war["sides"][1 - side]["roster"]
	var me: Dictionary = war["sides"][side]["roster"][place]
	var open := range(maxi(0, place - PLACES_OFF), mini(theirs.size() - 1, place + PLACES_OFF) + 1)
	for i: int in mini(ATTACKED_PCT.size(), int(_catalog.online["war"]["attacks"])):
		var id := "%s-%d-%d-%d" % [war["war_id"], side, place, i]
		var rng := _drawn(id)
		if open.is_empty() or rng.range_int(0, 99) >= ATTACKED_PCT[i]:
			break
		var lasts := int(war["ends_at"]) - int(war["battle_at"])
		var at := int(war["battle_at"]) + lasts * rng.range_int(FALLS_AT[0], FALLS_AT[1]) / 1000
		var target: Dictionary = theirs[open.pop_at(rng.range_int(0, open.size() - 1))]
		var is_simulated := SimulatedWorld.is_simulated(target)
		var entry := WarRules.new_entry(id, side, me["user_id"], target["user_id"], at, at, WarRules.DONE if is_simulated else WarRules.DUE)
		if is_simulated:
			var harder := LEVEL_PCT * (int(target["cc"]) - int(me["cc"]))
			var draw := rng.range_int(0, 99)
			entry["stars"] = FEWER_THAN.filter(func(share: int) -> bool: return draw >= clampi(share + harder, BOUNDS[0], BOUNDS[1])).size()
			entry["destruction"] = rng.range_int(DESTRUCTION[entry["stars"]][0], DESTRUCTION[entry["stars"]][1])
		made.append(entry)
	return made


## The seed a simulated player's battle on a player's base is fought from.
static func seed_of(attack_id: String) -> int:
	return Sector.mix(SALT, attack_id.md5_text().left(8).hex_to_int())


static func _drawn(what: String) -> SeededRng:
	return SeededRng.new(seed_of(what))
