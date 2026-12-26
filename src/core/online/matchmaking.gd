class_name Matchmaking
extends RefCounted
## Who a player can attack (docs/reference/online-rules.md), over online.json's `matchmaking`: the
## tests one target must pass, shared with AttackRules, and the draw of a set of them. Pure logic,
## like all of src/core.

const ERR_SHIELDED := "target_shielded"
const ERR_LOCKED := "target_under_attack"
const ERR_SEEN := "target_online"
const ERR_LEVELS := "target_out_of_range"

## Mixed with the host's seed, so seeds one apart draw unrelated sets.
const PICK_SALT := 0x3A7C4E19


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
	# By id before any draw, so the order the host's query gave them in changes nothing.
	var ids := by_id.keys()
	ids.sort()
	var found: Array[Dictionary] = []
	for id: String in ids:
		found.append(by_id[id])
	var gaps: Array[int] = []
	for card: Dictionary in found:
		gaps.append(absi(int(card["points"]) - points))
	var window := _window(rules, gaps)
	var pool: Array[Dictionary] = []
	for i: int in found.size():
		if gaps[i] <= window:
			pool.append(found[i])
	var rng := SeededRng.new(Sector.mix(PICK_SALT, seed_value))
	var picked: Array[Dictionary] = []
	while picked.size() < count and not pool.is_empty():
		var index := rng.range_int(0, pool.size() - 1)
		picked.append(pool[index])
		pool.remove_at(index)
	return picked


## Seconds until a new set is free: refresh_seconds after the last one was offered, none once an
## attack has begun since, or before the first set (`offered_at` 0).
static func refresh_seconds_left(catalog: Catalog, offered_at: int, attacked_at: int, now: int) -> int:
	if offered_at == 0 or attacked_at >= offered_at:
		return 0
	return maxi(0, offered_at + int(catalog.online["matchmaking"]["refresh_seconds"]) - now)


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
