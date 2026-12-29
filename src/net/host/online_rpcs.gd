class_name OnlineRpcs
extends RefCounted
## The online game's server functions on an OnlineHost (docs/reference/online.md, **The RPCs**): a
## player's base kept in step with the server's copy, players to attack, and an attack from its
## beginning to both sides settled. Each reads stored objects, asks a rule in src/core/online, and
## stores what the rule gives, all or none. What a rule decides is decided there, and a rule's
## refusal goes out as `rejected` with the rule's code.
##
## Nothing here runs by itself. An attack nobody submitted is closed when either of its players is next
## touched by any of these calls, before the call goes on (_close_late).
##
## The first call after an absence finds the raids of simulated players that fell in it (RaidRules), whichever
## call it is: every one that counts the player as back, or would move their stored base on, asks first, and
## goes no further while there are any (_has_raids_due). It answers at once, and whatever runs the host
## works them out one at a time between requests (has_raids, work_raid), each stored whole as it ends. Until
## the last is, a sync takes no base and says that there is more, and the others are refused.
##
## Like the host it is plain logic, and runs wherever the host does: on the fake's worker.

const INBOX := OnlineObjects.INBOX
const OFFERS := OnlineObjects.OFFERS
## The time a player was away while raids of it are still to be fought (RaidRules).
const AWAY := OnlineObjects.AWAY
## Attack ids count down from here by the second, so a list in key order gives the newest first.
const ID_FROM := 9_999_999_999
## Mixed with a player's id into the seed of their planet, which their battles are fought on.
const PLANET_SALT := 0x2B1D5E77

## The players a new player finds here, for a server that has to make them up: called with a user id
## and the time, it gives [{"player", "guard"}, ...], cards and guards as the rules keep them.
var newcomers: Callable
## The base of a player who has a card and none stored: called with the card and the time, it gives a
## BaseState linked to them, or null.
var missing_base: Callable
## Whether a player raids those who are away: called with their card. Without it nobody does.
var is_raider: Callable
## What reinforcements the server makes up for a player who is attacked or whose base a war freezes: called with their card,
## their stored base and the time, it gives what the base says of them then, {} for nothing more. It is laid over a copy (_met):
## their stored base has nothing of it, and a frozen one keeps it.
var garrison_of: Callable
## The functions for alliances, on the same objects.
var alliances: AllianceRpcs
## The league's board, on the same objects.
var league: LeagueRpcs
## The alliances' rooms.
var chat: AllianceChat
## The units members ask for and give, on the same objects.
var donations: DonationRpcs
## The alliances' wars, on the same objects.
var wars: WarRpcs

var _host: OnlineHost
var _catalog: Catalog
var _stamp: String
var _objects: OnlineObjects
## The users whose last upload was refused: a refusal is logged once until one of theirs is taken.
var _refused: Dictionary[String, bool] = {}
## Who has raids still to be fought, as their calls found; not kept, since the next call finds them again.
var _raided: Array[String] = []


func _init(host: OnlineHost, catalog: Catalog) -> void:
	_host = host
	_catalog = catalog
	_stamp = BattleSim.rules_stamp(catalog)
	_objects = OnlineObjects.new(host.storage)
	alliances = AllianceRpcs.new(host, catalog, _objects)
	alliances.is_raided = _has_raids_due
	league = LeagueRpcs.new(host, catalog, _objects, alliances)
	league.is_raided = _has_raids_due
	league.close_late = _close_late
	chat = AllianceChat.new(host, catalog, alliances)
	donations = DonationRpcs.new(host, catalog, _objects, alliances, chat)
	donations.is_raided = _has_raids_due
	donations.close_late = _close_late
	chat.units = donations.catch_up
	wars = WarRpcs.new(host, catalog, _objects, alliances)
	wars.base_at = _met.bind(true)
	for id: String in ["base_sync", "targets_find", "target_scout", "attack_begin", "attack_submit", "replay_get"]:
		host.add_rpc(id, _call.bind(id))


## The seed of a player's planet: how it looks, and the landscape and seed of every battle there.
static func planet_seed(user_id: String) -> int:
	return Sector.mix(PLANET_SALT, user_id.md5_text().left(8).hex_to_int())


# --- The calls -----------------------------------------------------------------

func _call(user_id: String, body: Dictionary, at: int, id: String) -> Dictionary:
	_objects.begin(at)
	var problem := _check(body, id)
	if problem != "":
		return OnlineHost.failure(BackendResult.INVALID, problem)
	if _catalog.online.is_empty():
		return _rejected(AttackRules.ERR_NO_RULES)
	if id in ["base_sync", "attack_begin"] and body["battle_rules"] != _stamp:
		return _rejected(OnlineApi.ERR_UPDATE)
	_close_late([user_id], at)
	if id == "base_sync" and alliances.bots != null:
		alliances.bots.catch_up(alliances, user_id, at)
		chat.catch_up(user_id, at)
	if id in ["targets_find", "target_scout", "attack_begin"] and _has_raids_due(user_id, at):
		return _rejected(OnlineApi.ERR_RAIDED)
	match id:
		"base_sync":
			return _base_sync(user_id, body, at)
		"targets_find":
			return _targets_find(user_id, body, at)
		"target_scout":
			return _target_scout(user_id, body, at)
		"attack_begin":
			return _attack_begin(user_id, body, at)
		"attack_submit":
			return _attack_submit(user_id, body, at)
	return _replay_get(user_id, body, at)


## Whether `body` has a call's arguments, each of its type; "" or what is wrong. What else is in it is
## nobody's to read.
static func _check(body: Dictionary, id: String) -> String:
	var texts: Array[String] = []
	match id:
		"base_sync":
			texts = ["request_id", "battle_rules", "device"]
			if not Backend.is_text(body.get("account"), 0) or typeof(body.get("starting")) != TYPE_BOOL \
					or typeof(body.get("take_over")) != TYPE_BOOL \
					or BaseState.bounded_whole(body.get("seq")) < 0 or typeof(body.get("rev")) != TYPE_INT:
				return "account, seq, rev, starting and take_over are needed"
			if not OnlineShapes.is_whole(body.get("known", 0)):
				return "known must be a whole number"
			if typeof(body.get("base", {})) != TYPE_DICTIONARY:
				return "base must be an object"
		"targets_find":
			texts = ["request_id"]
			if typeof(body.get("refresh")) != TYPE_BOOL:
				return "refresh must be a truth value"
		"target_scout":
			texts = ["user_id"]
		"attack_begin":
			texts = ["request_id", "battle_rules", "user_id"]
		"attack_submit":
			texts = ["request_id", "attack_id"]
			if typeof(body.get("commands")) != TYPE_ARRAY or typeof(body.get("claimed")) != TYPE_DICTIONARY:
				return "commands must be a list and claimed an object"
		"replay_get":
			texts = ["attack_id"]
	if id in ["target_scout", "attack_begin"] and (not Backend.is_text(body.get("revenge", ""), 0) \
			or (body.get("revenge", "") as String).contains("\n")):
		return "revenge must be a text of at most %d characters on one line" % Backend.TEXT_MAX
	if id in ["target_scout", "attack_begin"] and body.has("war"):
		texts.append("war")
		if body.get("revenge", "") != "":
			return "an attack is a revenge or a war's, not both"
	for name: String in texts:
		if not Backend.is_text(body.get(name)) or (body[name] as String).contains("\n"):
			return "%s must be a text of 1 to %d characters on one line" % [name, Backend.TEXT_MAX]
	return ""


## Keeps the server's copy of a base in step with the player's. The client sends the account and the
## number of the last event its base has, and its base when it changed. In the order asked: another
## account's base, or a base the stored one does not follow from, is a `conflict`; a device that is not
## the active one is `superseded`, unless its game is `starting`; a base behind the server's gets the
## `events` it lacks, and is sent again once they are in it; the rest is checked and stored, and is
## `ok`. What a war that is over owes the player is paid into the stored one first (WarRpcs.pay), so the base is behind by
## that event. The reinforcements it says it holds are the stored base's, or it is refused (BaseSnapshot.check_lent): asked
## only here, where both are at one number, so a device that has yet to hear of a gift, or of an attack that spent
## some, is behind like any other and gets the events.
##
## One base with no event leading from it to the stored one is no conflict: the very one stored, from a game
## killed after it was tied to the account here and before it was saved with that `link` (_is_unheard).
## It is told the `link` again.
##
## While raids of the time the player was away are still to be fought (_has_raids_due), no base is taken, as
## they are fought on the stored one: the answer is `events` with those there are, none perhaps, and `more`.
##
## `take_over` is the way out of the first two, asked for by the player: the base sent is the account's
## from now on, whatever it was, tied to it at the number the server has reached. What the server did to
## the one before stays with that one, raids still due on it included, which come first; and an attack it
## had open is over.
## Asked again by a base it was done for, one that has not heard its `link` (_is_unheard), it is not done again: the
## `link` is told, and the next sync gives the events since, so none of them is undone.
## One the game was closed on is asked for at a later start, and the account may have gone on elsewhere since: it says
## in `known` how often a device had put a base here when this one was last in step (_puts), and is a `conflict` if one
## has since. Without `known` it is asked for now, and whatever is stored goes.
func _base_sync(user_id: String, body: Dictionary, at: int) -> Dictionary:
	var account: String = body["account"]
	var device: String = body["device"]
	var seq: int = body["seq"]
	var upload: Dictionary = body.get("base", {})
	var stored := _read(AttackRules.BASE, user_id, user_id)
	var guard := _read(AttackRules.GUARD, user_id, user_id)
	var inbox := _inbox(user_id)
	var unheard := not stored.is_empty() and _is_unheard(inbox, body, stored)
	if body["take_over"]:
		if upload.is_empty():
			return _rejected(OnlineApi.ERR_NO_BASE)
		if not unheard and body.has("known") and not stored.is_empty() and _puts(stored) > int(body["known"]):
			return _status(OnlineApi.CONFLICT)
		if _has_raids_due(user_id, at):
			return _status(OnlineApi.EVENTS, {"events": [], "more": true})
		if not unheard:
			return _store_upload(user_id, body, at, stored, guard, true)
		var refusal := _refusal(user_id, body, at, stored, true)
		if not refusal.is_empty():
			return refusal
	elif stored.is_empty():
		if account != "" and account != user_id:
			return _status(OnlineApi.CONFLICT)
		if upload.is_empty():
			return _rejected(OnlineApi.ERR_NO_BASE)
		# One tied to this account by a server that has nothing of it anymore is tied anew when it holds units others
		# gave: who gave them is not known here, and a tie leaves none.
		return _store_upload(user_id, body, at, stored, guard, account == "" or not BaseSnapshot.lent(_catalog, upload).is_empty())
	if account != user_id and not unheard:
		return _status(OnlineApi.CONFLICT)
	if guard["device"] != device and not body["starting"] and not body["take_over"]:
		return _status(OnlineApi.SUPERSEDED)
	if unheard:
		var due := _has_raids_due(user_id, at)
		return _heard([_own(AttackRules.GUARD, _seen(guard, device, at))], at,
			_status(OnlineApi.EVENTS, {"events": [_link(user_id, inbox["tied"]["at"])], "more": due}))
	if stored["device"] != device and body["rev"] != stored["rev"]:
		return _status(OnlineApi.CONFLICT)
	if seq > stored["seq"] or seq < int(stored["seq"]) - (inbox["events"] as Array).size():
		return _status(OnlineApi.CONFLICT)
	if wars.pay(user_id, at):
		stored = _read(AttackRules.BASE, user_id, user_id)
	var more := _has_raids_due(user_id, at)
	if more or seq < stored["seq"]:
		return _heard([_own(AttackRules.GUARD, _seen(guard, device, at)), _inbox_from(user_id, seq)], at,
			_status(OnlineApi.EVENTS, {"events": _events_after(user_id, seq), "more": more}))
	if upload.is_empty():
		return _heard([_own(AttackRules.GUARD, _seen(guard, device, at)), _inbox_from(user_id, seq)], at,
			_status(OnlineApi.OK, _standing(user_id, stored["rev"], at)))
	return _store_upload(user_id, body, at, stored, guard, false)


## `answer` to a sync that stores no base, once `writes`, that its device was heard from and what it showed, are in.
## A device told otherwise would take itself for the active one with no server knowing.
func _heard(writes: Array, at: int, answer: Dictionary) -> Dictionary:
	var refused := _commit(writes, [], at)
	return answer if refused == "" else OnlineHost.failure(refused, "something of the player's changed meanwhile")


## The answer to an uploaded base that is not taken in the place of `stored`, {} for one that is; `link` as for
## _store_upload.
func _refusal(user_id: String, body: Dictionary, at: int, stored: Dictionary, link: bool) -> Dictionary:
	var upload: Dictionary = body["base"]
	var problem := BaseSnapshot.check_save(_catalog, upload)
	if problem == "" and (upload["online"]["account"] != body["account"] or upload["online"]["seq"] != body["seq"]):
		problem = "its account or seq is not the one it was sent with"
	if problem == "" and not link:
		problem = BaseSnapshot.check_lent(_catalog, upload, stored)
	if problem != "":
		if not _refused.has(user_id):
			_refused[user_id] = true
			push_warning("An uploaded base was refused: " + problem)
		return _rejected(OnlineApi.ERR_BAD_BASE)
	return _rejected(BaseState.ERR_BAD_CLOCK) if int(upload["now"]) > at + TimeSource.HOLD_SECONDS else {}


## Stores an uploaded base in the place of `stored` ({} for none). One new to the account (`link`) is
## tied to it here, at the number the server has reached, and the client is sent the same `link`.
func _store_upload(user_id: String, body: Dictionary, at: int, stored: Dictionary, guard: Dictionary,
		link: bool) -> Dictionary:
	var rev: int = stored.get("rev", 0)
	var refusal := _refusal(user_id, body, at, stored, link)
	if not refusal.is_empty():
		return refusal
	if link:
		var still_open := _abandon_attack(user_id, at)
		if still_open != "":
			# Left open it would end on the new base.
			return OnlineHost.failure(still_open, "the attack it has open changed meanwhile")
		guard = _read(AttackRules.GUARD, user_id, user_id)
	var base := BaseSnapshot.stored(_catalog, body["base"], rev + 1, body["device"])
	var state := BaseState.from_dict(_catalog, base)
	var tie := _link(user_id, stored.get("seq", 0))
	if link:
		var error := state.apply(tie, state.now)
		if error != "":
			return OnlineHost.failure(BackendResult.INTERNAL, "the base could not be linked: " + error)
		base = BaseSnapshot.stored_state(state, rev + 1, body["device"])
	var writes := [_own(AttackRules.BASE, base, user_id), _inbox_from(user_id, state.online_seq, body if link else {})]
	var card := _read(AttackRules.PLAYER, user_id, user_id)
	var points: int = card["points"] if not card.is_empty() else int(_catalog.online["league"]["start_points"])
	if guard.is_empty():
		guard = AttackRules.new_guard(_catalog, user_id, body["device"], at)
		if newcomers.is_valid():
			for other: Dictionary in newcomers.call(user_id, at):
				writes.append(_own(AttackRules.PLAYER, other["player"]))
				writes.append(_own(AttackRules.GUARD, other["guard"]))
	writes.append(_own(AttackRules.PLAYER, BaseSnapshot.card_of(state, user_id, _host.username_of(user_id), points,
		card.get("alliance", {}))))
	writes.append(_own(AttackRules.GUARD, _seen(guard, body["device"], at)))
	var refused := _commit(writes, [], at)
	if refused != "":
		return OnlineHost.failure(refused, "the base changed meanwhile")
	_refused.erase(user_id)
	if link:
		return _status(OnlineApi.EVENTS, {"events": [tie], "more": false})
	return _status(OnlineApi.OK, _standing(user_id, rev + 1, at))


## The players offered to this one: the set they hold while it stands (Matchmaking.is_offer_over), or a new
## one (Matchmaking.pick) when one is due (refresh_seconds_left) and either asked for or needed. Nobody
## when the set is over and another is not due, with the time it will be.
func _targets_find(user_id: String, body: Dictionary, at: int) -> Dictionary:
	var me := _read(AttackRules.PLAYER, user_id, user_id)
	if me.is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	var offers := _read(OFFERS, user_id, user_id)
	if offers.is_empty():
		offers = {"user_id": user_id, "offered_at": 0, "attacked_at": 0, "fought": false, "targets": []}
	var left := Matchmaking.refresh_seconds_left(_catalog, offers, at)
	if left == 0 and (body["refresh"] or Matchmaking.is_offer_over(_catalog, offers, at)):
		_close_late(_host.storage.all(AttackRules.GUARD).map(func(object: Dictionary) -> String: return object["user_id"]), at)
		me = _read(AttackRules.PLAYER, user_id, user_id)
		var cards := []
		var guards := {}
		for object: Dictionary in _host.storage.all(AttackRules.PLAYER):
			cards.append(object["value"])
		for object: Dictionary in _host.storage.all(AttackRules.GUARD):
			guards[object["user_id"]] = object["value"]
		var seed_value := ("%s:%d" % [user_id, at]).md5_text().left(8).hex_to_int()
		var picked := Matchmaking.pick(_catalog, me, cards, guards, offers["targets"], seed_value, at)
		if picked.is_empty():
			# Nobody else to offer: the last ones again.
			picked = Matchmaking.pick(_catalog, me, cards, guards, [], seed_value, at)
		offers["targets"] = picked.map(func(card: Dictionary) -> String: return card["user_id"])
		# With nobody to offer (a player too low to attack yet, say) nothing was offered.
		offers["offered_at"] = at if not picked.is_empty() else 0
		offers["attacked_at"] = 0
		offers["fought"] = false
		_commit([_own(OFFERS, offers)], [], at)
		left = Matchmaking.refresh_seconds_left(_catalog, offers, at)
	var targets := []
	# A set that is over offers nobody, though another may still be some time away.
	if not Matchmaking.is_offer_over(_catalog, offers, at):
		_close_late(offers["targets"], at)
		for target: String in offers["targets"]:
			targets.append(_card(target))
	return OnlineHost.success({"targets": targets, "refresh_at": at + left})


## A player's card and base as an attacker may see it before the attack (BaseSnapshot.scouted), its
## stores as they are now. One looked at for a `revenge` (_right_to) need not be offered, and is refused for all that
## attack_begin would refuse them for now but an army that is missing: a shield, an attack on them, their being
## online, the Command Center range, an attack of the player's own. So a player learns it before choosing an army, and
## the revenge is left.
## A base of a `war` is asked for by the war alone (WarRpcs.scout), and shown as it is fought on.
func _target_scout(user_id: String, body: Dictionary, at: int) -> Dictionary:
	var target: String = body["user_id"]
	if body.has("war"):
		var seen := wars.scout(user_id, body["war"], target, at)
		if seen["error"] != "":
			return _rejected(seen["error"])
		return OnlineHost.success({"card": _card(target), "defender": seen["defender"]})
	var right := _right_to(user_id, target, body.get("revenge", ""), at)
	if right["error"] != "":
		return _rejected(right["error"])
	var base := _base_of(target, at)
	if base.is_empty():
		return OnlineHost.failure(BackendResult.NOT_FOUND, "no such player")
	if not (right["row"] as Dictionary).is_empty():
		var error := AttackRules.check_begin(_catalog, _read(AttackRules.BASE, user_id, user_id),
			_read(AttackRules.GUARD, user_id, user_id), base, _read(AttackRules.GUARD, target, target), at)
		# The army is asked after last, so nothing is hidden behind it.
		if error != "" and error != AttackRules.ERR_NO_ARMY:
			return _rejected(error)
	var state := BaseState.from_dict(_catalog, base)
	state.advance_to(at)
	return OnlineHost.success({"card": _card(target), "defender": BaseSnapshot.scouted(_catalog,
		BaseSnapshot.defender_of(state))})


## Whether a player may look at and attack `target`: {"error", "row", "offers"}. Either they are offered them
## (`offers`, the set that has them), or, with the id of an attack in `revenge`, it was `target` who made it and it is
## not avenged yet (`row`, {} else). Of the client's words the id alone counts, and only for a row of the player's own
## log. The target's late attacks are closed on the way, and the row read again after it: one more battle in the log
## may have put it out.
func _right_to(user_id: String, target: String, revenge: String, at: int) -> Dictionary:
	var right := {"error": "", "row": {}, "offers": {}}
	if revenge == "":
		right["offers"] = _read(OFFERS, user_id, user_id)
		right["error"] = Matchmaking.check_offered(_catalog, right["offers"], target, at)
	else:
		right["error"] = RevengeRules.check(_catalog, _read(AttackRules.BATTLE_LOG, revenge, user_id), target, at)
	if right["error"] != "":
		return right
	_close_late([target], at)
	if revenge != "":
		right["row"] = _read(AttackRules.BATTLE_LOG, revenge, user_id)
		right["error"] = RevengeRules.check(_catalog, right["row"], target, at)
	return right


## Begins an attack on a player offered, which uses the set of them up, or a `revenge` or one in a `war`, which leave it as
## it is.
func _attack_begin(user_id: String, body: Dictionary, at: int) -> Dictionary:
	if body.has("war"):
		return wars.again(_war_begin.bind(user_id, body, at), at)
	var target: String = body["user_id"]
	var mine := _read(AttackRules.BASE, user_id, user_id)
	if mine.is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	var right := _right_to(user_id, target, body.get("revenge", ""), at)
	if right["error"] != "":
		return _rejected(right["error"])
	var theirs := _met(target, at)
	if theirs.is_empty():
		return OnlineHost.failure(BackendResult.NOT_FOUND, "no such player")
	var my_guard := _read(AttackRules.GUARD, user_id, user_id)
	var their_guard := _read(AttackRules.GUARD, target, target)
	if _is_left_open(my_guard["attacking"], at) or _is_left_open(their_guard["lock"], at):
		return _still_open()
	var answer := AttackRules.begin(_catalog, mine, my_guard, theirs, their_guard, _attack_id(user_id, body, at), planet_seed(target),
		at, _stamp, right["row"])
	if answer["error"] != "":
		return _rejected(answer["error"])
	if (right["row"] as Dictionary).is_empty():
		right["offers"]["attacked_at"] = at
		answer["writes"].append(_own(OFFERS, right["offers"]))
	var refused := _commit(answer["writes"], answer["events"], at)
	if refused != "":
		return OnlineHost.failure(refused, "another attack came first")
	return _begun(answer["attack"])


## Begins an attack in a war, on its target's base as it was frozen.
func _war_begin(user_id: String, body: Dictionary, at: int) -> Dictionary:
	# The guard first: it is written, so what is read after it is held to the same moment.
	var guard := _read(AttackRules.GUARD, user_id, user_id)
	var base := _read(AttackRules.BASE, user_id, user_id)
	if base.is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	if _is_left_open(guard["attacking"], at):
		return _still_open()
	var target: String = body["user_id"]
	var answer := wars.begin(user_id, body["war"], target, base, guard, _attack_id(user_id, body, at), planet_seed(target), _stamp, at)
	if answer["error"] != "":
		return _rejected(answer["error"])
	return _begun(answer["attack"]) if answer["refused"] == "" \
		else OnlineHost.failure(answer["refused"], "the war changed meanwhile")


func _attack_id(user_id: String, body: Dictionary, at: int) -> String:
	return "%010d-%s" % [ID_FROM - at, ("%s:%s" % [user_id, body["request_id"]]).md5_text().left(16)]


## Whether an attack a guard holds is past its time and not closed: its closing was refused (_close_late), and its place in
## the guards is all that leads to it. One that is gone has nothing left to close, and a new one takes its place.
func _is_left_open(held: Dictionary, at: int) -> bool:
	return not held.is_empty() and int(held["until"]) <= at and not _read(AttackRules.ATTACKS, held["attack_id"], "").is_empty()


static func _still_open() -> Dictionary:
	return OnlineHost.failure(BackendResult.CONFLICT, "an attack past its time is still open")


func _begun(attack: Dictionary) -> Dictionary:
	return OnlineHost.success({"attack_id": attack["attack_id"], "user_id": attack["defender"], "setup": attack["setup"],
		"expires_at": attack["expires_at"], "battle_rules": _stamp})


## Runs the battle again from the setup frozen at the beginning and the commands sent, and settles both
## sides by what that gives, whatever was claimed.
func _attack_submit(user_id: String, body: Dictionary, at: int) -> Dictionary:
	var id: String = body["attack_id"]
	var attack := _read(AttackRules.ATTACKS, id, "")
	if attack.is_empty() or attack["attacker"] != user_id:
		return OnlineHost.failure(BackendResult.NOT_FOUND, "no such attack of this player's")
	# The one submitted is the caller's, closed already if it was late; any other of the defender's goes
	# before it, as their time was up before now. An attack in a war does nothing to its defender.
	if not attack.has("war"):
		_close_late([attack["defender"]], at)
	attack = _read(AttackRules.ATTACKS, id, "")
	# One that is closed only gives its first answer again.
	if attack["state"] == AttackRules.OPEN and _has_raids_due(user_id, at):
		return _rejected(OnlineApi.ERR_RAIDED)
	var verified := {"result": {}, "matches": false, "refused": ""}
	if attack["state"] == AttackRules.OPEN:
		var setup: Dictionary = (attack["setup"] as Dictionary).duplicate()
		setup["commands"] = body["commands"]
		verified = BattleVerify.run(_catalog, setup, body["claimed"])
	if attack.has("war"):
		# The battle is the frozen setup's whatever else has changed, so one run does for every try.
		return wars.again(_war_submit.bind(user_id, id, verified, at), at)
	var target: String = attack["defender"]
	var answer := AttackRules.settle(_catalog, attack, verified, _read(AttackRules.PLAYER, user_id, user_id),
		_read(AttackRules.PLAYER, target, target), _read(AttackRules.BASE, user_id, user_id),
		_read(AttackRules.BASE, target, target), _read(AttackRules.GUARD, user_id, user_id),
		_read(AttackRules.GUARD, target, target), at)
	for write: Dictionary in answer["writes"]:
		# A revenge came from no set of targets and earns no other: its player may never have had one.
		if write["collection"] == AttackRules.ATTACKS and AttackRules.was_fought(write["value"]) \
				and not write["value"].has("revenge_of"):
			var offers := _read(OFFERS, user_id, user_id)
			offers["fought"] = true
			answer["writes"].append(_own(OFFERS, offers))
			break
	var refused := _close(attack, answer, at)
	if refused != "":
		return OnlineHost.failure(refused, "the attack changed meanwhile")
	return _settled(user_id, answer)


## Settles an attack in a war with `verified`, from what is stored now.
func _war_submit(user_id: String, id: String, verified: Dictionary, at: int) -> Dictionary:
	var attack := _read(AttackRules.ATTACKS, id, "")
	var guard := _read(AttackRules.GUARD, user_id, user_id)
	var answer := WarRules.settle(_catalog, wars.war_of(attack["war"]), attack, verified,
		_read(AttackRules.BASE, user_id, user_id), guard, at)
	var refused := _close(attack, answer, at)
	return _settled(user_id, answer) if refused == "" else OnlineHost.failure(refused, "the war changed meanwhile")


func _settled(user_id: String, answer: Dictionary) -> Dictionary:
	if answer["error"] != "":
		return _rejected(answer["error"])
	# The events the player has not shown yet, not this attack's alone: they apply in order.
	return OnlineHost.success({"outcome": answer["outcome"], "corrected": answer["corrected"],
		"events": _events_after(user_id, 0)})


## A fought attack's battle, for either of its players: the setup with the commands accepted, what it
## gave and the stamp of the rules that played it.
func _replay_get(user_id: String, body: Dictionary, at: int) -> Dictionary:
	var attack := _read(AttackRules.ATTACKS, body["attack_id"], "")
	if attack.is_empty() or attack["attacker"] != user_id and attack["defender"] != user_id:
		return OnlineHost.failure(BackendResult.NOT_FOUND, "no such attack of this player's")
	_close_late([attack["attacker"], attack["defender"]], at)
	if attack["state"] != AttackRules.SETTLED:
		return _rejected(OnlineApi.ERR_NO_BATTLE)
	var setup: Dictionary = (attack["setup"] as Dictionary).duplicate()
	setup["commands"] = attack["commands"]
	return OnlineHost.success({"attack_id": attack["attack_id"], "attacker": attack["attacker"],
		"defender": attack["defender"], "setup": setup, "result": attack["result"], "battle_rules": attack["battle_rules"]})


# --- Raids by simulated players --------------------------------------------------

## Whether a raid that a call found due waits to be fought, or a simulated player's attack in a war.
func has_raids() -> bool:
	return not _raided.is_empty() or wars.has_battles()


## Fights the next raid due, and stores all of it at once: the attack closed, both bases, the shield, the
## points, the logs and the event, and how far the player's time away has gotten. So a host stopped at any
## moment has the raid or has none of it, and works out the same one again. With none due, the next battle of a war
## (WarRpcs.work_battle). A host's own work (OnlineHost.run_own).
func work_raid(now: int) -> Dictionary:
	if _raided.is_empty():
		return wars.work_battle(now, _stamp)
	var user_id: String = _raided.pop_front()
	_objects.begin(now)
	var away := _read(AWAY, user_id, user_id)
	if away.is_empty():
		return OnlineHost.success()
	var target := _side(user_id)
	var seed_value := _raid_seed(away)
	var at := RaidRules.falls_at(_catalog, away, target["guard"], target["base"]["now"], seed_value)
	var answer := {"error": RaidRules.ERR_NOBODY}
	if at != RaidRules.NEVER:
		var raider := _raider_of(target, at, seed_value)
		if not raider.is_empty():
			answer = RaidRules.raid(_catalog, raider, target, away, "%010d-%s" % [ID_FROM - at,
				("raid:%s:%d" % [user_id, seed_value]).md5_text().left(16)], planet_seed(user_id), seed_value, at, _stamp)
	if answer["error"] != "":
		_objects.remove(AWAY, user_id, user_id)
		return OnlineHost.success()
	away["fought"] += 1
	away["ended_at"] = answer["ended_at"]
	var stored := {}
	for write: Dictionary in answer["writes"]:
		stored["%s/%s" % [write["collection"], write["user_id"]]] = write["value"]
	var is_over := RaidRules.falls_at(_catalog, away, stored["guard/" + user_id], stored["base/" + user_id]["now"],
		_raid_seed(away)) == RaidRules.NEVER
	answer["writes"].append(_own(AWAY, away))
	var refused := _close(stored["attacks/"], answer, answer["ended_at"])
	if refused != "":
		return OnlineHost.failure(refused, "the raid could not be stored")
	if is_over:
		_objects.remove(AWAY, user_id, user_id)
	else:
		_raided.append(user_id)
	return OnlineHost.success()


## One raid on a player at once, whatever shield they have (RaidRules.raid_now): success(), or the rule's
## refusal. For whoever is building the game: no RPC, so nothing a client sends leads here.
func raid_now(user_id: String, at: int) -> Dictionary:
	_objects.begin(at)
	_close_late([user_id], at)
	var target := _side(user_id)
	if target["base"].is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	var seed_value := ("now:%s:%d:%s" % [user_id, at, target["base"]["seq"]]).md5_text().left(8).hex_to_int()
	var raider := _raider_of(target, at, seed_value)
	if raider.is_empty():
		return _rejected(RaidRules.ERR_NOBODY)
	var id := "%010d-%s" % [ID_FROM - at, ("raid:%s:%d" % [user_id, seed_value]).md5_text().left(16)]
	var answer := RaidRules.raid_now(_catalog, raider, target, id, planet_seed(user_id), seed_value, at, _stamp)
	if answer["error"] != "":
		return _rejected(answer["error"])
	for write: Dictionary in answer["writes"]:
		if write["collection"] == AttackRules.ATTACKS:
			var refused := _close(write["value"], answer, at)
			return OnlineHost.success() if refused == "" else OnlineHost.failure(refused, "the base changed meanwhile")
	return OnlineHost.failure(BackendResult.INTERNAL, "the raid was not settled")


## Whether raids of the time a player was away are still to be fought, heard from again at `at`; they are then
## up for fighting. The rule is asked each time (RaidRules.falls_at), of the time away kept while there are
## any, or of the one that ends now: that one is kept from here on, and the player counts as seen, so that the
## same time never brings raids twice.
func _has_raids_due(user_id: String, at: int) -> bool:
	var base := _read(AttackRules.BASE, user_id, user_id)
	if not is_raider.is_valid() or base.is_empty():
		return false
	var guard := _read(AttackRules.GUARD, user_id, user_id)
	var away := _read(AWAY, user_id, user_id)
	var is_new := away.is_empty()
	if is_new:
		away = RaidRules.absence(_catalog, guard, at)
	var falls_at := RaidRules.NEVER if away.is_empty() \
		else RaidRules.falls_at(_catalog, away, guard, base["now"], _raid_seed(away))
	if falls_at == RaidRules.NEVER or not _is_in_reach(base, falls_at):
		if not is_new:
			_objects.remove(AWAY, user_id, user_id)
		return false
	if is_new:
		guard["last_seen"] = at
		_commit([_own(AWAY, away), _own(AttackRules.GUARD, guard)], [], at)
	if not _raided.has(user_id):
		_raided.append(user_id)
	return true


## Whether a base's Command Center is at `at` one that players of its own level may attack.
func _is_in_reach(base: Dictionary, at: int) -> bool:
	var cc := _advanced(base, at).cc_level()
	return Matchmaking.check_levels(_catalog, cc, cc) == ""


func _advanced(base: Dictionary, at: int) -> BaseState:
	var state := BaseState.from_dict(_catalog, base)
	state.advance_to(at)
	return state


## Who raids `target` at `at`, as RaidRules.raid takes them, their base made first when nobody has met them
## yet; {} for nobody.
func _raider_of(target: Dictionary, at: int, seed_value: int) -> Dictionary:
	var cards := []
	for object: Dictionary in _host.storage.all(AttackRules.PLAYER):
		if is_raider.is_valid() and is_raider.call(object["value"]):
			cards.append(object["value"])
	var card := Matchmaking.raider(_catalog, target["player"], _advanced(target["base"], at).cc_level(), cards, seed_value)
	if card.is_empty() or _base_of(card["user_id"], at).is_empty():
		return {}
	return _side(card["user_id"])


## A player's stored objects, as RaidRules.raid takes a side.
func _side(user_id: String) -> Dictionary:
	return {"player": _read(AttackRules.PLAYER, user_id, user_id), "guard": _read(AttackRules.GUARD, user_id, user_id),
		"base": _read(AttackRules.BASE, user_id, user_id)}


## The seed of the next raid of a time away: its own for each player, absence and raid of it.
static func _raid_seed(away: Dictionary) -> int:
	return ("%s:%d:%d" % [away["user_id"], away["from"], away["fought"]]).md5_text().left(8).hex_to_int()


# --- Closing an attack -----------------------------------------------------------

## Closes every attack past its time that one of `players` has a part in, and then every one of whoever
## else had a part in those, since closing one moves the points of both. The earliest to end goes first,
## as if each had been closed as its time came. One whose closing is refused, another server having changed what it
## goes by, stays open until the next call that asks.
func _close_late(players: Array, at: int) -> void:
	var waiting := players.duplicate()
	var seen := {}
	var late := {}
	while not waiting.is_empty():
		var player: String = waiting.pop_back()
		if seen.has(player):
			continue
		seen[player] = true
		var guard := _read(AttackRules.GUARD, player, player)
		for open: String in ["attacking", "lock"]:
			var held: Dictionary = guard.get(open, {})
			if held.is_empty() or int(held["until"]) > at or late.has(held["attack_id"]):
				continue
			var attack := _read(AttackRules.ATTACKS, held["attack_id"], "")
			if not attack.is_empty():
				late[held["attack_id"]] = attack
				# One in a war moves nobody's points and is nothing of its defender's.
				waiting.append_array([attack["attacker"], attack["defender"]] if not attack.has("war") else [])
	var ids := late.keys()
	ids.sort_custom(func(a: String, b: String) -> bool:
		return late[a]["expires_at"] < late[b]["expires_at"] or late[a]["expires_at"] == late[b]["expires_at"] and a < b)
	for id: String in ids:
		_close_unfought(late[id], at, true)


## Ends the attack a player has open, if any, their base being about to be replaced; "" or why it is open still.
func _abandon_attack(user_id: String, at: int) -> String:
	var held: Dictionary = _read(AttackRules.GUARD, user_id, user_id).get("attacking", {})
	if not held.is_empty():
		var attack := _read(AttackRules.ATTACKS, held["attack_id"], "")
		if not attack.is_empty():
			return _close_unfought(attack, at, false)
	return ""


## Closes an attack nobody fought, `is_late` or before its time (expire, abandon); "" or why it was not stored.
func _close_unfought(attack: Dictionary, at: int, is_late: bool) -> String:
	var mine: String = attack["attacker"]
	var theirs: String = attack["defender"]
	if attack.has("war"):
		var war := wars.war_of(attack["war"])
		var guard := _read(AttackRules.GUARD, mine, mine)
		return _close(attack, WarRules.expire(war, attack, guard, at) if is_late else WarRules.abandon(war, attack, guard), at)
	var rule := AttackRules.expire if is_late else AttackRules.abandon
	return _close(attack, rule.call(_catalog, attack, _read(AttackRules.PLAYER, mine, mine), _read(AttackRules.PLAYER, theirs, theirs),
		_read(AttackRules.GUARD, mine, mine), _read(AttackRules.GUARD, theirs, theirs), at), at)


## Stores what closing an attack gave, tells the defender, and lets go of battles too old to keep; ""
## or why it was not stored. Of one in a war the players of both sides are told instead, and it is in no log.
func _close(attack: Dictionary, answer: Dictionary, at: int) -> String:
	if (answer["writes"] as Array).is_empty():
		return ""
	var refused := _commit(answer["writes"] + alliances.points_writes(answer["writes"]), answer["events"], at)
	if refused != "":
		return refused
	if attack.has("war"):
		wars.settled(answer["war"], attack["attacker"], at)
		return ""
	_host.push(attack["defender"], {"id": attack["attack_id"], "subject": "attacked", "code": OnlineApi.NOTICE_ATTACKED,
		"content": {"attack_id": attack["attack_id"]}, "sender_id": attack["attacker"], "create_time": at})
	for player: String in [attack["attacker"], attack["defender"]]:
		for row: Dictionary in rows_of(player).slice(OnlineApi.LOG_KEPT):
			forget(row)
	return ""


## A player's rows of the battle log, newest first.
func rows_of(player: String) -> Array[Dictionary]:
	var rows := _host.storage.all(AttackRules.BATTLE_LOG, player)
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["key"] < b["key"])
	return rows


## Lets a player's row go, and the battle with it once the other side has let theirs go.
func forget(row: Dictionary) -> void:
	_objects.remove(AttackRules.BATTLE_LOG, row["key"], row["user_id"])
	if _host.storage.find(AttackRules.BATTLE_LOG, row["key"], row["value"]["opponent"]).is_empty():
		_objects.remove(AttackRules.ATTACKS, row["key"], "")


# --- Stored objects -------------------------------------------------------------

## An object's value, a copy to change at will, {} for none; its version kept for the write.
func _read(collection: String, key: String, user_id: String) -> Dictionary:
	return _objects.read(collection, key, user_id)


## A player's stored base, made first when they have a card and none (missing_base); {} for no player.
func _base_of(user_id: String, at: int) -> Dictionary:
	var base := _read(AttackRules.BASE, user_id, user_id)
	if not base.is_empty() or not missing_base.is_valid():
		return base
	var card := _read(AttackRules.PLAYER, user_id, user_id)
	if card.is_empty():
		return {}
	var state: BaseState = missing_base.call(card, at)
	if state == null:
		return {}
	_commit([_own(AttackRules.BASE, BaseSnapshot.stored_state(state, 1, "none"), user_id)], [], at)
	return _read(AttackRules.BASE, user_id, user_id)


## The same as an attack that begins at `at` meets it: with what the server makes up of reinforcements. `is_member`: whether
## they are taken for a member of an alliance whatever their card says, as they were when a war of theirs was met.
func _met(user_id: String, at: int, is_member: bool = false) -> Dictionary:
	var base := _base_of(user_id, at)
	if not base.is_empty() and garrison_of.is_valid():
		var card := _read(AttackRules.PLAYER, user_id, user_id)
		base.merge(garrison_of.call(card.merged({"alliance": {}}) if is_member else card, base, at), true)
	return base


func _commit(writes: Array, events: Array, at: int) -> String:
	return _objects.commit(writes, events, at)


func _inbox(user_id: String) -> Dictionary:
	return _objects.inbox(user_id)


## Whether what is synced is the stored base as it was before it was tied, its `link` never heard: the same
## base, from the same device, saying of itself just what it said then. The first sync that shows the
## link clears the mark (_inbox_from): by its number, or, tied where it already was, by holding no units that others
## gave, which a tie leaves none of. From then on a base with those numbers is an old one put back,
## which must not undo what has happened since. A take-over is asked for until its answer is heard, so there the
## numbers alone say it.
func _is_unheard(inbox: Dictionary, body: Dictionary, stored: Dictionary) -> bool:
	if not inbox.has("tied") or stored["device"] != body["device"]:
		return false
	if not body["take_over"] and body["account"] == inbox["user_id"] and body["seq"] == inbox["tied"]["at"] \
			and BaseSnapshot.lent(_catalog, body.get("base", {})).is_empty():
		# A base that said the same before its tie as it does since: only one that holds units has not heard it.
		return false
	return body["account"] == inbox["tied"]["account"] and body["seq"] == inbox["tied"]["seq"] \
		and _is_same_base(body.get("base", {}), stored)


## The events a player's base lacks after number `seq`, oldest first, OnlineApi.EVENTS_SENT at most.
func _events_after(user_id: String, seq: int) -> Array:
	return (_inbox(user_id)["events"] as Array).filter(func(event: Dictionary) -> bool:
		return event["seq"] > seq).slice(0, OnlineApi.EVENTS_SENT)


## The write of a player's inbox without what their base shows by `seq`; {} when that changes nothing.
## `untied` is the sync of a base that is being tied at `seq`: what it said of itself is kept until it
## shows otherwise.
func _inbox_from(user_id: String, seq: int, untied: Dictionary = {}) -> Dictionary:
	var inbox := _inbox(user_id)
	var left := {"user_id": user_id, "events": (inbox["events"] as Array).filter(func(event: Dictionary) -> bool:
		return event["seq"] > seq)}
	if not untied.is_empty():
		left["tied"] = {"at": seq, "account": untied["account"], "seq": untied["seq"]}
	return _own(INBOX, left) if left != inbox else {}


## The write of an object a player has one of.
static func _own(collection: String, value: Dictionary, user_id: String = "") -> Dictionary:
	var user: String = user_id if user_id != "" else value["user_id"]
	return {"collection": collection, "key": user, "user_id": user, "value": value}


static func _seen(guard: Dictionary, device: String, at: int) -> Dictionary:
	guard["last_seen"] = at
	guard["device"] = device
	return guard


static func _link(user_id: String, seq: int) -> Dictionary:
	return {"op": "link", "account": user_id, "seq": seq}


## How often a device has put a base here, by an upload or a take-over. Whatever the server does to a base comes as one
## event, and moves its `rev` and its `seq` by one each. Counted from the `seq` it came with where the server had lost the
## one before, so it may be below 0.
static func _puts(stored: Dictionary) -> int:
	return int(stored["rev"]) - int(stored["seq"])


## Whether an upload is the base stored, at whatever point of its life: a base's sector is seeded as it
## is made. Read by type, since nobody has checked the upload yet.
static func _is_same_base(upload: Dictionary, stored: Dictionary) -> bool:
	var sector: Variant = upload.get("sector")
	return typeof(sector) == TYPE_DICTIONARY and typeof(sector.get("seed")) == TYPE_INT \
		and sector["seed"] == stored["sector"]["seed"]


## A player's card with their planet's seed.
func _card(user_id: String) -> Dictionary:
	var card := _read(AttackRules.PLAYER, user_id, user_id)
	card["seed"] = planet_seed(user_id)
	return card


## Where a player stands, for their own client: their alliance and whether notices wait for them with it, and in one the mark
## of its wars.
func _standing(user_id: String, rev: int, at: int) -> Dictionary:
	var mark := wars.mark(user_id, at)
	return alliances.standing(user_id).merged({"war": mark} if mark != "" else {}).merged({"notices": _host.has_notices(user_id), "rev": rev, "player": _card(user_id),
		"shield_until": _read(AttackRules.GUARD, user_id, user_id)["shield_until"]})


static func _status(status: String, more: Dictionary = {}) -> Dictionary:
	return OnlineHost.success(more.merged({"status": status}))


static func _rejected(code: String) -> Dictionary:
	return OnlineHost.failure(BackendResult.REJECTED, code)
