class_name AllianceLink
extends Node
## Between the online client and the alliance's part of the HUD (docs/reference/hud.md, **Alliance**): the button, the panel
## (AlliancePanel) and the news. It hands the panel what the client has as the client's signals say so, asks the client
## for what the panel wants, and words every notice and refusal. A child of its client, so it ends with it.

## How long what a war paid waits to be told with how the war ended.
const REWARD_WAITS := 10
## How often the war is read as a phase's time is up, a second apart, while no answer has the next phase; after that the beats
## bring it.
const PHASE_READS := 5

var _client: OnlineClient
var _hud: Hud
var _catalog: Catalog
var _panel: AlliancePanel
## Whether what was asked for is on its way.
var _is_acting: bool = false
## Whether others changed the alliance meanwhile, which the answer may be older than; and how the player stood when the
## client last told of a change, [their alliance, their requests]: the same again means that others made it.
var _is_behind: bool = false
var _standing: Array = []
## The searches asked for and not answered. The client answers each once and in order, so only the answer that leaves none is
## the last one's; those before it are of a search the player has left. Further pages are not counted: the client may
## let go of one without a word. The panel opening counts anew, so nothing ever lost is waited for longer than that.
var _searches: int = 0
## The first alliance of the last answer: a further page's begins with the very same, and a new search's never does.
var _first: Variant = null
var _state: BaseState
## Whether units are being asked for.
var _is_asking: bool = false
## The request the gift on its way is for, [user id, when it was asked], [] for none; and the one a gift is being asked to go to
## right now: while another is on its way the client refuses it at once, and the other goes on.
var _gift: Array = []
var _gift_now: Array = []
## How the alliance stood with wars when it was last told, and the phase whose time ran out here, for which it was read again.
var _war: Dictionary = {}
var _war_read_for: String = ""
var _war_reads: int = 0
var _war_read_at: int = 0
## What wars have paid and is still to be told, once it is known how each ended: {"war_id", "owed", "gained", "until": no longer than}.
var _rewards: Array[Dictionary] = []


## Call once, `client` set up.
func setup(client: OnlineClient, hud: Hud, catalog: Catalog) -> void:
	_client = client
	_hud = hud
	_catalog = catalog
	_panel = hud.alliance()
	client.alliance_changed.connect(_on_changed)
	client.alliances_searched.connect(_on_searched)
	client.alliance_shown.connect(func(id: String) -> void:
		_panel.show_view(_client.alliance_seen(id))
		_count())
	client.alliance_done.connect(_on_done)
	client.alliance_failed.connect(_on_failed)
	client.noticed.connect(_on_noticed)
	client.chat.changed.connect(_on_chat)
	client.donations.changed.connect(_on_requests)
	client.donations.done.connect(_on_units_done)
	client.donations.failed.connect(_on_units_failed)
	client.wars.changed.connect(_on_war)
	client.wars.done.connect(func(action: String) -> void:
		if action != "skip":
			_end())
	client.wars.failed.connect(_on_war_failed)
	_panel.wanted_war.connect(client.wars.refresh)
	_panel.units_asked.connect(func() -> void:
		_is_asking = true
		_show_units()
		_client.donations.ask())
	_panel.units_given.connect(func(user_id: String, asked_at: int, units: Dictionary) -> void:
		_gift_now = [user_id, asked_at]
		_client.donations.give(user_id, asked_at, units)
		if not _gift_now.is_empty():
			_gift = _gift_now
			_gift_now = []
		_show_units())
	_panel.said.connect(func(text: String) -> void:
		if _client.chat.send(text) != "":
			_panel.line_taken()
		else:
			_hud.show_message("Too many unsent messages", Hud.ToastKind.REFUSAL))
	_panel.said_again.connect(client.chat.send_again)
	_panel.line_dropped.connect(client.chat.drop)
	_panel.chat_read.connect(client.chat.mark_read)
	_panel.asked.connect(_on_asked)
	_panel.wanted_view.connect(client.show_alliance)
	_panel.wanted_search.connect(func(name: String) -> void:
		_searches += 1
		_client.search_alliances(name))
	_panel.wanted_more.connect(func() -> void:
		if _client.has_more_alliances():
			_client.search_more()
		else:
			_panel.show_found(_client.alliances_found, false))
	_panel.wanted_session.connect(client.wake)
	_panel.visibility_changed.connect(func() -> void:
		_searches = 0
		_refresh_open())
	client.status_changed.connect(func(_status: OnlineClient.Status) -> void:
		_refresh_open()
		_count_requests())
	client.sync_stopped.connect(func(_reason: String) -> void:
		_refresh_open()
		_count_requests())
	_panel.finish()
	_on_changed()
	_on_chat()
	_on_requests()
	_on_war()


## With each second and each change of `state`: whether there is a session, and what the base has to found one with.
func refresh(state: BaseState) -> void:
	_state = state
	_panel.tick(state.now)
	_count()
	_count_requests()
	_follow_war()
	_tell_rewards()
	_refresh_open()


func _refresh_open() -> void:
	if not _panel.visible or _state == null:
		return
	_panel.set_session(OnlineText.no_session(_client), _client.stopped != "")
	_show_units()
	var beacon := AllianceRules.check_beacon(_catalog, _state)
	var found := AllianceRules.check_found(_catalog, _state, "")
	_panel.set_means("" if beacon == "" else OnlineText.alliance_reason(beacon),
		"" if found == "" else OnlineText.alliance_reason(found), AllianceRules.short_of(_catalog, _state))


func _on_changed() -> void:
	_panel.set_standing(_client.session.user_id if _client.session != null else "", _client.alliance, _client.alliance_requests)
	var standing := [_client.alliance, _client.alliance_requests]
	# What an action of the player's own changed comes with its answer.
	if not _is_acting:
		_look()
	elif standing == _standing:
		_is_behind = true
	_standing = standing
	_count()
	_count_requests()


## Looks at the player's alliance again, if it is on the screen, or its count of those who ask is.
func _look() -> void:
	if not _client.alliance.is_empty() and (_panel.visible or int(_client.alliance["role"]) <= AllianceRules.OFFICER):
		_client.show_alliance(_client.alliance["alliance_id"])


func _count() -> void:
	_hud.set_alliance(_client.status != OnlineClient.Status.OFF, _panel.waiting() + _client.chat.unread())


## The room is not what it was: a line, how many are unread, or whether it is open.
func _on_chat() -> void:
	_panel.show_chat(_client.chat.lines(), _client.chat.unread(), _client.chat.is_open())
	_count()


## Whether the member `me` may give for `request`, one of OnlineDonations.requests, at `now`: another's, open, with no gift of theirs
## yet, and with room left for a unit of `housing`. The count of the requests to donate to asks it of the smallest unit there
## is to give, a request's card of any: its sheet says when none fits.
static func may_give(request: Dictionary, me: String, now: int, housing: int = 1) -> bool:
	return request["user_id"] != me and int(request["until"]) > now and int(request["room"]) - int(request["given"]) >= housing \
		and (request["mine"] as Dictionary).is_empty()


## The open requests the player can donate to now, by the army that is here: on the button's badge and over the chat. None
## without a session or once the sync has stopped, as nothing could be given. Counted each second too, as time running out and
## a unit trained are told by nobody.
func _count_requests() -> void:
	var open: Array = []
	if _state != null and _client.is_online() and _client.stopped == "" and _client.session != null and not _client.alliance.is_empty():
		open = _client.donations.requests()
	if not open.is_empty():
		var least: int = _catalog.online["donations"]["giver_housing"] + 1
		for unit: String in _army_here():
			least = mini(least, _catalog.unit_housing(unit))
		if least > int(_catalog.online["donations"]["giver_housing"]):
			open = []
		else:
			var me := _client.session.user_id
			open = open.filter(func(request: Dictionary) -> bool: return may_give(request, me, _state.now, least))
	_hud.set_alliance_donations(open.size())
	_panel.show_donatable(open)


func _on_requests() -> void:
	_panel.show_requests(_client.donations.requests())
	_count_requests()


## Whether units can be asked for, by what DonationRules.ask asks of the base and the last request; and what there is to give.
func _show_units() -> void:
	if _state == null:
		return
	var why := ""
	var wait := _client.donations.ask_at() - _state.now
	var most := DonationRules.capacity(_state)
	if wait > 0:
		why = "Next request in %s" % Format.duration(wait)
	elif most == 0:
		why = OnlineText.donation_reason(AllianceRules.ERR_BEACON)
	elif _state.reinforcements_used() >= most:
		why = OnlineText.donation_reason(DonationRules.ERR_FULL)
	_panel.chat().show_asking(why, _is_asking)
	_panel.set_army(_army_here(), _state.unit_levels, not _client.donations.on_their_way().is_empty())


## What of the army is here to give, {unit: count}, no 0: not what is out on an attack or on its way to somebody (committed),
## nor what is in a battle here.
func _army_here() -> Dictionary:
	var out: Dictionary = _client.committed()["units"]
	var fighting: Dictionary = _client.donations.in_battle.call() if _client.donations.in_battle.is_valid() else {}
	var army := {}
	for unit: String in _state.army:
		var here := _state.army[unit] - int(out.get(unit, 0)) - int(fighting.get(unit, 0))
		if here > 0:
			army[unit] = here
	return army


func _on_units_done(action: String) -> void:
	if action == "ask":
		_is_asking = false
	elif not _gift.is_empty():
		_panel.gift_done(_gift[0], _gift[1])
		_gift = []
	_show_units()


func _on_units_failed(action: String, reason: String) -> void:
	var why := OnlineText.donation_reason(reason)
	if action == "ask":
		_is_asking = false
		_panel.chat().tell_ask(why)
	# What there is to give as it stands now, for the sheet to go on with.
	_show_units()
	if action == "give":
		var gift := _gift_now if not _gift_now.is_empty() else _gift
		if not _gift_now.is_empty():
			_gift_now = []
		else:
			_gift = []
		if gift.is_empty() or not _panel.gift_failed(gift[0], gift[1], why):
			_hud.show_message(why, Hud.ToastKind.REFUSAL)
	_on_requests()


# --- War ----------------------------------------------------------------------------------

func _on_war() -> void:
	var was := _war
	_war = _client.wars.state()
	_panel.show_war(_war)
	var phase: String = _war.get("phase", "")
	var war: Dictionary = _war.get("war", {})
	if was.get("phase") == WarRules.SEARCHING and phase == WarRules.PREP:
		_hud.queue_message(OnlineText.war_found(int(war["battle_at"]) - _state.now))
	elif was.get("phase") == WarRules.PREP and phase == WarRules.BATTLE and was["war"]["war_id"] == war["war_id"]:
		_hud.queue_message(OnlineText.WAR_BEGUN)
	elif phase == WarRules.ENDED and was.get("phase", phase) != phase:
		# With one more in its record; and what it pays comes with a sync, which is not waited for.
		_look()
		_client.wake()
	_tell_rewards()


## A phase whose time is up is read again: nobody is told of it, and the next beat may be long in coming.
func _follow_war() -> void:
	var phase: String = _war.get("phase", "")
	if phase != WarRules.PREP and phase != WarRules.BATTLE:
		return
	var war: Dictionary = _war["war"]
	var is_up := _state.now >= int(war["battle_at" if phase == WarRules.PREP else "ends_at"])
	var key := "%s:%s" % [war["war_id"], phase]
	if not is_up:
		return
	if key != _war_read_for:
		_war_read_for = key
		_war_reads = 0
	if _war_reads < PHASE_READS and (_war_reads == 0 or _state.now > _war_read_at):
		_war_reads += 1
		_war_read_at = _state.now
		_client.wars.refresh()


func _on_war_failed(action: String, reason: String) -> void:
	match action:
		"get":
			_panel.show_war_failed(OnlineText.war_reason(reason))
		"skip":
			var is_none := reason == WarRules.ERR_NO_WAR or reason == BackendResult.NOT_FOUND
			_hud.show_message(WarPage.NO_WAR if is_none else OnlineText.war_reason(reason), Hud.ToastKind.REFUSAL)
		_:
			_hud.show_message(OnlineText.war_reason(reason), Hud.ToastKind.REFUSAL)
			_client.wake()
			_end()


## The war `war_id` has paid `owed`, and the stores took `gained` of it.
func tell_reward(war_id: String, owed: Dictionary, gained: Dictionary) -> void:
	_rewards.append({"war_id": war_id, "owed": owed, "gained": gained, "until": _state.now + REWARD_WAITS})


## The base may have what a war paid before the war itself is read, so it waits for that, REWARD_WAITS seconds at most: the
## alliance may be in another by now, or the player in no alliance.
func _tell_rewards() -> void:
	for told: Dictionary in _rewards.duplicate():
		var war: Dictionary = _war.get("war", {})
		var result: String = war["result"] if war.get("war_id") == told["war_id"] else ""
		if result == "" and _state.now < int(told["until"]):
			continue
		_rewards.erase(told)
		_hud.queue_message(OnlineText.war_over(_catalog, result, told["gained"], told["owed"]), Hud.ToastKind.REWARD)


func _on_asked(action: String, arguments: Array) -> void:
	_is_acting = true
	match action:
		"found":
			_client.found_alliance(arguments[0], arguments[1], arguments[2], arguments[3])
		"join":
			_client.join_alliance(arguments[0])
		"cancel":
			_client.cancel_request(arguments[0])
		"leave":
			_client.leave_alliance()
		"accept":
			_client.accept_member(arguments[0])
		"decline":
			_client.decline_member(arguments[0])
		"kick":
			_client.kick_member(arguments[0])
		"set_role":
			_client.set_member_role(arguments[0], arguments[1])
		"war_start":
			_client.wars.start(arguments[0])
		"war_cancel":
			_client.wars.cancel()
		"settings":
			_client.change_alliance(arguments[0], arguments[1])


func _on_done(action: String) -> void:
	_end()
	if action == "settings":
		_hud.show_message("Saved")


## Anything the player asked for that is not done; nothing heard may mean that it was, so the next beat, which says how
## they stand, comes at once.
func _on_failed(action: String, reason: String) -> void:
	if action == "search" and not _is_last_search():
		return
	if action == "search" or action == "get":
		_panel.show_failed(action, OnlineText.alliance_reason(reason))
		return
	_hud.show_message(OnlineText.alliance_reason(reason), Hud.ToastKind.REFUSAL)
	_client.wake()
	_is_behind = false
	_end()
	if not _client.alliance.is_empty():
		_client.show_alliance(_client.alliance["alliance_id"])


## A search has its alliances, or a further page has come to them.
func _on_searched() -> void:
	var found := _client.alliances_found
	var is_page := not found.is_empty() and is_same(found[0], _first)
	_first = found[0] if not found.is_empty() else null
	# A page that comes with a search under way is of the one before it.
	if _searches == 0 if is_page else _is_last_search():
		_panel.show_found(found, _client.has_more_alliances())


## A search is over: whether no later one is awaited. A page's failure cannot be told from a search's; taken for one, it shows
## until the search's own answer does.
func _is_last_search() -> bool:
	_searches = maxi(0, _searches - 1)
	return _searches == 0


func _end() -> void:
	_is_acting = false
	_panel.finish()
	_count()
	if _is_behind:
		_is_behind = false
		_look()


## Tells of what others did, a toast each, but one for all who ask to join. The client's state shows it by now.
func _on_noticed(notices: Array) -> void:
	var asking := PackedStringArray()
	for notice: Dictionary in notices:
		if notice["subject"] == AllianceRules.TOLD_ASKED:
			asking.append(notice["content"]["player"]["name"])
			continue
		var words := OnlineText.news(notice["subject"], notice["content"]["name"])
		if words != "":
			_hud.queue_message(words, Hud.ToastKind.REWARD if notice["subject"] == AllianceRules.TOLD_ACCEPTED else Hud.ToastKind.INFO)
	if not asking.is_empty():
		_hud.queue_message(OnlineText.asking(asking))
	# Who asks, and a member's role, are in no standing of the player's own.
	if not _client.alliance.is_empty():
		_client.show_alliance(_client.alliance["alliance_id"])
