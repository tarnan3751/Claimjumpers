class_name Matchmaking
extends RefCounted
## Who a player can attack (docs/reference/online-rules.md), over online.json's `matchmaking`: the
## tests one target must pass, shared with AttackRules, and the draw of a set of them. Pure logic,
## like all of src/core.

const ERR_SHIELDED := "target_shielded"
const ERR_LOCKED := "target_under_attack"
const ERR_SEEN := "target_online"
const ERR_LEVELS := "target_out_of_range"
const ERR_NOT_OFFERED := "target_not_offered"

## Mixed with the host's seed, so seeds one apart draw unrelated sets.
const PICK_SALT := 0x3A7C4E19
const RAIDER_SALT := 0x66D2B08F


## Whether a player may scout or attack `target` at all at `now`: only somebody in the set they hold, or
## a list of every player would let them pick the richest, and only while the set stands, or one kept for
## good would let them come back whenever a shield ends. `offers` is their `offers` object, {} for none,
## whose `targets` are the set's ids; another way to a target is another list in it.
static func check_offered(catalog: Catalog, offers: Dictionary, target: String, now: int) -> String:
	if is_offer_over(catalog, offers, now):
		return ERR_NOT_OFFERED
	for id: Variant in offers["targets"]:
		if typeof(id) == TYPE_STRING and id == target:
			return ""
	return ERR_NOT_OFFERED


## Whether the set in `offers` offers nothing any more, or never did: an attack has begun from it
## (`attacked_at`, 0 for none; whatever the two times say of each other, since a clock may have been set
## back between them), or it is offer_seconds old.
static func is_offer_over(catalog: Catalog, offers: Dictionary, now: int) -> bool:
	return offers.is_empty() or (offers["targets"] as Array).is_empty() \
		or int(offers["attacked_at"]) > 0 \
		or now - int(offers["offered_at"]) >= int(catalog.online["matchmaking"]["offer_seconds"])


## Whether a player at Command Center `mine` may attack one at `theirs`: both at min_cc or above,
## and no more than cc_window apart.
static func check_levels(catalog: Catalog, mine: int, theirs: int) -> String:
	var rules: Dictionary = catalog.online["matchmaking"]
	if mine < int(rules["min_cc"]):
		return BaseState.ERR_CC_LEVEL
	if theirs < int(rules["min_cc"]) or absi(theirs - mine) > int(rules["cc_window"]):
		return ERR_LEVELS
	return ""


## Whether the player `guard` belongs to can be attacked at `now`: no shield, no attack on them
## open, and not seen in the last seen_seconds.
static func check_guard(catalog: Catalog, guard: Dictionary, now: int) -> String:
	if int(guard["shield_until"]) > now:
		return ERR_SHIELDED
	var lock: Dictionary = guard["lock"]
	if not lock.is_empty() and int(lock["until"]) > now:
		return ERR_LOCKED
	if now - int(guard["last_seen"]) < int(catalog.online["matchmaking"]["seen_seconds"]):
		return ERR_SEEN
	return ""


## Up to `targets` of `cards`, in the order drawn, for the player whose card is `me`. `guards` holds
## each candidate's guard by user id, and one without a guard is passed over; `recent` the user ids
## offered or attacked lately, passed over too. Of those who can be attacked, only those within
## points_window of the player's points are drawn from, the window widened by points_step until it
## holds enough of them or all there are. A player listed twice counts once.
static func pick(catalog: Catalog, me: Dictionary, cards: Array, guards: Dictionary, recent: Array,
		seed_value: int, now: int) -> Array[Dictionary]:
	var rules: Dictionary = catalog.online["matchmaking"]
	var count: int = rules["targets"]
	var points := int(me["points"])
	var by_id: Dictionary[String, Dictionary] = {}
	for card: Dictionary in cards:
		var id := str(card["user_id"])
		if id != str(me["user_id"]) and not recent.has(id) and guards.has(id) \
				and check_levels(catalog, int(me["cc"]), int(card["cc"])) == "" \
				and check_guard(catalog, guards[id], now) == "":
			var whole: Dictionary = Catalog.ints(card)
			# Of two different cards of one player, the first as text: neither depends on the order.
			if not by_id.has(id) or JSON.stringify(whole) < JSON.stringify(by_id[id]):
				by_id[id] = whole
	var pool := _in_reach(rules, by_id, points)
	var rng := SeededRng.new(Sector.mix(PICK_SALT, seed_value))
	var picked: Array[Dictionary] = []
	while picked.size() < count and not pool.is_empty():
		var index := rng.range_int(0, pool.size() - 1)
		picked.append(pool[index])
		pool.remove_at(index)
	return picked


## Who of `cards` raids the player whose card is `me` and whose Command Center is `cc`, {} for nobody:
## pick's rules from the raider's side, the levels from theirs to the player's and the points within the
## same window. Their own shields and locks keep nobody from attacking.
static func raider(catalog: Catalog, me: Dictionary, cc: int, cards: Array, seed_value: int) -> Dictionary:
	var by_id: Dictionary[String, Dictionary] = {}
	for card: Dictionary in cards:
		if str(card["user_id"]) != str(me["user_id"]) and check_levels(catalog, int(card["cc"]), cc) == "":
			by_id[str(card["user_id"])] = Catalog.ints(card)
	var pool := _in_reach(catalog.online["matchmaking"], by_id, int(me["points"]))
	if pool.is_empty():
		return {}
	return pool[SeededRng.new(Sector.mix(RAIDER_SALT, seed_value)).range_int(0, pool.size() - 1)]


## Seconds until the player `offers` belongs to may have another set: none before the first, or once they
## have fought an attack from this one (`fought`, AttackRules.was_fought), and else refresh_seconds
## after it was offered. An attack begun and never fought earns nothing: a surrender at once costs next to
## nothing, and a new set for each would show a player everybody's base within minutes.
static func refresh_seconds_left(catalog: Catalog, offers: Dictionary, now: int) -> int:
	if offers.is_empty() or int(offers["offered_at"]) == 0 or offers["fought"]:
		return 0
	return maxi(0, int(offers["offered_at"]) + int(catalog.online["matchmaking"]["refresh_seconds"]) - now)


## Those of `by_id` ({user id: card}) within the window round `points`, by id, so that the order the
## host's query gave them in changes no draw from them.
static func _in_reach(rules: Dictionary, by_id: Dictionary[String, Dictionary], points: int) -> Array[Dictionary]:
	var ids := by_id.keys()
	ids.sort()
	var gaps: Array[int] = []
	for id: String in ids:
		gaps.append(absi(int(by_id[id]["points"]) - points))
	var window := _window(rules, gaps)
	var pool: Array[Dictionary] = []
	for i: int in ids.size():
		if gaps[i] <= window:
			pool.append(by_id[ids[i]])
	return pool


## The narrowest window, points_window and whole points_steps, that holds `targets` of the gaps, or
## all of them when there are fewer.
static func _window(rules: Dictionary, gaps: Array[int]) -> int:
	var window: int = rules["points_window"]
	if gaps.is_empty():
		return window
	var sorted := gaps.duplicate()
	sorted.sort()
	var needed: int = sorted[mini(int(rules["targets"]), sorted.size()) - 1]
	if needed <= window:
		return window
	var step: int = rules["points_step"]
	return window + (needed - window + step - 1) / step * step
