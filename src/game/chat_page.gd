class_name ChatPage
extends VBoxContainer
## The chat's page of the alliance's panel (docs/reference/hud.md, **Alliance**, **Chat**): the room's lines, newest at the
## foot, over one field to type in. A player's line has their name, how long ago and what they said, the player's own at
## the right on yellow; what the server says of the alliance is one quiet sentence in the middle. A line on its way is dim;
## one that failed says why, with Retry and Delete. A member's request for units is a card (RequestCard), whose state
## is that of the requests there are (show_requests) and never the line's.
##
## It shows plain values, the lines as OnlineChat has them, and asks for nothing itself. A row is built when its line comes
## and changed when its line does; the others stay. Of a room opened, the newest CHUNK are built at once and CHUNK
## older ones each frame after, until all are there; none is ever built for a scroll.
##
## The list keeps its place: at the foot it stays there as lines come, and anywhere else the row at its top stays where it
## is; a chip then says that there are new messages. While a finger is on the list, or what it threw still moves
## (_is_held), nothing writes the scroll: a line that comes is added at the foot, which moves nothing, and whatever would
## (older rows, the oldest going) waits until the list is let go.
##
## While there are requests the player can donate to (show_donatable), a pill over the list's top says how many and leads to
## the oldest. The rows begin under it, so the first of them can be scrolled clear of it.

## The player's own doings: a line to be said, one that failed to be tried again or let go of.
signal said(text: String)
signal again(key: String)
signal dropped(key: String)
## Every line there is has been in view.
signal read
signal retry_pressed
## Request pressed, with nothing against it; and Donate on `request`, one of those given to show_requests.
signal asks
signal gives(request: Dictionary)

## How many rows are built at first, and in each frame after.
const CHUNK := 15
## How far from the foot still counts as at it.
const FOOT := 12.0
## The frames in which a list that changed is put back in its place: a wrapped text has its height a frame after its row.
const SETTLING := 4
const ROW_GAP := 6
const ROW_WIDTH := 560.0
const SEND_SIZE := Vector2(120, 56)
const ACTION_SIZE := Vector2(138, 56)
const NOTE_HEIGHT := 24.0
const RETRY_SIZE := Vector2(190, 72)
## The chip lies right of others' rows, over none of their words, so its own are smaller than a button's.
const CHIP_SIZE := Vector2(140, 56)
const CHIP_TEXT := 20
## The pill's least size, wider with its words, and the room between it and a row brought under it.
const PILL_SIZE := Vector2(190, 56)
const PILL_GAP := 8.0
const SENDING_ALPHA := 0.55
## The letters left at which the counter shows.
const COUNTED_FROM := 40
const COMING := "Joining chat..."
const EMPTY := "No messages yet"
const PLACEHOLDER := "Message"
const ASK := "Request"
const ASKING := "Sending..."
const ASK_SIZE := Vector2(172, 56)
const ASK_MARK := 34.0
## For how many seconds it stays said why units cannot be asked for.
const ASK_NOTE_SECONDS := 6
## For how long a request just told of may be missing from the requests: they are read as the line comes.
const READ_SECONDS := 20


## One line's row, as it was last built or changed.
class Row:
	var control: Control
	var state: String
	var reason: String
	var at: int
	## Its time in words, null for the server's lines.
	var time: Label
	## A request's: its card and its line.
	var card: RequestCard
	var line: Dictionary


var _catalog: Catalog
var _lines: Array[Dictionary] = []
var _rows: Dictionary[String, Row] = {}
## How many of the oldest lines have no row yet.
var _unbuilt: int = 0
var _now: int = 0
var _is_at_foot: bool = true
var _settling: int = 0
## A finger is on the list; it moves the list, or what it threw still does.
var _finger: bool = false
var _thrown: bool = false
## The scroll is being written here, not by the player.
var _is_writing: bool = false
## The lines ever shown of this room, and whether one of somebody else's has come since the foot was last in view.
var _seen: Dictionary[String, bool] = {}
var _has_new: bool = false
## The row that keeps its place while the list settles, and how far under the list's top it stands.
var _anchor: Control
var _anchor_at: float = 0.0
var _scroll: ScrollContainer
var _margin: MarginContainer
var _column: VBoxContainer
var _message: VBoxContainer
var _words: Label
var _retry: Button
var _chip: Button
var _pill: Button
## The requests the player can donate to, the oldest first.
var _donatable: Array = []
var _note: Label
var _field: LineEdit
var _send: Button
var _ask: Button
## Why units cannot be asked for now, in words, "" when they can; and for how many seconds more it is shown.
var _why_no_ask: String = ""
var _ask_note: String = ""
var _ask_note_left: int = 0
## The requests that are open (OnlineDonations.requests), whose the player is, and the lines that had come when they were read.
var _requests: Array = []
var _me: String = ""
var _settled: Dictionary[String, bool] = {}
## Why nothing can be said or heard now, over the field when there are lines.
var _state: String = ""


func _init(catalog: Catalog) -> void:
	_catalog = catalog
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_build_list()
	_build_field()
	set_process(false)
	set_process_input(false)
	visibility_changed.connect(_on_shown)


# --- What it shows --------------------------------------------------------------

## The room's lines (OnlineChat.lines), whether it is open, and why there is no session, "" with one.
func show_room(lines: Array[Dictionary], is_open: bool, no_session: String, now: int) -> void:
	_now = now
	# A kind this version does not know is no row.
	_lines = lines.filter(func(line: Dictionary) -> bool: return line["kind"] == ChatRules.SAY or OnlineText.chat_line(_catalog, line) != "")
	_message.visible = _lines.is_empty()
	_retry.visible = no_session != ""
	_state = no_session.replace("\n", ". ") if no_session != "" else "" if is_open else COMING
	_words.text = no_session if no_session != "" else EMPTY if is_open else COMING
	_show_note()
	if is_visible_in_tree():
		_show_lines()


## Another alliance's room, or none: nothing typed or scrolled in the last one stays.
func leave() -> void:
	_field.text = ""
	_ask_note = ""
	_requests = []
	_settled = {}
	_lines = []
	_seen = {}
	_has_new = false
	_is_at_foot = true
	_show_lines()
	_show_note()


## What was typed has been taken.
func clear_field() -> void:
	_field.text = ""
	_show_note()


## Each second while it shows: how long ago each line was.
func tick(now: int) -> void:
	_now = now
	for key: String in _rows:
		_tell_time(_rows[key])
		_show_request(_rows[key])
	if _ask_note_left > 0:
		_ask_note_left -= 1
		if _ask_note_left == 0:
			_ask_note = ""
			_show_note()


## Whose page it is, by their user id: what is theirs reads so, and is built anew when it is somebody else's.
func set_player(me: String) -> void:
	if me == _me:
		return
	_me = me
	for key: String in _rows.keys():
		_let_go(key)


## Whether the room has told of a gift of the player's for the request `user_id` made at `asked_at`.
func has_given(user_id: String, asked_at: int) -> bool:
	return _lines.any(func(line: Dictionary) -> bool:
		return line["kind"] == ChatRules.GAVE and line["by"] == _me and line["user_id"] == user_id and int(line["asked_at"]) == asked_at)


## The requests there are now: the cards of those that changed change.
func show_requests(requests: Array) -> void:
	_requests = requests
	for line: Dictionary in _lines:
		if line["kind"] == ChatRules.ASKS:
			_settled[line["key"]] = true
	_show_cards()


## Those of the requests the player can donate to now, the oldest first: how many, on the pill.
func show_donatable(requests: Array) -> void:
	_donatable = requests
	_pill.visible = not requests.is_empty()
	if _pill.visible:
		var words := "1 unit request" if requests.size() == 1 else "%d unit requests" % requests.size()
		if _pill.text != words:
			_pill.text = words
	if _is_room_wrong() and not _is_held() and is_visible_in_tree():
		_hold_place()
		_make_room()


## Whether units can be asked for: `why_not` in words, "" when they can; and whether they are being asked for.
func show_asking(why_not: String, is_asking: bool) -> void:
	_ask.text = ASKING if is_asking else ASK
	_ask.disabled = is_asking
	_ask.modulate.a = 1.0 if why_not == "" or is_asking else SENDING_ALPHA
	if why_not != _why_no_ask:
		if _ask_note != "" and _ask_note == _why_no_ask:
			_ask_note = why_not
			_show_note()
		_why_no_ask = why_not


## Says over the field why units were not asked for.
func tell_ask(why: String) -> void:
	_ask_note = why
	_ask_note_left = ASK_NOTE_SECONDS
	_show_note()


func _on_shown() -> void:
	_take_back()
	if is_visible_in_tree():
		_is_at_foot = true
		_show_lines()


## Brings the rows in step with the lines: those that are gone go, new ones are built where they belong, and one whose line
## is another state is built again.
func _show_lines() -> void:
	# The first line of a room is met at the foot.
	_is_at_foot = _is_at_foot or _lines.is_empty()
	_hold_place()
	_make_room()
	var kept := {}
	for line: Dictionary in _lines:
		kept[line["key"]] = true
		if not _seen.has(line["key"]):
			_has_new = _has_new or not line["mine"] and not _seen.is_empty()
	_seen.assign(kept)
	# The oldest go from the top, and move all the rest: not under a finger.
	var going := 0
	var is_top := true
	for key: String in _keys_in_order():
		is_top = is_top and not kept.has(key)
		if is_top and _is_held() and not _lines.is_empty():
			going += 1
		elif not kept.has(key):
			_let_go(key)
	var oldest := _lines.find_custom(func(line: Dictionary) -> bool: return _rows.has(line["key"]))
	_unbuilt = oldest if oldest >= 0 else maxi(0, _lines.size() - CHUNK)
	for i: int in range(_unbuilt, _lines.size()):
		_show_line(_lines[i], going + i - _unbuilt)
	# One more request may close another, and a gift says how far one came that is over.
	_show_cards()
	_show_chip()


## The row of `line` as it is now, the `index`th from the top.
func _show_line(line: Dictionary, index: int) -> void:
	var key: String = line["key"]
	var row: Row = _rows.get(key)
	if row != null and (row.state != line["state"] or row.reason != line["reason"]):
		_let_go(key)
		row = null
	if row == null:
		row = _build_row(line)
		_rows[key] = row
		_column.add_child(row.control)
	row.at = line["at"]
	_tell_time(row)
	if row.control.get_index() != index:
		_column.move_child(row.control, index)


## The keys of the rows there are, from the top.
func _keys_in_order() -> Array[String]:
	var keys: Array[String] = []
	keys.assign(_rows.keys())
	keys.sort_custom(func(a: String, b: String) -> bool: return _rows[a].control.get_index() < _rows[b].control.get_index())
	return keys


## Older rows over the ones there are.
func _build_older() -> void:
	_hold_place()
	var from := maxi(0, _unbuilt - CHUNK)
	for i: int in range(from, _unbuilt):
		_show_line(_lines[i], i - from)
		_show_request(_rows[_lines[i]["key"]])
	_unbuilt = from


## The chip while there is something new under what is in view; at the foot, it is read.
func _show_chip() -> void:
	if _is_at_foot and not _is_held():
		_has_new = false
		_tell_read()
	_chip.visible = _has_new and not _is_at_foot and not _lines.is_empty()


func _let_go(key: String) -> void:
	var control := _rows[key].control
	_rows.erase(key)
	_column.remove_child(control)
	control.queue_free()


func _tell_time(row: Row) -> void:
	if row.time == null:
		return
	var words := Format.ago(maxi(0, _now - row.at))
	if row.time.text != words:
		row.time.text = words


func _tell_read() -> void:
	if is_visible_in_tree() and not _lines.is_empty():
		read.emit()


# --- Its place ----------------------------------------------------------------------

func to_foot() -> void:
	_take_back()
	_is_at_foot = true
	_anchor = null
	_settle()
	_place()
	_show_chip()


## Leads to the oldest request the player can donate to, its card right under the pill. One whose line is no longer among the
## room's has no card, so its sheet opens instead.
func _to_request() -> void:
	if _donatable.is_empty():
		return
	var request: Dictionary = _donatable[0]
	var card: RequestCard = null
	for key: String in _rows:
		var row := _rows[key]
		if row.card != null and row.line["user_id"] == request["user_id"] and int(row.line["asked_at"]) == int(request["asked_at"]):
			card = row.card
	if card == null:
		gives.emit(request)
		return
	_take_back()
	_make_room()
	_anchor = card
	_anchor_at = _room()
	_is_at_foot = false
	_settle()
	_place()
	var bar := _scroll.get_v_scroll_bar()
	_is_at_foot = bar.value + bar.page >= bar.max_value - FOOT
	_show_chip()


## Where a row stands in what is scrolled.
func _top_of(control: Control) -> float:
	return _column.position.y + control.position.y


## The room over the rows for the pill, none without it.
func _room() -> int:
	return int(PILL_SIZE.y + Hud.SHADOW_SMALL.y + PILL_GAP) if _pill.visible else 0


func _is_room_wrong() -> bool:
	return _margin.get_theme_constant("margin_top") != _room()


## It moves the rows, so only while the list is not held.
func _make_room() -> void:
	if _is_room_wrong() and not _is_held():
		_margin.add_theme_constant_override("margin_top", _room())


## Whether the player has the list: then its scroll is theirs alone.
func _is_held() -> bool:
	return _finger or _thrown


## Takes the list out of the player's hand, its throw ended: the engine drops both as its scroll is set, to whatever it is.
func _take_back() -> void:
	_scroll.scroll_vertical = _scroll.scroll_vertical
	_finger = false
	_thrown = false


## Before the rows change: which of them is to stay where it is, unless the list is at its foot or held.
func _hold_place() -> void:
	if _is_held():
		_anchor = null
	elif not _is_at_foot and (_anchor == null or _settling == 0):
		_anchor = null
		for row: Node in _column.get_children():
			var control := row as Control
			if _top_of(control) + control.size.y > _scroll.scroll_vertical:
				_anchor = control
				_anchor_at = _top_of(control) - _scroll.scroll_vertical
				break
	_settle()


func _settle() -> void:
	_settling = SETTLING
	set_process(true)


## Runs only while older rows are still to be built, and for the few frames in which a list that changed is laid out; never
## while the list is held.
func _process(_delta: float) -> void:
	if _is_held() or not is_visible_in_tree():
		set_process(false)
		return
	_place()
	if _unbuilt > 0:
		_build_older()
		return
	_settling -= 1
	if _settling <= 0:
		_anchor = null
		set_process(false)


func _place() -> void:
	if _is_held():
		return
	var bar := _scroll.get_v_scroll_bar()
	_is_writing = true
	if _is_at_foot:
		bar.value = bar.max_value
	elif is_instance_valid(_anchor) and _anchor.is_inside_tree():
		bar.value = roundf(_top_of(_anchor) - _anchor_at)
	_is_writing = false


func _on_scrolled(_value: float) -> void:
	if _is_writing or _settling > 0 and not _is_held():
		return
	var bar := _scroll.get_v_scroll_bar()
	_is_at_foot = bar.value + bar.page >= bar.max_value - FOOT
	_show_chip()


## A finger down on the list, wherever on its rows.
func _on_touched(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press == null or press.button_index != MOUSE_BUTTON_LEFT or not press.pressed:
		return
	_finger = true
	set_process_input(true)
	# What was being laid out is where the player has it now.
	_anchor = null
	_settling = 0


## Listens only from a finger's coming down on the list to its going up, wherever that is: the row it went down on may be gone
## by then, and the list told nothing.
func _input(event: InputEvent) -> void:
	var press := event as InputEventMouseButton
	if press != null and press.button_index == MOUSE_BUTTON_LEFT:
		_finger = false
		set_process_input(false)
		_let_be.call_deferred()


## The list is let go of, and at rest: what waited for that is done.
func _let_be() -> void:
	if not _is_held() and is_visible_in_tree():
		_show_lines()


# --- Typing -------------------------------------------------------------------------

func _show_note() -> void:
	var most: int = _catalog.online["chat"]["line_max"]
	var typed := ChatRules.cleaned(_field.text)
	var error := ChatRules.check_text(_catalog, _field.text) if typed != "" else ""
	var is_told := error == "" and _ask_note != ""
	var is_state := error == "" and _state != "" and not _lines.is_empty()
	_send.disabled = typed == "" or error != ""
	if error != "":
		_note.text = OnlineText.reason(error, "")
	elif is_told:
		_note.text = _ask_note
	elif is_state:
		_note.text = _state
	else:
		_note.text = "%d / %d" % [typed.length(), most] if most - typed.length() <= COUNTED_FROM else ""
	_note.theme_type_variation = &"FormError" if error != "" else &"InfoNext" if is_state or is_told else &"CardCount"


func _on_send() -> void:
	# The field tells of a change at the end of a frame, and Return may come within it.
	_show_note()
	if not _send.disabled:
		to_foot()
		said.emit(_field.text)


# --- Rows ---------------------------------------------------------------------------

## The row of a line, by its kind: what a player says, or a sentence of the server's. A kind with more to it gets a builder of
## its own here.
func _build_row(line: Dictionary) -> Row:
	var row := Row.new()
	row.state = line["state"]
	row.reason = line["reason"]
	match line["kind"]:
		ChatRules.SAY:
			_build_said(row, line)
		ChatRules.ASKS:
			row.line = line
			row.card = RequestCard.new(OnlineText.chat_line(_catalog, line, _me), line["user_id"] == _me)
			row.card.give_pressed.connect(func() -> void:
				var request := _request_of(line)
				if not request.is_empty():
					gives.emit(request))
			row.control = row.card
		_:
			var sentence := Label.new()
			sentence.text = OnlineText.chat_line(_catalog, line, _me)
			sentence.theme_type_variation = &"CardCount"
			sentence.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			sentence.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			row.control = sentence
	return row


## The open request a line told of, {} when it is among them no more.
func _request_of(line: Dictionary) -> Dictionary:
	for request: Dictionary in _requests:
		if request["user_id"] == line["user_id"] and int(request["asked_at"]) == int(line["asked_at"]):
			return request
	return {}


func _show_cards() -> void:
	for key: String in _rows:
		_show_request(_rows[key])


## A request's card as things stand: open, with Donate when the player may; else closed, and whether it was filled as far as the
## lines tell.
func _show_request(row: Row) -> void:
	if row.card == null:
		return
	var line := row.line
	var request := _request_of(line)
	var now := _now
	if not request.is_empty() and int(request["until"]) > now and int(request["given"]) < int(request["room"]):
		var gave: bool = not (request["mine"] as Dictionary).is_empty()
		row.card.show_as({"given": int(request["given"]), "room": int(request["room"]), "time": Format.duration(int(request["until"]) - now) + " left",
			"word": "Donated" if gave else "", "is_open": true, "can_give": AllianceLink.may_give(request, _me, now)})
		return
	var given := 0
	var is_last := true
	for other: Dictionary in _lines:
		if other.get("user_id") == line["user_id"]:
			if other["kind"] == ChatRules.GAVE and int(other["asked_at"]) == int(line["asked_at"]):
				given += DonationRules.housing_of(_catalog, _known(other["units"]))
			elif other["kind"] == ChatRules.ASKS and int(other["asked_at"]) > int(line["asked_at"]):
				is_last = false
	var room: int = line["room"]
	if not request.is_empty():
		given = int(request["given"])
	# Only just told of, and the requests not read since.
	var is_coming := request.is_empty() and is_last and given < room and not _settled.has(line["key"]) and now < int(line["at"]) + READ_SECONDS
	row.card.show_as({"given": mini(given, room), "room": room, "time": Format.ago(maxi(0, now - int(line["at"]))),
		"word": "" if is_coming else "Filled" if given >= room else "Closed", "is_open": is_coming, "can_give": false})


## The units of a line that there are.
func _known(units: Dictionary) -> Dictionary:
	var known := {}
	for unit: String in units:
		if _catalog.has_unit(unit):
			known[unit] = units[unit]
	return known


func _build_said(row: Row, line: Dictionary) -> void:
	var mine: bool = line["mine"]
	var card := PanelContainer.new()
	card.theme_type_variation = &"ChatOwnRow" if mine else &"ChatRow"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size.x = ROW_WIDTH
	card.size_flags_horizontal = Control.SIZE_SHRINK_END if mine else Control.SIZE_SHRINK_BEGIN
	var parts := AlliancePanel.box(card, VBoxContainer.new(), 0)
	var head := AlliancePanel.box(parts, HBoxContainer.new(), 8)
	var name_label := AlliancePanel.label(head, RaidTargets.one_line(line["name"]), &"InkCardCostSmall" if mine else &"InfoNext")
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.time = AlliancePanel.label(head, "", &"InkCardTime" if mine else &"CardCount")
	var words := AlliancePanel.label(parts, RaidTargets.one_line(line["text"]), &"InkCardCostSmall" if mine else &"InfoDetail")
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if row.state == OnlineChat.SENDING:
		card.modulate.a = SENDING_ALPHA
	elif row.state == OnlineChat.FAILED:
		_build_failed(parts, line)
	row.control = card


## Why the player's line was not said, and what they can do about it.
func _build_failed(parts: Control, line: Dictionary) -> void:
	var foot := AlliancePanel.box(parts, HBoxContainer.new(), 12)
	var why := AlliancePanel.label(foot, OnlineText.reason(line["reason"], "Not sent"), &"InkCardTime")
	why.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	why.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var key: String = line["key"]
	for act: Array in [["Delete", dropped, &"TabButton"], ["Retry", again, &"ReplayButton"]]:
		var button := AlliancePanel.button(foot, act[0], ACTION_SIZE, act[2])
		button.mouse_filter = Control.MOUSE_FILTER_PASS
		button.pressed.connect(func() -> void: (act[1] as Signal).emit(key))
	# Inside the card, their shadows and all.
	Hud.spacer(foot, Vector2.ZERO)
	Hud.spacer(parts, Vector2(0, 6))


# --- Queries for the harness ------------------------------------------------------

func field() -> LineEdit:
	return _field


func send_button() -> Button:
	return _send


func chip() -> Button:
	return _chip


## The pill of the requests to donate to; hidden with none.
func pill() -> Button:
	return _pill


func scroller() -> ScrollContainer:
	return _scroll


func rows() -> Array[Node]:
	return _column.get_children()


func is_at_foot() -> bool:
	return _is_at_foot


func note() -> String:
	return _note.text


func retry_button() -> Button:
	return _retry


func ask_button() -> Button:
	return _ask


## The cards of requests there are, from the top.
func cards() -> Array[RequestCard]:
	var found: Array[RequestCard] = []
	for row: Node in rows():
		if row is RequestCard:
			found.append(row as RequestCard)
	return found


## The line in the lines' place, "" with any.
func message() -> String:
	return _words.text if _message.visible else ""


## The buttons of a failed line's row: Delete, Retry; none for any other.
func actions(key: String) -> Array[Node]:
	return _rows[key].control.find_children("*", "Button", true, false) if _rows.has(key) else ([] as Array[Node])


func row_texts() -> Array:
	return rows().map(func(row: Node) -> PackedStringArray:
		return PackedStringArray([(row as Label).text]) if row is Label else AlliancePanel.texts(row))


# --- Building -----------------------------------------------------------------------

func _build_list() -> void:
	var place := Control.new()
	place.mouse_filter = Control.MOUSE_FILTER_IGNORE
	place.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(place)
	var room := Control.new()
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	room.clip_contents = true
	place.add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	room.add_child(_scroll)
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin = MarginContainer.new()
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_margin)
	_column = VBoxContainer.new()
	_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_column.add_theme_constant_override("separation", ROW_GAP)
	_margin.add_child(_column)
	var bar := _scroll.get_v_scroll_bar()
	bar.value_changed.connect(_on_scrolled)
	_scroll.gui_input.connect(_on_touched)
	_scroll.scroll_started.connect(func() -> void: _thrown = true)
	_scroll.scroll_ended.connect(func() -> void:
		_thrown = false
		_let_be.call_deferred())
	# In place before they are drawn: as the list has another height, and again as its rows have their places.
	for laid_out: Signal in [bar.changed, _margin.sort_children, _column.sort_children]:
		laid_out.connect(func() -> void:
			if _settling > 0:
				_place())
	_message = VBoxContainer.new()
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.alignment = BoxContainer.ALIGNMENT_CENTER
	_message.add_theme_constant_override("separation", 24)
	room.add_child(_message)
	_message.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_words = AlliancePanel.label(_message, "", &"BattleHeading")
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_retry = AlliancePanel.button(_message, "Retry", RETRY_SIZE, &"ConfirmButton")
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.pressed.connect(func() -> void: retry_pressed.emit())
	_chip = AlliancePanel.button(place, "New messages", CHIP_SIZE, &"ReplayButton")
	_chip.add_theme_font_size_override("font_size", CHIP_TEXT)
	# At the right, where only the player's own lines are, and seldom any words: in line with Send, its shadow past the
	# list's edge as Send's is.
	_chip.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_chip.offset_left = -CHIP_SIZE.x
	_chip.offset_right = 0.0
	_chip.offset_top = -CHIP_SIZE.y - Hud.SHADOW_SMALL.y
	_chip.offset_bottom = -Hud.SHADOW_SMALL.y
	_chip.visible = false
	_chip.pressed.connect(to_foot)
	_pill = AlliancePanel.button(place, "", PILL_SIZE, &"ReplayButton")
	_pill.add_theme_font_size_override("font_size", CHIP_TEXT)
	_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pill.visible = false
	_pill.pressed.connect(_to_request)


func _build_field() -> void:
	_note = AlliancePanel.label(self, "", &"CardCount")
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	# Its room stays with nothing in it, so the list keeps its height as one types.
	_note.custom_minimum_size.y = NOTE_HEIGHT
	var row := AlliancePanel.box(self, HBoxContainer.new(), 14)
	_field = LineEdit.new()
	_field.placeholder_text = PLACEHOLDER
	_field.max_length = int(_catalog.online["chat"]["line_max"])
	_field.custom_minimum_size.y = AllianceForm.FIELD_HEIGHT
	_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field.context_menu_enabled = false
	_field.keep_editing_on_text_submit = true
	_field.text_changed.connect(func(_new: String) -> void: _show_note())
	_field.text_submitted.connect(func(_text: String) -> void: _on_send())
	row.add_child(_field)
	_ask = AlliancePanel.button(row, ASK, ASK_SIZE, &"LogButton")
	var mark := HudIcon.new()
	mark.kind = "army"
	mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ask.add_child(mark)
	mark.position = Vector2(Hud.LOG_MARK_LEFT, (ASK_SIZE.y - ASK_MARK) / 2.0)
	mark.size = Vector2.ONE * ASK_MARK
	_ask.pressed.connect(func() -> void:
		if _why_no_ask != "":
			tell_ask(_why_no_ask)
		else:
			asks.emit())
	_send = AlliancePanel.button(row, "Send", SEND_SIZE, &"ReplayButton")
	_send.pressed.connect(_on_send)
	_show_note()
