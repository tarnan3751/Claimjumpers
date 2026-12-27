class_name ChatRules
extends RefCounted
## An alliance's chat (docs/reference/online-rules.md, **Chat**): who may be in its room, what a member may say
## and how fast, and what the server says there of the alliance's changes, over online.json's `chat`. Pure logic,
## like all of src/core.
##
## What a line says is an object, its content: {"kind", ...}. A player sends SAY alone, {"kind", "id", "text"},
## `id` being the sender's own name for the line, by which one sent twice is known. Every other kind is the
## server's, {"kind", "user_id", "name", "by", "by_name"}, the last two only for one that somebody else did: whom it
## is about and who did it, named as they were then, never a finished sentence. Two are of units (DonationRules):
## ASKS has "asked_at" and "room" of a request beside whose it is, GAVE its "asked_at" and the "units" that `by` gave. Who sent a line decides which it
## may be (is_line), never the content alone, which a player could forge. The server's sender is "".

const SAY := "say"
const JOINED := "joined"
const LEFT := "left"
const KICKED := "kicked"
const PROMOTED := "promoted"
const LEADER := "leader"
const ASKS := "asks"
const GAVE := "gave"
const SERVER_KINDS := [JOINED, LEFT, KICKED, PROMOTED, LEADER, ASKS, GAVE]

const ERR_BAD_LINE := "bad_line"
const ERR_TOO_FAST := "too_fast"
## The line is there already: the same player's, by the same id.
const ERR_SENT := "already_sent"

## The longest id of a line, in characters: ASCII letters, digits and dashes.
const ID_MAX := 40
const _USEC := 1_000_000


# --- Who ----------------------------------------------------------------------------

## The name of an alliance's room.
static func room_of(alliance_id: String) -> String:
	return "alliance:" + alliance_id


## "" when the player whose `member` object this is may be in `room`, read there and talk: their own alliance's
## alone. The object is written in the one batch that lets them in or puts them out (AllianceRules).
static func check_room(member: Dictionary, room: String) -> String:
	var alliance_id: String = member["alliance_id"]
	return "" if alliance_id != "" and room == room_of(alliance_id) else AllianceRules.ERR_NOT_MEMBER


# --- What a player says ---------------------------------------------------------------

## Text as it is kept: no spaces at its ends, one where there were several, and a plain one for each that does
## not break, which some keyboards put before a mark.
static func cleaned(text: String) -> String:
	return AllianceRules.trimmed(text.replace("\u00a0", " "))


## "" when `text`, cleaned, can be said: 1 to line_max characters, each one the HUD's body font draws (ASCII,
## the letters and marks of Latin-1, and `symbols`), and no refused word.
static func check_text(catalog: Catalog, text: String) -> String:
	var rules: Dictionary = catalog.online["chat"]
	# Before anything walks it.
	if text.length() > 4 * int(rules["line_max"]):
		return ERR_BAD_LINE
	var kept := cleaned(text)
	if kept == "" or kept.length() > int(rules["line_max"]):
		return ERR_BAD_LINE
	for i: int in kept.length():
		var character := kept.unicode_at(i)
		# The soft hyphen is no mark, and the font has no macron.
		var is_drawn := character >= 0x20 and character < 0x7F \
			or character > 0xA0 and character <= 0xFF and character != 0xAD and character != 0xAF
		if not is_drawn and not str(rules["symbols"]).contains(kept[i]):
			return ERR_BAD_LINE
	return AllianceRules.check_words(catalog, kept)


## What a player asks to say, whatever they sent: {"error", "content"}, the content made anew of what it may hold
## and nothing else, {} with an error.
static func said(catalog: Catalog, content: Variant) -> Dictionary:
	if typeof(content) != TYPE_DICTIONARY or not is_same_text(content.get("kind"), SAY) or not is_id(content.get("id")) \
			or typeof(content.get("text")) != TYPE_STRING:
		return {"error": ERR_BAD_LINE, "content": {}}
	var error := check_text(catalog, content["text"])
	return {"error": error, "content": {"kind": SAY, "id": content["id"], "text": cleaned(content["text"])} if error == "" else {}}


## Whether a player may say the line `id` now, by the room's newest lines, `recent` ([{"sender_id", "content",
## "create_usec"}, ...] in any order): ERR_SENT when it is there, ERR_TOO_FAST after `lines` of theirs in
## `seconds`. By sender and id together: another's line with the same id is another line.
static func check_pace(catalog: Catalog, user_id: String, id: String, recent: Array, now: int) -> String:
	var rules: Dictionary = catalog.online["chat"]
	var lately := 0
	for line: Dictionary in recent:
		var content: Dictionary = line["content"]
		if line["sender_id"] != user_id or not is_same_text(content.get("kind"), SAY):
			continue
		if is_same_text(content.get("id"), id):
			return ERR_SENT
		# Either way of now: a clock set back must not silence whoever talked before it was.
		if absi(now - int(line["create_usec"]) / _USEC) < int(rules["seconds"]):
			lately += 1
	return ERR_TOO_FAST if lately >= int(rules["lines"]) else ""


static func is_id(value: Variant) -> bool:
	if typeof(value) != TYPE_STRING or value == "" or (value as String).length() > ID_MAX:
		return false
	for i: int in (value as String).length():
		var character := (value as String).unicode_at(i)
		if not (character == 0x2D or character >= 0x30 and character <= 0x39 or character >= 0x41 and character <= 0x5A \
				or character >= 0x61 and character <= 0x7A):
			return false
	return true


## Whether `value`, of any type, is the text `text`.
static func is_same_text(value: Variant, text: String) -> bool:
	return typeof(value) == TYPE_STRING and value == text


# --- What the server says ---------------------------------------------------------------

## What a change to an alliance made by `by` is told as in its room: [{"kind", "user_id", "by"}, ...], `by` "" for
## what a player did themselves. Nothing for one just founded or dissolved, and nothing of a demotion, which its
## player alone is told of.
static func told(before: Dictionary, after: Dictionary, by: String) -> Array:
	var lines := []
	if before.is_empty() or after.is_empty():
		return lines
	for entry: Dictionary in before["members"]:
		var gone: String = entry["user_id"]
		if AllianceRules.role_of(after, gone) < 0:
			lines.append({"kind": LEFT, "user_id": gone, "by": ""} if gone == by else {"kind": KICKED, "user_id": gone, "by": by})
	for entry: Dictionary in after["members"]:
		var user: String = entry["user_id"]
		var was := AllianceRules.role_of(before, user)
		if was < 0:
			lines.append({"kind": JOINED, "user_id": user, "by": by if user != by else ""})
		elif int(entry["role"]) < was:
			lines.append({"kind": LEADER if int(entry["role"]) == AllianceRules.LEADER else PROMOTED, "user_id": user, "by": by})
	return lines


## What a request for units just made is told as, or, `by` a member, the last gift for it.
static func units_line(request: Dictionary, by: String) -> Dictionary:
	var line := {"kind": GAVE if by != "" else ASKS, "user_id": request["user_id"], "by": by, "asked_at": request["asked_at"]}
	if by != "":
		line["units"] = request["gifts"][-1]["units"]
	else:
		line["room"] = request["room"]
	return line


## The content of a line of `told` or `units_line`, with the names the two go by.
static func server_line(line: Dictionary, name: String, by_name: String) -> Dictionary:
	var content := line.duplicate(true)
	content["name"] = name
	if line["by"] != "":
		content["by_name"] = by_name
	else:
		content.erase("by")
	return content


## Whether `content` may come from `sender_id`: a player says and the server tells, and neither is believed of
## the other's kind. A kind nobody knows here is no line.
static func is_line(sender_id: String, content: Dictionary) -> bool:
	return is_same_text(content.get("kind"), SAY) if sender_id != "" else SERVER_KINDS.has(content.get("kind"))
