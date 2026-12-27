class_name AllianceList
extends VBoxContainer
## A list of the alliance's panel (AlliancePanel): rows that scroll, or in their place a line for one that is still to
## come, is empty or could not be had, with Retry. Rows are built when what they show changes and never otherwise, and
## a list that only grew keeps those it has.

signal retry_pressed
## Scrolled to within END_ROOM of the last row.
signal end_neared

enum Shown { ROWS, LOADING, EMPTY, FAILED }

const ROW_GAP := 4
const RETRY_SIZE := Vector2(190, 72)
const END_ROOM := 300.0

var shown: Shown = Shown.LOADING
var _items: Array = []
## A row's control for an item: build(item: Dictionary) -> Control.
var _build: Callable
var _scroll: ScrollContainer
var _rows: VBoxContainer
var _message: VBoxContainer
var _words: Label
var _retry: Button


func _init(build: Callable) -> void:
	_build = build
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_scroll)
	_rows = VBoxContainer.new()
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", ROW_GAP)
	_scroll.add_child(_rows)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_value: float) -> void: _look_for_end())
	_message = VBoxContainer.new()
	_message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_message.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_message.alignment = BoxContainer.ALIGNMENT_CENTER
	_message.add_theme_constant_override("separation", 24)
	add_child(_message)
	_words = AlliancePanel.label(_message, "", &"BattleHeading")
	_words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_retry = AlliancePanel.button(_message, "Retry", RETRY_SIZE, &"ConfirmButton")
	_retry.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_retry.pressed.connect(func() -> void: retry_pressed.emit())
	_show(Shown.LOADING, "")


## The rows of `items`, or `empty` when there are none.
func show_items(items: Array, empty: String) -> void:
	if items.is_empty():
		show_words(Shown.EMPTY, empty)
		return
	if items != _items:
		var kept := _items.size()
		if kept == 0 or kept > items.size() or items.slice(0, kept) != _items:
			clear()
			kept = 0
		for item: Dictionary in items.slice(kept):
			_rows.add_child(_build.call(item))
		_items = items.duplicate(true)
	_show(Shown.ROWS, "")


## `words` in the rows' place.
func show_words(what: Shown, words: String) -> void:
	clear()
	_show(what, words)


## Without its rows, so that the next ones are built whatever they show.
func clear() -> void:
	_items = []
	for row: Node in _rows.get_children():
		_rows.remove_child(row)
		row.queue_free()


func scroll_to_top() -> void:
	_scroll.scroll_vertical = 0


func _show(what: Shown, words: String) -> void:
	shown = what
	_scroll.visible = what == Shown.ROWS
	_message.visible = what != Shown.ROWS
	_retry.visible = what == Shown.FAILED
	_words.text = words


func _look_for_end() -> void:
	var bar := _scroll.get_v_scroll_bar()
	if bar.value + bar.page >= bar.max_value - END_ROOM:
		end_neared.emit()


# --- Queries for the harness ------------------------------------------------------

func rows() -> Array[Node]:
	return _rows.get_children()


func scroller() -> ScrollContainer:
	return _scroll


func message() -> String:
	return _words.text if _message.visible else ""


func retry_button() -> Button:
	return _retry
