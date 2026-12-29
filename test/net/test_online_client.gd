extends TestCase
## The client's session: signing in, renewing, losing the server and finding it again.

const Net := preload("res://test/support/net.gd")

var net: Net
var backend: LocalBackend
var client: OnlineClient
var time: TimeSource
var statuses: Array[OnlineClient.Status]
var device_path: String


func before_each() -> void:
	net = Net.new()
	time = TimeSource.new()
	time.override = net.clock
	backend = net.backend()
	device_path = OS.get_cache_dir().path_join("space-game-test-device-%d.json" % OS.get_process_id())
	DirAccess.remove_absolute(device_path)
	client = OnlineClient.new()
	client.setup(backend, time, device_path)
	statuses = []
	client.status_changed.connect(func(status: OnlineClient.Status) -> void: statuses.append(status))


func _done() -> void:
	client.free()
	DirAccess.remove_absolute(device_path)


## Runs what is due, whatever its time, to its end.
func _beat() -> void:
	client.wake()
	client.tick(Time.get_ticks_msec())
	Net.settle(backend, func() -> bool: return not client._busy)


func test_it_signs_in() -> void:
	_beat()
	assert_eq(statuses, [OnlineClient.Status.CONNECTING, OnlineClient.Status.ONLINE] as Array[OnlineClient.Status])
	assert_true(client.is_online() and client.session.user_id != "")
	var waits := client._next_at - Time.get_ticks_msec()
	assert_true(waits > (OnlineClient.BEAT_SECONDS - 5) * 1000, "the next beat in %d ms" % waits)
	_done()


func test_the_device_file_keeps_the_account() -> void:
	_beat()
	var first := client._device_id
	client.free()
	client = OnlineClient.new()
	client.setup(net.backend(), time, device_path)
	assert_eq(client._device_id, first)
	_done()


func test_a_device_file_no_server_would_take_is_replaced() -> void:
	for text: String in ["", "nonsense", "[1]", "{}", '{"device_id":"ab"}', '{"device_id":[1]}', '{"device_id":null}',
			'{"device_id":12345678901}', '{"device_id":"%s"}' % "x".repeat(200), '{"device_id":"a device id\\u000b"}']:
		client.free()
		var file := FileAccess.open(device_path, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		backend = net.backend()
		client = OnlineClient.new()
		client.setup(backend, time, device_path)
		_beat()
		assert_true(client.is_online(), "signs in after %s" % text.left(30))
		var kept := Backend.read_json(FileAccess.get_file_as_string(device_path))
		assert_eq(kept["device_id"], client._device_id, "and keeps the new id")
	_done()


func test_it_renews_its_token() -> void:
	_beat()
	var token := backend.token
	var user := client.session.user_id
	_beat()
	assert_eq(backend.token, token, "a fresh one is kept")
	net.at += OnlineHost.TOKEN_SECONDS - 5
	_beat()
	assert_true(backend.token != token, "renewed before it expires")
	net.at += OnlineHost.REFRESH_SECONDS * 2
	_beat()
	assert_true(client.is_online(), "signed in afresh once the refresh token has expired too")
	assert_eq(client.session.user_id, user)
	assert_eq(statuses.size(), 2, "with no break in the session")
	_done()


func test_it_survives_an_outage() -> void:
	_beat()
	var user := client.session.user_id
	backend.set_down(true)
	assert_eq(client.status, OnlineClient.Status.OFFLINE, "the socket's end tells at once")
	var waits: Array[int] = []
	for i: int in 7:
		client._next_at = 0
		client.tick(Time.get_ticks_msec())
		Net.settle(backend, func() -> bool: return not client._busy)
		waits.append(roundi((client._next_at - Time.get_ticks_msec()) / 1000.0))
	assert_eq(waits, [2, 4, 8, 16, 32, 60, 60] as Array[int])
	backend.set_down(false)
	_beat()
	assert_true(client.is_online())
	assert_eq(client.session.user_id, user)
	assert_eq(client._retry_seconds, OnlineClient.RETRY_MIN_SECONDS)
	_done()


func test_a_beat_with_no_answer_ends_the_session() -> void:
	_beat()
	backend.faults.next = [FaultPlan.Outcome.LOSE]
	_beat()
	assert_eq(client.status, OnlineClient.Status.OFFLINE)
	_beat()
	assert_true(client.is_online())
	_done()


func test_a_beat_refused_a_new_sign_in_ends_the_session() -> void:
	_beat()
	# The server knows neither token anymore, and does not take the device's id.
	net.at += OnlineHost.REFRESH_SECONDS * 2
	client._device_id = "short"
	client.wake()
	client.tick(Time.get_ticks_msec())
	Net.settle(backend, func() -> bool: return client.status != OnlineClient.Status.ONLINE)
	assert_eq(client.status, OnlineClient.Status.OFFLINE)
	Net.settle(backend, func() -> bool: return not client._busy)
	client._device_id = "device-number-one"
	_beat()
	assert_true(client.is_online(), "and it finds its way back")
	_done()


func test_a_wake_during_an_attempt_is_kept() -> void:
	client.tick(Time.get_ticks_msec())
	client.wake()
	Net.settle(backend, func() -> bool: return not client._busy)
	assert_eq(client._next_at, 0)
	_done()


func test_without_a_backend_it_is_off() -> void:
	client.free()
	client = OnlineClient.new()
	client.setup(null, time, device_path)
	DirAccess.remove_absolute(device_path)
	client.tick(Time.get_ticks_msec())
	assert_eq(client.status, OnlineClient.Status.OFF)
	assert_false(FileAccess.file_exists(device_path), "and makes no file")
	client.free()


# --- The base and an attack, on the fake with its players ---------------------------

const World := preload("res://test/support/online_world.gd")

var catalog: Catalog
var state: BaseState
var heard: Array[String]
var ticket: Dictionary
var outcome: Dictionary
var replay: Dictionary


## Beats until the server has no more raids to tell of.
func _beat_through_raids() -> void:
	for i: int in 10:
		if not client.is_raided():
			return
		_beat()
	assert_false(client.is_raided(), "every raid is told of in the end")


## The player's new shield gone, and then a time away with room for three raids.
func _go_away() -> void:
	var user := client.session.user_id
	var guard: Dictionary = backend._host.storage.find("guard", user, user)["value"].merged({"shield_until": 0}, true)
	backend._host.storage.put("guard", user, user, guard, 0, 0, "", net.at)
	backend._host.changed = true
	net.at += 5000


## A client on a fake that serves the online game, with a base to keep in step.
func _play() -> void:
	client.free()
	catalog = World.online_catalog()
	backend = LocalBackend.new()
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	state = World.base(catalog, net.at - 100_000)
	_client()


## A client of this device's on the backend there is, as a run of the game makes one.
func _client() -> void:
	client = OnlineClient.new()
	client.setup(backend, time, device_path)
	client.keep_base(func() -> BaseState: return state, BattleSim.rules_stamp(catalog))
	heard = []
	client.base_events.connect(func(events: Array) -> void:
		for event: Dictionary in events:
			heard.append(event["op"])
			assert_eq(state.apply(event, net.at), "", event["op"]))
	client.sync_stopped.connect(func(reason: String) -> void: heard.append("stopped " + reason))
	client.targets_changed.connect(func() -> void: heard.append("targets"))
	client.scouted.connect(func(_user: String) -> void: heard.append("scouted"))
	client.attack_ready.connect(func(given: Dictionary) -> void:
		ticket = given
		heard.append("ready"))
	client.attack_failed.connect(func(reason: String) -> void: heard.append("failed " + reason))
	client.scout_failed.connect(func(_user: String, reason: String) -> void: heard.append("failed " + reason))
	client.attack_settled.connect(func(given: Dictionary) -> void:
		outcome = given
		heard.append("settled"))
	client.log_changed.connect(func() -> void: heard.append("log"))
	client.replay_ready.connect(func(given: Dictionary) -> void: replay = given)


func _idle() -> void:
	Net.settle(backend, func() -> bool: return not client._busy)


## Drops the client as a killed game does, the server and the device's file staying.
func _kill() -> void:
	client.remove_child(backend)
	client.free()
	backend.token = ""
	_client_on_kept_backend()


## The backend closes as it leaves a tree or goes; out of one it only changes parents.
func _client_on_kept_backend() -> void:
	for signal_name: String in ["socket_closed", "notification_received"]:
		for connection: Dictionary in backend.get_signal_connection_list(signal_name):
			backend.disconnect(signal_name, connection["callable"])
	_client()


## The army thrown at a ticket's setup by a script, each command noted as the battle takes it.
func _fight(given: Dictionary, most: int = 1 << 30) -> Dictionary:
	var setup: Dictionary = given["setup"].duplicate(true)
	setup["commands"] = ScriptedAttack.commands(catalog, setup, "edge", 5)
	var result := BattleSim.run(catalog, setup)
	for command: Dictionary in (result["commands"] as Array).slice(0, most):
		client.note_attack_command(command)
	return result


func _raid() -> void:
	client.begin_attack(client.targets[0]["user_id"])
	_idle()


func test_a_session_brings_the_base_in_step_and_players_to_attack() -> void:
	_play()
	_beat()
	assert_eq(heard, ["link", "targets"] as Array[String])
	assert_eq(state.online_account, client.session.user_id)
	assert_eq(client.stopped, "")
	assert_eq(client.player["points"], 500)
	assert_eq(client.shield_until, net.at + 1000)
	assert_eq(client.targets.size(), 2)
	assert_eq(backend._host.storage.find("base", state.online_account, state.online_account)["value"]["rev"], 2)
	client.scout(client.targets[0]["user_id"])
	_idle()
	assert_true(client.scouted_base(client.targets[0]["user_id"]).has("defender"))
	assert_eq(client.scouted_base("nobody"), {})
	_done()


func test_a_command_sends_the_base_soon_and_a_beat_does_not() -> void:
	_play()
	_beat()
	var rev := client._rev
	_beat()
	assert_eq(client._rev, rev, "nothing changed, nothing sent")
	assert_eq(state.apply({"op": "place", "type": "extractor", "cell": [30, 30]}, net.at), "")
	client.note_command({}, net.at)
	assert_true(client._next_at - Time.get_ticks_msec() <= OnlineClient.DIRTY_SECONDS * 1000)
	_beat()
	assert_eq(client._rev, rev + 1)
	_done()


func test_an_attack_from_the_client() -> void:
	_play()
	_beat()
	heard.clear()
	var before := state.resources.duplicate()
	_raid()
	assert_eq(heard, ["ready"] as Array[String])
	assert_true(client.is_attacking())
	client.begin_attack(client.targets[1]["user_id"])
	_idle()
	assert_eq(heard[-1], "failed " + AttackRules.ERR_ATTACKING)
	var result := _fight(ticket)
	net.at += 40
	heard.clear()
	client.submit_attack(result)
	_idle()
	assert_eq(heard.slice(0, 2), ["attack_settled", "settled"] as Array[String], "the base has the spoils before it is told")
	assert_true(heard.has("log") and heard.has("targets"))
	assert_eq([outcome["corrected"], outcome["cut_short"], outcome["stars"]], [false, false, result["stars"]])
	assert_false(client.is_attacking())
	assert_eq(state.online_seq, 1)
	assert_eq(state.army["melee"], 10 - int(result["deployed"]["melee"]))
	assert_eq(state.resources["metal"], mini(state.capacity("metal"), before["metal"] + result["loot"]["metal"] + outcome["bonus"]["metal"]))
	assert_eq(client.battle_log.size(), 1)
	assert_eq(client.battle_log[0]["attack_id"], ticket["attack_id"])
	client.fetch_replay(ticket["attack_id"])
	_idle()
	assert_eq(BattleVerify.run(catalog, replay["setup"], replay["result"])["matches"], true)
	assert_eq(replay["result"]["hash"], result["hash"])
	_done()


func test_answers_lost_on_the_way_settle_once() -> void:
	_play()
	_beat()
	backend.faults.next = [FaultPlan.Outcome.NONE, FaultPlan.Outcome.LOSE, FaultPlan.Outcome.LOSE]
	_raid()
	assert_eq(heard[-1], "ready", "the sync, then the begin lost twice and asked again")
	backend.faults.next = [FaultPlan.Outcome.LOSE]
	client.submit_attack(_fight(ticket))
	_idle()
	assert_eq(heard.count("settled"), 1)
	assert_eq(state.online_seq, 1)
	assert_eq(backend._host.storage.all("attacks").size(), 1)
	_done()


func test_a_server_gone_in_battle_hears_of_it_when_it_is_back() -> void:
	_play()
	_beat()
	_raid()
	var result := _fight(ticket)
	backend.set_down(true)
	client.submit_attack(result)
	_beat()
	assert_true(client.is_attacking(), "waiting")
	assert_eq(client.committed(), {"units": result["deployed"], "abilities": result["abilities_used"]}, "its units are out")
	backend.set_down(false)
	_beat()
	assert_eq(client.committed(), {"units": {}, "abilities": {}})
	assert_eq(heard.count("settled"), 1)
	assert_eq([outcome["corrected"], outcome["cut_short"]], [false, false])
	_done()


## The server settles, no answer to the submission comes, and the next session brings the event before the
## submission is made again: from the event on the units are taken from the base, and are not out as well.
func test_the_event_ahead_of_the_submissions_answer() -> void:
	for restarted: bool in [false, true]:
		_play()
		_beat()
		var before := state.army.duplicate()
		_raid()
		var result := _fight(ticket)
		backend.faults.next = [FaultPlan.Outcome.LOSE, FaultPlan.Outcome.LOSE, FaultPlan.Outcome.LOSE]
		client.submit_attack(result)
		_idle()
		assert_eq(client.committed()["units"], result["deployed"], "settled, and nobody has heard")
		var gone := func(_events: Array) -> void: backend.set_down(true)
		client.base_events.connect(gone)
		_beat()
		assert_eq(state.online_seq, 1, "the event came")
		assert_eq(heard.count("settled"), 0)
		if restarted:
			_kill()
		assert_true(client.is_attacking(), "the submission still waits")
		assert_eq(client.committed(), {"units": {}, "abilities": {}}, "restarted: %s" % restarted)
		for unit: String in before:
			assert_eq(state.army[unit], before[unit] - int(result["deployed"].get(unit, 0)), unit)
		if not restarted:
			client.base_events.disconnect(gone)
		backend.set_down(false)
		_beat()
		assert_eq(heard.count("settled"), 1)
		assert_eq(outcome["deployed"], result["deployed"], "the answer knows what was charged")
		assert_eq(state.online_seq, 1, "once")
	_done()


## A battle that could not be opened: sent as one nobody was in, so another attack may follow.
func test_an_attack_given_up_is_closed() -> void:
	_play()
	_beat()
	var before := state.army.duplicate()
	_raid()
	assert_eq(heard[-1], "ready")
	client.give_up_attack()
	_idle()
	assert_eq(heard.count("settled"), 1)
	assert_eq([outcome["deployed"], outcome["stars"]], [{}, 0])
	assert_eq(state.army, before)
	assert_false(client.is_attacking())
	client.give_up_attack()
	_idle()
	assert_eq(heard.count("settled"), 1, "nothing left to give up")
	_done()


func test_a_game_killed_in_battle_submits_what_it_had() -> void:
	_play()
	_beat()
	_raid()
	_fight(ticket, 4)
	client.tick(client._write_at)
	var id: String = ticket["attack_id"]
	_kill()
	assert_true(client.is_attacking(), "the device's file remembers")
	_beat()
	assert_eq(heard.count("settled"), 1)
	assert_eq(outcome["attack_id"], id)
	assert_eq([outcome["corrected"], outcome["cut_short"], outcome["state"]], [false, true, AttackRules.SETTLED])
	assert_eq(state.army["melee"], 6, "the four it had deployed")
	assert_false(client.is_attacking())
	assert_false(Backend.read_json(FileAccess.get_file_as_string(device_path)).has("attack"))
	# And one found long after its time.
	backend._host.storage.put("guard", client.targets[0]["user_id"], client.targets[0]["user_id"],
		AttackRules.new_guard(catalog, client.targets[0]["user_id"], "none", 0).merged({"shield_until": 0}, true), 0, 0, "", 1)
	heard.clear()
	_raid()
	assert_eq(heard[-1], "ready")
	_fight(ticket, 2)
	client.tick(client._write_at)
	_kill()
	net.at += 5000
	_beat()
	assert_eq(outcome["state"], AttackRules.EXPIRED)
	assert_true(outcome["points"] < 0)
	assert_eq(state.army["melee"], 6, "nothing spent")
	_done()


func test_the_commands_are_written_at_most_once_a_second_and_on_a_pause() -> void:
	_play()
	_beat()
	_raid()
	var written := func() -> int:
		return Backend.read_json(FileAccess.get_file_as_string(device_path))["attack"]["commands"].size()
	client._write_at = 1 << 50
	_fight(ticket, 3)
	client.tick(Time.get_ticks_msec())
	assert_eq(written.call(), 0, "not yet")
	client.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	assert_eq(written.call(), 3)
	_idle()
	_done()


func test_another_devices_session_stops_this_one() -> void:
	_play()
	_beat()
	var user := client.session.user_id
	var guard: Dictionary = backend._host.storage.find("guard", user, user)["value"].merged({"device": "another"}, true)
	backend._host.storage.put("guard", user, user, guard, 0, 0, "", net.at)
	_beat()
	assert_eq(heard[-1], "stopped " + OnlineApi.SUPERSEDED)
	assert_true(client.is_online(), "the session goes on, for the time")
	client.begin_attack("somebody")
	client.scout("somebody")
	_idle()
	assert_eq(heard[-1], "failed " + OnlineApi.SUPERSEDED)
	var beats := heard.size()
	_beat()
	assert_eq(heard.size(), beats, "said once")
	_done()


## Whatever ends the sync ends an attack that is open, and says so: no screen waits for ever.
func test_a_sync_that_stops_ends_the_attack() -> void:
	for reason: String in [OnlineApi.SUPERSEDED, OnlineApi.CONFLICT, OnlineApi.ERR_BAD_BASE]:
		for fought: bool in [false, true]:
			_play()
			_beat()
			_raid()
			var result := _fight(ticket)
			var user := client.session.user_id
			match reason:
				OnlineApi.SUPERSEDED:
					var guard: Dictionary = backend._host.storage.find("guard", user, user)["value"].merged({"device": "another"}, true)
					backend._host.storage.put("guard", user, user, guard, 0, 0, "", net.at)
				OnlineApi.CONFLICT:
					state = World.base(catalog, net.at - 100_000 + 9)
				_:
					state.resources["metal"] = 10_000_000
			client.mark_changed()
			_beat()
			var what := "%s, the battle over: %s" % [reason, fought]
			assert_true(heard.has("failed " + reason) and heard.has("stopped " + reason), "%s: %s" % [what, heard])
			assert_false(client.is_attacking(), what)
			assert_false(Backend.read_json(FileAccess.get_file_as_string(device_path)).has("attack"), what)
			if fought:
				client.submit_attack(result)
				client.note_attack_command({})
				_idle()
				assert_eq(heard.count("failed " + reason), 1, "said once")
				assert_false(heard.has("settled"))


func test_taking_over_is_the_way_out() -> void:
	for reason: String in [OnlineApi.SUPERSEDED, OnlineApi.CONFLICT]:
		_play()
		_beat()
		_raid()
		client.submit_attack(_fight(ticket))
		_idle()
		var user := client.session.user_id
		if reason == OnlineApi.CONFLICT:
			state = World.base(catalog, net.at - 100_000 + 9)
		else:
			var guard: Dictionary = backend._host.storage.find("guard", user, user)["value"].merged({"device": "another"}, true)
			backend._host.storage.put("guard", user, user, guard, 0, 0, "", net.at)
		client.mark_changed()
		_beat()
		assert_eq(client.stopped, reason)
		client.take_over()
		_beat()
		assert_eq([client.stopped, state.online_account, state.online_seq], ["", user, 1], reason)
		assert_eq(backend._host.storage.find("base", user, user)["value"]["sector"]["seed"], state.sector.sector_seed)
		_beat()
		assert_eq(client.stopped, "", "and it stays so")
	# A base ahead of the server, as when the server's file is an old one put back.
	state.apply({"op": "link", "account": client.session.user_id, "seq": 9}, net.at)
	client.mark_changed()
	_beat()
	assert_eq(client.stopped, OnlineApi.CONFLICT)
	client.take_over()
	_beat()
	assert_eq([client.stopped, state.online_seq], ["", 1])
	# Asked for offline, it is done as the session comes.
	backend.set_down(true)
	state = World.base(catalog, net.at - 100_000 + 10)
	client.take_over()
	_beat()
	assert_eq(state.online_account, "")
	backend.set_down(false)
	_beat()
	assert_eq([client.stopped, state.online_account], ["", client.session.user_id])
	_done()


## A take-over asked for while an earlier sync is on its way: that one's answer, whatever it says, does not
## stop it.
func test_a_take_over_is_not_lost_to_an_earlier_answer() -> void:
	for earlier: String in [OnlineApi.CONFLICT, OnlineApi.SUPERSEDED, OnlineApi.ERR_BAD_BASE, OnlineApi.OK]:
		for pumps: int in [0, 1]:
			_play()
			_beat()
			var user := client.session.user_id
			match earlier:
				OnlineApi.CONFLICT:
					state = World.base(catalog, net.at - 100_000 + 9)
				OnlineApi.SUPERSEDED:
					var guard: Dictionary = backend._host.storage.find("guard", user, user)["value"].merged({"device": "another"}, true)
					backend._host.storage.put("guard", user, user, guard, 0, 0, "", net.at)
				OnlineApi.ERR_BAD_BASE:
					state.resources["metal"] = 10_000_000
			client.mark_changed()
			client.wake()
			client.tick(Time.get_ticks_msec())
			for i: int in pumps:
				backend.pump(Time.get_ticks_msec() + Net.LATER, 0)
			assert_true(client._busy, "the earlier one is on its way")
			state = World.base(catalog, net.at - 100_000 + 10)
			client.take_over()
			_idle()
			_beat()
			assert_eq([client.stopped, client._taking_over, state.online_account], ["", false, user], "%s after %d pumps" % [earlier, pumps])
			assert_false(heard.any(func(what: String) -> bool: return what.begins_with("stopped")), "and nothing said to have stopped")
			assert_eq(backend._host.storage.find("base", user, user)["value"]["sector"]["seed"], state.sector.sector_seed)
	# One that is itself refused does stop.
	_play()
	_beat()
	state.resources["metal"] = 10_000_000
	client.take_over()
	_beat()
	assert_eq([client.stopped, client._taking_over], [OnlineApi.ERR_BAD_BASE, false])
	_done()


## Another base takes over in the middle of an attack, at whatever point of it: it is over on both sides,
## and nothing of it comes to the new base.
func test_a_take_over_ends_an_attack() -> void:
	for when: String in ["beginning", "in battle", "submitted"]:
		_play()
		_beat()
		var user := client.session.user_id
		client.begin_attack(client.targets[0]["user_id"])
		if when == "beginning":
			# The sync before it answered, and the beginning itself at the server.
			Net.settle(backend, func() -> bool: return backend._running != null and backend._running.text.contains("attack_begin"))
			assert_true(client._busy and not heard.has("ready"))
		else:
			_idle()
			var result := _fight(ticket)
			if when == "submitted":
				client.submit_attack(result)
		state = World.base(catalog, net.at - 100_000 + 11)
		state.army["melee"] = 3
		var metal := state.resources["metal"]
		client.take_over()
		_idle()
		_beat()
		assert_eq(heard.count("failed " + OnlineApi.TAKEN_OVER), 1, "%s: %s" % [when, heard])
		assert_eq(heard.has("ready"), when != "beginning")
		assert_eq([client.is_attacking(), client.stopped, heard.has("settled")], [false, "", false], when)
		client.submit_attack({"commands": []})
		_idle()
		assert_eq([state.army["melee"], state.resources["metal"]], [3, metal], "%s: the new base is as it was" % when)
		var guard: Dictionary = backend._host.storage.find("guard", user, user)["value"]
		assert_eq(guard["attacking"], {}, when)
		for object: Dictionary in backend._host.storage.all("guard"):
			assert_eq(object["value"]["lock"], {}, when)
		var stored := BaseState.from_dict(catalog, backend._host.storage.find("base", user, user)["value"])
		assert_eq(stored.army["melee"], 3)
	_done()


## A set shown here that no longer stands: the refusal is told, and the set that does is asked for.
func test_a_lapsed_offer_brings_a_new_one() -> void:
	_play()
	_beat()
	for how: String in ["scout", "attack"]:
		var target: String = client.targets[0]["user_id"]
		net.at += 500
		heard.clear()
		if how == "scout":
			client.scout(target)
		else:
			client.begin_attack(target)
		_idle()
		assert_eq(heard, ["failed " + Matchmaking.ERR_NOT_OFFERED, "targets"] as Array[String], how)
		client.scout(client.targets[0]["user_id"])
		_idle()
		assert_eq(heard[-1], "scouted", "from the new set")
	_done()


const KILL := "space-game-test-kill-%d.json"

var _path: String
var _saved: Dictionary
var _moments: Array[Dictionary]


## A game whose three files a kill can be read from: the fake's, the device's, and the base as main saves
## it, whenever events are applied.
func _play_on_files() -> void:
	_path = OS.get_cache_dir().path_join(KILL % OS.get_process_id())
	_moments = []
	client.free()
	DirAccess.remove_absolute(_path)
	catalog = World.online_catalog()
	backend = LocalBackend.new()
	backend.setup(_path, net.clock, FaultPlan.new(), catalog)
	state = World.base(catalog, net.at - 100_000)
	_client()
	_saved = state.to_dict()
	client.base_events.connect(func(_events: Array) -> void: _saved = state.to_dict())
	_beat()


func _snap(moment: String) -> void:
	_moments.append({"moment": moment, "base": JSON.stringify(_saved), "server": FileAccess.get_file_as_string(_path),
		"device": FileAccess.get_file_as_string(device_path)})


## Pumps the client's requests to their end, keeping the files as they lie after every pump, a frame's
## answers told apart from the work behind them.
func _snap_to_the_end() -> void:
	for i: int in 3000:
		if not client._busy:
			break
		backend.pump(Time.get_ticks_msec() + Net.LATER, Net.NEXT_FRAME if i % 2 == 0 else 0)
		_snap("pump %d" % i)
		OS.delay_msec(1)
	assert_false(client._busy, "to the end")


## A fresh server and a fresh client on the files of each moment: the two bases come out one. Gives how
## many different moments there were; `check` is asked of each. `from` is the revision a base in conflict
## was stored at before it took over, when there was one. `first` is asked of each before anything is
## heard from the server.
func _restart_at_every_moment(check: Callable, from: int = -1, first: Callable = func(_moment: String) -> void: pass) -> int:
	client.free()
	var seen := {}
	for moment: Dictionary in _moments:
		var files: String = moment["base"] + moment["server"] + moment["device"]
		if seen.has(files):
			continue
		seen[files] = true
		for file: Array in [[_path, moment["server"]], [device_path, moment["device"]]]:
			var out := FileAccess.open(file[0], FileAccess.WRITE)
			out.store_string(file[1])
			out.close()
		state = BaseState.from_dict(catalog, JSON.parse_string(moment["base"]))
		backend = LocalBackend.new()
		backend.setup(_path, net.clock, FaultPlan.new(), catalog)
		_client()
		first.call(moment["moment"])
		_beat()
		_beat()
		_beat_through_raids()
		if client.stopped == OnlineApi.CONFLICT and backend._host.storage.find("base", state.online_account, state.online_account)["value"]["rev"] == from:
			# The server had not stored the take-over yet, and it was a conflict that was taken over from.
			client.take_over()
			_beat()
		assert_eq([client.stopped, client.is_attacking()], ["", false], moment["moment"])
		var stored := BaseState.from_dict(catalog, backend._host.storage.find("base", state.online_account, state.online_account)["value"])
		stored.advance_to(net.at)
		state.advance_to(net.at)
		assert_eq(JSON.stringify(stored.to_dict()), JSON.stringify(state.to_dict()), moment["moment"])
		check.call(moment["moment"])
		client.free()
	client = OnlineClient.new()
	DirAccess.remove_absolute(_path)
	return seen.size()


## The game killed at any moment round a settlement.
func test_a_kill_at_any_moment_ends_in_step() -> void:
	_play_on_files()
	client.attack_settled.connect(func(_outcome: Dictionary) -> void: _snap("as it settles"))
	client.log_changed.connect(func() -> void: _snap("as the log comes"))
	_snap("in step")
	_raid()
	var result := _fight(ticket)
	client._write_device()
	_snap("in battle")
	client.submit_attack(result)
	_snap_to_the_end()
	assert_true(_moments.any(func(moment: Dictionary) -> bool: return moment["moment"] == "as it settles"))
	# Whatever a kill left, the units there are for another battle are those not deployed: never too many,
	# and none both taken and out.
	var home := func(moment: String) -> void:
		var out := int(client.committed()["units"].get("melee", 0))
		assert_eq(state.army["melee"] - out, 10 - (0 if moment == "in step" else int(result["deployed"]["melee"])), moment)
	var moments := _restart_at_every_moment(func(moment: String) -> void:
		assert_eq(state.online_seq, 0 if moment == "in step" else 1, moment), -1, home)
	assert_true(moments >= 4, "%d different moments" % moments)
	_done()


## The same round a take-over: with two events of the server's not heard yet, and from a base ahead of the
## server's.
func test_a_kill_during_a_take_over_ends_in_step() -> void:
	for how: String in ["two events pending", "the server behind"]:
		_play_on_files()
		var user := client.session.user_id
		if how == "two events pending":
			var base: Dictionary = backend._host.storage.find("base", user, user)["value"].duplicate(true)
			var copy := BaseState.from_dict(catalog, base)
			var events := []
			for n: int in [1, 2]:
				events.append({"op": "defense_loss", "seq": n, "attack_id": "a%d" % n, "loot": {"metal": 10}})
				copy.apply(events[-1], net.at)
			var stored := BaseSnapshot.stored_state(copy, int(base["rev"]) + 1, base["device"])
			backend._host.storage.put("base", user, user, stored, 1, 0, "", net.at)
			backend._host.storage.put("inbox", user, user, {"user_id": user, "events": events}, 0, 0, "", net.at)
			backend._host.changed = true
			HostWork.write_file(_path, backend._host)
		else:
			state.apply({"op": "link", "account": user, "seq": 6}, net.at)
			_saved = state.to_dict()
		var rev: int = backend._host.storage.find("base", user, user)["value"]["rev"] if how == "the server behind" else -1
		_snap("before")
		client.take_over()
		client.tick(Time.get_ticks_msec())
		_snap_to_the_end()
		assert_eq(client.stopped, "", how)
		var moments := _restart_at_every_moment(func(moment: String) -> void:
			assert_eq(state.online_seq, 2 if how == "two events pending" else 0, "%s, %s" % [how, moment]), rev)
		assert_true(moments >= 3, "%s: %d different moments" % [how, moments])
	_done()


## The game started again on its files.
func _start_again() -> void:
	client.free()
	state = BaseState.from_dict(catalog, JSON.parse_string(JSON.stringify(_saved)))
	backend = LocalBackend.new()
	backend.setup(_path, net.clock, FaultPlan.new(), catalog)
	_client()


## Another base in this one's place with no server, and the game closed before there was one: the next start still asks
## for it, however often it is started, so what the server does to a base that is replaced is done.
func test_a_take_over_outlives_the_game() -> void:
	_play_on_files()
	_beat()
	_raid()
	var user := client.session.user_id
	backend.set_down(true)
	state = World.base(catalog, net.at - 100_000 + 7)
	state.apply({"op": "link", "account": user, "seq": 0}, net.at)
	_saved = state.to_dict()
	client.take_over()
	for i: int in 2:
		_start_again()
		assert_true(client._taking_over, "start %d" % i)
	_beat()
	assert_eq([client.stopped, client._taking_over], ["", false])
	assert_eq(backend._host.storage.find("base", user, user)["value"]["sector"]["seed"], state.sector.sector_seed)
	assert_eq(backend._host.storage.find("guard", user, user)["value"]["attacking"], {}, "the last one's attack is over")
	_start_again()
	assert_false(client._taking_over, "asked for once")
	# One noted for a base that never was saved is let go of.
	client.take_over()
	state = World.base(catalog, net.at - 100_000 + 7)
	state.apply({"op": "link", "account": user, "seq": 0}, net.at)
	client._claim["sector"] = 5
	client._write_device()
	_saved = state.to_dict()
	_start_again()
	_beat()
	assert_eq([client.stopped, client._claim], ["", {}])
	_done()


## The note of a take-over the game was closed on goes with any answer: one the server refuses is not asked for at the
## next start.
func test_a_refused_take_over_is_not_asked_for_again() -> void:
	_play_on_files()
	state.resources["metal"] = 10_000_000
	client.take_over()
	assert_true(Backend.read_json(FileAccess.get_file_as_string(device_path)).has("taking_over"))
	_beat()
	assert_eq([client.stopped, client._claim], [OnlineApi.ERR_BAD_BASE, {}])
	assert_false(Backend.read_json(FileAccess.get_file_as_string(device_path)).has("taking_over"))
	_start_again()
	assert_false(client._taking_over)
	_done()


## Asked for with no server and the game closed: the next start asks for it still, over raids due on the last base and
## from a run that never had a session. But once the account has gone on from another device it is an ordinary
## start, which stops, and the newer base stays.
func test_a_take_over_of_an_earlier_run_never_undoes_a_newer_base() -> void:
	for how: String in ["nothing since", "raids due", "gone on elsewhere"]:
		_play_on_files()
		_beat()
		client._write_device()
		var user := client.session.user_id
		_start_again()
		backend.set_down(true)
		_beat()
		state = World.base(catalog, net.at - 100_000 + 7)
		state.apply({"op": "link", "account": user, "seq": 0}, net.at)
		_saved = state.to_dict()
		client.take_over()
		var host := HostWork.read_file(_path)
		if how == "raids due":
			var guard: Dictionary = host.storage.find("guard", user, user)["value"].merged({"shield_until": 0}, true)
			host.storage.put("guard", user, user, guard, 0, 0, "", net.at)
			net.at += 5000
		elif how == "gone on elsewhere":
			var newer := World.base(catalog, net.at - 100_000 + 9)
			newer.resources["metal"] = 77
			var rev: int = host.storage.find("base", user, user)["value"]["rev"]
			host.storage.put("base", user, user, BaseSnapshot.stored_state(newer, rev + 1, "another"), 1, 0, "", net.at)
		client.free()
		client = OnlineClient.new()
		host.changed = true
		assert_true(HostWork.write_file(_path, host))
		_start_again()
		assert_true(client._taking_over and client._is_claim_kept)
		_beat()
		if how == "raids due":
			assert_true(client.is_raided() and client._taking_over)
			_beat_through_raids()
		var stored: Dictionary = backend._host.storage.find("base", user, user)["value"]
		if how != "gone on elsewhere":
			assert_eq([client.stopped, client._claim, stored["sector"]["seed"]], ["", {}, state.sector.sector_seed], how)
			continue
		assert_eq([client.stopped, client._claim, int(stored["resources"]["metal"])], [OnlineApi.CONFLICT, {}, 77])
		_start_again()
		assert_false(client._taking_over)
		_beat()
		assert_eq([client.stopped, int(backend._host.storage.find("base", user, user)["value"]["resources"]["metal"])], [OnlineApi.CONFLICT, 77])
		client.take_over()
		_beat()
		assert_eq([client.stopped, backend._host.storage.find("base", user, user)["value"]["sector"]["seed"]], ["", state.sector.sector_seed],
			"pressed now it is taken")
	_done()


## Where the server had lost its copy the base is stored again with the number it had, and counts of what devices put
## there run from below 0. A take-over the game was closed on is remembered and held to them all the same.
func test_a_take_over_of_an_earlier_run_after_a_lost_copy() -> void:
	for how: String in ["nothing since", "gone on elsewhere", "never in step"]:
		var seed_then := 0
		_play_on_files()
		_beat()
		var user := client.session.user_id
		state.apply({"op": "link", "account": user, "seq": 6}, net.at)
		_saved = state.to_dict()
		var host := HostWork.read_file(_path)
		for collection: String in ["base", "inbox"]:
			host.storage.remove(collection, user, user)
		_put_server(host)
		_start_again()
		_beat()
		assert_eq([client.stopped, client._known], ["", -5])
		if how == "never in step":
			client._known = OnlineClient.NEVER_KNOWN
			seed_then = backend._host.storage.find("base", user, user)["value"]["sector"]["seed"]
		client._write_device()
		_start_again()
		backend.set_down(true)
		_beat()
		state = World.base(catalog, net.at - 100_000 + 7)
		state.apply({"op": "link", "account": user, "seq": 6}, net.at)
		_saved = state.to_dict()
		client.take_over()
		var seed_now: int = state.sector.sector_seed if how != "never in step" else seed_then
		if how == "gone on elsewhere":
			host = HostWork.read_file(_path)
			var newer := World.base(catalog, net.at - 100_000 + 9)
			newer.apply({"op": "link", "account": user, "seq": 6}, net.at)
			seed_now = newer.sector.sector_seed
			host.storage.put("base", user, user, BaseSnapshot.stored_state(newer, 2, "another"), 1, 0, "", net.at)
			_put_server(host)
		_start_again()
		assert_true(client._taking_over and client._is_claim_kept, how)
		_beat()
		assert_eq([client.stopped, client._claim, backend._host.storage.find("base", user, user)["value"]["sector"]["seed"]],
			["" if how == "nothing since" else OnlineApi.CONFLICT, {}, seed_now], how)
	_done()


## The server's file made `host`'s, with no game on it.
func _put_server(host: OnlineHost) -> void:
	client.free()
	client = OnlineClient.new()
	host.changed = true
	assert_true(HostWork.write_file(_path, host))


## A refusal that says nothing about the base leaves the take-over to the next start, as of a game that is too old and
## then updated.
func test_a_take_over_a_game_too_old_asked_for_waits() -> void:
	for reason: String in [OnlineApi.ERR_UPDATE, AttackRules.ERR_NO_RULES]:
		_play_on_files()
		_beat()
		var user := client.session.user_id
		state = World.base(catalog, net.at - 100_000 + 7)
		_saved = state.to_dict()
		if reason == OnlineApi.ERR_UPDATE:
			client._stamp = "0-older"
			client.take_over()
			_beat()
		else:
			client.take_over()
			client._stop(reason)
		assert_eq([client.stopped, client._claim.is_empty()], [reason, false])
		_start_again()
		assert_true(client._taking_over, reason)
		_beat()
		assert_eq([client.stopped, client._claim, backend._host.storage.find("base", user, user)["value"]["sector"]["seed"]],
			["", {}, state.sector.sector_seed], reason)
	_done()


func test_another_base_in_its_place() -> void:
	_play()
	_beat()
	var account := state.online_account
	# A new base tied to the account where the last left off, as main ties one.
	state = World.base(catalog, net.at - 100_000 + 7)
	state.apply({"op": "link", "account": account, "seq": 0}, net.at)
	client.mark_changed()
	_beat()
	assert_eq(client.stopped, "")
	assert_eq(backend._host.storage.find("base", account, account)["value"]["sector"]["seed"], state.sector.sector_seed)
	# One that is not is a conflict.
	state = World.base(catalog, net.at - 100_000 + 8)
	client.mark_changed()
	_beat()
	assert_eq(client.stopped, OnlineApi.CONFLICT)
	_done()


func test_a_base_the_server_will_not_take_stops_the_sync() -> void:
	_play()
	_beat()
	state.resources["metal"] = 10_000_000
	client.mark_changed()
	_beat()
	assert_eq(client.stopped, OnlineApi.ERR_BAD_BASE)
	_done()


## Every request under heavy faults, a raid at a time: whatever is lost on the way, the base ends equal
## to the server's copy and no raid is settled twice.
func test_raids_under_heavy_faults() -> void:
	_play()
	_beat()
	backend.faults.fail_per_mille = 200
	backend.faults.lose_per_mille = 200
	var settled := 0
	for i: int in 20:
		net.at += 200
		for target: Dictionary in client.targets:
			var id: String = target["user_id"]
			backend._host.storage.put("guard", id, id, AttackRules.new_guard(catalog, id, "none", 0).merged({"shield_until": 0}, true), 0, 0, "", 1)
		state.army["melee"] = 10
		client.mark_changed()
		heard.clear()
		if not client.is_attacking() and client.is_online() and not client.targets.is_empty():
			_raid()
			if heard.has("ready"):
				client.submit_attack(_fight(ticket))
		for beat: int in 3:
			_beat()
		assert_true(heard.count("settled") <= 1)
		settled += heard.count("settled")
	backend.faults.fail_per_mille = 0
	backend.faults.lose_per_mille = 0
	_beat()
	_beat()
	assert_eq(client.stopped, "")
	assert_true(settled >= 5, "%d of twenty settled" % settled)
	var stored := BaseState.from_dict(catalog, backend._host.storage.find("base", state.online_account, state.online_account)["value"])
	stored.advance_to(net.at)
	state.advance_to(net.at)
	assert_eq(JSON.stringify(stored.to_dict()), JSON.stringify(state.to_dict()))
	assert_eq(state.online_seq, backend._host.storage.all("attacks").filter(func(object: Dictionary) -> bool:
		return object["value"]["state"] == AttackRules.SETTLED).size())
	_done()


# --- Requests lost -------------------------------------------------------------------

## A backend whose socket closes with any request that is lost, as one connection for everything does.
class OneConnection extends LocalBackend:
	func _send(kind: Kind, call_name: String, args: Dictionary) -> BackendResult:
		var result := await super(kind, call_name, args)
		if result.code in [BackendResult.OFFLINE, BackendResult.TIMEOUT]:
			_close_socket("the connection broke")
		return result


func _play_on_one_connection() -> void:
	_play()
	client.free()
	backend = OneConnection.new()
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	_client()
	client.status_changed.connect(func(status: OnlineClient.Status) -> void: statuses.append(status))
	_beat()
	statuses.clear()


func _next_attempt() -> int:
	return client._next_at - Time.get_ticks_msec()


func test_a_request_that_gets_through_in_three_keeps_the_session() -> void:
	_play_on_one_connection()
	var opened := [0]
	backend.socket_opened.connect(func() -> void: opened[0] += 1)
	for lost: int in OnlineClient.TRIES:
		for outcome: FaultPlan.Outcome in [FaultPlan.Outcome.FAIL, FaultPlan.Outcome.LOSE]:
			opened[0] = 0
			backend.faults.next.clear()
			for i: int in lost:
				backend.faults.next.append(outcome)
			client.scout(client.targets[0]["user_id"])
			_idle()
			assert_eq([heard[-1], client.is_online(), opened[0]], ["scouted", true, 1 if lost > 0 else 0], "%d lost" % lost)
			assert_true(_next_attempt() > 30_000, "the next beat is as far off as it was")
	assert_eq(statuses.size(), 0, "the game never hears that it is offline")
	# The socket opened again takes pushes.
	client._next_at = 1 << 50
	backend._host.push(client.session.user_id, {"id": "n", "code": OnlineApi.NOTICE_ATTACKED})
	client.refresh_log()
	_idle()
	assert_eq(client._next_at, 0, "told, it asks at once")
	_done()


func test_a_lost_request_of_any_kind_is_followed_by_an_attempt_soon() -> void:
	for how: String in ["find", "scout", "attack", "socket"]:
		_play_on_one_connection()
		backend.faults.down = true
		match how:
			"find":
				client.find_targets()
			"scout":
				client.scout(client.targets[0]["user_id"])
			"attack":
				client.begin_attack(client.targets[0]["user_id"])
			"socket":
				# Through at last, and then no socket to be had.
				backend.faults.down = false
				backend.faults.next = [FaultPlan.Outcome.LOSE, FaultPlan.Outcome.NONE, FaultPlan.Outcome.FAIL,
					FaultPlan.Outcome.FAIL, FaultPlan.Outcome.FAIL]
				client.scout(client.targets[0]["user_id"])
		_idle()
		assert_eq(client.status, OnlineClient.Status.OFFLINE, how)
		assert_true(_next_attempt() > 0 and _next_attempt() <= OnlineClient.RETRY_MIN_SECONDS * 1000, "%s: in %d ms" % [how, _next_attempt()])
		backend.faults.down = false
		_beat()
		assert_true(client.is_online(), how)
	_done()


## A server that signs everybody in and never gets through a sync is asked less and less.
func test_a_server_that_fails_every_sync_is_asked_by_the_back_off() -> void:
	_play()
	client.free()
	var server := NoSync.new()
	backend = server
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	_client()
	var waits: Array[int] = []
	for i: int in 7:
		_beat()
		assert_eq(client.status, OnlineClient.Status.OFFLINE)
		waits.append(roundi(_next_attempt() / 1000.0))
	assert_eq(waits, [2, 4, 8, 16, 32, 60, 60] as Array[int])
	assert_eq(server.asked, 7 * OnlineClient.TRIES)
	server.failing = false
	_beat()
	assert_true(client.is_online())
	server.failing = true
	client.mark_changed()
	_beat()
	assert_eq(client.status, OnlineClient.Status.OFFLINE)
	assert_true(_next_attempt() <= OnlineClient.RETRY_MIN_SECONDS * 1000, "from the start again after a session that worked")
	_done()


class NoSync extends LocalBackend:
	var failing: bool = true
	var asked: int = 0

	func _send(kind: Kind, call_name: String, args: Dictionary) -> BackendResult:
		if failing and args.get("id") == "base_sync":
			asked += 1
			faults.next = [FaultPlan.Outcome.LOSE]
		return await super(kind, call_name, args)


# --- A server that is not believed ----------------------------------------------------

const WRONG := [null, true, 7, -3, 1.5, "a text", [], [1], [[]], {}, {"a": "b"}]


## A server whose answer to one call is bent on its way: `bend` takes the payload and gives another.
class Bent extends LocalBackend:
	var target: String = ""
	var bend: Callable
	var bent: int = 0

	func _send(kind: Kind, call_name: String, args: Dictionary) -> BackendResult:
		var result := await super(kind, call_name, args)
		var name: String = args["id"] if call_name == "rpc" else call_name
		if result.ok and name == target:
			bent += 1
			result.payload = bend.call(result.payload.duplicate(true))
		return result


## Every place in a payload: [path, value], a list's first entry standing for all of it.
func _places(value: Variant, path: Array = []) -> Array:
	var found := []
	if typeof(value) == TYPE_DICTIONARY:
		for key: String in value:
			found.append([path + [key], value[key]])
			found.append_array(_places(value[key], path + [key]))
	elif typeof(value) == TYPE_ARRAY and not (value as Array).is_empty():
		found.append([path + [0], value[0]])
		found.append_array(_places(value[0], path + [0]))
	return found


static func _put(payload: Dictionary, path: Array, value: Variant, erase: bool) -> Dictionary:
	var inside: Variant = payload
	for key: Variant in path.slice(0, -1):
		inside = inside[key]
	if erase and typeof(inside) == TYPE_DICTIONARY:
		inside.erase(path[-1])
	else:
		inside[path[-1]] = value
	return payload


func test_every_shape_takes_its_answer_and_no_bent_one_raises() -> void:
	_play()
	client.free()
	var server := Bent.new()
	backend = server
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	_client()
	# The answers as they are, one of each call.
	var seen := {}
	server.bend = func(payload: Dictionary) -> Dictionary:
		seen[server.target] = payload
		return payload
	var steps: Dictionary[String, Callable] = {
		"authenticate": func() -> void:
			client._lose_session()
			client.wake(),
		"ping": func() -> void:
			client._lose_session()
			client.wake(),
		"base_sync": func() -> void: client.wake(),
		"targets_find": func() -> void: client.find_targets(),
		"target_scout": func() -> void: client.scout(client.targets[0]["user_id"]),
		"list_objects": func() -> void: client.refresh_log(),
		"replay_get": func() -> void: client.fetch_replay(client.battle_log[0]["attack_id"]),
		"league_board": func() -> void: client.refresh_board(),
	}
	server.target = "ping"
	_beat()
	server.target = "attack_begin"
	_raid()
	server.target = "attack_submit"
	client.submit_attack(_fight(ticket))
	_idle()
	assert_eq(heard.count("settled"), 1)
	for step: String in steps:
		server.target = step
		steps[step].call()
		client.tick(Time.get_ticks_msec())
		_idle()
		assert_true(seen.has(step), step + " is asked")
	var tried := 0
	for call_name: String in seen:
		var shape: Variant = OnlineShapes.SESSION if call_name == "authenticate" else OnlineShapes.LOG
		var is_rpc := OnlineShapes.RPCS.has(call_name)
		for place: Array in _places(seen[call_name]):
			for wrong: Variant in WRONG + ["(missing)"]:
				var bent := _put((seen[call_name] as Dictionary).duplicate(true), place[0], wrong, typeof(wrong) == TYPE_STRING and wrong == "(missing)")
				var taken := OnlineShapes.is_answer(call_name, bent) if is_rpc else OnlineShapes.fits(bent, shape)
				tried += 1
				# One of the parts at the top, bent, is never an answer.
				if (place[0] as Array).size() == 1 and place[0][0] in _parts(call_name) and typeof(wrong) != typeof(place[1]):
					assert_false(taken, "%s: %s as %s" % [call_name, place[0], str(wrong)])
				if taken or not steps.has(call_name):
					continue
				# Through the client: nothing of it is taken, and the next good one is.
				var kept := _kept()
				server.target = call_name
				server.bend = func(_payload: Dictionary) -> Dictionary: return bent
				server.bent = 0
				heard.clear()
				steps[call_name].call()
				client.tick(Time.get_ticks_msec())
				_idle()
				assert_true(server.bent > 0, call_name)
				assert_eq(_kept(), kept, "%s: %s as %s" % [call_name, place[0], str(wrong)])
				assert_false(heard.has("scouted") or heard.has("targets") and call_name == "targets_find", call_name)
				server.target = ""
				client.wake()
				client.tick(Time.get_ticks_msec())
				_idle()
				assert_true(client.is_online() and client.stopped == "", "%s: found again" % call_name)
	assert_true(tried > 1000, "%d tried" % tried)
	_done()


func _parts(call_name: String) -> Array:
	if call_name == "authenticate":
		return OnlineShapes.SESSION.keys()
	if call_name == "list_objects":
		return OnlineShapes.LOG.keys()
	return (OnlineShapes.RPCS[call_name] as Dictionary).keys()


## What the client and its base know, as text.
func _kept() -> String:
	return JSON.stringify([client.targets, client.targets_refresh_at, client.player, client.shield_until, client.battle_log,
		client.session.user_id, client._scouted, client.board, state.to_dict()])


func test_a_bent_answer_to_an_attack_fails_it_whole() -> void:
	for call_name: String in ["attack_begin", "attack_submit"]:
		for part: String in OnlineShapes.RPCS[call_name]:
			_play()
			client.free()
			var server := Bent.new()
			backend = server
			backend.setup("", net.clock, FaultPlan.new(), catalog)
			_client()
			_beat()
			server.bend = func(payload: Dictionary) -> Dictionary: return _put(payload, [part], 1.5, false)
			server.target = call_name
			heard.clear()
			_raid()
			if call_name == "attack_submit":
				var before := JSON.stringify(state.to_dict())
				client.submit_attack(_fight(ticket))
				Net.settle(backend, func() -> bool: return server.bent > 0 and not client.is_attacking())
				assert_eq(JSON.stringify(state.to_dict()), before, "nothing of it is taken")
				_idle()
			assert_true(heard.has("failed " + BackendResult.INTERNAL), "%s of %s: %s" % [part, call_name, heard])
			assert_false(heard.has("settled") or client.is_attacking())
			server.target = ""
			_beat()
			assert_eq([client.stopped, state.online_seq], ["", 1 if call_name == "attack_submit" else 0], "the next sync brings what was done")
	_done()


## What the client reads of an event goes by its op, and a row stored before rows had a stamp is one still.
func test_events_and_rows_have_what_is_read_of_them() -> void:
	var settled := {"op": "attack_settled", "seq": 1, "attack_id": "a", "deployed": {"melee": 1}, "abilities_used": {}, "loot": {}}
	var loss := {"op": "defense_loss", "seq": 1, "attack_id": "a", "loot": {"metal": 1}}
	var link := {"op": "link", "seq": 1, "account": "ann"}
	for event: Dictionary in [settled, loss, link]:
		assert_true(OnlineShapes.is_answer("base_sync", {"status": OnlineApi.EVENTS, "events": [link, event], "more": false}), event["op"])
		for part: String in event:
			for wrong: Variant in WRONG:
				if part == "op" or typeof(wrong) == typeof(event[part]) and typeof(wrong) != TYPE_DICTIONARY or typeof(wrong) == TYPE_DICTIONARY \
						and wrong.is_empty():
					continue
				var bent := event.duplicate()
				bent[part] = wrong
				assert_false(OnlineShapes.is_answer("base_sync", {"status": OnlineApi.EVENTS, "events": [link, bent], "more": false}),
					"%s: %s as %s" % [event["op"], part, str(wrong)])
	assert_false(OnlineShapes.is_answer("base_sync", {"status": OnlineApi.EVENTS, "events": [link]}), "whether there is more")
	var row := {"attack_id": "a", "side": "attack", "opponent": "bob", "opponent_name": "Bob", "stars": 1, "destruction": 50,
		"loot": {}, "bonus": {}, "points": 5, "at": 9}
	assert_true(OnlineShapes.fits(row, OnlineShapes.ROW))
	assert_true(OnlineShapes.fits(row.merged({"battle_rules": "1-abc"}), OnlineShapes.ROW))
	assert_false(OnlineShapes.fits(row.merged({"battle_rules": null}), OnlineShapes.ROW))


## What a battle with a garrison adds is optional everywhere, and amounts wherever it is.
func test_a_garrison_has_its_shape_wherever_it_is() -> void:
	var defender := {"buildings": [], "resources": {}}
	var result := {"stars": 0, "destruction": 0, "ticks": 1, "hash": 1, "loot": {}, "deployed": {}, "abilities_used": {}}
	var row := {"attack_id": "a", "side": "defense", "opponent": "bob", "opponent_name": "Bob", "stars": 1, "destruction": 50,
		"loot": {}, "bonus": {}, "points": 5, "at": 9}
	for place: Array in [[result, OnlineShapes.RESULT, "garrison_lost"], [row, OnlineShapes.ROW, "reinforcements"],
			[{"attack_id": "a", "loot": {}}, OnlineShapes.EVENTS["defense_loss"], "reinforcements"]]:
		assert_true(OnlineShapes.fits(place[0], place[1]), "left out")
		for good: Dictionary in [{}, {"melee": 2}]:
			assert_true(OnlineShapes.fits(place[0].merged({place[2]: good}), place[1]))
		for wrong: Variant in [null, 3, "x", [], {"melee": -1}, {"melee": 1.5}, {"melee": {}}]:
			assert_false(OnlineShapes.fits(place[0].merged({place[2]: wrong}), place[1]), "%s as %s" % [place[2], str(wrong)])
	assert_true(OnlineShapes.fits(defender, OnlineShapes.DEFENDER))
	assert_true(OnlineShapes.fits(defender.merged({"garrison": {"units": {"melee": 2}, "unit_levels": {"melee": 1}}}), OnlineShapes.DEFENDER))
	for wrong: Variant in [null, 3, [], {}, {"units": {}}, {"units": {"melee": -1}, "unit_levels": {}}, {"units": {}, "unit_levels": []}]:
		assert_false(OnlineShapes.fits(defender.merged({"garrison": wrong}), OnlineShapes.DEFENDER), str(wrong))


func test_notices_of_any_shape_are_heard() -> void:
	_beat()
	for wrong: Variant in WRONG:
		for notice: Dictionary in [{"code": wrong}, {}]:
			client._next_at = 1 << 50
			client._on_notice(notice)
			assert_eq(client._next_at, 1 << 50, str(wrong))
	client._on_notice({"code": OnlineApi.NOTICE_ATTACKED})
	assert_eq(client._next_at, 0)
	_done()


## A server whose time cannot be right moves nothing: there is no session with it, the client says why, and it
## tries again by the back-off.
func test_a_server_with_an_impossible_clock_is_not_played_on() -> void:
	var device := int(Time.get_unix_time_from_system())
	time.override = Callable()
	for off: int in [TimeSource.BELIEVED_SECONDS + 100, -TimeSource.BELIEVED_SECONDS - 100, Backend.MAX_NUMBER - device - 4000]:
		net.at = device + off
		client._retry_seconds = OnlineClient.RETRY_MIN_SECONDS
		var waits: Array[int] = []
		for i: int in 3:
			_beat()
			assert_eq([client.status, client.offline_reason], [OnlineClient.Status.OFFLINE, OnlineApi.ERR_CLOCK], "%+d s" % off)
			waits.append(roundi((client._next_at - Time.get_ticks_msec()) / 1000.0))
		assert_eq(waits, [2, 4, 8] as Array[int])
		assert_true(absi(time.now() - device) < 60, "the clock is the device's still")
	assert_false(statuses.has(OnlineClient.Status.ONLINE))
	net.at = device + 100
	_beat()
	assert_eq([client.status, client.offline_reason], [OnlineClient.Status.ONLINE, ""])
	# One whose clock jumps in a session: the time goes on from where it was.
	net.at = device + 40 * 24 * 3600
	_beat()
	assert_eq([client.status, client.offline_reason], [OnlineClient.Status.OFFLINE, OnlineApi.ERR_CLOCK])
	assert_true(absi(time.now() - device - 100) < 60)
	backend.set_down(true)
	_beat()
	assert_eq(client.offline_reason, "", "a server not found is only that")


## Away for a while: the first sync answers before any raid is fought, and what comes is told of once.
func test_raids_while_away() -> void:
	_play()
	_beat()
	_go_away()
	heard.clear()
	client.wake()
	client.tick(Time.get_ticks_msec())
	Net.settle(backend, func() -> bool: return client.is_raided())
	assert_true(client.is_raided() and not heard.has("defense_loss"), "more are being fought")
	_idle()
	_beat_through_raids()
	_beat()
	assert_eq(heard.count("defense_loss"), 3)
	assert_true(heard.rfind("log") > heard.rfind("defense_loss"), "the log follows the last of them")
	assert_true(heard.rfind("targets") > heard.rfind("defense_loss"), "and the players offered")
	assert_eq(client.untold_defenses().size(), 3)
	assert_true(client.shield_until > 0)
	var stored := BaseState.from_dict(catalog, backend._host.storage.find("base", state.online_account, state.online_account)["value"])
	assert_eq(stored.resources, state.resources)
	client.told_defenses(client.untold_defenses())
	assert_eq(client.untold_defenses(), [])
	_kill()
	_beat()
	assert_eq([client.battle_log.size(), client.untold_defenses()], [3, []], "nor by the next start")
	client.raid_me()
	_idle()
	assert_eq(client.untold_defenses().size(), 1, "one asked for")
	_done()


## The game killed at any moment of coming back to raids: the same raids, each once.
func test_a_kill_at_any_moment_of_the_raids_ends_in_step() -> void:
	_play_on_files()
	_go_away()
	_saved = state.to_dict()
	HostWork.write_file(_path, backend._host)
	_snap("away")
	for i: int in 10:
		client.wake()
		client.tick(Time.get_ticks_msec())
		_snap_to_the_end()
		if not client.is_raided():
			break
	var ids := func() -> Array:
		var keys := backend._host.storage.all("attacks").map(func(object: Dictionary) -> Array:
			return [object["key"], object["value"]["result"]["hash"]])
		keys.sort()
		return keys
	var raids: Array = ids.call()
	assert_eq(raids.size(), 3)
	var moments := _restart_at_every_moment(func(moment: String) -> void:
		assert_eq(state.online_seq, 3, moment)
		assert_eq(ids.call(), raids, moment)
		assert_eq(client.untold_defenses().size(), 3, moment))
	assert_true(moments >= 6, "%d different moments" % moments)
	_done()


func test_raids_while_away_under_heavy_faults() -> void:
	_play()
	_beat()
	var fell := 0
	for i: int in 6:
		_go_away()
		backend.faults.fail_per_mille = 200
		backend.faults.lose_per_mille = 200
		for beat: int in 4:
			_beat()
		backend.faults.fail_per_mille = 0
		backend.faults.lose_per_mille = 0
		_beat()
		_beat_through_raids()
		_beat()
		fell = backend._host.storage.all("attacks").size()
		assert_eq([client.stopped, state.online_seq], ["", fell])
		assert_eq(client.untold_defenses().size(), fell)
	assert_true(fell >= 12, "%d raids" % fell)
	var stored := BaseState.from_dict(catalog, backend._host.storage.find("base", state.online_account, state.online_account)["value"])
	stored.advance_to(net.at)
	state.advance_to(net.at)
	assert_eq(JSON.stringify(stored.to_dict()), JSON.stringify(state.to_dict()))
	_done()


## The device's clock moved by hand, days off and back.
class MovedDevice extends TimeSource:
	var off: int = 0

	func device_now() -> int:
		return super() + off


## Runs `ask` with the answer to `call_name` refused for its time `times` times, the device's clock or the
## server's having jumped as it came and stood right again by the next: how often it was refused.
func _refused_for_its_time(server: Bent, call_name: String, how: String, times: int, ask: Callable) -> int:
	var refused := [0]
	var moved := time as MovedDevice
	server.target = call_name
	server.bend = func(payload: Dictionary) -> Dictionary:
		moved.off = 0
		if refused[0] < times:
			refused[0] += 1
			if how == "device":
				moved.off = 40 * 24 * 3600
			else:
				payload["server_time"] += 40 * 24 * 3600
		return payload
	ask.call()
	_idle()
	moved.off = 0
	return refused[0]


func _play_by_the_clock() -> Bent:
	time = MovedDevice.new()
	net.at = int(Time.get_unix_time_from_system())
	_play()
	client.free()
	var server := Bent.new()
	backend = server
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	# Nobody raids: hours pass in these tests, and what they count is the attack's.
	server._rpcs.is_raider = Callable()
	_client()
	_beat()
	heard.clear()
	return server


func test_an_attack_submitted_to_a_clock_not_believed_is_submitted_again() -> void:
	for how: String in ["device", "server"]:
		var server := _play_by_the_clock()
		_raid()
		var result := _fight(ticket)
		heard.clear()
		assert_eq(_refused_for_its_time(server, "attack_submit", how, 1, client.submit_attack.bind(result)), 1)
		assert_eq([client.status, client.offline_reason], [OnlineClient.Status.OFFLINE, OnlineApi.ERR_CLOCK], how)
		assert_true(client.is_attacking() and heard.is_empty(), "%s: kept, and nothing said of it: %s" % [how, heard])
		assert_true(Backend.read_json(FileAccess.get_file_as_string(device_path)).has("attack"), "in the device's file too")
		_beat()
		assert_eq([heard.count("settled"), heard.has("failed " + BackendResult.INTERNAL), client.is_attacking()], [1, false, false], how)
		assert_eq([outcome["corrected"], outcome["stars"], state.online_seq], [false, result["stars"], 1], "as it was fought, once")
		assert_eq(outcome["deployed"], result["deployed"])
	_done()


## A beginning refused for its time has failed, there and then: nothing of it waits for a later session.
func test_an_attack_begun_by_a_clock_not_believed_has_failed() -> void:
	for how: String in ["device", "server"]:
		var server := _play_by_the_clock()
		var target: String = client.targets[0]["user_id"]
		assert_eq(_refused_for_its_time(server, "attack_begin", how, 1, client.begin_attack.bind(target)), 1)
		assert_eq(heard, ["failed " + BackendResult.TIMEOUT] as Array[String], how)
		assert_eq([client.status, client.offline_reason], [OnlineClient.Status.OFFLINE, OnlineApi.ERR_CLOCK])
		assert_eq([client.is_attacking(), client.committed()], [false, {"units": {}, "abilities": {}}], "no unit is out on it")
		assert_false(Backend.read_json(FileAccess.get_file_as_string(device_path)).has("attack"))
		# The clock right again, a first sync that fails or does not: the game hears no more of it.
		server.target = "base_sync"
		server.bend = func(_payload: Dictionary) -> Dictionary: return {}
		_beat()
		server.target = ""
		for i: int in 3:
			_beat()
		assert_true(client.is_online())
		assert_eq([heard.count("ready"), client.is_attacking()], [0, false], how)
		# At the server it stands until its time is up, and costs a defeat.
		client.begin_attack(target)
		_idle()
		assert_true(heard.has("failed " + Matchmaking.ERR_NOT_OFFERED), "its set is used up: %s" % str(heard))
		var points: int = client.player["points"]
		net.at += 2000
		(time as MovedDevice).off = net.at - int(Time.get_unix_time_from_system())
		_beat()
		client.mark_changed()
		_beat()
		assert_true(client.player["points"] < points, "%d, then %d points" % [points, client.player["points"]])
	_done()


## A take-over asked for while the beginning is on its way, whose answer is then refused for its time.
func test_a_take_over_during_a_beginning_refused_for_its_time() -> void:
	var server := _play_by_the_clock()
	server.target = "attack_begin"
	server.bend = func(payload: Dictionary) -> Dictionary:
		client.take_over()
		payload["server_time"] += 40 * 24 * 3600
		return payload
	client.begin_attack(client.targets[0]["user_id"])
	_idle()
	server.target = ""
	for i: int in 3:
		_beat()
	assert_eq([heard.count("ready"), heard.count("failed " + BackendResult.TIMEOUT), client.is_attacking()], [0, 1, false], str(heard))
	assert_true(client.is_online() and client.stopped == "")
	_done()


## A ticket is a battle only while its time runs: one whose answer came after it is a failure.
func test_a_ticket_past_its_end_is_no_battle() -> void:
	for past: int in [-1, 0, 7130]:
		var server := _play_by_the_clock()
		server.target = "attack_begin"
		server.bend = func(payload: Dictionary) -> Dictionary:
			payload["expires_at"] = time.now() - past
			return payload
		client.begin_attack(client.targets[0]["user_id"])
		_idle()
		if past < 0:
			assert_eq([heard, client.is_attacking()], [["ready"] as Array[String], true], "a second left")
		else:
			assert_eq([heard, client.is_attacking()], [["failed " + BackendResult.TIMEOUT] as Array[String], false], "%d s ago" % past)
	_done()


## What happened to a base left for long comes a page at a time, every page at once: each event is applied
## once, in order, and the base ends as the server's copy.
func test_a_long_backlog_of_events_is_drained_at_once() -> void:
	const EVENTS := 7000
	_play()
	_beat()
	client.mark_changed()
	_beat()
	var user := client.session.user_id
	var rpcs := {"asked": 0}
	var copy := BaseState.from_dict(catalog, backend._host.storage.find("base", user, user)["value"])
	var stored: Dictionary = backend._host.storage.find("base", user, user)["value"]
	var events := []
	for i: int in EVENTS:
		var event := {"op": "defense_loss", "seq": copy.online_seq + 1, "attack_id": "a%d" % i, "loot": {"metal": i % 3 / 2}}
		assert_eq(copy.apply(event, net.at), "")
		events.append(event)
	backend._host.storage.put("base", user, user, BaseSnapshot.stored_state(copy, stored["rev"] + 1, stored["device"]), 1, 0, "", net.at)
	backend._host.storage.put("inbox", user, user, {"user_id": user, "events": events}, 0, 0, "", net.at)
	var seqs: Array[int] = []
	client.base_events.connect(func(page: Array) -> void:
		rpcs["asked"] += 1
		assert_true(page.size() <= OnlineApi.EVENTS_SENT)
		for event: Dictionary in page:
			seqs.append(event["seq"]))
	_beat()
	assert_eq(rpcs["asked"], EVENTS / OnlineApi.EVENTS_SENT, "in one beat")
	assert_eq(seqs, range(1, EVENTS + 1) as Array[int], "each once and in order")
	assert_eq([client.stopped, state.online_seq], ["", EVENTS])
	var there := BaseState.from_dict(catalog, backend._host.storage.find("base", user, user)["value"])
	assert_eq(JSON.stringify(state.to_dict()), JSON.stringify(there.to_dict()))
	assert_eq(backend._host.storage.find("inbox", user, user)["value"]["events"], [], "nothing is left waiting")
	_done()


## A server that gives the same full page again and again holds nobody up: only a page that moved the base on
## is worth asking after at once.
func test_a_page_given_again_and_again_ends_the_sync() -> void:
	_play()
	client.free()
	var server := Bent.new()
	backend = server
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	_client()
	_beat()
	var page := []
	for i: int in OnlineApi.EVENTS_SENT:
		page.append({"op": "defense_loss", "seq": 0, "attack_id": "a", "loot": {}})
	server.target = "base_sync"
	server.bend = func(payload: Dictionary) -> Dictionary:
		return {"status": OnlineApi.EVENTS, "events": page, "more": false, "server_time": payload["server_time"]}
	server.bent = 0
	_beat()
	assert_eq(server.bent, OnlineClient.ROUNDS)
	_done()


## Told of the defenses shown and of no other, the log having read more by then; and of what the base lost, not
## of what the raider took.
func test_only_what_was_shown_is_told() -> void:
	_play()
	client.base_events.connect(func(events: Array) -> void:
		if events[-1]["op"] == "defense_loss":
			client.note_losses({events[-1]["attack_id"]: {"metal": state.online_seq}}))
	_beat()
	client.raid_me()
	_idle()
	var shown := client.untold_defenses()
	assert_eq([shown.size(), shown[0]["lost"]], [1, {"metal": 1}])
	client.raid_me()
	_idle()
	assert_eq(client.untold_defenses().size(), 2)
	client.told_defenses(shown)
	var left := client.untold_defenses()
	assert_eq([left.size(), left[0]["lost"]], [1, {"metal": 2}])
	assert_true(left[0]["attack_id"] != shown[0]["attack_id"])
	_kill()
	_beat()
	assert_eq(client.untold_defenses(), left, "a start later too")
	client.told_defenses(left)
	assert_eq([client.untold_defenses(), client._losses], [[], {}])
	_done()


## A backlog of events and raids still to be fought: the pages come at once, all of them in the first beat, and the
## raids after them as they are fought.
func test_a_backlog_and_raids_drain_together() -> void:
	const EVENTS := 1200
	_play()
	_beat()
	var user := client.session.user_id
	var stored: Dictionary = backend._host.storage.find("base", user, user)["value"]
	var copy := BaseState.from_dict(catalog, stored)
	var events := []
	for i: int in EVENTS:
		events.append({"op": "defense_loss", "seq": copy.online_seq + 1, "attack_id": "a%d" % i, "loot": {}})
		assert_eq(copy.apply(events[-1], net.at), "")
	backend._host.storage.put("base", user, user, BaseSnapshot.stored_state(copy, stored["rev"] + 1, stored["device"]), 1, 0, "", net.at)
	backend._host.storage.put("inbox", user, user, {"user_id": user, "events": events}, 0, 0, "", net.at)
	_go_away()
	var pages: Array[int] = []
	var seqs: Array[int] = []
	client.base_events.connect(func(page: Array) -> void:
		pages.append(page.size())
		for event: Dictionary in page:
			seqs.append(event["seq"]))
	_beat()
	assert_true(client.is_raided(), "raids are still to come")
	assert_eq(pages.slice(0, 2), [OnlineApi.EVENTS_SENT, OnlineApi.EVENTS_SENT] as Array[int])
	assert_true(state.online_seq >= EVENTS, "the backlog is in by the first beat")
	_beat_through_raids()
	_beat()
	assert_eq(seqs, range(1, EVENTS + 4) as Array[int], "each once and in order")
	var there := BaseState.from_dict(catalog, backend._host.storage.find("base", user, user)["value"])
	there.advance_to(net.at)
	state.advance_to(net.at)
	assert_eq(JSON.stringify(there.to_dict()), JSON.stringify(state.to_dict()))
	assert_eq(backend._host.storage.find("inbox", user, user)["value"]["events"], [])
	_done()


## What a server's row says of the loss is not what the base lost.
func test_a_row_cannot_speak_for_the_base() -> void:
	_play()
	client.base_events.connect(func(events: Array) -> void:
		if events[-1]["op"] == "defense_loss":
			client.note_losses({events[-1]["attack_id"]: {"metal": 7}}))
	_beat()
	client.raid_me()
	_idle()
	for bent: Variant in [5, "a text", {"metal": 900}, {"metal": "all"}, null]:
		client.battle_log[0]["lost"] = bent
		assert_eq(client.untold_defenses()[0]["lost"], {"metal": 7}, str(bent))
	client._losses = {}
	assert_eq(client.untold_defenses()[0]["lost"], {}, "nothing known, nothing lost")
	_done()


## The log has every raid of a time away in the session it ended in, on the base that comes back and on another
## in its place, which has no event of them.
func test_the_log_is_read_once_the_raids_are_over() -> void:
	for how: String in ["return", "take-over"]:
		_play()
		_beat()
		_go_away()
		if how == "take-over":
			var account := state.online_account
			state = World.base(catalog, net.at - 100_000)
			state.apply({"op": "link", "account": account, "seq": 0}, net.at)
			client.take_over()
		heard.clear()
		_beat()
		assert_true(client.is_raided(), how)
		_beat_through_raids()
		assert_eq([client.battle_log.size(), client.untold_defenses().size()], [3, 3], how)
		assert_eq(heard.count("defense_loss"), 3 if how == "return" else 0, how)
		assert_true(heard.rfind("log") > maxi(heard.rfind("defense_loss"), heard.rfind("link")), "told of last: %s" % str(heard))
		assert_eq([client.stopped, client._taking_over], ["", false])
	_done()


## Requests that never stop coming do not keep a raid that is due from being fought.
func test_a_raid_gets_its_turn() -> void:
	_play()
	_beat()
	_go_away()
	var box: Array[BackendResult] = []
	client.wake()
	client.tick(Time.get_ticks_msec())
	var fought := false
	for i: int in 5000:
		# Only with the host at rest: a task under way changes what this would read.
		if backend._running == null or WorkerThreadPool.is_task_completed(backend._task):
			fought = backend._host.storage.all("attacks").size() > 0
		if fought:
			break
		while backend._jobs.size() < 8:
			Net.start(backend.call_rpc.bind("ping"), box)
		backend.pump(Time.get_ticks_msec() + Net.LATER, Net.NEXT_FRAME)
		OS.delay_msec(1)
	assert_true(fought, "after %d pings" % box.size())
	_done()


## A server with always another full page, each of them good, does not keep one sync going for ever.
func test_a_server_that_never_runs_out_of_events_is_left() -> void:
	_play()
	client.free()
	var server := Bent.new()
	backend = server
	backend.setup("", net.clock, FaultPlan.new(), catalog)
	_client()
	_beat()
	server.target = "base_sync"
	server.bend = func(payload: Dictionary) -> Dictionary:
		var page := []
		for i: int in OnlineApi.EVENTS_SENT:
			page.append({"op": "defense_loss", "seq": state.online_seq + 1 + i, "attack_id": "a", "loot": {}})
		return {"status": OnlineApi.EVENTS, "events": page, "more": false, "server_time": payload["server_time"]}
	server.bent = 0
	_beat()
	assert_eq([server.bent, state.online_seq], [OnlineClient.PAGES, OnlineClient.PAGES * OnlineApi.EVENTS_SENT])
	assert_true(_next_attempt() > 0, "the next beat takes up the rest")
	server.target = ""
	_done()


# --- A revenge and the league's board ---------------------------------------------------

## The board's news beside the rest of `heard`.
func _hear_board() -> void:
	client.board_changed.connect(func() -> void: heard.append("board"))
	client.board_failed.connect(func(reason: String) -> void: heard.append("no board: " + reason))


## Away for a while and back, with every raid told of and ten of melee at home: the defenses that can be avenged.
func _raided() -> Array:
	_go_away()
	_beat()
	_beat_through_raids()
	_arm()
	return _to_avenge()


func _arm() -> void:
	state.army["melee"] = 10
	client.mark_changed()
	_beat()


func _to_avenge() -> Array:
	return client.battle_log.filter(func(row: Dictionary) -> bool:
		return RevengeRules.check(catalog, row, row["opponent"], net.at) == "")


func _stored(collection: String, user: String) -> Dictionary:
	return backend._host.storage.find(collection, user, user).get("value", {})


func test_a_revenge_from_the_client() -> void:
	_play()
	_beat()
	_hear_board()
	var defenses := _raided()
	assert_eq(defenses.size(), 3)
	var row: Dictionary = defenses[0]
	var offered := _stored("offers", state.online_account).duplicate(true)
	heard.clear()
	client.scout(row["opponent"], row["attack_id"])
	_idle()
	assert_true(heard == (["scouted"] as Array[String]) and client.scouted_base(row["opponent"]).has("defender"))
	client.begin_attack(row["opponent"], row["attack_id"])
	_idle()
	assert_eq(heard.slice(1), ["ready", "log"] as Array[String], "the log says so at once")
	assert_eq([_to_avenge().size(), ticket["user_id"]], [2, row["opponent"]])
	net.at += 20
	client.submit_attack(_fight(ticket))
	_idle()
	assert_true(heard.has("settled"))
	assert_eq(client.battle_log[0]["revenge"], true)
	assert_eq(_stored("offers", state.online_account), offered)
	client.refresh_board()
	_idle()
	assert_eq([heard[-1], client.board["me"]["points"]], ["board", client.player["points"]])
	assert_eq(client.board["me"]["points"], _stored("player", state.online_account)["points"])
	_arm()
	for wrong: Array in [[row["opponent"], row["attack_id"], RevengeRules.ERR_TAKEN], [row["opponent"], "nothing", RevengeRules.ERR_NO_DEFENSE]]:
		client.begin_attack(wrong[0], wrong[1])
		_idle()
		assert_true(heard.has("failed " + wrong[2]), wrong[2])
	assert_false(client.is_attacking())
	_done()


## The log shown still has a revenge that was used up with its answers lost: refused, it is read again.
func test_a_revenge_begun_unheard() -> void:
	_play()
	_beat()
	var row: Dictionary = _raided()[0]
	backend.faults.next = [FaultPlan.Outcome.NONE, FaultPlan.Outcome.LOSE, FaultPlan.Outcome.LOSE, FaultPlan.Outcome.LOSE]
	client.begin_attack(row["opponent"], row["attack_id"])
	_idle()
	assert_eq(heard[-1], "failed " + BackendResult.TIMEOUT)
	assert_eq(_to_avenge().size(), 3, "as far as it knows")
	_beat()
	assert_eq(_to_avenge().size(), 2, "the next session's log tells")
	backend.faults.next = [FaultPlan.Outcome.NONE, FaultPlan.Outcome.LOSE, FaultPlan.Outcome.LOSE]
	net.at += 100
	row = _to_avenge()[0]
	_arm()
	client.begin_attack(row["opponent"], row["attack_id"])
	_idle()
	assert_true(heard.has("ready"), "lost twice and asked again is one revenge")
	assert_eq(_to_avenge().size(), 1)
	_done()


## Asked for as the first thing after an absence: the raids are fought first, and it comes by itself.
func test_a_board_waits_for_raids() -> void:
	_play()
	_beat()
	_hear_board()
	_go_away()
	heard.clear()
	client.refresh_board()
	_idle()
	assert_true(client.is_raided() and not heard.has("board"), "not while they are being fought")
	for i: int in 10:
		client.tick(Time.get_ticks_msec() + OnlineClient.RAIDS_MSEC)
		_idle()
	assert_eq([heard.count("board"), heard.count("defense_loss"), client.is_raided()], [1, 3, false], "%s" % [heard])
	assert_false(heard.any(func(news: String) -> bool: return news.begins_with("no board")))
	assert_eq(client.board["me"]["points"], _stored("player", state.online_account)["points"])
	# The server gone, or the sync stopped, while it waits.
	for how: String in ["offline", "stopped"]:
		_go_away()
		heard.clear()
		client.refresh_board()
		_idle()
		assert_true(client._board_due)
		if how == "offline":
			backend.set_down(true)
			_beat()
			assert_eq(heard.count("no board: offline"), 1)
			backend.set_down(false)
			_beat()
			_beat_through_raids()
		else:
			client._stop(OnlineApi.CONFLICT)
			assert_eq(heard.count("no board: conflict"), 1)
		assert_false(client._board_due)
	client.refresh_board()
	_idle()
	assert_eq(heard[-1], "no board: conflict")
	_done()


## A server that always says raids are due is asked no more than so often.
func test_a_board_refused_for_ever_is_given_up() -> void:
	_play()
	_beat()
	_hear_board()
	var asked := [0]
	backend._host.add_rpc("league_board", func(_user: String, _body: Dictionary, _at: int) -> Dictionary:
		asked[0] += 1
		return OnlineHost.failure(BackendResult.REJECTED, OnlineApi.ERR_RAIDED))
	heard.clear()
	client.refresh_board()
	_idle()
	assert_eq([heard, asked[0]], [["no board: base_under_attack"] as Array[String], OnlineClient.BOARD_WAITS + 1])
	_done()


func test_a_board_of_any_other_shape_is_no_board() -> void:
	var place := {"rank": 1, "user_id": "u", "name": "N", "cc": 3, "points": 500, "tier": 1}
	var emblem := {"shape": 0, "color": 1}
	var good := {"top": [place], "around": [place], "me": place}
	assert_true(OnlineShapes.is_answer("league_board", good))
	assert_true(OnlineShapes.is_answer("league_board", {"top": [], "around": [], "me": {}}))
	place["alliance"] = {"id": "a", "name": "A", "emblem": emblem}
	assert_true(OnlineShapes.is_answer("league_board", good))
	for bent: Dictionary in [{"rank": -1}, {"points": 1 << 60}, {"tier": 1.0}, {"name": "x".repeat(129)}, {"user_id": 5}, {"alliance": {}},
			{"alliance": {"id": "a", "name": "x".repeat(129), "emblem": emblem}}]:
		for part: String in ["top", "around", "me"]:
			var other: Dictionary = place.merged(bent, true)
			assert_false(OnlineShapes.is_answer("league_board", good.merged({part: other if part == "me" else [other]}, true)), "%s in %s" % [bent, part])
	for longer: Dictionary in [{"top": range(51).map(func(_i: int) -> Dictionary: return place)}, {"around": range(22).map(func(_i: int) -> Dictionary: return place)}]:
		assert_false(OnlineShapes.is_answer("league_board", good.merged(longer, true)), "a longer list")
	assert_true(OnlineShapes.is_answer("league_board", good.merged({"top": range(50).map(func(_i: int) -> Dictionary: return place)}, true)))


## Raided, avenged and looked at while requests are lost: every defense is avenged once at most, the board says what
## the server does, and the bases are one.
func test_revenges_under_heavy_faults() -> void:
	_play()
	_beat()
	_hear_board()
	var fought := 0
	var boards := 0
	for i: int in 8:
		_raided()
		backend.faults.fail_per_mille = 200
		backend.faults.lose_per_mille = 200
		heard.clear()
		for row: Dictionary in _to_avenge().slice(0, 1):
			client.begin_attack(row["opponent"], row["attack_id"])
			_idle()
			if heard.has("ready"):
				client.submit_attack(_fight(ticket))
		client.refresh_board()
		for beat: int in 4:
			_beat()
		fought += heard.count("settled")
		boards += heard.count("board")
		backend.faults.fail_per_mille = 0
		backend.faults.lose_per_mille = 0
		_beat()
		_beat()
	assert_eq(client.stopped, "")
	assert_true(fought >= 3 and boards >= 3, "%d revenges and %d boards" % [fought, boards])
	var avenged := {}
	for object: Dictionary in backend._host.storage.all("attacks"):
		if object["value"].has("revenge_of"):
			assert_false(avenged.has(object["value"]["revenge_of"]), "once")
			avenged[object["value"]["revenge_of"]] = true
	client.refresh_board()
	_idle()
	assert_eq(client.board["me"]["points"], _stored("player", state.online_account)["points"])
	var stored := BaseState.from_dict(catalog, _stored("base", state.online_account))
	stored.advance_to(net.at)
	state.advance_to(net.at)
	assert_eq(stored.resources, state.resources)
	_done()
