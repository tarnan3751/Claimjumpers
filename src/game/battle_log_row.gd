class_name BattleLogRow
extends RefCounted
## One battle as the Battle log shows it (docs/reference/hud.md, **Battle log**): plain values, so
## the panel (BattleLog) does not know where its rows come from: a raid the base kept (of_raids), or an
## battle with another player, an attack on them or a defense against theirs, from the server's log
## (of_battles). It is presentation: nothing here is
## saved, and nothing changes through it.

## Why a battle fought under rules that have changed since cannot be replayed.
const OLDER_RULES := "Older game\nversion"

## A raid of the base's own, an attack on another player, or a defense against one's.
enum Kind { RAID, ATTACK, DEFENSE }

## What there is to say of a defense's revenge (RevengeRules): nothing, once it can no longer be taken or for an
## attack that was one; that it can be taken, until `revenge_until`; that it has been.
enum Revenge { NONE, OPEN, TAKEN }

var kind: Kind = Kind.RAID
var revenge: Revenge = Revenge.NONE
var revenge_until: int = 0
## The battle's place in BaseState.raids, which its replay is opened by (BaseState.raid_setup), -1 for one
## with another player; and that one's id, which the server gives its replay for, "" for a raid of the base's.
var index: int = -1
var attack_id: String = ""
## The other player's user id, "" for a raid of the base's.
var opponent: String = ""
## What was attacked, or who attacked, and who or what it is.
var title: String
var subtitle: String
var stars: int
## Percent.
var destruction: int
## What the raid took, by resource; what was lost, for a defense.
var loot: Dictionary[String, int] = {}
## How many reinforcements a defense lost.
var units: int
## When it was fought, in unix seconds.
var at: int
## Whether it can be replayed, and why not when it cannot: two short lines.
var replayable: bool = true
var reason: String


## Whether `raid`, one of BaseState.raids, was laid out and fought under today's rules: the string it
## carries is the one they give for a raid of its kind, `expedition_rules` for an expedition's, kept
## without its defender, and `battle_rules` for any other (main.gd's, docs/reference/battle.md, **The
## rules' stamp**). A raid kept before the game stamped them so was fought under older rules.
static func is_current(raid: Dictionary, battle_rules: String, expedition_rules: String) -> bool:
	return str(raid.get("battle_rules", "")) == (expedition_rules if raid.has("expedition") else battle_rules)


## A row per battle in `battles` (OnlineClient.battle_log, the server's rows of this player's attacks and
## defenses, newest first), in its order: whom it was with, the league points it moved for this player, the
## attacker's stars, and what came home, the league's bonus in it, or what a defense lost; replayable when it
## was fought by today's `battle_rules`, which a row kept before the server stamped them does not say; and what
## there is of a revenge at `now`.
static func of_battles(catalog: Catalog, battles: Array, battle_rules: String, now: int) -> Array[BattleLogRow]:
	var rows: Array[BattleLogRow] = []
	for battle: Dictionary in battles:
		var row := BattleLogRow.new()
		row.kind = Kind.DEFENSE if battle["side"] == "defense" else Kind.ATTACK
		row.attack_id = battle["attack_id"]
		row.opponent = battle["opponent"]
		row.title = RaidTargets.one_line(battle["opponent_name"])
		var what := "Revenge" if battle.has("revenge") else "Defense" if row.kind == Kind.DEFENSE else "Attack"
		row.subtitle = "%s · %+d points" % [what, int(battle["points"])]
		match RevengeRules.check(catalog, battle, row.opponent, now) if row.kind == Kind.DEFENSE else RevengeRules.ERR_OVER:
			"":
				row.revenge = Revenge.OPEN
				row.revenge_until = int(battle["at"]) + int(catalog.online["revenge"]["open_seconds"])
			RevengeRules.ERR_TAKEN:
				row.revenge = Revenge.TAKEN
		row.stars = battle["stars"]
		row.destruction = battle["destruction"]
		row.loot = OnlineText.banked(catalog, battle)
		row.units = units_lost(battle)
		row.at = battle["at"]
		row.replayable = battle.get("battle_rules") == battle_rules
		if not row.replayable:
			row.reason = OLDER_RULES
		rows.append(row)
	return rows


## How many reinforcements were lost in `battle`, a row of the server's log: 0 where it has none, or none that can
## be read.
static func units_lost(battle: Dictionary) -> int:
	var lost: Variant = battle.get("reinforcements")
	if not are_units(lost):
		return 0
	var total := 0
	for count: int in (lost as Dictionary).values():
		total += count
	return total


## Whether `lost` is units by type, each a count.
static func are_units(lost: Variant) -> bool:
	return typeof(lost) == TYPE_DICTIONARY and (lost as Dictionary).values().all(func(count: Variant) -> bool:
		return typeof(count) == TYPE_INT and int(count) >= 0)


## `a` and `b`, each newest first, as one list, newest first.
static func merged(a: Array[BattleLogRow], b: Array[BattleLogRow]) -> Array[BattleLogRow]:
	var rows: Array[BattleLogRow] = []
	var i := 0
	for row: BattleLogRow in a:
		while i < b.size() and b[i].at > row.at:
			rows.append(b[i])
			i += 1
		rows.append(row)
	rows.append_array(b.slice(i))
	return rows


## A row per raid of `raids` (BaseState.raids), the newest first, replayable when it is current. A
## saved raid is loaded unchecked (BaseState.from_dict), so one with no battle or no result is passed
## over.
static func of_raids(catalog: Catalog, raids: Array[Dictionary], battle_rules: String,
		expedition_rules: String) -> Array[BattleLogRow]:
	var rows: Array[BattleLogRow] = []
	for i: int in range(raids.size() - 1, -1, -1):
		var raid := raids[i]
		if typeof(raid.get("battle")) != TYPE_DICTIONARY or typeof(raid.get("result")) != TYPE_DICTIONARY:
			continue
		var battle: Dictionary = raid["battle"]
		var result: Dictionary = raid["result"]
		var row := BattleLogRow.new()
		row.index = i
		row.title = "Enemy base"
		if typeof(raid.get("expedition")) == TYPE_DICTIONARY:
			var field: Dictionary = raid["expedition"]
			row.title = RaidTargets.colony_name(maxi(0, BattleMath.whole(battle.get("seed"))))
			row.subtitle = RaidTargets.OUTPOST_OWNER
			var band := Sector.band_of(catalog, BattleMath.whole(field.get("seed")),
				BattleMath.whole(field.get("epoch")), BattleMath.whole(field.get("index")))
			if not band.is_empty():
				row.subtitle += " · CC %d" % OutpostGenerator.outpost_cc(catalog, band, BattleMath.whole(field.get("cc")))
		row.stars = clampi(BattleMath.whole(result.get("stars")), 0, 3)
		row.destruction = clampi(BattleMath.whole(result.get("destruction")), 0, 100)
		if typeof(result.get("loot")) == TYPE_DICTIONARY:
			var taken: Dictionary = result["loot"]
			for res: String in catalog.resources:
				row.loot[res] = maxi(0, BattleMath.whole(taken.get(res, 0)))
		row.at = maxi(0, BattleMath.whole(raid.get("at")))
		row.replayable = is_current(raid, battle_rules, expedition_rules)
		if not row.replayable:
			row.reason = OLDER_RULES
		rows.append(row)
	return rows
