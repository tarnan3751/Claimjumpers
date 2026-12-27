class_name SimulatedLeague
extends RefCounted
## The simulated players' own battles (docs/reference/online.md, **The simulated world**), so that the league's board
## moves while nobody but the player fights. No battle is fought: who meets whom and the stars are drawn, and the points
## move between the two as LeagueRules has them move, so none are made or lost.
##
## Nothing here runs by itself. The battles of each hour since the account last looked at the board are drawn as it
## asks again (catch_up), each hour from a seed of its own, so an hour comes out the same whether it is caught up with
## alone or with others. The first look only notes the hour, and of a longer absence than HOURS_AT_MOST the first part
## is passed over, so a call's work has a bound.
##
## So a sync alone moves nothing here, and the same calls at the same times give the same league. But looking at the
## board moves the simulated players' points, and raiders are picked by theirs (Matchmaking.raider): a player who looks
## is later raided by others than one who does not.

const HOUR := 3600
const HOURS_AT_MOST := 72
const BATTLES_AN_HOUR := 2
## In a hundred battles, how many end with fewer than 1, 2 and 3 stars.
const FEWER_THAN := [45, 65, 85]
const SALT := 0x1E3FB92D

var _catalog: Catalog


func _init(catalog: Catalog) -> void:
	_catalog = catalog


## The battles among an account's simulated players in the hours it has not seen, up to `at`, stored in one batch
## with the points of their alliances: at most a card for each of them.
func catch_up(objects: OnlineObjects, alliances: AllianceRpcs, user_id: String, at: int) -> void:
	var hour := at / HOUR
	var seen := objects.read(OnlineObjects.LEAGUE_BOTS, user_id, user_id)
	if not seen.is_empty() and int(seen["hour"]) >= hour:
		return
	var writes := [_own(OnlineObjects.LEAGUE_BOTS, {"user_id": user_id, "hour": hour})]
	if not seen.is_empty():
		var cards: Array[Dictionary] = []
		for i: int in SimulatedWorld.POPULATION:
			var card := objects.read(AttackRules.PLAYER, SimulatedWorld.id_of(user_id, i), SimulatedWorld.id_of(user_id, i))
			if not card.is_empty():
				cards.append(card)
		var before := cards.map(func(card: Dictionary) -> int: return card["points"])
		for each: int in range(maxi(int(seen["hour"]), hour - HOURS_AT_MOST) + 1, hour + 1):
			_play(cards, user_id, each)
		for i: int in cards.size():
			if cards[i]["points"] != before[i]:
				writes.append(_own(AttackRules.PLAYER, cards[i]))
	objects.commit(writes + alliances.points_writes(writes), [], at)


## The battles of one hour, on `cards` as they stand: whoever attacks meets one of the nearest in points among those
## of a level with them, as many as a player is offered.
func _play(cards: Array[Dictionary], user_id: String, hour: int) -> void:
	var rng := SeededRng.new(Sector.mix(SALT, ("league:%s:%d" % [user_id, hour]).md5_text().left(8).hex_to_int()))
	for battle: int in BATTLES_AN_HOUR:
		if cards.is_empty():
			return
		var attacker := cards[rng.range_int(0, cards.size() - 1)]
		var points: int = attacker["points"]
		var others := cards.filter(func(card: Dictionary) -> bool:
			return card["user_id"] != attacker["user_id"] and Matchmaking.check_levels(_catalog, attacker["cc"], card["cc"]) == "")
		others.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			var near := absi(int(a["points"]) - points) - absi(int(b["points"]) - points)
			return near < 0 or near == 0 and a["user_id"] < b["user_id"])
		var defender_at := rng.range_int(0, int(_catalog.online["matchmaking"]["targets"]) - 1)
		var draw := rng.range_int(0, 99)
		if others.is_empty():
			continue
		var defender: Dictionary = others[mini(defender_at, others.size() - 1)]
		var stars := FEWER_THAN.filter(func(share: int) -> bool: return draw >= share).size()
		var moved := LeagueRules.points_for(_catalog, points, defender["points"], stars)
		attacker["points"] += moved
		defender["points"] -= moved
		for card: Dictionary in [attacker, defender]:
			card["tier"] = LeagueRules.tier_of(_catalog, card["points"])


static func _own(collection: String, value: Dictionary) -> Dictionary:
	return {"collection": collection, "key": value["user_id"], "user_id": value["user_id"], "value": value}
