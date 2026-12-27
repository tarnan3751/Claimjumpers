extends "res://tools/harness/scenarios/pair_chat_screen_a.gd"
## The other of the pair whose leader, pair_chat_screen_a, tells the story.


func run(main: MainScript) -> void:
	await _meet(main)
	main.online.join_alliance((await hear_other("founded"))["alliance_id"])
	await _until(main, func() -> bool: return main.online.chat.is_open(), "in the alliance and its room")
	await _opens(main)
	tell_other("open")
	await _until(main, func() -> bool: return _shown(main).back() == "Can you read this?", "a line comes by itself")
	await _says(main, "Loud and clear")
	await _types(main, "And another th")
	tell_other("typing", {"user_id": main.state.online_account})
	var panel := main.hud.alliance()
	await _until(main, func() -> bool: return main.online.alliance.is_empty(), "put out")
	check(panel.visible and panel.page() == Page.FIND and not panel.tab_button(Page.CHAT).visible, "the tab is gone, and the panel at those there are")
	check(main.get_viewport().gui_get_focus_owner() == null and panel.chat().rows().is_empty() and panel.chat().field().text == "", "with the line half typed")
	await _until(main, func() -> bool: return main.hud.toast_text() == OnlineText.news("kicked", "Two On Screen"), "and says why: %s" % main.hud.toast_text())
	tell_other("out")
	await _in_step(main, "in step at the end")
