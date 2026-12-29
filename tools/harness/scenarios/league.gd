extends HarnessScenario
## The league in the game (docs/reference/hud.md, **League**), by taps, on the fake among its simulated players, or on
## the loopback server with the same (run_pair.sh league --bots), on a phone's screen with a notch.
##
## The button under LOG has the player's points, the shield's chip under it, and nothing in that corner lies over
## anything else. It opens the panel, which waits for the board, shows its top and the players around, the player's own row
## in both, and scrolls by a drag. With the server gone it says so at once, Retry asks again, and it finds the board by
## itself once there is a server. After a day away it is the first thing opened, and the board comes once the raids are
## fought, with no failure shown. A player below the least Command Center has no place; one in the highest league has none
## after it. The system map's status chip is shot beside its header.

const FROM := 2_000_000_000
const DAY := 86_400
const FRAMES := 3000
const SLOW := "latency=900"
const SIZES: Array[Vector2i] = [Vector2i(1560, 720), Vector2i(1280, 720)]
const NOTCH := Vector4i(48, 0, 48, 34)

var _main: MainScript
var _hud: Hud
var _panel: LeaguePanel
var _area: Rect2


func run(main: MainScript) -> void:
	_main = main
	_hud = main.hud
	_panel = main.hud.league()
	main.system_map.instant = true
	await _until(func() -> bool: return main.online.is_online() and main.state.online_account != "", "signed in and linked")
	advance(FROM - now())
	main.hud.template_button().pressed.emit()
	await _quiet()
	await _to(SIZES[0])
	await _corner()
	await _opened()
	await _while_loading()
	await _gone()
	await _after_a_day()
	await _ends()
	await _to(SIZES[1])
	await _narrow()
	await _low()


# --- The parts ----------------------------------------------------------------------

## The top right column with everything in it.
func _corner() -> void:
	say("-- the corner")
	_main.online.shield_until = now() + 34_000
	_main._refresh_hud()
	await frames(3)
	var parts: Array[Control] = [_hud.gear_button(), _hud.log_button(), _hud.league_button(), _hud.shield_chip()]
	for i: int in parts.size():
		var rect := parts[i].get_global_rect()
		check(parts[i].is_visible_in_tree() and _area.encloses(rect), "%s stands at %s" % [["the gear", "LOG", "the league", "the shield"][i], rect])
		check(i == 0 or rect.position.y >= parts[i - 1].get_global_rect().end.y + Hud.SHADOW_SMALL.y, "clear of the one above")
	check(_hud.league_button().text == Format.amount(_main.online.player["points"]), "with the points: %s" % _hud.league_button().text)
	_check_button()
	await wait_seconds(_main, 2.2)
	await screenshot("corner")
	_hud.log_button().pressed.emit()
	await wait_seconds(_main, Hud.MENU_OPEN_SECONDS)
	check(not _hud.league_button().visible and _hud.shield_chip().get_global_rect().end.y < _hud.battle_log().get_global_rect().position.y,
		"the shield's chip clears the panels at the bottom")
	await _tap(_hud.battle_log().close_button())
	await wait_seconds(_main, Hud.MENU_CLOSE_SECONDS)


func _opened() -> void:
	say("-- opened")
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(_hud.league_button())
	check(_panel.visible and _panel.shown() == LeaguePanel.Shown.LOADING and _panel.message() == LeaguePanel.LOADING, "it waits for the board")
	await screenshot("loading")
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.ROWS, "which comes")
	set_faults(_main, FaultPlan.new())
	await frames(3)
	_check_card()
	say("standing: %s" % " | ".join(_panel.standing()))
	check(_panel.next_bonus() == "%s league: up to %d%%" % [LeagueRules.name_of(_main.catalog, 2), _main.catalog.online["league"]["tiers"][1]["bonus_pct"]],
		"and what the next one pays: %s" % _panel.next_bonus())
	check(_panel.row_texts().size() == OnlineApi.BOARD_TOP, "%d rows from the top" % _panel.row_texts().size())
	for text: PackedStringArray in _panel.row_texts().slice(0, 3):
		say(" ".join(text))
	check(_panel.list().scroll_vertical == 0, "from its first")
	_check_badges()
	await screenshot("top")
	say("the panel open costs %d draw calls" % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
	var list := _panel.list().get_global_rect()
	await _drag(list.get_center() + Vector2(0, 100), Vector2(0, -20), 10)
	check(_panel.list().scroll_vertical > 50, "a drag on the rows scrolls them, to %d" % _panel.list().scroll_vertical)
	await _tap(_panel.tab_button(LeaguePanel.Tab.AROUND))
	await frames(4)
	var own := _panel.own_row()
	check(own != null and list.encloses(own.get_global_rect()), "around the player, their own row in view")
	var place: Dictionary = _main.online.board["me"]
	check(own != null and LeaguePanel._texts(own)[0] == Format.amount(place["rank"]) and LeaguePanel._texts(own)[4] == Format.amount(place["points"]),
		"at place %d with %d points" % [place["rank"], place["points"]])
	await screenshot("around")
	await _tap(_panel.close_button())
	check(not _panel.visible, "closed")


## My rank chosen before the first board has come, when the list has never been laid out; and a newer board under a
## list the player has scrolled.
func _while_loading() -> void:
	say("-- another tab while it waits")
	_hud._league.free()
	_hud._build_league()
	_panel = _hud.league()
	set_faults(_main, FaultPlan.parse(SLOW))
	await _tap(_hud.league_button())
	await _tap(_panel.tab_button(LeaguePanel.Tab.AROUND))
	check(_panel.shown() == LeaguePanel.Shown.LOADING, "it still waits")
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.ROWS, "the board comes")
	await frames(4)
	var list := _panel.list().get_global_rect()
	var own := _panel.own_row().get_global_rect()
	check(list.encloses(own) and absf(own.get_center().y - list.get_center().y) < 30.0, "the player's own row (%s) in the middle of the list (%s)" % [own, list])
	await wait_seconds(_main, 0.3)
	await screenshot("around-while-loading")
	for tab: LeaguePanel.Tab in [LeaguePanel.Tab.TOP, LeaguePanel.Tab.AROUND]:
		await _tap(_panel.tab_button(tab))
		await frames(4)
		_panel.list().scroll_vertical += 90
		await frames(2)
		var at := _panel.list().scroll_vertical
		_main.online.refresh_board()
		await _until(func() -> bool: return not _main.online._busy, "a newer board")
		await frames(4)
		check(at > 0 and _panel.list().scroll_vertical == at, "leaves the list at %d (%d)" % [at, _panel.list().scroll_vertical])
	set_faults(_main, FaultPlan.new())
	await _tap(_panel.close_button())


func _gone() -> void:
	say("-- the server gone")
	set_server_down(_main, true)
	await _until(func() -> bool: return not _main.online.is_online() and not _main.online._busy, "offline")
	_panel._board = {}
	await _tap(_hud.league_button())
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.FAILED, "it says so: %s" % _panel.message().replace("\n", ". "))
	_check_card()
	check(_panel.retry_button().is_visible_in_tree(), "with Retry")
	await screenshot("failed")
	await _tap(_panel.retry_button())
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.FAILED, "which asks again")
	set_server_down(_main, false)
	_main.online.wake()
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.ROWS, "and the board comes by itself with the server")
	await _tap(_panel.close_button())


## The first thing opened on the return: the raids are fought first, and no failure shows.
func _after_a_day() -> void:
	say("-- after a day away")
	_panel._board = {}
	_main.online.board = {}
	advance(DAY)
	_hud.league_button().pressed.emit()
	var failed := [false]
	await _until(func() -> bool:
		failed[0] = failed[0] or _panel.shown() == LeaguePanel.Shown.FAILED
		return _panel.shown() == LeaguePanel.Shown.ROWS, "the board comes")
	check(not failed[0], "with no failure on the way")
	check(not _hud.report().visible, "the report of the raids waits behind it")
	await _quiet()
	_main._refresh_hud()
	check(_panel.standing()[1].begins_with(Format.amount(_main.online.board["me"]["points"])), "and the standing has what they moved: %s" % _panel.standing()[1])
	await _tap(_panel.close_button())
	await _until(func() -> bool: return _hud.report().visible, "and comes as it closes")
	await _tap(_hud.report().close_button())


## The highest league, long names and the most points, as far as a card can go.
func _ends() -> void:
	say("-- the ends of it")
	var player: Dictionary = _main.online.player.merged({"points": RaidTargets.MOST_POINTS, "tier": 6}, true)
	var place := {"rank": 1, "user_id": player["user_id"], "name": "W".repeat(40), "cc": 10, "points": RaidTargets.MOST_POINTS, "tier": 6}
	# With no board asked for, which would take this one's place.
	_panel.open(player)
	var top: Array = [place, place.merged({"rank": 123456, "user_id": "other", "tier": 2}, true)]
	for tier: int in range(1, 7):
		top.append(place.merged({"rank": 2 + tier, "user_id": "other", "name": "Tier %d" % tier, "tier": tier}, true))
	_panel.show_board({"top": top, "around": [], "me": place})
	await frames(3)
	_check_card()
	_check_badges()
	_check_cells()
	check(_panel.standing()[2] == "Highest league" and _panel.standing()[0] == LeagueRules.name_of(_main.catalog, 6), "nothing after the last")
	check(_panel.next_bonus() == "", "nor another bonus")
	await screenshot("highest")
	await _tap(_panel.close_button())
	# The button in each league, by the points it starts at.
	var own: Dictionary = _hud._league_player
	for tier: Dictionary in _main.catalog.online["league"]["tiers"]:
		_hud.set_league(own.merged({"points": int(tier["points"])}, true))
		_check_button()
	_hud.set_league(own)


## The narrowest screen, and the map's status beside its header.
func _narrow() -> void:
	say("-- the narrowest screen")
	await _tap(_hud.league_button())
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.ROWS and not _main.online._busy, "open")
	await frames(3)
	_check_card()
	_check_cells()
	await screenshot("narrow")
	await _tap(_panel.close_button())
	set_server_down(_main, true)
	_main.open_system_map()
	await frames(4)
	var map: SystemMap = _main.system_map
	check(map.status_chip().visible and _area.encloses(map.status_chip().get_global_rect()), "the map says '%s'" % map.status_text())
	await wait_seconds(_main, 2.2)
	await screenshot("map-status")
	map.close()
	set_server_down(_main, false)
	_main.online.wake()
	await _until(func() -> bool: return _main.online.is_online() and not _main.online._busy, "back")


## A new base, whose Command Center is below the least there is a place for.
func _low() -> void:
	say("-- a new base")
	_main.hud.reset_button().pressed.emit()
	await _quiet()
	# Its toast gone from over the panel.
	await wait_seconds(_main, 2.6)
	_panel._board = {}
	await _tap(_hud.league_button())
	await _until(func() -> bool: return _panel.shown() == LeaguePanel.Shown.ROWS, "the top is there to see")
	check(_panel.own_row() == null, "without this player")
	check(_panel.place_line().is_visible_in_tree(), "whose standing says what it takes: %s" % _panel.place_line().text.replace("\n", " "))
	await _tap(_panel.tab_button(LeaguePanel.Tab.AROUND))
	await frames(2)
	check(_panel.shown() == LeaguePanel.Shown.UNRANKED, "and around them: %s" % _panel.message().replace("\n", " "))
	check(not _panel.place_line().is_visible_in_tree(), "said once")
	_check_card()
	await screenshot("unranked")
	await _tap(_panel.close_button())


# --- Helpers ---------------------------------------------------------------------------

## The card inside the safe area, and every word of it inside the card.
func _check_card() -> void:
	var card := _panel.card().get_global_rect()
	check(_area.encloses(card), "the card (%s) lies inside the safe area" % card)
	var out := PackedStringArray()
	for label: Node in _panel.card().find_children("*", "Label", true, false):
		var words := label as Label
		if words.is_visible_in_tree() and not _panel.list().is_ancestor_of(words) and not card.encloses(words.get_global_rect()):
			out.append(words.text)
	check(out.is_empty(), "with its words in it %s" % str(out))


## The league's button has the badge of the league its points are in.
func _check_button() -> void:
	var points := int(_hud._league_player["points"])
	var wanted := HudIcon.league_badge(LeagueRules.tier_of(_main.catalog, points))
	check(_hud.league_badge().kind == wanted, "the button has %s at %d points" % [_hud.league_badge().kind, points])


## The standing's badge is its league's, and each row's the league its words name.
func _check_badges() -> void:
	var names := PackedStringArray()
	for tier: int in range(1, HudIcon.LEAGUE_BADGES + 1):
		names.append(LeagueRules.name_of(_main.catalog, tier))
	check(_panel.badge().kind == HudIcon.league_badge(names.find(_panel.standing()[0]) + 1), "%s beside %s" % [_panel.badge().kind, _panel.standing()[0]])
	var texts := _panel.row_texts()
	var badges := _panel.row_badges()
	var right := badges.size() == texts.size()
	for i: int in mini(badges.size(), texts.size()):
		right = right and badges[i].kind == HudIcon.league_badge(names.find(texts[i][3]) + 1)
	check(right, "a badge a row, its league's, on %d rows" % texts.size())


## In every row, the badge clear of the words either side of it, and no word but the player's name wider than its cell.
func _check_cells() -> void:
	var touched := PackedStringArray()
	var cut := PackedStringArray()
	for badge: HudIcon in _panel.row_badges():
		for node: Node in badge.get_parent().find_children("*", "Label", true, false):
			var label := node as Label
			if badge.drawn_rect().intersects(label.get_rect()):
				touched.append(label.text)
			var width := label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				label.get_theme_font_size("font_size")).x
			if label.get_index() != 1 and width > label.size.x:
				cut.append(label.text)
	check(touched.is_empty(), "every row's badge clears its words %s" % touched)
	check(cut.is_empty(), "and no word but a name is cut %s" % cut)


func _until(done: Callable, what: String) -> void:
	for i: int in FRAMES:
		if done.call():
			break
		await frames(1)
	check(done.call(), what)


func _quiet() -> void:
	await _until(func() -> bool:
		if not _main.online._busy and _main.online._dirty:
			_main.online.wake()
		return _main.online.is_online() and not _main.online._busy and not _main.online._dirty and not _main.online.is_raided(), "in step")


func _tap(button: Button) -> void:
	await tap_screen(_main, button.get_global_rect().get_center())


## A finger down at `from`, moved by `step` so many times, and up.
func _drag(from: Vector2, step: Vector2, steps: int) -> void:
	var transform := _main.get_viewport().get_final_transform()
	touch_screen(_main, from, true)
	await frames(1)
	for i: int in steps:
		var drag := InputEventScreenDrag.new()
		drag.position = transform * (from + step * (i + 1))
		drag.relative = transform.basis_xform(step)
		Input.parse_input_event(drag)
		await frames(1)
	touch_screen(_main, from + step * steps, false)
	await frames(2)


func _to(size: Vector2i) -> void:
	_main.get_window().size = size
	await frames(4)
	_area = _main.get_viewport().get_visible_rect().grow_individual(-NOTCH.x, -NOTCH.y, -NOTCH.z, -NOTCH.w)
	_hud.apply_safe_area(_area)
	await frames(2)
