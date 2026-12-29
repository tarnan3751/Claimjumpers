class_name AlliancePanel
extends ColorRect
## The alliance (docs/reference/hud.md, **Alliance**): a card in the middle of the screen over the dimmed base, as the
## league's is. At its left the alliance it is about, its emblem, name, numbers and description, with what the player can
## do about it, or, for one in none, what an alliance needs. At its right, by tabs: for a player in none, the alliances
## to be found, those asked to join, and the form to found one; in one, its members, its war, its chat, and those who ask to join, for
## its leader and officers. Its settings, for its leader, are opened by a button over Leave, beside what they change, as the
## tabs' row has no room for them. A row of an alliance opens it in the tabs' place, with Back.
##
## Built in code and styled by the HUD's theme. It shows plain values and asks for nothing itself: `asked` says what the
## player wants done, `wanted_view`, `wanted_search` and `wanted_more` what it needs to show, and AllianceLink, which
## knows the client, answers through the set_ and show_ functions, whenever and however often. What a player may do to a
## member is asked of the rules themselves (AllianceRules), on the alliance as it is shown.
##
## One thing is done at a time: its button says so and nothing else can be pressed for it until finish(). Lists are built
## only when what they show changes. Itself it is the dimmer, a STOP over the whole screen; its layout containers and
## rows are IGNORE or PASS, so a drag on a row scrolls the list.

## What the player wants done: a call of the client's by its name there ("join", ...) and what it takes.
signal asked(action: String, arguments: Array)
signal wanted_view(alliance_id: String)
signal wanted_search(name: String)
signal wanted_more
## In the chat: a line to be said, one that failed to be tried again or let go of, and that every line has been in view.
signal said(text: String)
signal said_again(key: String)
signal line_dropped(key: String)
signal chat_read
## Units to be asked for; and to be given for the request `user_id` made at `asked_at`.
signal units_asked
signal units_given(user_id: String, asked_at: int, units: Dictionary)
## On the war's page: the state read again, a base of the other side's to be looked at (OnlineShapes.WAR_BASE), and a defense
## (WAR_DEFENSE) to be shown again.
signal wanted_war
signal base_pressed(base: Dictionary)
signal replay_pressed(defense: Dictionary)
## Retry with no session.
signal wanted_session
signal closed
## Any of its buttons, for its sound; `is_tab`, one that only turns to something else.
signal pressed(is_tab: bool)

enum Page { FIND, ASKED, FOUND, VIEW, MEMBERS, REQUESTS, SETTINGS, CHAT, WAR }

## Reaches past the safe area it is laid out in, to the screen's edges.
const OVERSCAN := 400.0
const SIZE := Vector2(1080, 620)
const LEFT_WIDTH := 300.0
const COLUMN_GAP := 28
const ROW_HEIGHT := 56.0
const EMBLEM := 64.0
const ROW_EMBLEM := 40.0
const CHEVRON := 22.0
const ROLE_WIDTH := 92.0
const CC_WIDTH := 66.0
const POINTS_WIDTH := 92.0
const COUNT_WIDTH := 84.0
const STATE_WIDTH := 120.0
const LEFT_BUTTON := Vector2(250, 72)
const SETTINGS_BUTTON := Vector2(250, 56)
const ROW_BUTTON := Vector2(120, 56)
## Wide enough for "Accepting...", which its style alone would let touch the border.
const ACCEPT_BUTTON := Vector2(150, 56)
## The same for "Kicking...".
const KICK_BUTTON := Vector2(135, 56)
const CONFIRM_WIDTH := 620.0
const CONFIRM_BUTTON := Vector2(240, 72)
## The room kept between a field and a phone's keyboard under it.
const KEYBOARD_GAP := 24.0
const TABS := {Page.FIND: "Find", Page.ASKED: "Requests", Page.FOUND: "Create", Page.MEMBERS: "Members", Page.WAR: "War", Page.CHAT: "Chat", Page.REQUESTS: "Requests",
	Page.SETTINGS: "Settings"}
const ROLES: Array[String] = ["Leader", "Officer", "Member"]
const LOADING := "Loading..."
const NONE_FOUND := "No alliances found"
const NONE := "No alliances yet"
const NONE_ASKED := "No pending requests"
const NOBODY_ASKS := "No join requests"
const FAILED := "Couldn't load alliances"
const FAILED_ONE := "Couldn't load the alliance"
const GIVEN := "Units donated"
const WAR_RECORD := "Wars: %d won, %d lost, %d drawn"
## What more a question says while a war is on, for leaving, putting somebody out and ending the alliance.
const LEAVE_IN_WAR := "You won't be able to attack in this war."
const KICK_IN_WAR := "They won't be able to attack in this war."
const DISBAND_IN_WAR := "Your alliance will lose the war."
const ALONE := "You're not in an alliance.\n\nJoin one or create your own."
## What a button reads while its thing is done.
const WORKING := {"join": "Joining...", "ask": "Requesting...", "cancel": "Canceling...", "leave": "Leaving...", "found": "Creating...",
	"settings": "Saving...", "accept": "Accepting...", "decline": "Declining...", "kick": "Kicking...", "promote": "Promoting...",
	"demote": "Demoting...", "lead": "Promoting...", "start": "Starting..."}

var _catalog: Catalog
var _me: String = ""
## The player's alliance with their role, {} for none, and the ids of those they have asked to join.
var _own: Dictionary = {}
var _requests: Array = []
## Whether the player's alliance is open to everyone, by whichever told of it last: how they stand, or its view, which comes sooner
## when somebody else changes it.
var _is_own_open: bool = false
## The alliances looked at, by id, as last seen.
var _views: Dictionary = {}
var _page: Page = Page.FIND
## The page that Back goes to, and the alliance looked at, with its row's summary until its view has come.
var _back: Page = Page.FIND
var _viewed: Dictionary = {}
var _found: Array = []
var _has_more: bool = false
var _is_searching: bool = false
var _has_searched: bool = false
var _search: String = ""
## Why the last search, or a view the page needs, did not come, in words with what it was; "" until one fails and once it is
## asked for again.
var _search_failure: String = ""
var _view_failure: String = ""
## Why there is no session, "" with one; `_is_stopped` when what is known here is no more the player's.
var _no_session: String = ""
var _is_stopped: bool = false
## Why the base may not join or found any, "" when it may.
var _no_beacon: String = ""
## What the player may do to a member of each role in the alliance as it is (_may).
var _may_by_role: Dictionary = {}
## The member whose actions are open.
var _managed: String = ""
var _is_working: bool = false
## The button that says so, its words before, and those held disabled meanwhile.
var _worker: Button
var _worker_text: String = ""
var _held: Array[Button] = []

var _card: PanelContainer
var _left_alone: Label
var _left: VBoxContainer
var _emblem: AllianceEmblem
var _name: Label
var _points: Label
var _count: Label
var _who: Label
var _wars: Label
var _about: Label
var _join: Button
var _settings_gap: Control
var _leave: Button
var _note: Label
## The button of each page: a tab, but for the settings' in the left column.
var _tabs: Dictionary[Page, Button] = {}
var _back_button: Button
var _close: Button
var _search_row: Control
var _search_field: LineEdit
var _search_button: Button
var _lists: Dictionary[Page, AllianceList] = {}
var _forms: Dictionary[Page, AllianceForm] = {}
var _chat: ChatPage
var _war: WarPage
## How the alliance stands with wars, as the client has it (OnlineWars.state), and why that could not be read, "" while it is
## waited for.
var _war_state: Dictionary = {}
var _war_failure: String = ""
var _gift: GiftSheet
var _pictures: ModelPreview
## The room as the client has it (OnlineChat): its lines, how many are unread and whether it is open.
var _lines: Array[Dictionary] = []
var _unread: int = 0
var _is_room_open: bool = false
## How many requests for units there are that the player can donate to.
var _donatable: int = 0
var _now: int = 0
var _confirm: ColorRect
var _confirm_title: Label
var _confirm_words: Label
var _confirm_yes: Button
var _confirm_no: Button
## What is confirmed: {"button", "word", "action", "arguments", "still": whether it can still be done}.
var _confirming: Dictionary = {}


## Call once, inside the HUD's theme; `pictures` the HUD's, of the units; `battle_rules` the stamp of today's rules, by which
## a battle can be shown again.
func setup(catalog: Catalog, pictures: ModelPreview, battle_rules: String = "") -> void:
	_catalog = catalog
	_pictures = pictures
	color = BattleHud.BACKDROP
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	offset_left = -OVERSCAN
	offset_top = -OVERSCAN
	offset_right = OVERSCAN
	offset_bottom = OVERSCAN
	_card = PanelContainer.new()
	_card.custom_minimum_size = SIZE
	add_child(_card)
	_card.set_anchors_preset(Control.PRESET_CENTER, true)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.grow_vertical = Control.GROW_DIRECTION_BOTH
	_card.gui_input.connect(_on_beside_input)
	gui_input.connect(_on_beside_input)
	var columns := box(_card, HBoxContainer.new(), COLUMN_GAP)
	_build_left(columns)
	_build_right(columns)
	_war.set_battle_rules(battle_rules)
	_build_confirm()
	_gift = GiftSheet.new()
	add_child(_gift)
	_gift.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_gift.setup(_catalog, _pictures)
	_gift.canceled.connect(_gift.close)
	_gift.chosen.connect(func(units: Dictionary) -> void:
		var request := _gift.request()
		units_given.emit(request["user_id"], request["asked_at"], units))
	for each: Node in find_children("*", "Button", true, false):
		_heard(each as Button, _tabs.values().has(each) or each == _back_button or _war.list_buttons().has(each))
	visible = false
	set_process(false)


# --- What it shows --------------------------------------------------------------

## Opens on the player's alliance, or on those there are for a player in none, asked for anew.
func open() -> void:
	# Before the chat shows, and what is unread there is read.
	var page_first := Page.CHAT if not _own.is_empty() and (_unread > 0 or _donatable > 0) else _home()
	visible = true
	_managed = ""
	for rows: AllianceList in _lists.values():
		rows.scroll_to_top()
	_go(page_first)


## Opens on the war, for whoever comes from a base of it; nothing for one in no alliance, and where it is open there already.
func open_war() -> void:
	if _own.is_empty() or is_on_war():
		return
	visible = true
	_managed = ""
	_go(Page.WAR)


func is_on_war() -> bool:
	return visible and _page == Page.WAR


func close() -> void:
	visible = false
	_confirm.visible = false
	_gift.close()
	set_process(false)


## The player: their id, their alliance with their role ({} for none), and the ids of those they have asked to join.
func set_standing(me: String, own: Dictionary, requests: Array) -> void:
	var was: String = _own.get("alliance_id", "")
	if own.get("alliance_id", "") != was or own.get("open") != _own.get("open"):
		_is_own_open = own.get("open", false)
	_me = me
	_own = own
	_may_by_role = {}
	_requests = requests.duplicate()
	if own.get("alliance_id", "") != was:
		# In one, out of it or in another: whatever was open was about how it stood before.
		_managed = ""
		_forms[Page.FOUND].fill()
		_chat.leave()
		_gift.close()
		_page = _home()
		if visible:
			_go(_page)
			return
	elif _page == Page.SETTINGS and _role() != AllianceRules.LEADER or _page == Page.REQUESTS and _role() > AllianceRules.OFFICER:
		_page = Page.MEMBERS
	_render()


## An alliance as it was just looked at (OnlineClient.alliance_seen).
func show_view(view: Dictionary) -> void:
	var was_open := _is_own_open
	if view["alliance_id"] == _own.get("alliance_id", ""):
		_is_own_open = view["open"]
	if _views.get(view["alliance_id"], {}) == view and _is_own_open == was_open:
		return
	_views[view["alliance_id"]] = view
	_may_by_role = {}
	_render()


## The alliances of the search asked for last (`wanted_search`) so far, and whether there are more.
func show_found(found: Array, has_more: bool) -> void:
	_is_searching = false
	_search_failure = ""
	_has_searched = true
	_found = found
	_has_more = has_more
	_render()


## What was wanted did not come, for `why`, words a player reads: a search's ("search") or a view's ("get"). What is
## known already stays, a page of a search to be asked for again by scrolling on.
func show_failed(what: String, why: String) -> void:
	if what == "search":
		_is_searching = false
		_search_failure = _failed(FAILED, why)
	else:
		_view_failure = _failed(FAILED if _page == Page.ASKED else FAILED_ONE, why)
	_render()


## The chat of the player's alliance as it is now: OnlineChat's lines, unread and is_open.
func show_chat(lines: Array[Dictionary], unread: int, is_open: bool) -> void:
	_lines = lines
	_unread = unread
	_is_room_open = is_open
	if visible:
		_render_tabs()
		_render_chat()


## The requests for units that are open (OnlineDonations.requests). The sheet has the room of the one it is for, and closes, saying
## which, when that is over or has a gift of the player's; not while a gift is on its way, whose answer says it all.
func show_requests(requests: Array) -> void:
	_chat.show_requests(requests)
	var chosen := _gift.request()
	if chosen.is_empty() or _gift.is_giving():
		return
	for request: Dictionary in requests:
		if request["user_id"] == chosen["user_id"] and int(request["asked_at"]) == int(chosen["asked_at"]):
			if not (request["mine"] as Dictionary).is_empty():
				_end_gift(GIVEN)
			else:
				_gift.set_room(int(request["room"]) - int(request["given"]))
			return
	# One that the player's gift filled is no more among them, but the room has told of the gift.
	_end_gift(GIVEN if _chat.has_given(chosen["user_id"], int(chosen["asked_at"])) else OnlineText.donation_reason(AllianceRules.ERR_NO_REQUEST))


## Those of the requests that the player can donate to now, the oldest first.
func show_donatable(requests: Array) -> void:
	_donatable = requests.size()
	_chat.show_donatable(requests)


func _end_gift(words: String) -> void:
	_gift.close()
	_chat.tell_ask(words)


## What there is to give out of the army ({unit: count}, no 0), and at which levels it stands; `is_on_way` while units are on
## their way, which are not in it.
func set_army(army: Dictionary, levels: Dictionary, is_on_way: bool = false) -> void:
	_gift.set_army(army, levels, is_on_way)


## The gift for the request `user_id` made at `asked_at` is given: its sheet is done with, if it is open still.
func gift_done(user_id: String, asked_at: int) -> void:
	if _gift.is_for(user_id, asked_at):
		_gift.close()


## That gift was refused, for `why` in words: whether its sheet is there to say so on.
func gift_failed(user_id: String, asked_at: int, why: String) -> bool:
	if not _gift.is_for(user_id, asked_at) or not _gift.is_giving() or not _gift.is_visible_in_tree():
		return false
	_gift.refuse(why)
	return true


## How the player's alliance stands with wars (OnlineWars.state), {} while that is not known.
func show_war(state: Dictionary) -> void:
	_war_state = state
	_war_failure = ""
	_render()


## The state was not read, for `why` in words; one there is stays.
func show_war_failed(why: String) -> void:
	_war_failure = why
	_render()


func _render_war() -> void:
	_war.visible = _page == Page.WAR and not _is_stopped
	if not _war.visible:
		return
	_war.show_state(_war_state, _no_session if _no_session != "" else _war_failure, _me, _role() <= AllianceRules.OFFICER,
		int(_views.get(_own["alliance_id"], _own)["members"]))
	_war.tick(_now)


## The war there is until its last attack may begin, {} for none; or, with `to_the_end`, until its result is in.
func _war_on(to_the_end: bool = false) -> Dictionary:
	var phase: String = _war_state.get("phase", "")
	return _war_state["war"] if phase == WarRules.PREP or phase == WarRules.BATTLE or to_the_end and phase == WarRules.COUNTING else {}


## The line typed is on its way: the field is empty for the next.
func line_taken() -> void:
	_chat.clear_field()


## Each second, at `now`, for how long ago a line was said.
func tick(now: int) -> void:
	_now = now
	if _chat.is_visible_in_tree():
		_chat.tick(now)
	if _war.is_visible_in_tree():
		_war.tick(now)
	# The requests are told of as they change, and not as their time runs out.
	var chosen := _gift.request()
	if not chosen.is_empty() and not _gift.is_giving() and int(chosen["until"]) <= now:
		_end_gift(OnlineText.donation_reason(AllianceRules.ERR_NO_REQUEST))


func _render_chat() -> void:
	_chat.visible = _page == Page.CHAT and not _is_stopped
	_chat.set_player(_me)
	if _chat.visible:
		_chat.show_room(_lines, _is_room_open, _no_session, _now)


## There is no session, for `why` ("" when there is one); `stopped`, and what is known here is not this base's.
func set_session(why: String, stopped: bool) -> void:
	if why == _no_session and stopped == _is_stopped:
		return
	var is_back := _no_session != "" and why == ""
	_no_session = why
	_is_stopped = stopped
	if not visible:
		return
	if is_back:
		_ask_for_page()
	_render()


## What the base lacks to join or found any alliance, and to pay for one: words, "" for nothing.
func set_means(no_beacon: String, why_not: String, short: Array) -> void:
	_forms[Page.FOUND].set_means(why_not, short)
	if no_beacon != _no_beacon:
		_no_beacon = no_beacon
		_render()


## What was asked is over, done or not: the buttons are the player's again, and show how things stand now.
func finish() -> void:
	_is_working = false
	if is_instance_valid(_worker):
		_worker.text = _worker_text
	_worker = null
	for held: Variant in _held:
		if is_instance_valid(held):
			(held as Button).disabled = false
	_held = []
	for fields: AllianceForm in _forms.values():
		fields.hold(false)
	_render()


func is_working() -> bool:
	return _is_working


# --- Pages ----------------------------------------------------------------------

func _home() -> Page:
	return Page.FIND if _own.is_empty() else Page.MEMBERS


func _role() -> int:
	return _own.get("role", AllianceRules.PLAIN + 1)


## Turns to `page`, asking for what it shows.
func _go(page: Page) -> void:
	_page = page
	_let_go_of_field()
	if page == Page.SETTINGS:
		_forms[page].fill(_own)
	elif page == Page.WAR:
		_war.open()
	_ask_for_page()
	_render()


## Asks for what the page shows; what is known of it shows meanwhile.
func _ask_for_page() -> void:
	_view_failure = ""
	if _no_session != "":
		return
	match _page:
		Page.FIND:
			_ask_search(_search)
		Page.ASKED:
			for id: String in _requests:
				wanted_view.emit(id)
		Page.VIEW:
			wanted_view.emit(_viewed["alliance_id"])
		Page.MEMBERS, Page.REQUESTS:
			wanted_view.emit(_own["alliance_id"])
		Page.WAR:
			_war_failure = ""
			_render_war()
			wanted_war.emit()


func _ask_search(name: String) -> void:
	if name != _search:
		_found = []
	_search = name
	_search_failure = ""
	_is_searching = true
	_render()
	wanted_search.emit(name)


func _look_at(alliance: Dictionary) -> void:
	_viewed = alliance
	_back = _page
	_lists[Page.VIEW].scroll_to_top()
	_go(Page.VIEW)


## The view behind the page: the player's own alliance's, or the one looked at; {} until it has come.
func _shown_view() -> Dictionary:
	return _views.get(_viewed.get("alliance_id", "") if _page == Page.VIEW else _own.get("alliance_id", ""), {})


func _render() -> void:
	if not visible:
		return
	_render_left()
	_render_tabs()
	for page: Page in _lists:
		_lists[page].visible = page == _page and not _is_stopped
	for page: Page in _forms:
		_forms[page].visible = page == _page and not _is_stopped
	_render_chat()
	_render_war()
	if _is_stopped or _page != Page.CHAT:
		_gift.close()
	_search_row.visible = _page == Page.FIND and not _is_stopped
	if _is_stopped:
		# Nothing known here is this base's: only why.
		_lists[Page.VIEW].visible = true
		_lists[Page.VIEW].show_words(AllianceList.Shown.EMPTY, _no_session)
	elif _lists.has(_page):
		_render_list(_lists[_page])
	if _confirm.visible and not (_confirming["still"] as Callable).call():
		_confirm.visible = false


func _render_left() -> void:
	var view := _shown_view()
	var alliance: Dictionary = _own
	if _page == Page.VIEW:
		alliance = view if not view.is_empty() else _viewed
	_left_alone.visible = alliance.is_empty() and not _is_stopped
	_left.visible = not alliance.is_empty() and not _is_stopped
	_left_alone.text = ALONE if _no_beacon == "" else "%s\n\n%s." % [ALONE, _no_beacon]
	if alliance.is_empty():
		return
	_emblem.emblem = alliance["emblem"]
	_name.text = RaidTargets.one_line(alliance["name"])
	var is_own: bool = alliance["alliance_id"] == _own.get("alliance_id", "")
	# The numbers of the members beside them, when they are there.
	var numbers := view if not view.is_empty() else alliance
	_points.text = "%s points" % Format.amount(int(numbers["points"]))
	_count.text = "%d of %d members" % [int(numbers["members"]), int(numbers["max_members"])]
	_who.text = "Open to everyone" if (_is_own_open if is_own else bool(alliance["open"])) else "Request only"
	var record: Dictionary = view.get("wars", {})
	_wars.visible = not record.is_empty()
	if _wars.visible:
		_wars.text = WAR_RECORD % [int(record["won"]), int(record["lost"]), int(record["drawn"])]
	_about.text = RaidTargets.one_line(alliance["description"])
	var has_asked := _requests.has(alliance["alliance_id"])
	_join.visible = not is_own
	_leave.visible = is_own
	if not _is_working:
		_join.text = "Cancel request" if has_asked else "Join" if alliance["open"] else "Request to join"
		_join.theme_type_variation = &"BarButton" if has_asked else &"ConfirmButton"
	var why := ""
	if not is_own and not has_asked:
		var error := AllianceRules.check_enter(_catalog, alliance, _own.get("alliance_id", ""), _requests)
		if _own.is_empty() and _no_beacon != "":
			why = _no_beacon
		elif error != "":
			why = OnlineText.alliance_reason(error)
	_note.text = "Request sent" if has_asked and not is_own else why
	_note.visible = _note.text != ""
	_join.disabled = why != "" or _is_working


func _render_tabs() -> void:
	var is_in := not _own.is_empty()
	var asking := waiting()
	for page: Page in _tabs:
		var tab := _tabs[page]
		match page:
			Page.FIND, Page.FOUND, Page.ASKED:
				tab.visible = not is_in
			Page.MEMBERS, Page.WAR, Page.CHAT:
				tab.visible = is_in
			Page.REQUESTS:
				tab.visible = is_in and _role() <= AllianceRules.OFFICER
			Page.SETTINGS:
				tab.visible = is_in and _role() == AllianceRules.LEADER
		tab.visible = tab.visible and _page != Page.VIEW and not _is_stopped
		tab.theme_type_variation = &"TabSelected" if page == _page else &"TabButton"
		var count := asking if page == Page.REQUESTS else _requests.size() if page == Page.ASKED else _unread if page == Page.CHAT else 0
		tab.text = TABS[page] + (" " + Format.badge(count) if count > 0 else "")
	_settings_gap.visible = _tabs[Page.SETTINGS].visible
	_back_button.visible = _page == Page.VIEW and not _is_stopped


func _render_list(list: AllianceList) -> void:
	match _page:
		Page.FIND:
			if not _found.is_empty():
				# With what the player has asked of each, which its row shows.
				list.show_items(_found.map(func(alliance: Dictionary) -> Dictionary:
					return alliance.merged({"asked": _requests.has(alliance["alliance_id"])})), "")
			elif _no_session != "":
				list.show_words(AllianceList.Shown.FAILED, _no_session)
			elif _search_failure != "":
				list.show_words(AllianceList.Shown.FAILED, _search_failure)
			elif _is_searching or not _has_searched:
				list.show_words(AllianceList.Shown.LOADING, LOADING)
			else:
				list.show_words(AllianceList.Shown.EMPTY, NONE if _search == "" else NONE_FOUND)
		Page.ASKED:
			var known := _requests.filter(func(id: String) -> bool: return _views.has(id)).map(
				func(id: String) -> Dictionary: return _summary(_views[id]).merged({"asked": true}))
			_show_or_wait(list, known, known.size() == _requests.size(), NONE_ASKED)
		Page.VIEW, Page.MEMBERS:
			var view := _shown_view()
			_show_or_wait(list, view.get("roster", []), not view.is_empty(), "")
		Page.REQUESTS:
			var view := _shown_view()
			_show_or_wait(list, view.get("asking", []), not view.is_empty(), NOBODY_ASKS)


## `items` once they are all there; else that they are waited for, or why they cannot come.
func _show_or_wait(list: AllianceList, items: Array, are_there: bool, empty: String) -> void:
	if are_there:
		list.show_items(items, empty)
	elif _no_session != "":
		list.show_words(AllianceList.Shown.FAILED, _no_session)
	elif _view_failure != "":
		list.show_words(AllianceList.Shown.FAILED, _view_failure)
	else:
		list.show_words(AllianceList.Shown.LOADING, LOADING)


## How many ask to join the player's alliance, as far as they are to answer them.
func waiting() -> int:
	if _own.is_empty() or _role() > AllianceRules.OFFICER:
		return 0
	return (_views.get(_own["alliance_id"], {}).get("asking", []) as Array).size()


static func _summary(view: Dictionary) -> Dictionary:
	var summary := view.duplicate()
	summary.erase("roster")
	summary.erase("asking")
	return summary


static func _failed(what: String, why: String) -> String:
	return "%s\n%s" % [what, why] if why != "" else what


# --- Doing something ----------------------------------------------------------------

## Asks for `action`, `button` saying so until finish().
func _do(button: Button, word: String, action: String, arguments: Array) -> void:
	if _is_working:
		return
	_is_working = true
	_worker = button
	_worker_text = button.text
	button.text = WORKING[word]
	for acting: Node in find_children("*", "Button", true, false):
		if acting.is_in_group(&"alliance_action"):
			_hold(acting as Button)
	for fields: AllianceForm in _forms.values():
		fields.hold(true)
	asked.emit(action, arguments)


func _hold(button: Button) -> void:
	if not button.disabled:
		button.disabled = true
		_held.append(button)


## One that does something, held while something else is being done.
func _acting(button: Button) -> Button:
	button.add_to_group(&"alliance_action")
	if _is_working:
		_hold(button)
	return button


## Asks first: `words` and what the player answers with, `yes`. It goes away when `still` says it can no more be done.
func _ask_first(title: String, words: String, yes: String, still: Callable, button: Button, word: String, action: String,
		arguments: Array) -> void:
	_confirming = {"button": button, "word": word, "action": action, "arguments": arguments, "still": still}
	_confirm_title.text = title
	_confirm_words.text = words
	_confirm_yes.visible = yes != ""
	_confirm_yes.text = yes
	# A war is begun and not something ended, as all else that is asked about.
	_confirm_yes.theme_type_variation = &"CommitButton" if action == "war_start" else &"EndButton"
	_confirm_no.text = "Cancel" if yes != "" else "Close"
	_confirm.visible = true


func _on_confirmed() -> void:
	_confirm.visible = false
	# Its list may have been built anew since; then there is no button left to say so.
	var button: Variant = _confirming["button"]
	_do(button if is_instance_valid(button) else _confirm_yes, _confirming["word"], _confirming["action"], _confirming["arguments"])


func _on_join() -> void:
	var alliance := _viewed
	if _requests.has(alliance["alliance_id"]):
		_do(_join, "cancel", "cancel", [alliance["alliance_id"]])
	else:
		_do(_join, "join" if alliance["open"] else "ask", "join", [alliance["alliance_id"]])


func _on_leave() -> void:
	var name_text := RaidTargets.one_line(_own["name"])
	var id: String = _own["alliance_id"]
	var role := _role()
	var is_alone := _is_alone()
	var is_open := _is_own_open
	# Each question is about one way of leaving: another role, or company, makes it another, and so does, for one who can come
	# back, another way of joining.
	var war := _war_on(is_alone)
	var more := "" if war.is_empty() else DISBAND_IN_WAR if is_alone else LEAVE_IN_WAR if war["in_war"] else ""
	var still := func() -> bool: return _own.get("alliance_id") == id and _role() == role and _is_alone() == is_alone \
		and (role == AllianceRules.LEADER or _is_own_open == is_open) and _war_on(is_alone).is_empty() == war.is_empty()
	if role != AllianceRules.LEADER:
		_ask_first("Leave %s?" % name_text, _with("You can rejoin later." if is_open else "You'll need to request to join again.", more),
			"Leave", still, _leave, "leave", "leave", [])
	elif not is_alone:
		_ask_first("Can't leave %s yet" % name_text, "Make an officer the leader first. No officers yet? Promote a member.", "",
			still, _leave, "leave", "leave", [])
	else:
		_ask_first("Disband %s?" % name_text, _with("You're the only member, so leaving disbands it. The creation cost isn't refunded.", more), "Disband",
			still, _leave, "leave", "leave", [])


static func _with(words: String, more: String) -> String:
	return "%s %s" % [words, more] if more != "" else words


## Whether the player is the only member of their alliance, by its members as last seen.
func _is_alone() -> bool:
	return int(_views.get(_own["alliance_id"], _own)["members"]) <= 1


## What the player may do to a member, by the rules: the words of WORKING. It is the same for all of one role.
func _may(user_id: String) -> PackedStringArray:
	var view := _shown_view()
	if _page != Page.MEMBERS or view.is_empty() or user_id == _me:
		return PackedStringArray()
	var role := AllianceRules.role_of({"members": view["roster"]}, user_id)
	if role < 0:
		return PackedStringArray()
	if not _may_by_role.has(role):
		_may_by_role[role] = _allowed(view.merged({"members": view["roster"], "requests": []}, true), user_id, role)
	return _may_by_role[role]


func _allowed(alliance: Dictionary, user_id: String, role: int) -> PackedStringArray:
	var may := PackedStringArray()
	for change: Array in [["promote", AllianceRules.OFFICER, AllianceRules.PLAIN], ["demote", AllianceRules.PLAIN, AllianceRules.OFFICER],
			["lead", AllianceRules.LEADER, AllianceRules.OFFICER]]:
		if role == change[2] and AllianceRules.set_role(_me, alliance, user_id, change[1])["error"] == "":
			may.append(change[0])
	var member := {"user_id": user_id, "alliance_id": alliance["alliance_id"], "requests": []}
	if AllianceRules.kick(_me, alliance, member, {"user_id": user_id})["error"] == "":
		may.append("kick")
	return may


func _on_member_action(what: String, member: Dictionary, button: Button) -> void:
	var user: String = member["user_id"]
	var name_text := RaidTargets.one_line(member["name"])
	var still := func() -> bool: return _may(user).has(what)
	match what:
		"promote":
			_do(button, what, "set_role", [user, AllianceRules.OFFICER])
		"demote":
			_do(button, what, "set_role", [user, AllianceRules.PLAIN])
		"lead":
			_ask_first("Make %s the leader?" % name_text, "You'll become an officer. Only the new leader can undo this.",
				"Make leader", still, button, what, "set_role", [user, AllianceRules.LEADER])
		"kick":
			var is_open := _is_own_open
			var fights := _fights(user)
			_ask_first("Kick %s?" % name_text, _with("They can rejoin later." if is_open else "They'll need to request to join again.",
				KICK_IN_WAR if fights else ""), "Kick",
				func() -> bool: return still.call() and _is_own_open == is_open and _fights(user) == fights, button, what, "kick", [user])


## Whether `user_id` is on the alliance's side of a war that is on.
func _fights(user_id: String) -> bool:
	var war := _war_on()
	return not war.is_empty() and (war["mine"]["roster"] as Array).any(func(base: Dictionary) -> bool: return base["user_id"] == user_id)


# --- Rows ---------------------------------------------------------------------------

## An alliance's row, which opens it.
func _alliance_row(alliance: Dictionary) -> Control:
	var row := _open_row()
	row.pressed.connect(_look_at.bind(alliance))
	var cells := _cells(row)
	var emblem := AllianceEmblem.new(ROW_EMBLEM)
	emblem.emblem = alliance["emblem"]
	cells.add_child(emblem)
	_cell(cells, RaidTargets.one_line(alliance["name"]), &"InfoDetail", 0.0)
	_cell(cells, "%d / %d" % [int(alliance["members"]), int(alliance["max_members"])], &"InfoDetail", COUNT_WIDTH)
	var is_full := int(alliance["members"]) >= int(alliance["max_members"])
	_cell(cells, "Requested" if alliance["asked"] else "Full" if is_full else "Open" if alliance["open"] else "Request only",
		&"InfoNext" if alliance["asked"] else &"InfoDetail", STATE_WIDTH)
	_cell(cells, Format.amount(int(alliance["points"])), &"InfoDetail", POINTS_WIDTH).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_chevron(cells)
	return row


## A member's row, the player's own on yellow. One the player may do something to opens what under it.
func _member_row(member: Dictionary) -> Control:
	var user: String = member["user_id"]
	var may := _may(user)
	if may.is_empty():
		var plain := PanelContainer.new()
		plain.theme_type_variation = &"LeagueOwnRow" if user == _me else &"LeagueRow"
		plain.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plain.custom_minimum_size.y = ROW_HEIGHT
		_member_cells(box(plain, HBoxContainer.new(), 8), member, &"InkCardCostSmall" if user == _me else &"InfoDetail")
		return plain
	var parts := box(null, VBoxContainer.new(), AllianceList.ROW_GAP)
	var row := _open_row()
	parts.add_child(row)
	var cells := _cells(row)
	_member_cells(cells, member, &"InfoDetail")
	_chevron(cells)
	var actions := box(parts, HBoxContainer.new(), 12)
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.visible = _managed == user
	for what: String in may:
		var act := _acting(_heard(button(actions, {"promote": "Promote", "demote": "Demote", "lead": "Make leader", "kick": "Kick"}[what],
			KICK_BUTTON if what == "kick" else ROW_BUTTON, &"RevengeButton" if what == "kick" else &"TabButton")))
		act.pressed.connect(func() -> void: _on_member_action(what, member, act))
	row.pressed.connect(func() -> void:
		_managed = "" if _managed == user else user
		for other: Node in _lists[Page.MEMBERS].rows():
			if other is VBoxContainer:
				(other.get_child(1) as Control).visible = other == parts and _managed == user)
	return parts


func _member_cells(cells: Control, member: Dictionary, words: StringName) -> void:
	_cell(cells, ROLES[clampi(int(member["role"]), 0, ROLES.size() - 1)], words, ROLE_WIDTH)
	_player_cells(cells, member, words)


func _player_cells(cells: Control, player: Dictionary, words: StringName) -> void:
	_cell(cells, RaidTargets.one_line(player["name"]), words, 0.0)
	_cell(cells, "CC %d" % int(player["cc"]), words, CC_WIDTH)
	_cell(cells, Format.amount(mini(int(player["points"]), RaidTargets.MOST_POINTS)), words, POINTS_WIDTH).horizontal_alignment = \
		HORIZONTAL_ALIGNMENT_RIGHT


## One who asks to join, to be accepted or refused.
func _asking_row(asker: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.theme_type_variation = &"LeagueRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size.y = ROW_HEIGHT + 14
	var cells := box(row, HBoxContainer.new(), 8)
	_player_cells(cells, asker, &"InfoDetail")
	Hud.spacer(cells, Vector2(8, 0))
	for answer: Array in [["decline", "Decline", &"TabButton", ROW_BUTTON], ["accept", "Accept", &"ReplayButton", ACCEPT_BUTTON]]:
		var act := _acting(_heard(button(cells, answer[1], answer[3], answer[2])))
		act.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		act.pressed.connect(func() -> void: _do(act, answer[0], answer[0], [asker["user_id"]]))
	return row


func _heard(pressing: Button, is_tab: bool = false) -> Button:
	pressing.pressed.connect(func() -> void: pressed.emit(is_tab))
	return pressing


## A row that takes a tap, and lets a drag on it scroll the list.
func _open_row() -> Button:
	var row := _heard(button(null, "", Vector2(0, ROW_HEIGHT), &"AllianceRow"), true)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	return row


func _cells(row: Button) -> Control:
	var inside := MarginContainer.new()
	inside.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: String in ["margin_left", "margin_right"]:
		inside.add_theme_constant_override(side, 12)
	row.add_child(inside)
	inside.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return box(inside, HBoxContainer.new(), 8)


func _chevron(cells: Control) -> void:
	var icon := HudIcon.new()
	icon.kind = "chevron"
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.custom_minimum_size = Vector2.ONE * CHEVRON
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cells.add_child(icon)


func _cell(parent: Control, text: String, variation: StringName, width: float) -> Label:
	return cell(parent, text, variation, width)


## A label cut with an ellipsis at its cell's width, or, with none, taking the room that is left.
static func cell(parent: Control, text: String, variation: StringName, width: float) -> Label:
	var words := label(parent, text, variation)
	words.custom_minimum_size.x = width
	words.clip_text = true
	words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if width == 0.0:
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return words


# --- Typing -------------------------------------------------------------------------

## A field has been touched, or let go of: while one is typed in, a phone's keyboard is looked for (_process).
func _on_field_focus(focused: bool) -> void:
	set_process(focused and DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD))
	if not focused:
		lift(0.0)


## The keyboard comes and goes with no signal of the engine's, so its height is read while a field is typed in.
func _process(_delta: float) -> void:
	lift(DisplayServer.virtual_keyboard_get_height() / get_viewport().get_final_transform().get_scale().y)


## Moves the card up as far as the field typed in needs to stand clear of a keyboard `height` tall, in the HUD's units.
func lift(height: float) -> void:
	var up := 0.0
	var field := get_viewport().gui_get_focus_owner()
	if height > 0.0 and field != null and _card.is_ancestor_of(field):
		var foot := field.get_global_rect().end.y - _card.position.y + _rest()
		up = maxf(0.0, foot + KEYBOARD_GAP - (get_viewport().get_visible_rect().size.y - height))
	_card.position.y = _rest() - up


## Where the card stands with no keyboard.
func _rest() -> float:
	return (size.y - _card.size.y) / 2.0


func _let_go_of_field() -> void:
	var field := get_viewport().gui_get_focus_owner()
	if field != null and is_ancestor_of(field):
		field.release_focus()


## A touch beside the fields ends the typing.
func _on_beside_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		_let_go_of_field()


# --- Queries for the harness ------------------------------------------------------

func card() -> Control:
	return _card


func page() -> Page:
	return _page


func tab_button(of: Page) -> Button:
	return _tabs[of]


func list(of: Page) -> AllianceList:
	return _lists[of]


func form(of: Page) -> AllianceForm:
	return _forms[of]


func chat() -> ChatPage:
	return _chat


func war() -> WarPage:
	return _war


func gift() -> GiftSheet:
	return _gift


func search_field() -> LineEdit:
	return _search_field


func search_button() -> Button:
	return _search_button


func back_button() -> Button:
	return _back_button


func close_button() -> Button:
	return _close


func join_button() -> Button:
	return _join


func leave_button() -> Button:
	return _leave


func note() -> String:
	return _note.text if _note.is_visible_in_tree() else ""


func confirm_words() -> String:
	return "%s %s" % [_confirm_title.text, _confirm_words.text] if _confirm.visible else ""


func confirm_button() -> Button:
	return _confirm_yes


func decline_button() -> Button:
	return _confirm_no


## Every word of a control's, from the left.
static func texts(root: Node) -> PackedStringArray:
	var found := PackedStringArray()
	for words: Node in root.find_children("*", "Label", true, false):
		found.append((words as Label).text)
	return found


# --- Building -----------------------------------------------------------------------

func _build_left(parent: Control) -> void:
	var column := box(parent, VBoxContainer.new(), 6)
	column.custom_minimum_size.x = LEFT_WIDTH
	label(column, "Alliance", &"InfoTitle").rotation_degrees = Hud.NAME_TURN
	Hud.spacer(column, Vector2(0, 4))
	_left_alone = label(column, "", &"InfoDetail")
	_left_alone.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_left = box(column, VBoxContainer.new(), 4)
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var head := box(_left, HBoxContainer.new(), 10)
	_emblem = AllianceEmblem.new(EMBLEM)
	head.add_child(_emblem)
	_name = label(head, "", &"AllianceName")
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_points = label(_left, "", &"BattleFigure")
	_count = label(_left, "", &"InfoDetail")
	_who = label(_left, "", &"InfoDetail")
	_wars = label(_left, "", &"InfoDetail")
	_wars.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Hud.spacer(_left, Vector2(0, 6))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_left.add_child(scroll)
	_about = label(scroll, "", &"CardCount")
	_about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note = label(_left, "", &"InfoNext")
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_join = _acting(button(_left, "Join", LEFT_BUTTON, &"ConfirmButton"))
	_join.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_join.pressed.connect(_on_join)
	var settings := button(_left, TABS[Page.SETTINGS], SETTINGS_BUTTON, &"TabButton")
	settings.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	settings.pressed.connect(_go.bind(Page.SETTINGS))
	_tabs[Page.SETTINGS] = settings
	_settings_gap = Hud.spacer(_left, Vector2(0, 6))
	_leave = _acting(button(_left, "Leave", LEFT_BUTTON, &"BarButton"))
	_leave.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_leave.pressed.connect(_on_leave)


func _build_right(parent: Control) -> void:
	var column := box(parent, VBoxContainer.new(), 12)
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var head := box(column, HBoxContainer.new(), 12)
	for page: Page in TABS:
		if page == Page.SETTINGS:
			continue
		_tabs[page] = button(head, TABS[page], Vector2(110, 56), &"TabButton")
		_tabs[page].pressed.connect(_go.bind(page))
	_back_button = button(head, "Back", Vector2(110, 56), &"TabButton")
	_back_button.pressed.connect(func() -> void: _go(_back))
	Hud.spacer(head, Vector2.ZERO).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_close = button(head, "", Hud.CLOSE_SIZE, &"CloseButton")
	Hud.add_cross(_close)
	_close.pressed.connect(func() -> void: closed.emit())
	var searching := box(column, HBoxContainer.new(), 14)
	_search_row = searching
	_search_field = LineEdit.new()
	_search_field.placeholder_text = "Alliance name"
	_search_field.max_length = int(_catalog.online["alliance"]["name_max"])
	_search_field.custom_minimum_size.y = AllianceForm.FIELD_HEIGHT
	_search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search_field.context_menu_enabled = false
	_search_field.text_submitted.connect(func(text: String) -> void: _ask_search(AllianceRules.trimmed(text)))
	searching.add_child(_search_field)
	_search_button = button(searching, "Search", Vector2(130, 56), &"ReplayButton")
	_search_button.pressed.connect(func() -> void:
		_let_go_of_field()
		_ask_search(AllianceRules.trimmed(_search_field.text)))
	for page: Page in [Page.FIND, Page.ASKED, Page.VIEW, Page.MEMBERS, Page.REQUESTS]:
		var rows := AllianceList.new(_alliance_row if page <= Page.ASKED else _asking_row if page == Page.REQUESTS else _member_row)
		column.add_child(rows)
		rows.retry_pressed.connect(_on_retry)
		_lists[page] = rows
	_lists[Page.FIND].end_neared.connect(func() -> void:
		if _has_more and not _is_searching:
			_is_searching = true
			wanted_more.emit())
	for page: Page in [Page.FOUND, Page.SETTINGS]:
		var fields := AllianceForm.new(_catalog, page == Page.FOUND)
		column.add_child(fields)
		_forms[page] = fields
	_forms[Page.FOUND].submitted.connect(func(wanted: Dictionary) -> void:
		_let_go_of_field()
		_do(_forms[Page.FOUND].submit_button(), "found", "found", [wanted["name"], wanted["description"], wanted["open"], wanted["emblem"]]))
	_forms[Page.SETTINGS].submitted.connect(func(wanted: Dictionary) -> void:
		_let_go_of_field()
		_do(_forms[Page.SETTINGS].submit_button(), "settings", "settings", [wanted["description"], wanted["open"]]))
	_chat = ChatPage.new(_catalog)
	_chat.visible = false
	column.add_child(_chat)
	_chat.said.connect(func(text: String) -> void: said.emit(text))
	_chat.again.connect(func(key: String) -> void:
		pressed.emit(false)
		said_again.emit(key))
	_chat.dropped.connect(func(key: String) -> void:
		pressed.emit(false)
		line_dropped.emit(key))
	_chat.read.connect(func() -> void:
		if _unread > 0:
			chat_read.emit())
	_chat.retry_pressed.connect(func() -> void: wanted_session.emit())
	_chat.asks.connect(func() -> void: units_asked.emit())
	_chat.gives.connect(func(request: Dictionary) -> void:
		pressed.emit(false)
		_let_go_of_field()
		_gift.open(request))
	_build_war(column)
	for field: Control in [_chat.field(), _search_field, _forms[Page.FOUND].name_field(), _forms[Page.FOUND].text_field(), _forms[Page.SETTINGS].text_field()]:
		field.focus_entered.connect(_on_field_focus.bind(true))
		field.focus_exited.connect(_on_field_focus.bind(false))


func _build_war(column: Control) -> void:
	_war = WarPage.new(_catalog)
	_war.visible = false
	column.add_child(_war)
	for button_there: Button in [_war.start_button(), _war.cancel_button()]:
		_acting(button_there)
	_war.retry_pressed.connect(_on_retry)
	_war.started.connect(func(size: int) -> void:
		_ask_first(WarPage.ASK_TITLE % [size, size], WarPage.ASK_WORDS % size, WarPage.START,
			func() -> bool: return _page == Page.WAR and _role() <= AllianceRules.OFFICER and [WarRules.NONE, WarRules.ENDED].has(_war_state.get("phase")),
			_war.start_button(), "start", "war_start", [size]))
	_war.canceled.connect(func() -> void: _do(_war.cancel_button(), "cancel", "war_cancel", []))
	_war.base_pressed.connect(func(base: Dictionary) -> void:
		pressed.emit(false)
		base_pressed.emit(base))
	_war.replay_pressed.connect(func(defense: Dictionary) -> void:
		pressed.emit(false)
		replay_pressed.emit(defense))


## Retry: a session first, when there is none, and then what the page shows.
func _on_retry() -> void:
	if _no_session != "":
		wanted_session.emit()
	_ask_for_page()


## The question before something that cannot be taken back, over the card.
func _build_confirm() -> void:
	_confirm = ColorRect.new()
	_confirm.color = BattleHud.BACKDROP
	_confirm.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm.visible = false
	add_child(_confirm)
	_confirm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var question := PanelContainer.new()
	question.custom_minimum_size.x = CONFIRM_WIDTH
	_confirm.add_child(question)
	question.set_anchors_preset(Control.PRESET_CENTER, true)
	question.grow_horizontal = Control.GROW_DIRECTION_BOTH
	question.grow_vertical = Control.GROW_DIRECTION_BOTH
	var column := box(question, VBoxContainer.new(), 18)
	_confirm_title = label(column, "", &"BattleTitle")
	_confirm_words = label(column, "", &"InfoDetail")
	for words: Label in [_confirm_title, _confirm_words]:
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var buttons := box(column, HBoxContainer.new(), 24)
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm_no = button(buttons, "Cancel", CONFIRM_BUTTON, &"ConfirmButton")
	_confirm_no.pressed.connect(func() -> void: _confirm.visible = false)
	_confirm_yes = button(buttons, "", CONFIRM_BUTTON, &"EndButton")
	_confirm_yes.pressed.connect(_on_confirmed)


## `container` in `parent` (null for one that gets its parent later), taking no touch.
static func box(parent: Control, container: BoxContainer, separation: int) -> BoxContainer:
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_theme_constant_override("separation", separation)
	if parent != null:
		parent.add_child(container)
	return container


static func label(parent: Control, text: String, variation: StringName) -> Label:
	var words := Label.new()
	words.text = text
	words.theme_type_variation = variation
	parent.add_child(words)
	return words


static func button(parent: Control, text: String, size: Vector2, variation: StringName) -> Button:
	var made := Button.new()
	made.text = text
	made.theme_type_variation = variation
	made.custom_minimum_size = size
	made.focus_mode = Control.FOCUS_NONE
	if parent != null:
		parent.add_child(made)
	return made
