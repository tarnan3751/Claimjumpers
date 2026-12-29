class_name WarRpcs
extends RefCounted
## The server's functions for wars between alliances (docs/reference/online.md, **Wars**), beside the online game's others
## (OnlineRpcs, which makes this). So far there are none to be had: war_get says so in the shape of every answer to come,
## and the calls that begin and cancel a search are refused. Plain logic, like the host.

const IDS := ["war_get", "war_start", "war_cancel"]

var _host: OnlineHost
var _catalog: Catalog
var _objects: OnlineObjects
var _alliances: AllianceRpcs


func _init(host: OnlineHost, catalog: Catalog, objects: OnlineObjects, alliances: AllianceRpcs) -> void:
	_host = host
	_catalog = catalog
	_objects = objects
	_alliances = alliances
	for id: String in IDS:
		host.add_rpc(id, _call.bind(id))


func _call(user_id: String, body: Dictionary, at: int, id: String) -> Dictionary:
	_objects.begin()
	var problem := _check(body, id)
	if problem != "":
		return OnlineHost.failure(BackendResult.INVALID, problem)
	if _catalog.online.is_empty():
		return _rejected(AttackRules.ERR_NO_RULES)
	if _objects.read(AttackRules.BASE, user_id, user_id).is_empty():
		return _rejected(OnlineApi.ERR_NO_BASE)
	if _alliances.member_of(user_id)["alliance_id"] == "":
		return _rejected(AllianceRules.ERR_NOT_MEMBER)
	if id != "war_get":
		return _rejected(AllianceRules.ERR_NOT_ALLOWED)
	return OnlineHost.success({"phase": WarRules.NONE, "mark": WarRules.NONE, "record": {"won": 0, "lost": 0, "drawn": 0},
		"size": 0, "since": 0, "war": {}})


## Whether `body` has a call's arguments, each of its type; "" or what is wrong. What else is in it is
## nobody's to read.
static func _check(body: Dictionary, id: String) -> String:
	if id == "war_start" and BaseState.bounded_whole(body.get("size")) < 1:
		return "size must be a whole number above 0"
	if id != "war_get" and (not Backend.is_text(body.get("request_id")) or (body["request_id"] as String).contains("\n")):
		return "request_id must be a text of 1 to %d characters on one line" % Backend.TEXT_MAX
	return ""


static func _rejected(code: String) -> Dictionary:
	return OnlineHost.failure(BackendResult.REJECTED, code)
