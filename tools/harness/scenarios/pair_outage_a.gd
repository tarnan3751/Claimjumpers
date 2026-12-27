extends OnlineScenario
## The raider of two games on one loopback server (run_pair.sh pair_outage_a pair_outage_b, no bots) when
## things die in the middle:
##
## 1. A's battle is over and its submission is on its way, B at play, when the server is killed (SIGKILL)
##    as it works on it. The runner starts it again on its file. The attack settles once, and both bases
##    end as the server's copies.
## 2. A day later A's game is killed in mid-battle and started again on its own files. What was fought is
##    submitted and settles, and both end in step again.

## How long the server has been at the submission when it is killed: past the frame's reading, well short of
## the battle's being run again (about 160 ms).
const KILL_AFTER_MSEC := 40


func run(main: MainScript) -> void:
	var other := await _meet(main)
	await hear_other("resting")
	_pass_unseen(main)
	await _in_step(main, "in step")
	await _begin(main)
	check(_ticket.get("user_id") == other, "the other is attacked")
	if _ticket.is_empty():
		return
	tell_other("attacked")
	await hear_other("playing")

	say("-- the server killed at work on the submission")
	var result := _fight(main)
	for command: Dictionary in result["commands"]:
		main.online.note_attack_command(command)
	advance(result["ticks"] / BattleSim.TICKS_PER_SECOND)
	var seq := main.state.online_seq
	var backend: LoopbackBackend = main.online.backend()
	main.online.submit_attack(result)
	await _until(main, func() -> bool: return not backend._calls.is_empty() and backend._calls[0].sent_at >= 0 \
		and backend._calls[0].text.contains("attack_submit"), "the submission is sent")
	OS.delay_msec(KILL_AFTER_MSEC)
	harness.server.kill(now())
	check(_outcome.is_empty(), "no answer has come")
	say("the server's file has the attack %s" % stored(main, "attacks", _ticket["attack_id"], "")["state"])
	await _until(main, func() -> bool: return not main.online.is_online() or not _outcome.is_empty(), "the client finds it gone")
	tell_other("killed")
	await _settle(main)
	check(_settled == 1 and main.state.online_seq == seq + 1, "it settled once, as event %d" % main.state.online_seq)
	check(not _outcome["corrected"] and _outcome["loot"] == result["loot"], "with what the battle showed")
	await _in_step(main, "and the server says the same")
	tell_other("settled", _told())

	say("-- the game killed in mid-battle")
	await hear_other("resting again")
	advance(24 * 3600)
	await _in_step(main, "a day later")
	await _begin(main)
	if _ticket.is_empty():
		check(false, "another attack begins: " + _failed)
		return
	for command: Dictionary in _fight(main)["commands"].slice(0, 30):
		main.online.note_attack_command(command)
	await wait_seconds(main, OnlineClient.JOURNAL_MSEC / 1000.0 + 0.1)
	_kill_client(main)
	_outcome = {}
	_start_client(main)
	await _settle(main)
	check(_outcome["attack_id"] == _ticket["attack_id"] and _outcome["cut_short"], "what was fought of it settled")
	await _in_step(main, "and the server says the same")
	tell_other("settled again", _told())
	await hear_other("done")
	await _in_step(main, "in step at the end")


## Waits for the attack to settle, the client trying to connect as often as it can.
func _settle(main: MainScript) -> void:
	await _until(main, func() -> bool:
		if _outcome.is_empty() and not main.online._busy:
			main.online.wake()
			OS.delay_msec(5)
		return not _outcome.is_empty(), "the attack settles")


func _told() -> Dictionary:
	return {"attack_id": _outcome["attack_id"], "loot": _outcome["loot"], "points": _outcome["points"]}
