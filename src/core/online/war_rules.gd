class_name WarRules
extends RefCounted
## Wars between two alliances (docs/reference/online-rules.md, **Wars**), over online.json's `war`: a search, a match, a
## time to prepare, a battle on frozen copies of the members' bases, and a bonus by the stars. Pure logic, like all of
## src/core. So far the words everybody shares, and the phases.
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


## The phase of a war at `now`: PREP until `battle_at`, BATTLE until `ends_at`, then COUNTING while what was begun in time
## is still fought, and ENDED once its result stands (`closed_at`), which a disbanded alliance brings at any time.
static func phase(war: Dictionary, now: int) -> String:
	if int(war["closed_at"]) > 0:
		return ENDED
	if now < int(war["battle_at"]):
		return PREP
	return BATTLE if now < int(war["ends_at"]) else COUNTING
