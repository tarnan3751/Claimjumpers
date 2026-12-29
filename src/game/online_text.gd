class_name OnlineText
extends RefCounted
## The words of the online game (docs/reference/hud.md, **Online words**): why something was refused,
## by its code, one line for every code a rule, the server or a call can give
## (docs/reference/online-rules.md, docs/reference/online.md), wherever it shows: a toast, the target
## sheet, the system map's status chip, a battle's result.

const REASONS := {
	"target_shielded": "Player is shielded",
	"target_under_attack": "Player is under attack",
	"target_online": "Player is online",
	"target_out_of_range": "Player's level is out of range",
	"target_not_offered": "Can't attack this player now",
	"no_such_defense": "Revenge no longer available",
	"revenge_taken": "Revenge already used",
	"revenge_over": "Revenge expired",
	"revenge_answered": "No revenge on revenge attacks",
	"needs_command_center_level": "Upgrade your Command Center first",
	"no_army": "Train some units first",
	"attack_open": "Still confirming your last attack",
	"base_under_attack": "Your base is under attack",
	"no_raider": "No raiders available",
	"own_base": "That's your own base",
	"wrong_player": "Base linked to another account",
	"no_online_rules": "Online play unavailable",
	"bad_attack_id": "Couldn't start the attack",
	"bad_battle": "Couldn't verify the battle",
	"not_expired": "Attack still in progress",
	"no_battle": "No replay for this battle",
	"not_found": "Player not found",
	"offline": "Can't reach the server",
	"timeout": "Can't reach the server",
	"unauthenticated": "Can't reach the server",
	"update_required": "Update the game to play online",
	"conflict": "Your base is out of sync",
	"superseded": "Signed in on another device",
	"taken_over": "Your base was replaced",
	"no_base": "Your base hasn't synced yet",
	"bad_base": "Couldn't sync your base",
	"bad_clock": "Check your device's date and time",
	"clocks_disagree": "Check your device's date and time",
	"needs_beacon": "Build an Alliance Beacon first",
	"in_alliance": "Already in an alliance",
	"not_in_alliance": "You're not in an alliance",
	"no_such_alliance": "Alliance not found",
	"bad_name": "Enter a valid name",
	"name_taken": "Name already taken",
	"bad_description": "Enter a valid description",
	"refused_words": "That word isn't allowed",
	"bad_emblem": "Choose another emblem",
	"cannot_afford": "Not enough resources",
	"base_moved_on": "Your base changed. Try again",
	"alliance_exists": "Couldn't create the alliance. Try again",
	"alliance_full": "Alliance is full",
	"already_asked": "Request already sent",
	"too_many_requests": "Too many pending requests",
	"alliance_has_too_many_requests": "That alliance has too many requests",
	"no_such_request": "Request already closed",
	"no_such_member": "They're no longer a member",
	"not_allowed": "You don't have permission",
	"not_yourself": "Can't do that to yourself",
	"not_an_officer": "Make them an officer first",
	"last_leader": "Make someone else leader first",
	"bad_role": "That role doesn't exist",
	"bad_line": "That character isn't allowed",
	"too_fast": "Sending too fast",
	"already_sent": "Already sent",
	"chat_not_open": "Chat isn't ready yet",
	"asked_lately": "Can't request again yet",
	"reinforcements_full": "Your Beacon is full",
	"own_request": "That's your own request",
	"already_gave": "You already donated",
	"request_full": "Request already filled",
	"bad_gift": "Choose units to donate",
	"gift_too_large": "Too many units",
	"not_enough_units": "Not enough units",
	"units_in_battle": "Those units are in battle",
	"gift_on_its_way": "Still sending your last donation",
	"no_war": "War not found",
	"war_open": "Your alliance is already in a war",
	"already_searching": "Already searching for a war",
	"not_searching": "Search already ended",
	"bad_war_size": "Choose another war size",
	"not_enough_members": "Not enough members",
	"not_in_war": "You're not in this war",
	"war_not_begun": "Battle Day hasn't started yet",
	"war_over": "War ended",
	"no_such_base": "That base isn't in this war",
	"already_attacked": "You already attacked this base",
	"no_attacks_left": "No attacks left",
}

## What others have done to the player's alliance or to them in it, by the notice (AllianceRules.TOLD_*), with the
## alliance's name.
const NEWS := {
	"accepted": "You joined %s",
	"declined": "%s declined your request",
	"kicked": "You were kicked from %s",
	"promoted": "You're now an officer of %s",
	"demoted": "You're no longer an officer of %s",
	"leader": "You're now the leader of %s",
	"dissolved": "%s was disbanded",
}

## How many kinds of a gift's units are named.
const GIFT_KINDS := 3

## How long until a war's battle begins, on its page, on the sheet of one of its bases and in the news of a match.
const BATTLE_STARTS := "Battle starts in %s"

## Why the sync has stopped, for the system map's chip: what happened, in STOPPED's words or STOPPED_ELSE, and
## that the game goes on (STOPPED_STILL).
const STOPPED := {
	"conflict": "Your base is out of sync",
	"superseded": "Signed in on another device",
	"update_required": "Update required",
	"no_online_rules": "Online play unavailable",
}
const STOPPED_ELSE := "Couldn't sync your base"
const STOPPED_STILL := "Playing offline"


## The words for `code`, or `otherwise` for one that has none.
static func reason(code: String, otherwise: String) -> String:
	return REASONS.get(code, otherwise)


## Why something of an alliance's was refused, or could not be had: what is not found there is the alliance.
static func alliance_reason(code: String) -> String:
	return reason(AllianceRules.ERR_NO_ALLIANCE if code == BackendResult.NOT_FOUND else code, "Something went wrong")


## A notice about the alliance `name` in words, "" for one this version does not know.
static func news(kind: String, name: String) -> String:
	return NEWS[kind] % RaidTargets.one_line(name) if NEWS.has(kind) else ""


## Who asks to join the player's alliance, by their `names`: one by theirs, several by the first and how many more.
static func asking(names: PackedStringArray) -> String:
	var first := RaidTargets.one_line(names[0])
	return "%s wants to join your alliance" % first if names.size() == 1 else "%s and %d more want to join" % [first, names.size() - 1]


## How many attacks the player has left in a war.
static func attacks_left(count: int) -> String:
	return "%d attacks left" % count if count > 1 else "1 attack left" if count == 1 else REASONS[WarRules.ERR_NONE_LEFT]


## The stars an attack in a war added to the alliance's, within a line; and those of one that came to nothing.
const NO_STARS := "no stars"


static func stars_gained(count: int) -> String:
	return "+%s" % stars(count) if count > 0 else "no new stars"


static func stars(count: int) -> String:
	return "%d %s" % [count, "star" if count == 1 else "stars"]


## What the server made of an attack in a war (AttackRules' outcome with its `war`), in two lines: the battle; the stars it
## added to the alliance's.
static func war_outcome(settled: Dictionary) -> String:
	var name := RaidTargets.one_line(settled["war"]["name"])
	var gained: int = settled["war"]["gained"]
	if settled["state"] != AttackRules.SETTLED:
		return "War attack on %s failed\nNo stars" % name
	var more := "+%s for your alliance" % stars(gained) if gained > 0 else "No new stars"
	return "War attack on %s: %s, %d%%\n%s" % [name, stars(int(settled["stars"])), int(settled["destruction"]), more]


## A match has been found for the alliance's search, `seconds` before the battle.
static func war_found(seconds: int) -> String:
	return "War found!\n" + BATTLE_STARTS % Format.duration(seconds)


const WAR_BEGUN := "Battle Day has started"
## How a war ended, over what it paid; and for one whose end is not known here any more.
const WAR_OVER := {WarRules.WON: "War won!", WarRules.LOST: "War lost", WarRules.DRAWN: "War ended in a draw"}
const WAR_PAID := "War reward"
const WAR_FULL := "Storages are full"


## A war that ended in `result` ("" for not known) has paid what the stores had room for: `gained`, by resource. With none of what was
## `owed` it says why.
static func war_over(catalog: Catalog, result: String, gained: Dictionary, owed: Dictionary) -> String:
	var parts := PackedStringArray()
	for res: String in catalog.resources:
		if int(gained.get(res, 0)) > 0:
			parts.append("+%s %s" % [Format.amount(gained[res]), catalog.resource_name(res).to_lower()])
	var over: String = WAR_OVER.get(result, WAR_PAID)
	if not parts.is_empty():
		return over + "\n" + ", ".join(parts)
	return over + "\n" + WAR_FULL if owed.values().any(func(amount: int) -> bool: return amount > 0) else over


## Why something of a war's was refused or could not be read.
static func war_reason(code: String) -> String:
	return reason(WarRules.ERR_NO_WAR if code == BackendResult.NOT_FOUND else code, "Something went wrong")


## Why units were not asked for or given: the request there is none of is the one for units.
static func donation_reason(code: String) -> String:
	return "Request closed" if code == AllianceRules.ERR_NO_REQUEST else reason(code, "Something went wrong")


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
			return "%s joined" % who if by == "" else "%s was accepted by %s" % [who, by]
		ChatRules.LEFT:
			return "%s left" % who
		ChatRules.KICKED:
			return "%s was kicked by %s" % [who, by]
		ChatRules.PROMOTED:
			return "%s is now an officer" % who
		ChatRules.LEADER:
			return "%s is now the leader" % who
		ChatRules.ASKS:
			return "You requested units" if me != "" and line["user_id"] == me else "%s requested units" % who
		ChatRules.GAVE:
			var gift := units(catalog, line.get("units", {}))
			if gift == "":
				return ""
			return "%s donated %s to %s" % ["You" if me != "" and line["by"] == me else by, gift, "you" if me != "" and line["user_id"] == me else who]
	return ""


## Why nothing can be asked of the server now, as things stand with `client`; "" in a session.
static func no_session(client: OnlineClient) -> String:
	if client.stopped != "":
		return "%s\n%s" % [STOPPED.get(client.stopped, STOPPED_ELSE), STOPPED_STILL]
	match client.status:
		OnlineClient.Status.ONLINE:
			return ""
		OnlineClient.Status.CONNECTING:
			return "Connecting..."
	return reason(client.offline_reason, "Can't reach the server")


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
			return "Connecting..."
		OnlineClient.Status.OFFLINE:
			return reason(client.offline_reason, "Offline")
	if not client.targets.is_empty():
		return ""
	if needs_cc > 0:
		return "Reach CC %d to attack players" % needs_cc
	if client.targets_refresh_at > now:
		return "New players in %s" % Format.duration(client.targets_refresh_at - now)
	return "Finding players..."


## An attack that came to nothing, and why, for the code `code`, after `between`. `not_found` is an attack the server
## has no record of, and REASONS speaks of a player.
static func not_counted(code: String, between: String) -> String:
	var why := "Something went wrong"
	return "This attack didn't count" + between + (why if code == BackendResult.NOT_FOUND else reason(code, why))


## What the server made of an attack on `opponent` (AttackRules' outcome), in two lines: the battle; the
## league points and `gained`, what it really added to the stores by resource ({} when that is not known:
## the base had it before the game was last closed). `opponent` is their name as they gave it.
static func outcome(catalog: Catalog, opponent: String, settled: Dictionary, gained: Dictionary) -> String:
	opponent = RaidTargets.one_line(opponent)
	var points := "%+d league points" % int(settled["points"])
	if settled["state"] != AttackRules.SETTLED:
		return "Attack on %s failed\n%s" % [opponent, points]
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
	return "Attacking cuts your shield by %s" % Format.duration(shield_until - after)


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
