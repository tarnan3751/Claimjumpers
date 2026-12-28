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
	"no_such_defence": "That attack is no longer in your log",
	"revenge_taken": "You have had your revenge",
	"revenge_over": "It is too late for revenge",
	"revenge_answered": "A revenge cannot be avenged",
	"needs_command_center_level": "Your Command Center is too low",
	"no_army": "Train some units first",
	"attack_open": "You have an attack under way",
	"base_under_attack": "Your base is under attack",
	"no_raider": "Nobody can raid your base yet",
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
	"clocks_disagree": "The server's clock and this device's disagree",
	"needs_beacon": "Build an Alliance Beacon first",
	"in_alliance": "Already in an alliance",
	"not_in_alliance": "You are in no alliance",
	"no_such_alliance": "That alliance is gone",
	"bad_name": "That name will not do",
	"name_taken": "That name is taken",
	"bad_description": "That description will not do",
	"refused_words": "That word is not allowed here",
	"bad_emblem": "Choose another emblem",
	"cannot_afford": "Not enough resources",
	"base_moved_on": "Your base has changed. Try again",
	"alliance_exists": "That did not work. Try again",
	"alliance_full": "The alliance is full",
	"already_asked": "You have asked already",
	"too_many_requests": "You are asking enough alliances",
	"alliance_has_too_many_requests": "Too many are asking to join",
	"no_such_request": "They no longer ask to join",
	"no_such_member": "They are no longer a member",
	"not_allowed": "Your role does not allow that",
	"not_yourself": "Not with yourself",
	"not_an_officer": "Make them an officer first",
	"last_leader": "Pass the lead first",
	"bad_role": "There is no such role",
	"bad_line": "That cannot be written here",
	"too_fast": "Too fast. Wait a little",
	"already_sent": "That has been said",
	"chat_not_open": "The room is not open yet",
	"asked_lately": "You asked a short while ago",
	"reinforcements_full": "Your Beacon is full",
	"own_request": "That is your own request",
	"already_gave": "You have given for this one",
	"request_full": "There is no room left",
	"bad_gift": "Choose the units to give",
	"gift_too_large": "That is more than there is room for",
	"not_enough_units": "You do not have that many",
	"units_in_battle": "Those units are in a battle",
	"gift_on_its_way": "Your last gift is on its way",
}

## What others have done to the player's alliance or to them in it, by the notice (AllianceRules.TOLD_*), with the
## alliance's name.
const NEWS := {
	"accepted": "You are in %s now",
	"declined": "%s did not take you in",
	"kicked": "%s has put you out",
	"promoted": "You are an officer of %s now",
	"demoted": "You are no longer an officer of %s",
	"leader": "You lead %s now",
	"dissolved": "%s is no more",
}

## How many kinds of a gift's units are named.
const GIFT_KINDS := 3

## Why the sync has stopped, for the system map's chip: what happened, in STOPPED's words or STOPPED_ELSE, and
## that the game goes on (STOPPED_STILL).
const STOPPED := {
	"conflict": "Your online base is another version",
	"superseded": "Another device is online",
	"update_required": "This version is too old",
}
const STOPPED_ELSE := "The server refused your base"
const STOPPED_STILL := "You play offline"


## The words for `code`, or `otherwise` for one that has none.
static func reason(code: String, otherwise: String) -> String:
	return REASONS.get(code, otherwise)


## Why something of an alliance's was refused, or could not be had: what is not found there is the alliance.
static func alliance_reason(code: String) -> String:
	return reason(AllianceRules.ERR_NO_ALLIANCE if code == BackendResult.NOT_FOUND else code, "That did not work")


## A notice about the alliance `name` in words, "" for one this version does not know.
static func news(kind: String, name: String) -> String:
	return NEWS[kind] % RaidTargets.one_line(name) if NEWS.has(kind) else ""


## Who asks to join the player's alliance, by their `names`: one by theirs, several by the first and how many more.
static func asking(names: PackedStringArray) -> String:
	var first := RaidTargets.one_line(names[0])
	return "%s asks to join your alliance" % first if names.size() == 1 else "%s and %d more ask to join" % [first, names.size() - 1]


## Why units were not asked for or given: the request there is none of is the one for units.
static func donation_reason(code: String) -> String:
	return "That request is over" if code == AllianceRules.ERR_NO_REQUEST else reason(code, "That did not work")


## Units in words, the first GIFT_KINDS kinds in the catalog's order and how many more: "3 Rangers and a Titan"; "" for none
## known.
static func units(catalog: Catalog, counts: Dictionary) -> String:
	var parts := PackedStringArray()
	var more := 0
	for unit: String in catalog.unit_types():
		var count := int(counts.get(unit, 0))
		if count < 1:
			continue
		if parts.size() == GIFT_KINDS:
			more += count
			continue
		parts.append(("a %s" if count == 1 else "%d %ss" % [count, "%s"]) % catalog.unit_name(unit))
	if more > 0:
		parts.append("%d more" % more)
	if parts.size() < 2:
		return "".join(parts)
	return "%s and %s" % [", ".join(parts.slice(0, -1)), parts[-1]]


## What the server says in an alliance's room, from its kind and the names in it, a gift's and a request's to the player `me` as
## "you"; "" for a kind this version does not know.
static func chat_line(catalog: Catalog, line: Dictionary, me: String = "") -> String:
	var who := RaidTargets.one_line(str(line.get("name", "")))
	var by := RaidTargets.one_line(str(line.get("by_name", "")))
	match line["kind"]:
		ChatRules.JOINED:
			return "%s joined" % who if by == "" else "%s was let in by %s" % [who, by]
		ChatRules.LEFT:
			return "%s left" % who
		ChatRules.KICKED:
			return "%s was put out by %s" % [who, by]
		ChatRules.PROMOTED:
			return "%s is an officer now" % who
		ChatRules.LEADER:
			return "%s leads the alliance now" % who
		ChatRules.ASKS:
			return "You ask for units" if me != "" and line["user_id"] == me else "%s asks for units" % who
		ChatRules.GAVE:
			var gift := units(catalog, line.get("units", {}))
			if gift == "":
				return ""
			return "%s gave %s %s" % ["You" if me != "" and line["by"] == me else by, "you" if me != "" and line["user_id"] == me else who, gift]
	return ""


## Why nothing can be asked of the server now, as things stand with `client`; "" in a session.
static func no_session(client: OnlineClient) -> String:
	if client.stopped != "":
		return "%s\n%s" % [STOPPED.get(client.stopped, STOPPED_ELSE), STOPPED_STILL]
	match client.status:
		OnlineClient.Status.ONLINE:
			return ""
		OnlineClient.Status.CONNECTING:
			return "Connecting"
	return reason(client.offline_reason, "The server cannot be reached")


## Why the system map has no players on it, as things stand with `client` at `now`; "" when it has some or
## there is no backend, so nothing is missing. `needs_cc`: the Command Center players are met from, when
## the base's is below it, else 0.
static func no_players(client: OnlineClient, needs_cc: int, now: int) -> String:
	if client.stopped != "":
		return "%s. %s" % [STOPPED.get(client.stopped, STOPPED_ELSE), STOPPED_STILL]
	match client.status:
		OnlineClient.Status.OFF:
			return ""
		OnlineClient.Status.CONNECTING:
			return "Connecting"
		OnlineClient.Status.OFFLINE:
			return reason(client.offline_reason, "Offline")
	if not client.targets.is_empty():
		return ""
	if needs_cc > 0:
		return "Players from Command Center %d" % needs_cc
	if client.targets_refresh_at > now:
		return "New players in %s" % Format.duration(client.targets_refresh_at - now)
	return "Looking for players"


## An attack that came to nothing, and why, for the code `code`, after `between`.
static func not_counted(code: String, between: String) -> String:
	return "This attack did not count" + between + reason(code, "The server did not take it")


## What the server made of an attack on `opponent` (AttackRules' outcome), in two lines: the battle; the
## league points and `gained`, what it really added to the stores by resource ({} when that is not known:
## the base had it before the game was last closed). `opponent` is their name as they gave it.
static func outcome(catalog: Catalog, opponent: String, settled: Dictionary, gained: Dictionary) -> String:
	opponent = RaidTargets.one_line(opponent)
	var points := "%+d league points" % int(settled["points"])
	if settled["state"] != AttackRules.SETTLED:
		return "Attack on %s did not count\n%s" % [opponent, points]
	var stars: int = settled["stars"]
	var parts := PackedStringArray([points])
	for res: String in catalog.resources:
		if int(gained.get(res, 0)) > 0:
			parts.append("+%s %s" % [Format.amount(gained[res]), catalog.resource_name(res).to_lower()])
	return "Attack on %s: %d %s, %d%%\n%s" % [opponent, stars, "star" if stars == 1 else "stars",
		int(settled["destruction"]), ", ".join(parts)]


## What beginning an attack at `now` does to the player's own shield, which stands until `shield_until`; ""
## with none to lose.
static func shield_cost(catalog: Catalog, shield_until: int, now: int) -> String:
	if shield_until <= now:
		return ""
	var after := ShieldRules.after_attacking(catalog, shield_until, now)
	if after <= now:
		return "Attacking ends your shield"
	return "Attacking takes %s off your shield" % Format.duration(shield_until - after)


## What the server gave for an attack by resource, its loot and the league's bonus, whether or not the stores
## had room: `settled` an outcome or a row of
## the log, neither of which has either for one never fought.
static func banked(catalog: Catalog, settled: Dictionary) -> Dictionary[String, int]:
	var loot: Dictionary = settled["loot"]
	var bonus: Dictionary = settled["bonus"]
	var home: Dictionary[String, int] = {}
	for res: String in catalog.resources:
		home[res] = int(loot.get(res, 0)) + int(bonus.get(res, 0))
	return home
