class_name OnlineShapes
extends RefCounted
## The shape of every answer OnlineClient reads (docs/reference/online.md, **The RPCs**). A client believes
## nothing it is sent: an answer that lacks a part, or has one of another type, is no answer (`internal`),
## and nothing of it is taken. What the values mean is for whoever applies them to refuse: BaseState an
## event, BattleSim a setup.
##
## A shape is a type (TYPE_*); an object of shapes, whose parts must all be there, but for one whose name
## ends in "?", and beside which others may stand; a list of one shape, for a list of any length of it; or
## one of the two below.

## An object of whole numbers from 0 up, whatever its keys: resources, units, levels.
const AMOUNTS := "amounts"
## A cell, [x, y].
const CELL := "cell"

const SESSION := {"token": TYPE_STRING, "refresh_token": TYPE_STRING, "user_id": TYPE_STRING, "username": TYPE_STRING,
	"expires_at": TYPE_INT, "refresh_expires_at": TYPE_INT}
const CARD := {"user_id": TYPE_STRING, "name": TYPE_STRING, "cc": TYPE_INT, "points": TYPE_INT, "tier": TYPE_INT,
	"seed": TYPE_INT}
const EVENT := {"op": TYPE_STRING, "seq": TYPE_INT}
## What an event has beside these, by its op.
const EVENTS := {
	"link": {"account": TYPE_STRING},
	"attack_settled": {"attack_id": TYPE_STRING, "deployed": AMOUNTS, "abilities_used": AMOUNTS, "loot": AMOUNTS},
	"defence_loss": {"attack_id": TYPE_STRING, "loot": AMOUNTS},
}
const DEFENDER := {"buildings": [{"id": TYPE_INT, "type": TYPE_STRING, "level": TYPE_INT, "cell": CELL}],
	"resources": AMOUNTS}
const COMMAND := {"tick": TYPE_INT}
const SETUP := {"seed": TYPE_INT, "defender": DEFENDER, "commands": [COMMAND],
	"attacker": {"army": AMOUNTS, "unit_levels": AMOUNTS, "abilities": AMOUNTS, "ability_levels": AMOUNTS}}
const RESULT := {"stars": TYPE_INT, "destruction": TYPE_INT, "ticks": TYPE_INT, "hash": TYPE_INT, "loot": AMOUNTS,
	"deployed": AMOUNTS, "abilities_used": AMOUNTS}
const ROW := {"attack_id": TYPE_STRING, "side": TYPE_STRING, "opponent": TYPE_STRING, "opponent_name": TYPE_STRING,
	"stars": TYPE_INT, "destruction": TYPE_INT, "loot": AMOUNTS, "bonus": AMOUNTS, "points": TYPE_INT, "at": TYPE_INT,
	# Missing from a row stored before rows had it.
	"battle_rules?": TYPE_STRING}
## A page of the battle log, from list_objects.
const LOG := {"objects": [{"value": ROW}]}
## What base_sync adds to its status, by status.
const SYNCS := {
	OnlineApi.OK: {"rev": TYPE_INT, "player": CARD, "shield_until": TYPE_INT},
	OnlineApi.EVENTS: {"events": [EVENT], "more": TYPE_BOOL},
	OnlineApi.CONFLICT: {},
	OnlineApi.SUPERSEDED: {},
}
const RPCS := {
	"ping": {},
	"base_sync": {"status": TYPE_STRING},
	"targets_find": {"targets": [CARD], "refresh_at": TYPE_INT},
	"target_scout": {"card": CARD, "defender": DEFENDER},
	"attack_begin": {"attack_id": TYPE_STRING, "user_id": TYPE_STRING, "setup": SETUP, "expires_at": TYPE_INT,
		"battle_rules": TYPE_STRING},
	"attack_submit": {"corrected": TYPE_BOOL, "events": [EVENT], "outcome": {"attack_id": TYPE_STRING, "state": TYPE_STRING,
		"stars": TYPE_INT, "destruction": TYPE_INT, "points": TYPE_INT, "loot": AMOUNTS, "bonus": AMOUNTS}},
	"replay_get": {"attack_id": TYPE_STRING, "attacker": TYPE_STRING, "defender": TYPE_STRING, "setup": SETUP,
		"result": RESULT, "battle_rules": TYPE_STRING},
}


## Whether an RPC's payload is one its function gives.
static func is_answer(id: String, payload: Dictionary) -> bool:
	if not fits(payload, RPCS[id]):
		return false
	if id == "base_sync" and not (SYNCS.has(payload["status"]) and fits(payload, SYNCS[payload["status"]])):
		return false
	var has_events: bool = id == "attack_submit" or id == "base_sync" and payload["status"] == OnlineApi.EVENTS
	return not has_events or (payload["events"] as Array).all(func(event: Dictionary) -> bool:
		return fits(event, EVENTS.get(event["op"], {})))


## Whether `value` is of `shape`. It goes as deep as the shape does, whatever the value.
static func fits(value: Variant, shape: Variant) -> bool:
	match typeof(shape):
		TYPE_INT:
			return typeof(value) == shape
		TYPE_ARRAY:
			return typeof(value) == TYPE_ARRAY \
				and (value as Array).all(func(entry: Variant) -> bool: return fits(entry, shape[0]))
		TYPE_DICTIONARY:
			return typeof(value) == TYPE_DICTIONARY and (shape as Dictionary).keys().all(func(key: String) -> bool:
				var part := key.trim_suffix("?")
				if not (value as Dictionary).has(part):
					return part != key
				return fits(value[part], shape[key]))
	if shape == AMOUNTS:
		return typeof(value) == TYPE_DICTIONARY \
			and (value as Dictionary).values().all(func(entry: Variant) -> bool:
				return BaseState.bounded_whole(entry) >= 0)
	return fits(value, [TYPE_INT]) and (value as Array).size() == 2
