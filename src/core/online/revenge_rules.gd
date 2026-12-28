class_name RevengeRules
extends RefCounted
## When a player may attack whoever attacked them, outside the players they are offered
## (docs/reference/online-rules.md, **Revenge**). The right to it is the defense's own row in their battle log
## (AttackRules): there is no other record of it, so one that has left the log is gone. Pure logic, like all of
## src/core.
##
## AttackRules.begin takes the row, asks check and writes the row with "revenged", the id of the attack that took
## it, in the batch that begins the attack: a revenge is used up as it begins, whatever comes of it, and never by
## a beginning that was refused. The rows of an attack that was one say so with "revenge" true.

const DEFENSE := "defense"

## No defense of the player's against that attacker in their log.
const ERR_NO_DEFENSE := "no_such_defense"
const ERR_TAKEN := "revenge_taken"
const ERR_OVER := "revenge_over"
## The defense was against a revenge, which cannot be avenged, or two players could go on for ever.
const ERR_ANSWERED := "revenge_answered"


## Whether the player whose log has `row` may avenge it on `target` at `now`; "" or a code. `row` may be anything
## of an object, {} for none.
static func check(catalog: Catalog, row: Dictionary, target: String, now: int) -> String:
	var at := BaseState.bounded_whole(row.get("at"))
	if not _is_text(row.get("attack_id"), "") or not _is_text(row.get("side"), DEFENSE) or target == "" \
			or not _is_text(row.get("opponent"), target) or at < 0:
		return ERR_NO_DEFENSE
	if row.has("revenge"):
		return ERR_ANSWERED
	if row.has("revenged"):
		return ERR_TAKEN
	if now - at >= int(catalog.online["revenge"]["open_seconds"]):
		return ERR_OVER
	return ""


## `row` once the attack `attack_id` has avenged it.
static func taken(row: Dictionary, attack_id: String) -> Dictionary:
	var after: Dictionary = Catalog.ints(row)
	after["revenged"] = attack_id
	return after


## Whether `value` is a text, and `wanted` when that is not "". The type first: a text and a number cannot be compared.
static func _is_text(value: Variant, wanted: String) -> bool:
	return typeof(value) == TYPE_STRING and value != "" and (wanted == "" or value == wanted)
