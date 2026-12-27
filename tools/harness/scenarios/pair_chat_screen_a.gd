extends OnlineScenario
## The leader of two games whose players talk on their screens (run_pair.sh pair_chat_screen_a pair_chat_screen_b, no bots).
## Both have the alliance's panel open on Chat. What either types stands in the other's list by itself; the other's
## server lines too; and B, put out with a line half typed, loses the tab and is told why.

const Page := AlliancePanel.Page


func run(main: MainScript) -> void:
	await _meet(main)
	main.online.found_alliance("Two On Screen", "", true, {"shape": 1, "colour": 1})
	await _until(main, func() -> bool: return main.online.chat.is_open(), "founded, and in its room")
	await _opens(main)
	check(main.hud.alliance().chat().message() == ChatPage.EMPTY, "nobody has said anything")
	tell_other("founded", {"alliance_id": main.online.alliance["alliance_id"]})
	await _until(main, func() -> bool: return _shown(main) == ["%s joined" % (_names(main))], "the other's coming stands there: %s" % str(_shown(main)))
	await hear_other("open")
	await _says(main, "Can you read this?")
	await _until(main, func() -> bool: return _shown(main).back() == "Loud and clear", "the answer comes by itself")
	check(main.online.chat.unread() == 0 and main.hud.alliance_badge() == "", "and is read")
	var user: String = (await hear_other("typing"))["user_id"]
	main.online.kick_member(user)
	await _until(main, func() -> bool: return str(_shown(main).back()).contains(" was put out by "), "the other is put out: %s" % str(_shown(main).back()))
	await hear_other("out")
	await _in_step(main, "in step at the end")


func _names(main: MainScript) -> String:
	for line: Dictionary in main.online.chat.lines():
		if line["kind"] == ChatRules.JOINED:
			return line["name"]
	return ""


func _opens(main: MainScript) -> void:
	main.hud.alliance_button().pressed.emit()
	await frames(4)
	main.hud.alliance().tab_button(Page.CHAT).pressed.emit()
	await frames(4)
	check(main.hud.alliance().page() == Page.CHAT, "the panel is open on the chat")


## The last text of each row: a line's words, or the server's sentence.
func _shown(main: MainScript) -> Array:
	return main.hud.alliance().chat().row_texts().map(func(texts: PackedStringArray) -> String: return texts[2] if texts.size() > 2 else texts[0])


func _types(main: MainScript, text: String) -> void:
	var field := main.hud.alliance().chat().field()
	await tap_screen(main, field.get_global_rect().get_center())
	for i: int in text.length():
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = text.unicode_at(i)
		Input.parse_input_event(key)
	await frames(3)
	check(field.text == text, "typed: %s" % field.text)


func _says(main: MainScript, text: String) -> void:
	await _types(main, text)
	await tap_screen(main, main.hud.alliance().chat().send_button().get_global_rect().get_center())
	await _until(main, func() -> bool: return _shown(main).back() == text and main.online.chat.lines()[-1]["state"] == OnlineChat.SAID, "\"%s\" is said" % text)
