class_name AllianceChat
extends RefCounted
## An alliance's room, kept to its members (docs/reference/online.md, **The chat's guards**): the hooks in front of
## the host's channels, which let anybody in (HostChannels), and what a change to an alliance does to its room. Who
## may do what, and what is said, is ChatRules'. Plain logic, like the host.
##
## The three calls each have a guard of their own, since the channels check nothing: a join, every line sent, for a
## presence says only who somebody was as they came, and every list, which needs no join. The guards of a join and of
## a list are closed for every channel but the player's own alliance's, so nobody has any other.
##
## **A member put out hears nothing more.** Their membership is stored first; then everybody in the room who is no
## member by what is stored is taken out of it (changed). A join that was let in before and arrives after is taken
## out again by the hook behind it, which reads the membership anew: either the one sees it or the other.

## The simulated members' talk, null where there are none (fill).
var simulated: SimulatedChat
## Has the simulated members ask for units and give some, which the room is told of: units(alliance: Dictionary,
## at: int) (DonationRpcs.catch_up). Before the talk, which only goes on from a room's last line.
var units: Callable

var _host: OnlineHost
var _catalog: Catalog
var _alliances: AllianceRpcs


func _init(host: OnlineHost, catalog: Catalog, alliances: AllianceRpcs) -> void:
	_host = host
	_catalog = catalog
	_alliances = alliances
	host.add_before("channel_join", _before_join)
	host.add_after("channel_join", _after_join)
	host.add_before("channel_message_send", _before_send)
	host.add_before("channel_messages_list", _before_list)
	alliances.changed = changed


## Has the simulated players talk.
func fill() -> void:
	simulated = SimulatedChat.new(_host, _catalog, _alliances)


## Brings the room of a player's alliance up to date with what simulated members say.
func catch_up(user_id: String, at: int) -> void:
	if simulated != null:
		var alliance := _alliances.alliance_of(_alliances.member_of(user_id)["alliance_id"])
		if not alliance.is_empty():
			_catch_up(alliance, at)


func _catch_up(alliance: Dictionary, at: int) -> void:
	if simulated != null:
		units.call(alliance, at)
		simulated.catch_up(alliance, at)


## The simulated world's upkeep of the rooms (SimulatedChat.tidy).
func tidy() -> void:
	if simulated != null:
		simulated.tidy()


# --- The guards -----------------------------------------------------------------

# Each is the beginning of a request of its own, or its end, so it reads anew (OnlineObjects.begin).

## Into their own alliance's room alone, seen, and with every line kept: how to come in is not the client's to say.
func _before_join(user_id: String, args: Dictionary, at: int) -> Dictionary:
	_alliances.objects().begin(at)
	var refused := _check(user_id, args.get("target"))
	if refused != "":
		return OnlineHost.failure(BackendResult.REJECTED, refused)
	catch_up(user_id, at)
	return OnlineHost.success({"target": args["target"], "type": HostChannels.ROOM, "persistence": true, "hidden": false})


func _after_join(user_id: String, session: String, args: Dictionary, at: int) -> void:
	_alliances.objects().begin(at)
	if _check(user_id, args["target"]) != "":
		_host.channels.leave(session, HostChannels.id_of(args["target"]))


## A line the rules let through goes on as they made it, whatever else came with it.
func _before_send(user_id: String, args: Dictionary, at: int) -> Dictionary:
	_alliances.objects().begin(at)
	var refused := _check_channel(user_id, args.get("channel_id"))
	if refused != "":
		return OnlineHost.failure(BackendResult.REJECTED, refused)
	catch_up(user_id, at)
	var said := ChatRules.said(_catalog, args.get("content"))
	refused = said["error"]
	if refused == "":
		refused = ChatRules.check_pace(_catalog, user_id, said["content"]["id"],
			_host.channels.newest(args["channel_id"], OnlineApi.CHAT_KEPT), at)
	if refused != "":
		return OnlineHost.failure(BackendResult.REJECTED, refused)
	return OnlineHost.success({"channel_id": args["channel_id"], "content": said["content"]})


func _before_list(user_id: String, args: Dictionary, at: int) -> Dictionary:
	_alliances.objects().begin(at)
	var refused := _check_channel(user_id, args.get("channel_id"))
	if refused != "":
		return OnlineHost.failure(BackendResult.REJECTED, refused)
	catch_up(user_id, at)
	return OnlineHost.success(args)


## "" when `room`, of any type, is the one of this player's alliance as it is stored now.
func _check(user_id: String, room: Variant) -> String:
	if _catalog.online.is_empty():
		return AttackRules.ERR_NO_RULES
	return ChatRules.check_room(_alliances.member_of(user_id), room if typeof(room) == TYPE_STRING else "")


func _check_channel(user_id: String, channel_id: Variant) -> String:
	var room := ""
	if typeof(channel_id) == TYPE_STRING and (channel_id as String).begins_with(HostChannels.id_of("")):
		room = (channel_id as String).trim_prefix(HostChannels.id_of(""))
	return _check(user_id, room)


# --- What becomes of an alliance ----------------------------------------------------

## An alliance is stored as `after`, {} for one that is gone, and was `before`; `by` changed it. Whoever is no
## member anymore is out of its room, and those who are hear what happened (ChatRules.told). A room whose alliance is
## gone is let go of: nobody could read it again.
func changed(before: Dictionary, after: Dictionary, by: String, at: int) -> void:
	var room := ChatRules.room_of(before["alliance_id"])
	var channel_id := HostChannels.id_of(room)
	var there := _host.channels.present(channel_id)
	for session: String in there:
		if _check(there[session], room) != "":
			_host.channels.leave(session, channel_id)
	if after.is_empty():
		_host.channels.forget(channel_id)
	var lines := ChatRules.told(before, after, by)
	if not lines.is_empty():
		# What was said and done before this comes before it, by those who were there.
		_catch_up(before, at)
	for line: Dictionary in lines:
		tell(before, line, at)


## The server's `line` (ChatRules.told, units_line) in the room of `alliance`, after what its simulated members have
## said by then, but for `talk` false.
func tell(alliance: Dictionary, line: Dictionary, at: int, talk: bool = true) -> void:
	if simulated != null and talk:
		simulated.catch_up(alliance, at)
	_host.channels.write(HostChannels.id_of(ChatRules.room_of(alliance["alliance_id"])), "", "",
		ChatRules.server_line(line, _name_of(line["user_id"]), _name_of(line["by"])), at)


func _name_of(user_id: String) -> String:
	return _alliances.card_of(user_id).get("name", "")
