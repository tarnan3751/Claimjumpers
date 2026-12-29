class_name OnlineShapes
extends RefCounted
## The shape of every answer OnlineClient reads (docs/reference/online.md, **The RPCs**). A client believes
## nothing it is sent: an answer that lacks a part, or has one of another type, is no answer (`internal`),
## and nothing of it is taken. What the values mean is for whoever applies them to refuse: BaseState an
## event, BattleSim a setup.
##
## A shape is a type (TYPE_*); an object of shapes, whose parts must all be there, but for one whose name
## ends in "?", and beside which others may stand; a list of one shape, for a list of any length of it; or
## one of the texts below. Where a screen draws what comes as it is, a list and a text have a bound too (AT_MOST,
## SHORT).

## An object of whole numbers from 0 up, whatever its keys: resources, units, levels.
const AMOUNTS := "amounts"
## A cell, [x, y].
const CELL := "cell"
## An object of the shape that follows it, or an empty one: [OR_NONE, shape].
const OR_NONE := "or none"
## A list of no more entries than the number that follows, of the shape after it: [AT_MOST, count, shape].
const AT_MOST := "at most"
## A whole number from 0 up, one JSON holds exactly.
const COUNT := "count"
## A text of any length a name or an id may have (Backend.TEXT_MAX), "" included.
const SHORT := "short"

const SESSION := {"token": TYPE_STRING, "refresh_token": TYPE_STRING, "user_id": TYPE_STRING, "username": TYPE_STRING,
	"expires_at": TYPE_INT, "refresh_expires_at": TYPE_INT}
const EMBLEM := {"shape": TYPE_INT, "color": TYPE_INT}
const CARD := {"user_id": TYPE_STRING, "name": TYPE_STRING, "cc": TYPE_INT, "points": TYPE_INT, "tier": TYPE_INT,
	"seed": TYPE_INT,
	# Only while the player is in one.
	"alliance?": {"id": TYPE_STRING, "name": TYPE_STRING, "emblem": EMBLEM}}
## An alliance as anybody sees it (AllianceRules.summary), as its member does, and with its people.
const ALLIANCE := {"alliance_id": TYPE_STRING, "name": TYPE_STRING, "description": TYPE_STRING, "open": TYPE_BOOL,
	"emblem": EMBLEM, "points": TYPE_INT, "members": TYPE_INT, "max_members": TYPE_INT}
const OWN_ALLIANCE := {"alliance_id": TYPE_STRING, "name": TYPE_STRING, "description": TYPE_STRING, "open": TYPE_BOOL,
	"emblem": EMBLEM, "points": TYPE_INT, "members": TYPE_INT, "max_members": TYPE_INT, "role": TYPE_INT}
const ASKER := {"user_id": TYPE_STRING, "name": TYPE_STRING, "cc": TYPE_INT, "points": TYPE_INT, "tier": TYPE_INT, "at": TYPE_INT}
const MATE := {"user_id": TYPE_STRING, "name": TYPE_STRING, "cc": TYPE_INT, "points": TYPE_INT, "tier": TYPE_INT,
	"role": TYPE_INT, "joined_at": TYPE_INT}
## The wars an alliance has won, lost and drawn.
const WAR_RECORD := {"won": COUNT, "lost": COUNT, "drawn": COUNT}
const ALLIANCE_VIEW := {"alliance_id": TYPE_STRING, "name": TYPE_STRING, "description": TYPE_STRING, "open": TYPE_BOOL,
	"emblem": EMBLEM, "points": TYPE_INT, "members": TYPE_INT, "max_members": TYPE_INT, "roster": [MATE], "asking": [ASKER],
	# Only once it has fought one.
	"wars?": WAR_RECORD}
## What every call that changes something of a player's alliance gives.
const STANDING := {"alliance": [OR_NONE, OWN_ALLIANCE], "alliance_requests": [TYPE_STRING], "view": [OR_NONE, ALLIANCE_VIEW]}
## A page of the notices kept, from list_notifications.
const NOTICES := {"notifications": [{"id": TYPE_STRING, "subject": TYPE_STRING, "code": TYPE_INT, "content": TYPE_DICTIONARY,
	"sender_id": TYPE_STRING, "create_time": TYPE_INT}], "cursor": TYPE_STRING}
## What is in the push that an alliance changed.
const NUDGE := {"alliance_id": TYPE_STRING}
## What is in a notice about an alliance.
const ALLIANCE_NEWS := {"alliance_id": TYPE_STRING, "name": TYPE_STRING,
	"player?": {"user_id": TYPE_STRING, "name": TYPE_STRING}}
## A player's place on the league's board, and the board (LeagueRules.board).
const PLACE := {"rank": COUNT, "user_id": SHORT, "name": SHORT, "cc": COUNT, "points": COUNT, "tier": COUNT,
	"alliance?": {"id": SHORT, "name": SHORT, "emblem": {"shape": COUNT, "color": COUNT}}}
const BOARD := {"top": [AT_MOST, OnlineApi.BOARD_TOP, PLACE], "around": [AT_MOST, 2 * OnlineApi.BOARD_AROUND + 1, PLACE],
	"me": [OR_NONE, PLACE]}
## What a line of a channel says, by whether a player says it (ChatRules); the line round it is Backend.is_message's.
const LINES := {
	true: {"kind": TYPE_STRING, "id": TYPE_STRING, "text": TYPE_STRING},
	false: {"kind": TYPE_STRING, "user_id": TYPE_STRING, "name": TYPE_STRING, "by?": TYPE_STRING, "by_name?": TYPE_STRING},
}
## What the server's lines of units have beside those, by kind.
const UNIT_LINES := {
	ChatRules.ASKS: {"asked_at": COUNT, "room": COUNT},
	ChatRules.GAVE: {"asked_at": COUNT, "units": AMOUNTS, "by": TYPE_STRING, "by_name": TYPE_STRING},
}
## A member's request for units, "gifts" in the player's own alone.
const REQUEST := {"user_id": SHORT, "name": SHORT, "asked_at": COUNT, "until": COUNT, "room": COUNT, "given": COUNT, "mine": AMOUNTS,
	"gifts?": [AT_MOST, OnlineApi.REQUESTS_MOST, {"user_id": SHORT, "name": SHORT, "at": COUNT, "units": AMOUNTS}]}
## A base of a war, numbered by its place in the roster: the best result against it; what its player has used of their
## attacks and the stars they earned; and whether whoever asks has attacked it.
const WAR_BASE := {"user_id": SHORT, "name": SHORT, "cc": COUNT, "points": COUNT, "stars": COUNT, "destruction": COUNT,
	"attacks": COUNT, "earned": COUNT, "hit": TYPE_BOOL}
## A side, its stars and destruction the whole score.
const WAR_SIDE := {"alliance_id": SHORT, "name": SHORT, "emblem": {"shape": COUNT, "color": COUNT}, "stars": COUNT,
	"destruction": COUNT, "roster": [AT_MOST, OnlineApi.WAR_ROSTER_MOST, WAR_BASE]}
## An attack on the player's own base; `battle_rules` is "" when there is no battle to play again.
const WAR_DEFENSE := {"attack_id": SHORT, "name": SHORT, "stars": COUNT, "destruction": COUNT, "at": COUNT, "battle_rules": SHORT}
## The war itself: `attacks` each member has, and the player's own left; `result` is WarRules.WON, LOST or DRAWN, "" until it
## has ended, and `reward` what the player gets for it.
const WAR := {"war_id": SHORT, "size": COUNT, "battle_at": COUNT, "ends_at": COUNT, "mine": WAR_SIDE, "theirs": WAR_SIDE,
	"attacks": COUNT, "attacks_left": COUNT, "in_war": TYPE_BOOL, "result": SHORT, "reward": AMOUNTS,
	"defenses": [AT_MOST, 2 * OnlineApi.WAR_ROSTER_MOST, WAR_DEFENSE]}
## How the player's alliance stands with wars. `phase` is one of WarRules'; `size` and `since` are the search's, 0 for none;
## `mark` is another whenever there is something new to read.
const WAR_STATE := {"phase": SHORT, "mark": SHORT, "record": WAR_RECORD, "size": COUNT, "since": COUNT, "war": [OR_NONE, WAR]}
## How far a player has read, in the device's file.
const CHAT_READ := {"alliance_id": TYPE_STRING, "usec": TYPE_INT, "message_id": TYPE_STRING}
const EVENT := {"op": TYPE_STRING, "seq": TYPE_INT}
## What an event has beside these, by its op.
const EVENTS := {
	"link": {"account": TYPE_STRING},
	"attack_settled": {"attack_id": TYPE_STRING, "deployed": AMOUNTS, "abilities_used": AMOUNTS, "loot": AMOUNTS,
		"reinforcements?": AMOUNTS},
	"defense_loss": {"attack_id": TYPE_STRING, "loot": AMOUNTS, "reinforcements?": AMOUNTS},
	"alliance_founded": {"alliance_id": TYPE_STRING, "cost": AMOUNTS},
	"units_given": {"to": TYPE_STRING, "units": AMOUNTS},
	"reinforced": {"from": TYPE_STRING, "units": AMOUNTS},
	"war_reward": {"war_id": TYPE_STRING, "reward": AMOUNTS},
}
const DEFENDER := {"buildings": [{"id": TYPE_INT, "type": TYPE_STRING, "level": TYPE_INT, "cell": CELL}],
	"resources": AMOUNTS,
	# Only when reinforcements defend it, in an attack that has begun.
	"garrison?": {"units": AMOUNTS, "unit_levels": AMOUNTS}}
const COMMAND := {"tick": TYPE_INT}
const SETUP := {"seed": TYPE_INT, "defender": DEFENDER, "commands": [COMMAND],
	"attacker": {"army": AMOUNTS, "unit_levels": AMOUNTS, "abilities": AMOUNTS, "ability_levels": AMOUNTS,
		"reinforcements?": AMOUNTS}}
const RESULT := {"stars": TYPE_INT, "destruction": TYPE_INT, "ticks": TYPE_INT, "hash": TYPE_INT, "loot": AMOUNTS,
	"deployed": AMOUNTS, "abilities_used": AMOUNTS,
	# Of a battle with a garrison.
	"garrison_lost?": AMOUNTS}
const ROW := {"attack_id": TYPE_STRING, "side": TYPE_STRING, "opponent": TYPE_STRING, "opponent_name": TYPE_STRING,
	"stars": TYPE_INT, "destruction": TYPE_INT, "loot": AMOUNTS, "bonus": AMOUNTS, "points": TYPE_INT, "at": TYPE_INT,
	# Missing from a row stored before rows had it.
	"battle_rules?": TYPE_STRING,
	# On a defense, the reinforcements lost in it, when there were any.
	"reinforcements?": AMOUNTS,
	# On a defense that was avenged, the attack that did it; on both rows of a revenge.
	"revenged?": SHORT, "revenge?": TYPE_BOOL}
## A page of the battle log, from list_objects.
const LOG := {"objects": [{"value": ROW}]}
## What base_sync adds to its status, by status.
const SYNCS := {
	OnlineApi.OK: {"rev": TYPE_INT, "player": CARD, "shield_until": TYPE_INT, "alliance": [OR_NONE, OWN_ALLIANCE],
		"alliance_requests": [TYPE_STRING], "notices": TYPE_BOOL,
		# The mark of the alliance's WAR_STATE, while in one.
		"war?": SHORT},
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
		"stars": TYPE_INT, "destruction": TYPE_INT, "points": TYPE_INT, "loot": AMOUNTS, "bonus": AMOUNTS,
		# A war's: whose base it was, and the stars it added to the score.
		"war?": {"war_id": SHORT, "name": SHORT, "gained": COUNT}}},
	"replay_get": {"attack_id": TYPE_STRING, "attacker": TYPE_STRING, "defender": TYPE_STRING, "setup": SETUP,
		"result": RESULT, "battle_rules": TYPE_STRING},
	"league_board": BOARD,
	"alliance_found": {"alliance": [OR_NONE, OWN_ALLIANCE], "alliance_requests": [TYPE_STRING], "view": [OR_NONE, ALLIANCE_VIEW],
		"events": [EVENT]},
	"alliance_search": {"alliances": [ALLIANCE], "cursor": TYPE_STRING},
	"alliance_get": {"view": ALLIANCE_VIEW},
	"alliance_join": STANDING, "alliance_cancel": STANDING, "alliance_leave": STANDING, "alliance_accept": STANDING,
	"alliance_decline": STANDING, "alliance_kick": STANDING, "alliance_set_role": STANDING, "alliance_settings": STANDING,
	"war_get": WAR_STATE, "war_start": WAR_STATE, "war_cancel": WAR_STATE,
	"units_ask": {"request": REQUEST, "ask_at": COUNT},
	"units_give": {"request": REQUEST, "events": [EVENT]},
	"units_requests": {"requests": [AT_MOST, OnlineApi.REQUESTS_MOST, REQUEST], "ask_at": COUNT},
}


## Whether an RPC's payload is one its function gives.
static func is_answer(id: String, payload: Dictionary) -> bool:
	if not fits(payload, RPCS[id]):
		return false
	if id == "base_sync" and not (SYNCS.has(payload["status"]) and fits(payload, SYNCS[payload["status"]])):
		return false
	var has_events: bool = id in ["attack_submit", "alliance_found", "units_give"] or id == "base_sync" and payload["status"] == OnlineApi.EVENTS
	return not has_events or (payload["events"] as Array).all(func(event: Dictionary) -> bool:
		return fits(event, EVENTS.get(event["op"], {})))


## Whether `value` is a whole number, below 0 or not, one JSON holds exactly.
static func is_whole(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and BaseState.bounded_whole(abs(value)) >= 0


## Whether `value` is of `shape`. It goes as deep as the shape does, whatever the value.
static func fits(value: Variant, shape: Variant) -> bool:
	match typeof(shape):
		TYPE_INT:
			return typeof(value) == shape
		TYPE_ARRAY:
			if typeof(shape[0]) == TYPE_STRING and shape[0] == OR_NONE:
				return typeof(value) == TYPE_DICTIONARY and ((value as Dictionary).is_empty() or fits(value, shape[1]))
			if typeof(shape[0]) == TYPE_STRING and shape[0] == AT_MOST:
				return typeof(value) == TYPE_ARRAY and (value as Array).size() <= shape[1] and fits(value, [shape[2]])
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
	if shape == COUNT:
		return typeof(value) == TYPE_INT and BaseState.bounded_whole(value) >= 0
	if shape == SHORT:
		return Backend.is_text(value, 0)
	return fits(value, [TYPE_INT]) and (value as Array).size() == 2
