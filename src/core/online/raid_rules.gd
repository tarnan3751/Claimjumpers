class_name RaidRules
extends RefCounted
## The raids of simulated players on a player who is away (docs/reference/online-rules.md, **Raids by
## simulated players**), over online.json's `raids`: when each falls, the army it brings, and the attack
## itself, from its beginning to both sides settled. A raid is an attack like any other: AttackRules and
## BattleVerify decide everything they decide for a player's. Pure logic, like all of src/core.
##
## A player's time away is an `away` object: {"user_id", "from": when they were last seen, "to": when they
## were seen again, "fought": the raids fought so far, "ended_at": when the last of them ended, 0 for
## none}. It is made as they come back (absence) and gone once its raids are fought. Everything about a
## raid follows from it, the player's guard and base and a seed, so working the same raid out twice
## gives the same one.

## Nobody is there to raid (Matchmaking.raider).
const ERR_NOBODY := "no_raider"
## The battle could not be settled as one that was fought, so the raid does not count.
const ERR_UNFOUGHT := "raid_unfought"
## No raid (falls_at).
const NEVER := -1
## Mixed with a raid's seed, so its time, its army and its attack are drawn apart.
const TIME_SALT := 0x71E4A9D3
const ARMY_SALT := 0x2C90F5B7
const ATTACK_SALT := 0x5AD31E86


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


## The army a simulated player of Command Center `cc` raids with, as a base's save holds one: {"army",
## "unit_levels"}. It fills a share of the housing the best Hangars of that level give, drawn between the
## two of housing_pct, with up to `kinds` types drawn among those such a base can train, each taking an
## equal part of the room and the rest going to whichever still fits; every unit at the highest level the
## best Research Lab of that level allows.
static func army_of(catalog: Catalog, cc: int, seed_value: int) -> Dictionary:
	var rules: Dictionary = catalog.online["raids"]
	var rng := SeededRng.new(Sector.mix(ARMY_SALT, seed_value))
	var room := _housing(catalog, cc) * rng.range_int(int(rules["housing_pct"][0]), int(rules["housing_pct"][1])) / 100
	var known: Array[String] = []
	for unit: String in catalog.unit_types():
		var producer := catalog.unit_producer(unit)
		if catalog.max_count(producer, cc) > 0 and _best_level(catalog, producer, cc) >= catalog.unit_producer_level(unit):
			known.append(unit)
	var brought: Array[String] = []
	while brought.size() < int(rules["kinds"]) and not known.is_empty():
		var index := rng.range_int(0, known.size() - 1)
		brought.append(known[index])
		known.remove_at(index)
	var lab := _best_level(catalog, catalog.research_type, cc) if catalog.max_count(catalog.research_type, cc) > 0 else 0
	var levels := {}
	for unit: String in brought:
		levels[unit] = 1
		for level: int in range(2, catalog.unit_max_level(unit) + 1):
			if int(catalog.unit_level_stats(unit, level)["requires_lab"]) <= lab:
				levels[unit] = level
	return {"army": filled(catalog, room, brought), "unit_levels": levels}


## How many of each of `kinds` fill `room` of housing, {unit: count}, each in an equal part of it and the rest going to
## whichever still fits, in the order given; 0 of one that never does.
static func filled(catalog: Catalog, room: int, kinds: Array) -> Dictionary:
	var units := {}
	var left := room
	for unit: String in kinds:
		units[unit] = room / kinds.size() / catalog.unit_housing(unit)
		left -= units[unit] * catalog.unit_housing(unit)
	for unit: String in kinds:
		var more := left / catalog.unit_housing(unit)
		units[unit] += more
		left -= more * catalog.unit_housing(unit)
	return units


## One raid, fought and settled: `raider` and `target` are each {"player", "guard", "base"}, their stored
## objects; `away` is the target's time away, and `at` when the raid begins (falls_at). The raider is given an
## army of its level (army_of) and attacks by a script (ScriptedAttack), its strategy and its deploys
## drawn from `seed_value`; the battle is AttackRules.begin's frozen setup, run by BattleVerify, and ends
## its own length after it began. `ground_seed` and `battle_rules` are begin's `seed_value` and
## `battle_rules`.
##
## The answer is AttackRules.settle's, whose writes hold everything begin wrote too, so a host stores the
## whole raid in one batch and no attack is ever left open by one; with "attack_id" and "ended_at" more.
## The target is met as they were at `at`, unseen since they left, and their guard keeps the time they
## were really last seen. A refusal of begin's comes with nothing to write, and so does a battle that closes as one
## never fought (ERR_UNFOUGHT): a raid takes something or never was.
static func raid(catalog: Catalog, raider: Dictionary, target: Dictionary, away: Dictionary, attack_id: String,
		ground_seed: int, seed_value: int, at: int, battle_rules: String) -> Dictionary:
	var met: Dictionary = (target["guard"] as Dictionary).merged({"last_seen": away["from"]}, true)
	return _fight(catalog, raider, target, met, attack_id, ground_seed, seed_value, at, true, battle_rules)


## A raid at once, for whoever is building the game: `raid` begun at `now` whatever shield the target has
## and however lately they were seen, over in the same second. A shield that stands is not shortened by
## it. Every other rule holds.
static func raid_now(catalog: Catalog, raider: Dictionary, target: Dictionary, attack_id: String, ground_seed: int,
		seed_value: int, now: int, battle_rules: String) -> Dictionary:
	var seen := now - int(catalog.online["matchmaking"]["seen_seconds"])
	var met: Dictionary = (target["guard"] as Dictionary).merged({"last_seen": seen, "shield_until": 0}, true)
	return _fight(catalog, raider, target, met, attack_id, ground_seed, seed_value, now, false, battle_rules)


## A simulated player's battle from its frozen `setup`, its strategy and its deploys drawn from `seed_value`: what
## BattleVerify makes of it. Fought once as the attacker's game would, for the commands it accepts, and once as the
## server's check.
static func fought_out(catalog: Catalog, setup: Dictionary, seed_value: int) -> Dictionary:
	var rng := SeededRng.new(Sector.mix(ATTACK_SALT, seed_value))
	var strategy := ScriptedAttack.STRATEGIES[rng.range_int(0, ScriptedAttack.STRATEGIES.size() - 1)]
	var planned := ScriptedAttack.commands(catalog, setup, strategy, seed_value)
	var fought := BattleSim.run(catalog, setup.merged({"commands": planned}, true))
	return BattleVerify.run(catalog, setup.merged({"commands": fought["commands"]}, true), fought)


# --- Internals -----------------------------------------------------------------

## The raid on `target` with their guard as `met`; `lasts`: whether it ends its battle's length after `at`.
static func _fight(catalog: Catalog, raider: Dictionary, target: Dictionary, met: Dictionary, attack_id: String,
		ground_seed: int, seed_value: int, at: int, lasts: bool, battle_rules: String) -> Dictionary:
	var base: Dictionary = (raider["base"] as Dictionary).merged(
		army_of(catalog, int(raider["player"]["cc"]), seed_value), true)
	var begun := AttackRules.begin(catalog, base, raider["guard"], target["base"], met, attack_id, ground_seed, at,
		battle_rules)
	if begun["error"] != "":
		return _no_raid(begun["error"], attack_id)
	var guards := {}
	for write: Dictionary in begun["writes"]:
		if write["collection"] == AttackRules.GUARD:
			guards[write["user_id"]] = write["value"]
	var attack: Dictionary = begun["attack"]
	var verified := fought_out(catalog, attack["setup"], seed_value)
	var ended_at := at
	if lasts and verified["refused"] == "":
		ended_at += (int(verified["result"]["ticks"]) + BattleSim.TICKS_PER_SECOND - 1) / BattleSim.TICKS_PER_SECOND
	var answer := AttackRules.settle(catalog, attack, verified, raider["player"], target["player"], base, target["base"],
		guards[raider["guard"]["user_id"]], guards[target["guard"]["user_id"]], ended_at)
	if answer["error"] != "" or answer["outcome"]["state"] != AttackRules.SETTLED:
		return _no_raid(answer["error"] if answer["error"] != "" else ERR_UNFOUGHT, attack_id)
	for write: Dictionary in answer["writes"]:
		if write["collection"] == AttackRules.GUARD and write["user_id"] == target["guard"]["user_id"]:
			write["value"]["last_seen"] = int(target["guard"]["last_seen"])
			write["value"]["shield_until"] = maxi(write["value"]["shield_until"], int(target["guard"]["shield_until"]))
	answer["attack_id"] = attack_id
	answer["ended_at"] = ended_at
	return answer


static func _no_raid(error: String, attack_id: String) -> Dictionary:
	return {"error": error, "writes": [], "events": [], "corrected": false, "outcome": {}, "attack_id": attack_id,
		"ended_at": 0}


## The housing of a base of Command Center `cc` with every Hangar it may have, at the highest level it may.
static func _housing(catalog: Catalog, cc: int) -> int:
	var type := catalog.housing_type
	return catalog.max_count(type, cc) * int(catalog.level_stats(type, _best_level(catalog, type, cc)).get("capacity", 0))


## The highest level of `type` a Command Center of level `cc` allows; 0 when none.
static func _best_level(catalog: Catalog, type: String, cc: int) -> int:
	for level: int in range(catalog.max_level(type), 0, -1):
		if int(catalog.level_stats(type, level).get("requires_cc", 1)) <= cc:
			return level
	return 0
