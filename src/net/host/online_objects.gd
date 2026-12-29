class_name OnlineObjects
extends RefCounted
## The online rules' stored objects, as the functions of one request read and write them
## (docs/reference/online.md, **The RPCs**): each read is a copy whose version is remembered, and a rule's
## writes go in one batch, all or none, each against the version it was read at. So of two requests that
## read the same object, served by two servers, one stores what it made of it and the other is told of a
## `conflict`.
##
## What a write expects is the version its object had when this request read it first, however often it was read
## since: whatever was decided on the way was decided on that. So a request that anything it writes has changed under
## stores nothing, wherever between its reads the change fell.
##
## A write of what was not read only creates (HostStorage.CREATE_ONLY, Nakama's version "*"), so an id that
## something already has, however it was come by, never writes over what is there.
##
## Every write of a player's base goes through commit, whichever function's it is, so what has to happen before one is
## asked for here (before_base) and cannot be forgotten elsewhere.

const INBOX := "inbox"
const OFFERS := "offers"
## The time a player was away while raids of it are still to be fought (RaidRules).
const AWAY := "away"
## What each player's simulated alliances have done so far (SimulatedAlliances).
const ALLIANCE_BOTS := "alliance_bots"
## The hour each account's simulated players have fought their own battles up to (SimulatedLeague).
const LEAGUE_BOTS := "league_bots"
## Who may read each collection (HostStorage.READ_*); no client writes any of them.
const READ := {
	AttackRules.BASE: HostStorage.READ_OWNER, AttackRules.PLAYER: HostStorage.READ_PUBLIC,
	AttackRules.GUARD: HostStorage.READ_NONE, AttackRules.ATTACKS: HostStorage.READ_NONE,
	AttackRules.BATTLE_LOG: HostStorage.READ_OWNER, INBOX: HostStorage.READ_NONE, OFFERS: HostStorage.READ_NONE,
	AWAY: HostStorage.READ_NONE, AllianceRules.ALLIANCE: HostStorage.READ_NONE,
	AllianceRules.NAME: HostStorage.READ_NONE, AllianceRules.MEMBER: HostStorage.READ_NONE,
	WarRules.RECORD: HostStorage.READ_NONE, WarRules.WAR: HostStorage.READ_NONE,
	WarRules.BASE: HostStorage.READ_NONE, WarRules.MEMBER: HostStorage.READ_NONE,
	DonationRules.REQUEST: HostStorage.READ_NONE, SimulatedDonations.COLLECTION: HostStorage.READ_NONE,
	ALLIANCE_BOTS: HostStorage.READ_NONE, LEAGUE_BOTS: HostStorage.READ_NONE,
}

## Told of a base that is about to be written: before_base(user_id: String, at: int), with the time of the request.
var before_base: Callable

var _storage: HostStorage
## The time of this request, which a write of something that fell earlier is not stored under.
var _at: int = 0
## The version each object was first read at in this request, or that this request gave it, by "collection/key/user":
## what a write expects still to find.
var _versions: Dictionary[String, String] = {}


func _init(storage: HostStorage) -> void:
	_storage = storage


## Another request, at `at`: nothing has been read yet.
func begin(at: int) -> void:
	_at = at
	_versions.clear()


## An object's value, a copy to change at will, {} for none; its version kept for the write.
func read(collection: String, key: String, user_id: String) -> Dictionary:
	var object := _storage.find(collection, key, user_id)
	var address := "%s/%s/%s" % [collection, key, user_id]
	if not _versions.has(address):
		_versions[address] = object.get("version", HostStorage.CREATE_ONLY)
	return (object.get("value", {}) as Dictionary).duplicate(true)


## Lets go of an object, whatever its version.
func remove(collection: String, key: String, user_id: String) -> void:
	_storage.remove(collection, key, user_id)
	_versions["%s/%s/%s" % [collection, key, user_id]] = HostStorage.CREATE_ONLY


## The events a player's base has not shown yet: {"user_id", "events": [event, ...]}, oldest first. While a
## `link` made here has not been shown either, "tied" is {"at": its number, "account", "seq": what the base
## said of itself before it}.
func inbox(user_id: String) -> Dictionary:
	var kept := read(INBOX, user_id, user_id)
	return kept if not kept.is_empty() else {"user_id": user_id, "events": []}


## Stores a rule's writes and puts each event in its player's inbox, all or none: "" or the code of
## the refusal. Each object read in this request must be as it was read.
func commit(writes: Array, events: Array, at: int) -> String:
	var all := writes.filter(func(write: Dictionary) -> bool: return not write.is_empty())
	if before_base.is_valid():
		for write: Dictionary in all:
			if write["collection"] == AttackRules.BASE:
				before_base.call(write["user_id"], _at)
	var inboxes := {}
	for entry: Dictionary in events:
		var user: String = entry["user_id"]
		if not inboxes.has(user):
			inboxes[user] = inbox(user)
			all.append({"collection": INBOX, "key": user, "user_id": user, "value": inboxes[user]})
		inboxes[user]["events"].append(entry["event"])
	var entries := all.map(func(write: Dictionary) -> Dictionary:
		var entry := write.duplicate()
		entry["read"] = READ[write["collection"]]
		entry["write"] = HostStorage.WRITE_NONE
		entry["version"] = _versions.get("%s/%s/%s" % [write["collection"], write["key"], write["user_id"]],
			HostStorage.CREATE_ONLY)
		return entry)
	var result := _storage.put_all(entries, at)
	if not result["ok"]:
		return result["code"]
	for i: int in entries.size():
		var version: String = result["payload"]["versions"][i]
		_versions["%s/%s/%s" % [entries[i]["collection"], entries[i]["key"], entries[i]["user_id"]]] = \
			version if version != "" else HostStorage.CREATE_ONLY
	return ""
