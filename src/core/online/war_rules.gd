class_name WarRules
extends RefCounted
## Wars between two alliances (docs/reference/online-rules.md, **Wars**), over online.json's `war`: a search, a match, a
## time to prepare, a battle on frozen copies of the members' bases, and a bonus by the stars. Pure logic, like all of
## src/core, in the shape of every online rule: the stored objects come in with `now`, and one that changes something gives
##   {"error": "" or a code, "writes": [...], "events": [...],
##    "record": the alliance's `alliance_war` and "war": the war, as they are afterward, {} for none}
## always all of them, an error with nothing in the others. A write may say "delete": true.
##
## Nothing runs by itself, and nothing depends on who looks or when: a phase is reckoned from the war's times, a result
## stands from the war's own end, and who may attack is asked of the alliance as it is, so that nothing is written
## as members come and go. A disbanded alliance alone ends a war early.
##
## **A frozen base.** A base is frozen as it stood when the battle began, which a server may do later as long as it does so
## before it next writes that base (freeze): until then the stored one is what it was. A frozen base holds no
## resources, so the battle itself finds nothing to take.
##
## The objects, all the server's own:
##   `alliance_war`, by the alliance's id: {"alliance_id", "war_id": the war it is in or was last in, "" for none,
##     "search": {} or {"size", "strength", "at", "by"}, "won", "lost", "drawn", "idle_at": when it last came to be in
##     neither}
##   `war`, by its id: {"war_id", "size", "matched_at", "battle_at", "ends_at", "closed_at": 0 until its result stands,
##     "winner": -1 until then, 0 or 1 for a side, 2 for a draw, "sides": two of {"alliance_id", "name", "emblem",
##     "strength", "gone_at": 0 or when it was disbanded, "roster": [{"user_id", "name", "cc", "points"}, ...] the
##     strongest first}, "attacks": [{"attack_id", "side", "user_id", "target", "at", "until", "state", "stars",
##     "destruction", "gained": the stars it added to the score, "battle_rules": "" for one with no battle}, ...]}
##   `war_base`, by "<war id>:<user id>": {"war_id", "user_id", "defender": a battle's, as the base stood when the battle
##     began, with none of its resources}
##   `war_member`, a player's own: {"user_id", "wars": the ids of those they are on a roster of and not paid for}

const RECORD := "alliance_war"
const WAR := "war"
const BASE := "war_base"
const MEMBER := "war_member"

## How an alliance stands with wars: none, looking for one, and the war's own phases (phase).
const NONE := "none"
const SEARCHING := "searching"
const PREP := "prep"
const BATTLE := "battle"
const COUNTING := "counting"
const ENDED := "ended"

## How a war ended for one side.
const WON := "won"
const LOST := "lost"
const DRAWN := "drawn"

## An attack in a war: being fought by its player; a simulated player's that the server has still to run; its result in.
const OPEN := "open"
const DUE := "due"
const DONE := "done"

const ERR_NO_WAR := "no_war"
const ERR_IN_WAR := "war_open"
const ERR_SEARCHING := "already_searching"
const ERR_NOT_SEARCHING := "not_searching"
const ERR_BAD_SIZE := "bad_war_size"
const ERR_TOO_FEW := "not_enough_members"
const ERR_NOT_IN_WAR := "not_in_war"
const ERR_NOT_BEGUN := "war_not_begun"
const ERR_OVER := "war_over"
const ERR_NO_BASE := "no_such_base"
const ERR_ATTACKED := "already_attacked"
const ERR_NONE_LEFT := "no_attacks_left"

## `winner` of a war that is not over, and of a draw.
const NOBODY := -1
const BOTH := 2


## The phase of a war at `now`: PREP until `battle_at`, BATTLE until `ends_at`, then COUNTING while what was begun in time
## is still fought, and ENDED once its result stands (`closed_at`), which a disbanded alliance brings at any time.
static func phase(war: Dictionary, now: int) -> String:
	if int(war["closed_at"]) > 0:
		return ENDED
	if now < int(war["battle_at"]):
		return PREP
	return BATTLE if now < int(war["ends_at"]) else COUNTING


# --- Looking for a war ------------------------------------------------------------

## An alliance's `alliance_war` object before it has one.
static func new_record(alliance_id: String) -> Dictionary:
	return {"alliance_id": alliance_id, "war_id": "", "search": {}, "won": 0, "lost": 0, "drawn": 0, "idle_at": 0}


## The sizes an alliance of `members` has enough of them for, the smallest first.
static func sizes_for(catalog: Catalog, members: int) -> Array[int]:
	var sizes: Array[int] = []
	for size: int in catalog.online["war"]["sizes"]:
		if size <= members:
			sizes.append(size)
	return sizes


## "" when the member `by` may have the alliance look for a war of `size` a side: the leader or an officer, with no war on
## and no search. `war` is the one its record names, {} for none.
static func check_start(catalog: Catalog, by: String, alliance: Dictionary, record: Dictionary, war: Dictionary, size: int,
		now: int) -> String:
	var error := _check_leads(by, alliance)
	if error != "":
		return error
	if not war.is_empty() and phase(war, now) != ENDED:
		return ERR_IN_WAR
	if not (record["search"] as Dictionary).is_empty():
		return ERR_SEARCHING
	if not (catalog.online["war"]["sizes"] as Array).has(size):
		return ERR_BAD_SIZE
	return "" if (alliance["members"] as Array).size() >= size else ERR_TOO_FEW


## Begins the search. `cards` holds the members' cards by user id.
static func start(catalog: Catalog, by: String, alliance: Dictionary, cards: Dictionary, record: Dictionary, war: Dictionary,
		size: int, now: int) -> Dictionary:
	var error := check_start(catalog, by, alliance, record, war, size, now)
	if error != "":
		return _refused(error)
	var after: Dictionary = Catalog.ints(record)
	after["search"] = {"size": size, "strength": strength_of(catalog, roster_of(catalog, alliance, cards, size)), "at": now, "by": by}
	return _done([_record(after)], after, {})


static func cancel(by: String, alliance: Dictionary, record: Dictionary, now: int) -> Dictionary:
	var error := _check_leads(by, alliance)
	if error == "" and (record["search"] as Dictionary).is_empty():
		error = ERR_NOT_SEARCHING
	return _refused(error) if error != "" else _idle(record, now)


## Ends a search the alliance has no longer the members for; nothing to write for any other.
static func lapse(alliance: Dictionary, record: Dictionary, now: int) -> Dictionary:
	return _done([], record, {}) if _can_meet(alliance, record) else _idle(record, now)


# --- The match --------------------------------------------------------------------

## What a Command Center and points weigh together: the base decides, and the points tell those of one level apart.
static func _weight(catalog: Catalog, card: Dictionary) -> int:
	return int(card["cc"]) * int(catalog.online["war"]["cc_points"]) + int(card["points"])


## Who fights for an alliance: the `size` members with the most league points, of two with as many the lower user id. They
## are listed the strongest first, so a base's place in the list says how hard it is. `cards` holds the members'
## cards by user id.
static func roster_of(catalog: Catalog, alliance: Dictionary, cards: Dictionary, size: int) -> Array:
	var people := (alliance["members"] as Array).map(func(entry: Dictionary) -> Dictionary:
		var card: Dictionary = cards[entry["user_id"]]
		return {"user_id": card["user_id"], "name": card["name"], "cc": int(card["cc"]), "points": int(card["points"])})
	people.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["points"] > b["points"] or a["points"] == b["points"] and a["user_id"] < b["user_id"])
	var roster := people.slice(0, size)
	roster.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var mine := _weight(catalog, a)
		var theirs := _weight(catalog, b)
		return mine > theirs or mine == theirs and a["user_id"] < b["user_id"])
	return roster


static func strength_of(catalog: Catalog, roster: Array) -> int:
	var total := 0
	for card: Dictionary in roster:
		total += _weight(catalog, card)
	return total


## The alliance that the one `record` is of meets, "" for none yet: of `others` ([{"record", "alliance"}, ...]) those
## looking for a war of the same size with the members for it, the nearest in strength, then who has looked the longest, then
## the lower id. No difference is too great: with few alliances a far one is better than none.
static func opponent_of(record: Dictionary, others: Array) -> String:
	var search: Dictionary = record["search"]
	var met := ""
	var best := []
	for other: Dictionary in others:
		var theirs: Dictionary = other["record"]["search"]
		var id: String = other["record"]["alliance_id"]
		if id == record["alliance_id"] or theirs.is_empty() or int(theirs["size"]) != int(search["size"]) \
				or not _can_meet(other["alliance"], other["record"]):
			continue
		var order := [absi(int(theirs["strength"]) - int(search["strength"])), int(theirs["at"]), id]
		if met == "" or order < best:
			met = id
			best = order
	return met


## Two alliances meet at `now`: `a`, who was looking, and `b`, each {"alliance", "record", "cards", "war": the one its record
## names, {} for none}. Neither may be in a war that is not over, and `b` need not have been looking, but not for another
## size. The rosters stand from here on. `members` holds the `war_member` objects of the players on either by user id, {} for one who has none yet;
## a simulated player is not in it, and is given none.
static func matched(catalog: Catalog, a: Dictionary, b: Dictionary, war_id: String, members: Dictionary, now: int) -> Dictionary:
	var rules: Dictionary = catalog.online["war"]
	var search: Dictionary = a["record"]["search"]
	if search.is_empty():
		return _refused(ERR_NOT_SEARCHING)
	if a["alliance"]["alliance_id"] == b["alliance"]["alliance_id"]:
		# It cannot fight itself.
		return _refused(ERR_IN_WAR)
	var size := int(search["size"])
	var war := {"war_id": war_id, "size": size, "matched_at": now, "battle_at": now + int(rules["prep_seconds"]),
		"ends_at": now + int(rules["prep_seconds"]) + int(rules["battle_seconds"]), "closed_at": 0, "winner": NOBODY, "sides": [],
		"attacks": []}
	var writes := []
	var record := {}
	for side: Dictionary in [a, b]:
		var alliance: Dictionary = side["alliance"]
		var last: Dictionary = side["war"]
		# One that is named and not there may be on.
		if side["record"]["war_id"] != "" and (last.get("war_id") != side["record"]["war_id"] or phase(last, now) != ENDED):
			return _refused(ERR_IN_WAR)
		if int(side["record"]["search"].get("size", size)) != size:
			return _refused(ERR_BAD_SIZE)
		var roster := roster_of(catalog, alliance, side["cards"], size)
		if roster.size() < size:
			return _refused(ERR_TOO_FEW)
		war["sides"].append({"alliance_id": alliance["alliance_id"], "name": alliance["name"], "emblem": Catalog.ints(alliance["emblem"]),
			"strength": strength_of(catalog, roster), "gone_at": 0, "roster": roster})
		var after: Dictionary = Catalog.ints(side["record"])
		after["war_id"] = war_id
		after["search"] = {}
		writes.append(_record(after))
		record = after if record.is_empty() else record
		for person: Dictionary in roster:
			if members.has(person["user_id"]):
				var wars: Array = (members[person["user_id"]].get("wars", []) as Array).duplicate()
				writes.append(_member(person["user_id"], wars + [war_id]))
	return _done([_war(war)] + writes, record, war)


# --- Bases ------------------------------------------------------------------------

## A battle's defender with nothing in its stores: what a war shows of a base, and what it freezes.
static func unstocked(catalog: Catalog, defender: Dictionary) -> Dictionary:
	var bare := defender.duplicate()
	var nothing := {}
	for res: String in catalog.resources:
		nothing[res] = 0
	bare["resources"] = nothing
	return bare


## Freezes the base of `user_id`, on a roster, as it stood when the battle began. `base` is the stored one, which nobody may
## have written since. All the reinforcements it held then defend it, those of them out in a battle of their own at
## that moment too, since a copy takes nothing from there.
static func freeze(catalog: Catalog, war: Dictionary, user_id: String, base: Dictionary, now: int) -> Dictionary:
	if now < int(war["battle_at"]):
		return _refused(ERR_NOT_BEGUN)
	if side_with(war, user_id) < 0:
		return _refused(ERR_NOT_IN_WAR)
	var state := BaseState.from_dict(catalog, base)
	state.advance_to(int(war["battle_at"]))
	var defender := unstocked(catalog, BaseSnapshot.defender_of(state))
	var garrison := BaseSnapshot.garrison_of(state, {})
	if not garrison.is_empty():
		defender["garrison"] = garrison
	return _done([_write(BASE, base_key(war["war_id"], user_id), "", {"war_id": war["war_id"], "user_id": user_id,
		"defender": defender})], {}, war)


static func base_key(war_id: String, user_id: String) -> String:
	return "%s:%s" % [war_id, user_id]


# --- Who may do what --------------------------------------------------------------

## The side an alliance is, -1 for neither.
static func side_of(war: Dictionary, alliance_id: String) -> int:
	for side: int in (war.get("sides", []) as Array).size():
		if war["sides"][side]["alliance_id"] == alliance_id:
			return side
	return -1


## The side whose roster a player is on, -1 for neither.
static func side_with(war: Dictionary, user_id: String) -> int:
	for side: int in (war.get("sides", []) as Array).size():
		if not person_of(war, side, user_id).is_empty():
			return side
	return -1


## A player as a side's roster has them, {} for nobody on it.
static func person_of(war: Dictionary, side: int, user_id: String) -> Dictionary:
	for person: Dictionary in war["sides"][side]["roster"]:
		if person["user_id"] == user_id:
			return person
	return {}


## Whether a player fights for their `alliance` in the war: on its roster, and a member ever since. One who left and came
## back came anew.
static func is_fighting(war: Dictionary, alliance: Dictionary, user_id: String) -> bool:
	var side := side_of(war, alliance.get("alliance_id", ""))
	return side >= 0 and not person_of(war, side, user_id).is_empty() and (alliance["members"] as Array).any(
		func(entry: Dictionary) -> bool: return entry["user_id"] == user_id and int(entry["joined_at"]) <= int(war["matched_at"]))


## "" when a player may look at the base of `target`: any member may, at one of the other side's, until the war is over.
## `alliance` is their own and `war` the one its record names, {} for none.
static func check_scout(war: Dictionary, alliance: Dictionary, user_id: String, target: String, now: int) -> String:
	var side := side_of(war, alliance.get("alliance_id", ""))
	if side < 0 or AllianceRules.role_of(alliance, user_id) < 0:
		return ERR_NO_WAR
	if phase(war, now) == ENDED:
		return ERR_OVER
	return ERR_NO_BASE if person_of(war, 1 - side, target).is_empty() else ""


## "" when a player may attack the base of `target` now: one who fights in the war, in its battle, with an attack left, and
## never the same base twice.
static func check_attack(catalog: Catalog, war: Dictionary, alliance: Dictionary, user_id: String, target: String, now: int) -> String:
	var side := side_of(war, alliance.get("alliance_id", ""))
	if side < 0:
		return ERR_NO_WAR
	if not is_fighting(war, alliance, user_id):
		return ERR_NOT_IN_WAR
	match phase(war, now):
		PREP:
			return ERR_NOT_BEGUN
		COUNTING, ENDED:
			return ERR_OVER
	if person_of(war, 1 - side, target).is_empty():
		return ERR_NO_BASE
	var made := attacks_of(war, user_id)
	if made.any(func(entry: Dictionary) -> bool: return entry["target"] == target):
		return ERR_ATTACKED
	return "" if made.size() < int(catalog.online["war"]["attacks"]) else ERR_NONE_LEFT


## A player's entries, whatever became of them: an attack counts from its beginning.
static func attacks_of(war: Dictionary, user_id: String) -> Array:
	return (war["attacks"] as Array).filter(func(entry: Dictionary) -> bool: return entry["user_id"] == user_id)


# --- An attack --------------------------------------------------------------------

## A player attacks a base of the war, `frozen` its `war_base`: check_attack, then AttackRules.begin_war, whose answer this
## is, with the attack in the war's list from here on.
static func begin(catalog: Catalog, war: Dictionary, alliance: Dictionary, attacker_base: Dictionary, attacker_guard: Dictionary,
		frozen: Dictionary, attack_id: String, seed_value: int, now: int, battle_rules: String) -> Dictionary:
	var user_id: String = attacker_guard["user_id"]
	var target: String = frozen["user_id"]
	var error := check_attack(catalog, war, alliance, user_id, target, now)
	if error != "":
		return _refused(error).merged({"attack": {}})
	var answer := AttackRules.begin_war(catalog, attacker_base, attacker_guard, target, frozen["defender"], attack_id, seed_value,
		now, battle_rules, war["war_id"])
	if answer["error"] != "":
		return answer.merged(_refused(answer["error"]))
	var entered := enter(war, [new_entry(attack_id, side_with(war, user_id), user_id, target, now,
		int(answer["attack"]["expires_at"]), OPEN)])
	answer["writes"].append_array(entered["writes"])
	return answer.merged({"record": {}, "war": entered["war"]})


## Settles an attack in the war with `verified` (BattleVerify.run), as AttackRules.settle_war does, and puts its result into
## the war. The outcome has "war" more: {"war_id", "name": whose base it was, "gained": the stars it added to the score}.
## A war whose result stands takes it no more, but the units are spent all the same.
static func settle(catalog: Catalog, war: Dictionary, attack: Dictionary, verified: Dictionary, attacker_base: Dictionary,
		attacker_guard: Dictionary, now: int) -> Dictionary:
	return _with_result(war, attack, AttackRules.settle_war(catalog, attack, verified, attacker_base, attacker_guard, now))


## The same for one that nobody submitted in time, and for one whose player's base has been replaced.
static func expire(war: Dictionary, attack: Dictionary, attacker_guard: Dictionary, now: int) -> Dictionary:
	return _with_result(war, attack, AttackRules.expire_war(attack, attacker_guard, now))


static func abandon(war: Dictionary, attack: Dictionary, attacker_guard: Dictionary) -> Dictionary:
	return _with_result(war, attack, AttackRules.abandon_war(attack, attacker_guard))


## Fights the DUE attack `attack_id` of a simulated player on `frozen`, the target's `war_base`, as a raid of theirs is
## fought (RaidRules): an army of their Command Center, a strategy and deploys drawn from `seed_value`. The battle is kept to
## be seen again, and its result put into the war; one that could not be run, or in which nobody was deployed, counts
## nothing and is not kept. Nobody spends or loses anything. Nothing to write for an attack that is not DUE, or in a war
## whose result stands.
static func fight(catalog: Catalog, war: Dictionary, attack_id: String, frozen: Dictionary, ground_seed: int, seed_value: int,
		battle_rules: String) -> Dictionary:
	for entry: Dictionary in war["attacks"]:
		if entry["attack_id"] != attack_id or entry["state"] != DUE or int(war["closed_at"]) > 0:
			continue
		var army := RaidRules.army_of(catalog, int(person_of(war, int(entry["side"]), entry["user_id"])["cc"]), seed_value)
		var attack := AttackRules.fought_in_war(attack_id, entry["user_id"], {"army": army["army"], "unit_levels": army["unit_levels"],
			"abilities": {}, "ability_levels": {}}, entry["target"], frozen["defender"], ground_seed, int(entry["at"]), battle_rules,
			war["war_id"], func(setup: Dictionary) -> Dictionary: return RaidRules.fought_out(catalog, setup, seed_value))
		if attack.is_empty() or not AttackRules.was_fought(attack):
			return finish(war, attack_id, 0, 0, "")
		var answer := finish(war, attack_id, attack["result"]["stars"], attack["result"]["destruction"], battle_rules)
		attack["answer"]["outcome"]["war"] = _told(war, attack, answer["gained"])
		answer["writes"].append(_write(AttackRules.ATTACKS, attack_id, "", attack))
		return answer
	return _done([], {}, war)


# --- The score --------------------------------------------------------------------

## An attack as the war keeps it, not fought yet: OPEN for a player's, DUE for one the server has still to run.
static func new_entry(attack_id: String, side: int, user_id: String, target: String, at: int, until: int, state: String) -> Dictionary:
	return {"attack_id": attack_id, "side": side, "user_id": user_id, "target": target, "at": at, "until": until, "state": state,
		"stars": 0, "destruction": 0, "gained": 0, "battle_rules": ""}


## Adds `entries` (new_entry) to the war in their order, but for any it has. One that comes DONE has its stars and
## destruction, and is given what it gained.
static func enter(war: Dictionary, entries: Array) -> Dictionary:
	var after: Dictionary = Catalog.ints(war)
	var known := {}
	for entry: Dictionary in after["attacks"]:
		known[entry["attack_id"]] = true
	for entry: Dictionary in entries:
		if known.has(entry["attack_id"]) or int(after["closed_at"]) > 0:
			continue
		known[entry["attack_id"]] = true
		var added: Dictionary = Catalog.ints(entry)
		if added["state"] == DONE:
			added["gained"] = _gain(after, added)
		after["attacks"].append(added)
	return _done([_war(after)] if after["attacks"].size() > (war["attacks"] as Array).size() else [], {}, after)


## An attack's result is in: "gained" is added to the answer, the stars it brought the score. `battle_rules` is the stamp of
## a battle that can be played again, else "". A war whose result stands takes no more, nor one that has it already.
static func finish(war: Dictionary, attack_id: String, stars: int, destruction: int, battle_rules: String) -> Dictionary:
	var after: Dictionary = Catalog.ints(war)
	for entry: Dictionary in after["attacks"]:
		if entry["attack_id"] == attack_id and entry["state"] != DONE and int(after["closed_at"]) == 0:
			entry.merge({"stars": stars, "destruction": destruction, "battle_rules": battle_rules}, true)
			entry["gained"] = _gain(after, entry)
			entry["state"] = DONE
			return _done([_war(after)], {}, after).merged({"gained": entry["gained"]})
	return _done([], {}, after).merged({"gained": 0})


## The best result against a base: the most stars, then the most destruction. {"stars", "destruction"}.
static func best_against(war: Dictionary, side: int, target: String) -> Dictionary:
	var best := {"stars": 0, "destruction": 0}
	for entry: Dictionary in war["attacks"]:
		if entry["state"] == DONE and int(entry["side"]) != side and entry["target"] == target \
				and [int(entry["stars"]), int(entry["destruction"])] > [best["stars"], best["destruction"]]:
			best = {"stars": int(entry["stars"]), "destruction": int(entry["destruction"])}
	return best


## Each side's score, [{"stars", "destruction"}, ...]: the best result against each of the other's bases, added up.
static func scores(war: Dictionary) -> Array:
	var both := []
	for side: int in 2:
		var score := {"stars": 0, "destruction": 0}
		for person: Dictionary in war["sides"][1 - side]["roster"]:
			var best := best_against(war, 1 - side, person["user_id"])
			score["stars"] += best["stars"]
			score["destruction"] += best["destruction"]
		both.append(score)
	return both


# --- The end ----------------------------------------------------------------------

## Whether the result can stand: the battle is over, and nothing begun in time is still to come in. A player's attack
## is waited for until its own time is up, a simulated one until the server has run it.
static func can_close(war: Dictionary, now: int) -> bool:
	return phase(war, now) == COUNTING and not (war["attacks"] as Array).any(func(entry: Dictionary) -> bool:
		return entry["state"] == DUE or entry["state"] == OPEN and int(entry["until"]) > now)


## Ends a war that can be (can_close), with nothing to write for any other: more stars win, then more destruction, else it is
## a draw. `records` holds both alliances' by id; one that is gone has none. What is stored is the same whoever
## closes it, and when.
static func close(war: Dictionary, records: Dictionary, now: int) -> Dictionary:
	if not can_close(war, now):
		return _done([], {}, war)
	var both := scores(war)
	var mine := [both[0]["stars"], both[0]["destruction"]]
	var theirs := [both[1]["stars"], both[1]["destruction"]]
	return _end(war, records, BOTH if mine == theirs else 0 if mine > theirs else 1, int(war["ends_at"]))


## The alliance `alliance_id` is disbanded: its record goes, and a war in preparation or in its battle is lost there and then.
## A war past `ends_at` is left as it is, whether or not its last results are in, and is closed by its score as any other
## (close, with no record for this side): else how it ends would rest on whether the server had already run the last
## battles, or somebody had looked. `war` is {} for none.
static func disbanded(war: Dictionary, records: Dictionary, alliance_id: String, now: int) -> Dictionary:
	var writes := []
	var after := war
	var side := side_of(war, alliance_id)
	if side >= 0 and phase(war, now) in [PREP, BATTLE]:
		var others := records.duplicate()
		others.erase(alliance_id)
		var gone: Dictionary = Catalog.ints(war)
		gone["sides"][side]["gone_at"] = now
		var answer := _end(gone, others, 1 - side, now)
		writes = answer["writes"]
		after = answer["war"]
	if records.has(alliance_id):
		writes.append(_write(RECORD, alliance_id, "", {}).merged({"delete": true}))
	return _done(writes, {}, after)


## How a war that is over ended for a side; "" for one that is not.
static func result_of(war: Dictionary, side: int) -> String:
	if int(war["closed_at"]) == 0:
		return ""
	return DRAWN if int(war["winner"]) == BOTH else WON if int(war["winner"]) == side else LOST


## What a war that is over pays a player on a roster, {resource: int} without what comes to nothing: for each star of their
## own attacks the amount of the Command Center they were matched with, by how it ended for their side. Whoever has
## left since is paid too.
static func reward_of(catalog: Catalog, war: Dictionary, user_id: String) -> Dictionary:
	var reward := {}
	var side := side_with(war, user_id)
	if side < 0 or int(war["closed_at"]) == 0:
		return reward
	var stars := 0
	for entry: Dictionary in attacks_of(war, user_id):
		stars += int(entry["stars"])
	var rules: Dictionary = catalog.online["war"]["reward"]
	var cc := int(person_of(war, side, user_id)["cc"])
	var stars_paid: Dictionary = rules["stars"]
	for res: String in catalog.resources:
		var amount := 0
		if stars_paid.has(res):
			# A level the table has not is paid as the nearest it has.
			amount = int(stars_paid[res][clampi(cc, 1, (stars_paid[res] as Array).size()) - 1]) * stars * int(rules["result_pct"][result_of(war, side)]) / 100
		if amount > 0:
			reward[res] = amount
	return reward


## Pays a player for a war that is over: the event, their base with it and `member`, their `war_member`, without the war, in
## one batch, so that it is paid once. Nothing to write for a war that is not over or that `member` does not name. The
## base is written at the time it stands at and not moved on, or the raids of a time away would be put off.
static func pay(catalog: Catalog, war: Dictionary, user_id: String, base: Dictionary, member: Dictionary) -> Dictionary:
	var wars: Array = (member.get("wars", []) as Array).duplicate()
	if int(war["closed_at"]) == 0 or not wars.has(war["war_id"]):
		return _done([], {}, war)
	wars.erase(war["war_id"])
	var answer := _done([_member(user_id, wars)], {}, war)
	var reward := reward_of(catalog, war, user_id)
	if reward.is_empty():
		return answer
	var state := BaseState.from_dict(catalog, base)
	if state.online_account != user_id:
		return _refused(AttackRules.ERR_WRONG_PLAYER)
	var event := {"op": "war_reward", "seq": state.online_seq + 1, "war_id": war["war_id"], "reward": reward}
	var error := state.apply(event, state.now)
	if error != "":
		return _refused(error)
	answer["writes"].append(_write(AttackRules.BASE, user_id, user_id,
		BaseSnapshot.stored_state(state, int(base["rev"]) + 1, str(base["device"]))))
	answer["events"] = [{"user_id": user_id, "event": event}]
	return answer


## Has a war's next phase begin now, for whoever is building the game. When the alliances met stays: who may attack is
## told by it.
static func skip(war: Dictionary, now: int) -> Dictionary:
	var after: Dictionary = Catalog.ints(war)
	match phase(war, now):
		PREP:
			after["ends_at"] -= after["battle_at"] - now
			after["battle_at"] = now
		BATTLE:
			after["ends_at"] = now
		_:
			return _done([], {}, war)
	return _done([_war(after)], {}, after)


# --- What is shown ----------------------------------------------------------------

## How a member's alliance stands with wars (OnlineShapes.WAR_STATE). `war` is the one its record names, {} for none; a search
## is shown in the place of a war that is over.
static func state_of(catalog: Catalog, record: Dictionary, war: Dictionary, alliance: Dictionary, user_id: String, now: int) -> Dictionary:
	var search: Dictionary = record["search"]
	var is_searching := not search.is_empty()
	var shown := phase(war, now) if not war.is_empty() else NONE
	var state := {"phase": SEARCHING if is_searching else shown, "mark": mark_of(record, war, now),
		"record": {"won": int(record["won"]), "lost": int(record["lost"]), "drawn": int(record["drawn"])},
		"size": int(search.get("size", 0)), "since": int(search.get("at", 0)), "war": {}}
	if not is_searching and not war.is_empty():
		state["war"] = _shown(catalog, war, alliance, user_id)
	return state


## A text that is another whenever state_of has something new to say, but for what the clock alone changes.
static func mark_of(record: Dictionary, war: Dictionary, now: int) -> String:
	if not (record["search"] as Dictionary).is_empty():
		return "%s:%d:%d" % [SEARCHING, int(record["search"]["size"]), int(record["search"]["at"])]
	if war.is_empty():
		return NONE
	var entries: Array = war["attacks"]
	return "%s:%s:%d:%d" % [phase(war, now), war["war_id"], entries.size(), entries.filter(
		func(entry: Dictionary) -> bool: return entry["state"] == DONE).size()]


static func _shown(catalog: Catalog, war: Dictionary, alliance: Dictionary, user_id: String) -> Dictionary:
	var side := side_of(war, alliance["alliance_id"])
	var is_in := is_fighting(war, alliance, user_id)
	var made := attacks_of(war, user_id)
	var both := scores(war)
	var sides := []
	for each: int in 2:
		var of: Dictionary = war["sides"][each]
		var roster := (of["roster"] as Array).map(func(person: Dictionary) -> Dictionary:
			var used := attacks_of(war, person["user_id"])
			var row: Dictionary = Catalog.ints(person)
			row.merge(best_against(war, each, person["user_id"]))
			row["attacks"] = used.size()
			row["earned"] = used.reduce(func(sum: int, entry: Dictionary) -> int: return sum + int(entry["stars"]), 0)
			row["hit"] = each != side and made.any(func(entry: Dictionary) -> bool: return entry["target"] == person["user_id"])
			return row)
		sides.append({"alliance_id": of["alliance_id"], "name": of["name"], "emblem": Catalog.ints(of["emblem"]),
			"stars": both[each]["stars"], "destruction": both[each]["destruction"], "roster": roster})
	var defenses := (war["attacks"] as Array).filter(func(entry: Dictionary) -> bool:
		return entry["target"] == user_id and int(entry["side"]) != side and entry["state"] == DONE).map(
		func(entry: Dictionary) -> Dictionary: return {"attack_id": entry["attack_id"],
			"name": person_of(war, int(entry["side"]), entry["user_id"])["name"], "stars": int(entry["stars"]),
			"destruction": int(entry["destruction"]), "at": int(entry["at"]), "battle_rules": entry["battle_rules"]})
	defenses.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["at"] > b["at"] or a["at"] == b["at"] and a["attack_id"] < b["attack_id"])
	var most := int(catalog.online["war"]["attacks"])
	return {"war_id": war["war_id"], "size": int(war["size"]), "battle_at": int(war["battle_at"]), "ends_at": int(war["ends_at"]),
		"mine": sides[side], "theirs": sides[1 - side], "attacks": most, "attacks_left": maxi(0, most - made.size()) if is_in else 0,
		"in_war": is_in, "result": result_of(war, side), "reward": reward_of(catalog, war, user_id), "defenses": defenses}


# --- Internals --------------------------------------------------------------------

## `answer`, which closes `attack`, with its result in the war. A first answer given again has nothing to write and is
## left as it is.
static func _with_result(war: Dictionary, attack: Dictionary, answer: Dictionary) -> Dictionary:
	answer.merge({"record": {}, "war": war if answer["error"] == "" else {}})
	if (answer["writes"] as Array).is_empty():
		return answer
	var closed: Dictionary = answer["writes"][0]["value"]
	var stamp: String = closed["battle_rules"] if AttackRules.was_fought(closed) else ""
	var outcome: Dictionary = answer["outcome"]
	var finished := finish(war, attack["attack_id"], outcome["stars"], outcome["destruction"], stamp)
	for told: Dictionary in [outcome, closed["answer"]["outcome"]]:
		told["war"] = _told(war, attack, finished["gained"])
	answer["writes"].append_array(finished["writes"])
	answer["war"] = finished["war"]
	return answer


## What an outcome says of its war.
static func _told(war: Dictionary, attack: Dictionary, gained: int) -> Dictionary:
	return {"war_id": war["war_id"], "gained": gained,
		"name": person_of(war, side_with(war, attack["defender"]), attack["defender"])["name"]}


static func _check_leads(by: String, alliance: Dictionary) -> String:
	var role := AllianceRules.role_of(alliance, by)
	if role < 0:
		return AllianceRules.ERR_NOT_MEMBER
	return "" if role <= AllianceRules.OFFICER else AllianceRules.ERR_NOT_ALLOWED


## Whether an alliance that is looking for a war still has the members for it.
static func _can_meet(alliance: Dictionary, record: Dictionary) -> bool:
	return (alliance.get("members", []) as Array).size() >= int(record["search"].get("size", 0))


## The stars `entry` adds to its side's score, over what the war has already.
static func _gain(war: Dictionary, entry: Dictionary) -> int:
	return maxi(0, int(entry["stars"]) - int(best_against(war, 1 - int(entry["side"]), entry["target"])["stars"]))


static func _idle(record: Dictionary, now: int) -> Dictionary:
	var after: Dictionary = Catalog.ints(record)
	after["search"] = {}
	after["idle_at"] = now
	return _done([_record(after)], after, {})


static func _end(war: Dictionary, records: Dictionary, winner: int, at: int) -> Dictionary:
	var after: Dictionary = Catalog.ints(war)
	after["closed_at"] = at
	after["winner"] = winner
	var writes := [_war(after)]
	for side: int in 2:
		var id: String = after["sides"][side]["alliance_id"]
		if records.has(id):
			var record: Dictionary = Catalog.ints(records[id])
			record[result_of(after, side)] += 1
			record["idle_at"] = at
			writes.append(_record(record))
	return _done(writes, {}, after)


static func _record(value: Dictionary) -> Dictionary:
	return _write(RECORD, value["alliance_id"], "", value)


static func _war(value: Dictionary) -> Dictionary:
	return _write(WAR, value["war_id"], "", value)


static func _member(user_id: String, wars: Array) -> Dictionary:
	return _write(MEMBER, user_id, user_id, {"user_id": user_id, "wars": wars})


static func _write(collection: String, key: String, user_id: String, value: Dictionary) -> Dictionary:
	return {"collection": collection, "key": key, "user_id": user_id, "value": value}


static func _done(writes: Array, record: Dictionary, war: Dictionary) -> Dictionary:
	return {"error": "", "writes": writes, "events": [], "record": record, "war": war}


static func _refused(error: String) -> Dictionary:
	return {"error": error, "writes": [], "events": [], "record": {}, "war": {}}
