class_name AttackRules
extends RefCounted
## An attack on another player's base, from both sides (docs/reference/online-rules.md): beginning
## it, settling it with the battle the server verified, and closing one that was never fought. Pure
## logic, like all of src/core: the stored objects come in with `now`, and what comes out is
##   {"error": "" or a code,
##    "writes": [{"collection", "key", "user_id", "value"}, ...], which the host stores in one batch,
##    "events": [{"user_id", "event": a BaseState command with its `seq`}, ...]}
## with more keys per rule, always all of them. A host keeps nothing else, and an error comes with
## nothing to store.
##
## Objects may come as parsed JSON, floats included; none is changed. They are the host's own: a save a
## client uploads goes through BaseSnapshot.check_save and stored before it is one of them. A host
## links a base (BaseState's `link`) with the user id as its account, and a rule given a base checks
## it: an unlinked one can receive no event, so it takes no part in an attack.
##
## **An attack in a war** (WarRules, which calls these) is on a frozen copy of a base: begin_war, settle_war, expire_war and
## abandon_war do on the attacker's side what the others do, and nothing on the defender's. It asks no level, shield or
## presence and locks nobody; it moves no points, shortens no shield, brings no loot and is in nobody's log. Its object is
## an `attacks` one like any, with "war": {"war_id"} more.

const BASE := "base"
const PLAYER := "player"
const GUARD := "guard"
const ATTACKS := "attacks"
const BATTLE_LOG := "battle_log"

## An attack's state.
const OPEN := "open"
const SETTLED := "settled"
const EXPIRED := "expired"

const ERR_NO_RULES := "no_online_rules"
const ERR_SELF := "own_base"
const ERR_ATTACKING := "attack_open"
const ERR_NO_ARMY := "no_army"
const ERR_NOT_EXPIRED := "not_expired"
const ERR_BAD_ID := "bad_attack_id"
const ERR_WRONG_PLAYER := "wrong_player"
const ERR_BAD_BATTLE := "bad_battle"


## A new player's `guard`: shielded, nobody attacking, seen now on `device`.
##   {"user_id", "shield_until", "last_seen", "device",
##    "lock": {} or {"attacker", "attack_id", "until"}: the attack open on this player,
##    "attacking": {} or {"attack_id", "until"}: the attack this player has open}
## A lock and an open attack end at `until` whether or not anything released them. Each has "reinforcements" more, {unit:
## count}, while the battle has some of this player's in it: those the lock's battle is defended with, those they attack
## with (committed).
static func new_guard(catalog: Catalog, user_id: String, device: String, now: int) -> Dictionary:
	return {"user_id": user_id, "shield_until": ShieldRules.new_player_until(catalog, now), "last_seen": now,
		"device": device, "lock": {}, "attacking": {}}


## Whether the attack can begin at `now`; "" or a code.
static func check_begin(catalog: Catalog, attacker_base: Dictionary, attacker_guard: Dictionary,
		defender_base: Dictionary, defender_guard: Dictionary, now: int) -> String:
	if catalog.online.is_empty():
		return ERR_NO_RULES
	return _check_begin(catalog, _advanced(catalog, attacker_base, now), attacker_guard,
		_advanced(catalog, defender_base, now), defender_guard, now)


## Begins an attack: freezes the battle's setup (the attacker's army with their reinforcements in it, abilities
## and levels, the defender's buildings, stores and reinforcements, both advanced to `now`, and the seed), locks the
## defender until the attack expires and takes the attack's cost off the attacker's shield. Nothing is spent yet.
## `battle_rules` is the stamp of the rules that will play it (BattleSim.rules_stamp), kept as it
## comes. `revenge` is the row of the attacker's own log that the attack avenges (RevengeRules), {} for an attack
## that is none: it is written as taken with the rest, and the attack keeps its id as "revenge_of".
## The answer adds "attack", the object written, {} with an error.
##
## The sim knows one army. How many of it are reinforcements, when there are any, stands beside it in the setup as
## `attacker.reinforcements`, which the sim does not read and settle does. The defender's are their garrison,
## `defender.garrison`, there only when there is one.
##
## A unit is in one battle at a time, and the battle that froze it first has it: each side brings what it holds less what
## its other battle has of it (committed), and its guard keeps what this one has.
static func begin(catalog: Catalog, attacker_base: Dictionary, attacker_guard: Dictionary,
		defender_base: Dictionary, defender_guard: Dictionary, attack_id: String, seed_value: int, now: int,
		battle_rules: String = "", revenge: Dictionary = {}) -> Dictionary:
	if catalog.online.is_empty():
		return _not_begun(ERR_NO_RULES)
	if attack_id.is_empty():
		return _not_begun(ERR_BAD_ID)
	var attacker := _advanced(catalog, attacker_base, now)
	var defender := _advanced(catalog, defender_base, now)
	var error := _check_begin(catalog, attacker, attacker_guard, defender, defender_guard, now)
	if error == "" and not revenge.is_empty():
		error = RevengeRules.check(catalog, revenge, defender_guard["user_id"], now)
	if error != "":
		return _not_begun(error)
	var mine: Dictionary = Catalog.ints(attacker_guard)
	var theirs: Dictionary = Catalog.ints(defender_guard)
	var expires_at := now + catalog.battle_seconds + int(catalog.online["attack"]["grace_seconds"])
	var lent := _free(attacker, attacker_guard, now)
	var garrison := BaseSnapshot.garrison_of(defender, committed(theirs["attacking"], now))
	var met := BaseSnapshot.defender_of(defender)
	theirs["lock"] = {"attacker": mine["user_id"], "attack_id": attack_id, "until": expires_at}
	if not garrison.is_empty():
		met["garrison"] = garrison
		theirs["lock"]["reinforcements"] = garrison["units"]
	var attack := _opened(attack_id, attacker, lent, theirs["user_id"], met, seed_value, now, expires_at, battle_rules)
	mine["shield_until"] = ShieldRules.after_attacking(catalog, int(mine["shield_until"]), now)
	mine["attacking"] = _attacking(attack, lent)
	var writes := [_write(ATTACKS, attack_id, "", attack), _own(GUARD, mine), _own(GUARD, theirs)]
	if not revenge.is_empty():
		attack["revenge_of"] = revenge["attack_id"]
		writes.append(_write(BATTLE_LOG, revenge["attack_id"], mine["user_id"], RevengeRules.taken(revenge, attack_id)))
	return {"error": "", "writes": writes, "events": [], "attack": attack.duplicate(true)}


## Settles an attack with `verified`, what the server's own run of the battle gave (BattleVerify.run):
## {"result": BattleSim's result, "matches": whether the attacker's claim agreed, "refused": why the
## battle could not be run, or ""}. The attacker's base gets `attack_settled` (the units and abilities spent, of
## each type deployed the reinforcements that were frozen in the setup first, the loot and the win bonus banked), the
## defender's `defense_loss` (the loot, and the reinforcements that fell, no more than the setup has or are held); the points
## move, the defender
## earns a shield, the lock is released and each side gets a row in its log. A refused battle,
## or one that comes at or after the attack's expiry, closes as `expire` does.
##
## The answer adds "corrected" (the attacker's claim does not stand) and "outcome" ({"attack_id",
## "state", "refused", "stars", "destruction", "loot", "bonus", "points": the attacker's change}).
## It is kept with the attack: settling or expiring one that is closed gives the first answer
## again, with nothing to write. An error comes with "corrected" false and "outcome" {}:
## `wrong_player` when a card, a guard or a base is not the attack's player's, `bad_battle` when `verified` is
## not what BattleVerify gives; the attack stays open.
static func settle(catalog: Catalog, attack: Dictionary, verified: Dictionary, attacker_player: Dictionary,
		defender_player: Dictionary, attacker_base: Dictionary, defender_base: Dictionary,
		attacker_guard: Dictionary, defender_guard: Dictionary, now: int) -> Dictionary:
	if attack["state"] != OPEN:
		return _first_answer(attack)
	if not _are_theirs(attack, attacker_player, defender_player, attacker_guard, defender_guard) \
			or not _is_linked(attacker_base, attack["attacker"]) or not _is_linked(defender_base, attack["defender"]):
		return _not_closed(ERR_WRONG_PLAYER)
	if not _is_verified(verified):
		return _not_closed(ERR_BAD_BATTLE)
	var refused: String = verified["refused"]
	if refused != "" or now >= int(attack["expires_at"]):
		return _close_unfought(catalog, attack, refused, true, attacker_player, defender_player, attacker_guard,
			defender_guard, now)
	var id := str(attack["attack_id"])
	var result: Dictionary = Catalog.ints(verified["result"])
	var stars: int = result["stars"]
	var loot: Dictionary = result["loot"]
	var attacker := _advanced(catalog, attacker_base, now)
	var defender := _advanced(catalog, defender_base, now)
	var tier := LeagueRules.tier_of(catalog, int(attacker_player["points"]))
	var bonus := LeagueRules.bonus(catalog, tier, stars, attacker.capacities())
	var banked := {}
	var taken := {}
	for res: String in catalog.resources:
		banked[res] = int(loot.get(res, 0)) + bonus[res]
		taken[res] = mini(int(loot.get(res, 0)), defender.resources[res])
	var settled := _spending(attacker, attack, result, banked)
	var loss := {"op": "defense_loss", "seq": defender.online_seq + 1, "attack_id": id, "loot": loot}
	var fallen := _fallen_of(attack["setup"], result.get("garrison_lost", {}), defender)
	if not fallen.is_empty():
		loss["reinforcements"] = fallen
	for error: String in [attacker.apply(settled, now), defender.apply(loss, now)]:
		if error != "":
			return _not_closed(error)
	var closed := _fought(attack, result)
	var outcome := {"attack_id": id, "state": SETTLED, "refused": "", "stars": stars,
		"destruction": result["destruction"], "loot": loot, "bonus": bonus}
	var events := [{"user_id": closed["attacker"], "event": settled}, {"user_id": closed["defender"], "event": loss}]
	var answer := _close(catalog, closed, outcome, taken, fallen, events, not verified["matches"], attacker_player,
		defender_player, attacker_guard, defender_guard, now)
	answer["writes"].append(_next_base(closed["attacker"], attacker, attacker_base))
	answer["writes"].append(_next_base(closed["defender"], defender, defender_base))
	return answer


## Closes an attack that expired unsubmitted: a defeat with no commands, so the points of one are
## lost and nothing else changes hands. No base changes and there is no event. It answers as `settle`
## does; its errors are `wrong_player`, and `not_expired` before the attack's `expires_at`.
static func expire(catalog: Catalog, attack: Dictionary, attacker_player: Dictionary, defender_player: Dictionary,
		attacker_guard: Dictionary, defender_guard: Dictionary, now: int) -> Dictionary:
	if attack["state"] != OPEN:
		return _first_answer(attack)
	if not _are_theirs(attack, attacker_player, defender_player, attacker_guard, defender_guard):
		return _not_closed(ERR_WRONG_PLAYER)
	if now < int(attack["expires_at"]):
		return _not_closed(ERR_NOT_EXPIRED)
	return _close_unfought(catalog, attack, "", false, attacker_player, defender_player, attacker_guard, defender_guard, now)


## Closes an open attack before its time, as `expire` would have at its end: for an attacker whose base has
## been replaced, so that nothing of the old one's battle comes to the new.
static func abandon(catalog: Catalog, attack: Dictionary, attacker_player: Dictionary, defender_player: Dictionary,
		attacker_guard: Dictionary, defender_guard: Dictionary, now: int) -> Dictionary:
	if attack["state"] != OPEN:
		return _first_answer(attack)
	if not _are_theirs(attack, attacker_player, defender_player, attacker_guard, defender_guard):
		return _not_closed(ERR_WRONG_PLAYER)
	return _close_unfought(catalog, attack, "", false, attacker_player, defender_player, attacker_guard, defender_guard, now)


# --- An attack in a war ------------------------------------------------------------

## Begins an attack in the war `war_id` on `met`, a battle's defender as the war froze it, which is `defender_id`'s base.
## The answer is begin's, and so are its refusals as far as they are the attacker's own.
static func begin_war(catalog: Catalog, attacker_base: Dictionary, attacker_guard: Dictionary, defender_id: String,
		met: Dictionary, attack_id: String, seed_value: int, now: int, battle_rules: String, war_id: String) -> Dictionary:
	if catalog.online.is_empty():
		return _not_begun(ERR_NO_RULES)
	if attack_id.is_empty():
		return _not_begun(ERR_BAD_ID)
	var attacker := _advanced(catalog, attacker_base, now)
	if not _is_same(attacker.online_account, attacker_guard.get("user_id")):
		return _not_begun(ERR_WRONG_PLAYER)
	if attacker.online_account == defender_id:
		return _not_begun(ERR_SELF)
	if _is_attacking(attacker_guard, now):
		return _not_begun(ERR_ATTACKING)
	if not _has_army(attacker, attacker_guard, now):
		return _not_begun(ERR_NO_ARMY)
	var lent := _free(attacker, attacker_guard, now)
	var attack := _opened(attack_id, attacker, lent, defender_id, Catalog.ints(met), seed_value, now,
		now + catalog.battle_seconds + int(catalog.online["attack"]["grace_seconds"]), battle_rules)
	attack["war"] = {"war_id": war_id}
	var mine: Dictionary = Catalog.ints(attacker_guard)
	mine["attacking"] = _attacking(attack, lent)
	return {"error": "", "writes": [_write(ATTACKS, attack_id, "", attack), _own(GUARD, mine)], "events": [],
		"attack": attack.duplicate(true)}


## Settles one with `verified`, as settle does: the units and abilities are spent, and that is all it does to anybody.
static func settle_war(catalog: Catalog, attack: Dictionary, verified: Dictionary, attacker_base: Dictionary,
		attacker_guard: Dictionary, now: int) -> Dictionary:
	if attack["state"] != OPEN:
		return _first_answer(attack)
	if not _is_same(attacker_guard.get("user_id"), attack["attacker"]) or not _is_linked(attacker_base, attack["attacker"]):
		return _not_closed(ERR_WRONG_PLAYER)
	if not _is_verified(verified):
		return _not_closed(ERR_BAD_BATTLE)
	var refused: String = verified["refused"]
	if refused != "" or now >= int(attack["expires_at"]):
		return _close_war_unfought(attack, refused, true, attacker_guard)
	var result: Dictionary = Catalog.ints(verified["result"])
	var attacker := _advanced(catalog, attacker_base, now)
	var settled := _spending(attacker, attack, result, {})
	var error := attacker.apply(settled, now)
	if error != "":
		return _not_closed(error)
	var closed := _fought(attack, result)
	var answer := _close_war(closed, _war_outcome(closed, "", int(result["stars"]), int(result["destruction"])),
		[{"user_id": closed["attacker"], "event": settled}], not verified["matches"], attacker_guard)
	answer["writes"].append(_next_base(closed["attacker"], attacker, attacker_base))
	return answer


## Closes one that expired unsubmitted, and one before its time, as expire and abandon do: no star, and nothing spent.
static func expire_war(attack: Dictionary, attacker_guard: Dictionary, now: int) -> Dictionary:
	if attack["state"] == OPEN and now < int(attack["expires_at"]):
		return _not_closed(ERR_NOT_EXPIRED)
	return abandon_war(attack, attacker_guard)


static func abandon_war(attack: Dictionary, attacker_guard: Dictionary) -> Dictionary:
	if attack["state"] != OPEN:
		return _first_answer(attack)
	if not _is_same(attacker_guard.get("user_id"), attack["attacker"]):
		return _not_closed(ERR_WRONG_PLAYER)
	return _close_war_unfought(attack, "", false, attacker_guard)


## A battle in a war that the server fought for a simulated player, whose army is `side`, a setup's attacker, from its
## beginning to its end, as the `attacks` object of any that is over: for a player to see again. `run` gives what
## BattleVerify makes of a setup: run(setup: Dictionary) -> Dictionary. {} when the battle could not be run.
static func fought_in_war(attack_id: String, attacker_id: String, side: Dictionary, defender_id: String, met: Dictionary,
		seed_value: int, at: int, battle_rules: String, war_id: String, run: Callable) -> Dictionary:
	var attack := _object(attack_id, attacker_id, side, defender_id, Catalog.ints(met), seed_value, at, at, battle_rules)
	attack["war"] = {"war_id": war_id}
	var verified: Dictionary = run.call(attack["setup"])
	if verified["refused"] != "":
		return {}
	var closed := _fought(attack, Catalog.ints(verified["result"]))
	closed["answer"] = {"events": [], "corrected": false, "outcome": _war_outcome(closed, "", int(closed["result"]["stars"]),
		int(closed["result"]["destruction"]))}
	return closed


## Whether an attack was fought: settled, with at least one unit deployed. Only such a one earns the
## attacker another set of targets (Matchmaking.refresh_seconds_left).
static func was_fought(attack: Dictionary) -> bool:
	if attack["state"] != SETTLED:
		return false
	var deployed: Dictionary = attack["result"]["deployed"]
	return deployed.values().any(func(count: Variant) -> bool: return int(count) > 0)


## What a guard's `lock` or `attacking` has of the player's reinforcements in its battle, {unit: count}: none once its
## `until` has come, since a battle settled from then on closes as never fought and spends nothing.
static func committed(entry: Dictionary, now: int) -> Dictionary:
	return entry.get("reinforcements", {}) if not entry.is_empty() and int(entry["until"]) > now else {}


# --- Internals -----------------------------------------------------------------

static func _check_begin(catalog: Catalog, attacker: BaseState, attacker_guard: Dictionary, defender: BaseState,
		defender_guard: Dictionary, now: int) -> String:
	if not _is_same(attacker.online_account, attacker_guard.get("user_id")) \
			or not _is_same(defender.online_account, defender_guard.get("user_id")):
		return ERR_WRONG_PLAYER
	if attacker_guard["user_id"] == defender_guard["user_id"]:
		return ERR_SELF
	if _is_attacking(attacker_guard, now):
		return ERR_ATTACKING
	var error := Matchmaking.check_levels(catalog, attacker.cc_level(), defender.cc_level())
	if error == "":
		error = Matchmaking.check_guard(catalog, defender_guard, now)
	if error == "" and not _has_army(attacker, attacker_guard, now):
		error = ERR_NO_ARMY
	return error


static func _is_attacking(guard: Dictionary, now: int) -> bool:
	var attacking: Dictionary = guard["attacking"]
	return not attacking.is_empty() and int(attacking["until"]) > now


static func _has_army(attacker: BaseState, guard: Dictionary, now: int) -> bool:
	return attacker.housing_used() > 0 or not _free(attacker, guard, now).is_empty()


## The `attacks` object of a battle that begins at `now`: the attacker's army with `lent`, their reinforcements, in it
## against `met`, the setup's defender.
static func _opened(attack_id: String, attacker: BaseState, lent: Dictionary, defender_id: String, met: Dictionary,
		seed_value: int, now: int, expires_at: int, battle_rules: String) -> Dictionary:
	var save := attacker.to_dict()
	var army: Dictionary = save["army"]
	for unit: String in lent:
		army[unit] = int(army.get(unit, 0)) + int(lent[unit])
	var side := {"army": army, "unit_levels": save["unit_levels"], "abilities": save["abilities"]["stock"],
		"ability_levels": save["abilities"]["levels"]}
	if not lent.is_empty():
		side["reinforcements"] = lent
	return _object(attack_id, attacker.online_account, side, defender_id, met, seed_value, now, expires_at, battle_rules)


## The same between `side` and `met`, a setup's two sides.
static func _object(attack_id: String, attacker_id: String, side: Dictionary, defender_id: String, met: Dictionary,
		seed_value: int, now: int, expires_at: int, battle_rules: String) -> Dictionary:
	return {
		"attack_id": attack_id,
		"attacker": attacker_id,
		"defender": defender_id,
		# The seed a number JSON's floats hold exactly, and all SeededRng reads of one.
		"setup": {"seed": seed_value & SeededRng.MASK_32, "attacker": side, "defender": met, "commands": []},
		"commands": [],
		"result": {},
		"battle_rules": battle_rules,
		"begun_at": now,
		"expires_at": expires_at,
		"state": OPEN,
		"answer": {},
	}


## The attacker's `attacking` while `attack` is open, `lent` of their reinforcements in it.
static func _attacking(attack: Dictionary, lent: Dictionary) -> Dictionary:
	var attacking := {"attack_id": attack["attack_id"], "until": attack["expires_at"]}
	if not lent.is_empty():
		attacking["reinforcements"] = lent
	return attacking


## The event that spends what a battle's `result` took of the attacker's base and banks `loot`.
static func _spending(attacker: BaseState, attack: Dictionary, result: Dictionary, loot: Dictionary) -> Dictionary:
	var event := {"op": "attack_settled", "seq": attacker.online_seq + 1, "attack_id": str(attack["attack_id"]),
		"deployed": result["deployed"], "abilities_used": result["abilities_used"], "loot": loot}
	var lent := _lent_of(attack["setup"], result["deployed"])
	if not lent.is_empty():
		event["reinforcements"] = lent
	return event


## A copy of `attack` closed with the battle that gave `result`, which goes into it without its commands.
static func _fought(attack: Dictionary, result: Dictionary) -> Dictionary:
	var closed: Dictionary = Catalog.ints(attack)
	closed["commands"] = result["commands"]
	result.erase("commands")
	closed["result"] = result
	closed["state"] = SETTLED
	return closed


## A copy of the attacker's guard without the attack `id`, if it is still the one open.
static func _released(guard: Dictionary, id: String) -> Dictionary:
	var mine: Dictionary = Catalog.ints(guard)
	if mine["attacking"].get("attack_id", "") == id:
		mine["attacking"] = {}
	return mine


## The reinforcements a player can attack with, {unit: count}: those held less those defending their base in an attack that
## is open on it.
static func _free(attacker: BaseState, guard: Dictionary, now: int) -> Dictionary[String, int]:
	var defending := committed(guard["lock"], now)
	var free: Dictionary[String, int] = {}
	for unit: String in attacker.reinforcements:
		var count := attacker.reinforcements[unit] - int(defending.get(unit, 0))
		if count > 0:
			free[unit] = count
	return free


## How many of the units `fallen` in a setup's battle the defender loses: no more of a type than the setup's garrison had,
## so units given during the battle are not lost in it, nor than the base holds, since another may have taken its place.
static func _fallen_of(setup: Dictionary, fallen: Dictionary, defender: BaseState) -> Dictionary:
	var frozen: Dictionary = setup["defender"].get("garrison", {}).get("units", {})
	var lost := {}
	for unit: String in fallen:
		var count := mini(mini(int(fallen[unit]), int(frozen.get(unit, 0))), defender.reinforcements.get(unit, 0))
		if count > 0:
			lost[unit] = count
	return lost


## How many of the units `deployed` in a setup's battle were reinforcements: of each type those first. By the
## setup and not by what the base holds now, so units given during the battle are not spent in it.
static func _lent_of(setup: Dictionary, deployed: Dictionary) -> Dictionary:
	var held: Dictionary = setup["attacker"].get("reinforcements", {})
	var lent := {}
	for unit: String in deployed:
		var count := mini(int(deployed[unit]), int(held.get(unit, 0)))
		if count > 0:
			lent[unit] = count
	return lent


static func _are_theirs(attack: Dictionary, attacker_player: Dictionary, defender_player: Dictionary,
		attacker_guard: Dictionary, defender_guard: Dictionary) -> bool:
	return _is_same(attacker_player.get("user_id"), attack["attacker"]) \
		and _is_same(attacker_guard.get("user_id"), attack["attacker"]) \
		and _is_same(defender_player.get("user_id"), attack["defender"]) \
		and _is_same(defender_guard.get("user_id"), attack["defender"])


## Whether a stored base is linked to the account `user_id`.
static func _is_linked(base: Dictionary, user_id: Variant) -> bool:
	var online: Variant = base.get("online")
	return typeof(online) == TYPE_DICTIONARY and _is_same((online as Dictionary).get("account"), user_id)


## Whether two values are one user's id: the types first, since comparing a String with a number is
## an error.
static func _is_same(a: Variant, b: Variant) -> bool:
	return typeof(a) == TYPE_STRING and typeof(b) == TYPE_STRING and a != "" and a == b


## Whether `verified` has the shape of BattleVerify's answer, every part of the result that settling
## reads or keeps included; a refused battle has no result to look at.
static func _is_verified(verified: Dictionary) -> bool:
	if typeof(verified.get("refused")) != TYPE_STRING or typeof(verified.get("matches")) != TYPE_BOOL \
			or typeof(verified.get("result")) != TYPE_DICTIONARY:
		return false
	if verified["refused"] != "":
		return true
	var result: Dictionary = verified["result"]
	for field: String in ["stars", "destruction", "ticks", "hash"]:
		if BaseState.bounded_whole(result.get(field)) < 0:
			return false
	if int(result["stars"]) > 3 or int(result["destruction"]) > 100 or typeof(result.get("commands")) != TYPE_ARRAY:
		return false
	for command: Variant in result["commands"]:
		if typeof(command) != TYPE_DICTIONARY:
			return false
	# A battle without a garrison lost none, and says nothing of it.
	var lost: Variant = result.get("garrison_lost", {})
	for amounts: Variant in [result.get("deployed"), result.get("abilities_used"), result.get("loot"), lost]:
		if typeof(amounts) != TYPE_DICTIONARY:
			return false
		for key: Variant in amounts:
			if BaseState.bounded_whole(amounts[key]) < 0:
				return false
	return true


static func _close_unfought(catalog: Catalog, attack: Dictionary, refused: String, corrected: bool,
		attacker_player: Dictionary, defender_player: Dictionary, attacker_guard: Dictionary,
		defender_guard: Dictionary, now: int) -> Dictionary:
	var closed: Dictionary = Catalog.ints(attack)
	closed["state"] = EXPIRED
	var outcome := {"attack_id": closed["attack_id"], "state": EXPIRED, "refused": refused, "stars": 0,
		"destruction": 0, "loot": {}, "bonus": {}}
	return _close(catalog, closed, outcome, {}, {}, [], corrected, attacker_player, defender_player, attacker_guard,
		defender_guard, now)


## What every closed attack shares: the points, the shield, the lock and the open attack released (each
## only if it is still this attack's), the logs, and the answer kept in `attack`, which is
## the caller's own copy. `taken` is what the defender really lost, and `fallen` which of their reinforcements.
static func _close(catalog: Catalog, attack: Dictionary, outcome: Dictionary, taken: Dictionary, fallen: Dictionary,
		events: Array, corrected: bool, attacker_player: Dictionary, defender_player: Dictionary, attacker_guard: Dictionary,
		defender_guard: Dictionary, now: int) -> Dictionary:
	var id: String = attack["attack_id"]
	var stars: int = outcome["stars"]
	var attacker: Dictionary = Catalog.ints(attacker_player)
	var defender: Dictionary = Catalog.ints(defender_player)
	var points := LeagueRules.points_for(catalog, attacker["points"], defender["points"], stars)
	outcome["points"] = points
	attacker["points"] += points
	defender["points"] -= points
	for player: Dictionary in [attacker, defender]:
		player["tier"] = LeagueRules.tier_of(catalog, player["points"])
	var mine := _released(attacker_guard, id)
	var theirs: Dictionary = Catalog.ints(defender_guard)
	if theirs["lock"].get("attack_id", "") == id:
		theirs["lock"] = {}
	if stars > 0:
		theirs["shield_until"] = maxi(theirs["shield_until"], now + ShieldRules.shield_after(catalog, stars))
	attack["answer"] = {"events": events, "corrected": corrected, "outcome": outcome}
	var answer := _first_answer(attack)
	var defense := _row(RevengeRules.DEFENSE, defender, attacker, outcome, taken, {}, -points, attack["battle_rules"], now)
	if not fallen.is_empty():
		defense["value"]["reinforcements"] = fallen
	answer["writes"] = [
		_write(ATTACKS, id, "", attack),
		_own(PLAYER, attacker), _own(PLAYER, defender),
		_own(GUARD, mine), _own(GUARD, theirs),
		_row("attack", attacker, defender, outcome, outcome["loot"], outcome["bonus"], points, attack["battle_rules"], now),
		defense,
	]
	if attack.has("revenge_of"):
		for write: Dictionary in answer["writes"]:
			if write["collection"] == BATTLE_LOG:
				write["value"]["revenge"] = true
	return answer


static func _war_outcome(attack: Dictionary, refused: String, stars: int, destruction: int) -> Dictionary:
	return {"attack_id": attack["attack_id"], "state": attack["state"], "refused": refused, "stars": stars,
		"destruction": destruction, "loot": {}, "bonus": {}, "points": 0}


static func _close_war_unfought(attack: Dictionary, refused: String, corrected: bool, attacker_guard: Dictionary) -> Dictionary:
	var closed: Dictionary = Catalog.ints(attack)
	closed["state"] = EXPIRED
	return _close_war(closed, _war_outcome(closed, refused, 0, 0), [], corrected, attacker_guard)


## What every closed attack of a war shares: the attacker's guard lets go of it, and the answer is kept in `attack`, which
## is the caller's own copy and the first of the writes.
static func _close_war(attack: Dictionary, outcome: Dictionary, events: Array, corrected: bool,
		attacker_guard: Dictionary) -> Dictionary:
	attack["answer"] = {"events": events, "corrected": corrected, "outcome": outcome}
	var answer := _first_answer(attack)
	answer["writes"] = [_write(ATTACKS, attack["attack_id"], "", attack), _own(GUARD, _released(attacker_guard, attack["attack_id"]))]
	return answer


## The answer kept with a closed attack, with nothing to write.
static func _first_answer(attack: Dictionary) -> Dictionary:
	var answer: Dictionary = Catalog.ints(attack["answer"])
	answer["error"] = ""
	answer["writes"] = []
	return answer


## One side's row of the battle log. `loot` is what the attacker took or the defender lost; `battle_rules`
## the attack's stamp, so that a player sees which battles today's rules can still replay.
static func _row(side: String, player: Dictionary, opponent: Dictionary, outcome: Dictionary, loot: Dictionary,
		bonus: Dictionary, points: int, battle_rules: String, now: int) -> Dictionary:
	return _write(BATTLE_LOG, outcome["attack_id"], player["user_id"], {
		"attack_id": outcome["attack_id"], "side": side, "opponent": opponent["user_id"],
		"opponent_name": opponent["name"], "stars": outcome["stars"], "destruction": outcome["destruction"],
		"loot": loot, "bonus": bonus, "points": points, "battle_rules": battle_rules, "at": now})


static func _advanced(catalog: Catalog, base: Dictionary, now: int) -> BaseState:
	var state := BaseState.from_dict(catalog, base)
	state.advance_to(now)
	return state


## The write of a base an event was applied to: the next revision, by the device that wrote it last.
static func _next_base(user_id: String, state: BaseState, before: Dictionary) -> Dictionary:
	return _write(BASE, user_id, user_id, BaseSnapshot.stored_state(state, int(before["rev"]) + 1, str(before["device"])))


## The write of an object a player has one of, keyed by the player.
static func _own(collection: String, value: Dictionary) -> Dictionary:
	return _write(collection, value["user_id"], value["user_id"], value)


static func _write(collection: String, key: String, user_id: String, value: Dictionary) -> Dictionary:
	return {"collection": collection, "key": key, "user_id": user_id, "value": value}


static func _not_begun(error: String) -> Dictionary:
	return {"error": error, "writes": [], "events": [], "attack": {}}


static func _not_closed(error: String) -> Dictionary:
	return {"error": error, "writes": [], "events": [], "corrected": false, "outcome": {}}
