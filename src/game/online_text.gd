class_name OnlineText
extends RefCounted
## The words of the online game (docs/reference/hud.md, **Online words**): why something was refused,
## by its code, one line for every code a rule, the server or a call can give
## (docs/reference/online-rules.md, docs/reference/online.md), wherever it shows: a toast, the target
## sheet, the system map's status chip, a battle's result.

const REASONS := {
	"target_shielded": "This player is shielded",
	"target_under_attack": "This player is under attack",
	"target_online": "This player is online",
	"target_out_of_range": "This player is out of range",
	"target_not_offered": "This player has moved on",
	"needs_command_center_level": "Your Command Center is too low",
	"no_army": "Train some units first",
	"attack_open": "You have an attack under way",
	"own_base": "This is your own base",
	"wrong_player": "This base is another player's",
	"no_online_rules": "Online play is not available",
	"bad_attack_id": "The attack was not accepted",
	"bad_battle": "The attack was not accepted",
	"not_expired": "The attack is not over yet",
	"no_battle": "That battle was never fought",
	"not_found": "This player is gone",
	"offline": "The server cannot be reached",
	"timeout": "The server cannot be reached",
	"unauthenticated": "The server cannot be reached",
	"update_required": "Update the game to play online",
	"conflict": "Your online base is another version",
	"superseded": "Another device is online",
	"taken_over": "Another base took its place",
	"no_base": "The server has no base of yours",
	"bad_base": "The server did not take your base",
	"bad_clock": "Your base is ahead of the server",
}


## The words for `code`, or `otherwise` for one that has none.
static func reason(code: String, otherwise: String) -> String:
	return REASONS.get(code, otherwise)
