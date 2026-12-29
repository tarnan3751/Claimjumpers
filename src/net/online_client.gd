class_name OnlineClient
extends Node
## Everything online, as the game sees it (docs/reference/online.md, **The client**): the one long-lived
## object the game layer talks to. It keeps the session on a Backend, which nothing else calls, and
## tells what happened through signals. No screen awaits a call: a screen can close before an answer
## comes, and a coroutine resuming on a freed node is an engine error.
##
## It signs in with this device's id, takes the server's time (TimeSource), opens the socket, and
## then asks for the time again every BEAT_SECONDS, which also says whether the server is still
## there. When it is not, the game plays on offline, and the client tries again after
## RETRY_MIN_SECONDS, twice as long each time up to RETRY_MAX_SECONDS, whatever it was that found the
## server gone. One lost request is not that: it is made TRIES times first, and a socket that closed under
## it is opened again once it is through. The token is renewed when it
## is about to expire, as a call is made, and an unknown one signs in afresh.
##
## Without a backend (setup with null: a release build, until there is a server) it is OFF for
## good and does nothing.
##
## A frame costs it one reading of the engine's counter and a few comparisons, online or not.
##
## **The base.** The server keeps a copy of the player's base (base_sync). The client sends the base as
## the session starts, DIRTY_SECONDS after a command, before an attack and when the app is paused, and
## every beat says how far it has gotten. What the server did to its copy meanwhile comes back as events,
## which go out through base_events to be applied, in order and once each, and the base is sent again
## with them in it. After a time away the server may still be fighting the raids that fell in it: it says so,
## and the client asks again every RAIDS_MSEC, or as soon as it is told of one, until it has them all
## (is_raided). When the server will not go on from this base, or another device has taken over
## (sync_stopped, `stopped`), nothing more is sent and the base plays on alone, until take_over() makes
## this base the account's.
##
## **An attack.** begin_attack sends the base and asks for the battle's setup (attack_ready); every
## command the battle accepts is noted (note_attack_command) in the device's file; submit_attack
## sends them, and attack_settled brings what the server made of it, the spoils coming as events. An
## attack this device began and never submitted, the game having been killed or the server gone, is
## submitted with the commands noted as soon as there is a session.
##
## **A revenge** is scouted and begun by the same calls, with the id of the defense it avenges, a row of battle_log
## (RevengeRules.check says which can be); the log is read again after it, since the row says so from then on.
##
## **The chat** of the player's alliance is `chat` (OnlineChat), which this keeps in its room, and the units its
## members ask for and give are `donations` (OnlineDonations). Its wars are `wars` (OnlineWars); a base of one is scouted and
## attacked by the same calls as any, with the war's id.
##
## Requests run one at a time, in the order asked for. Everything learned is kept here to be read at
## any time (targets, scouted, battle_log), and the signals say when it changed.

signal status_changed(status: Status)
## Commands from the server for the base, each to be applied in this order before the signal returns.
signal base_events(events: Array)
## The base is no longer kept in step: OnlineApi.CONFLICT, SUPERSEDED, or a refusal's code.
signal sync_stopped(reason: String)
signal targets_changed
signal scouted(user_id: String)
signal scout_failed(user_id: String, reason: String)
## The battle may begin: {"attack_id", "user_id", "setup" (BattleSim's), "expires_at", "battle_rules"}, with "war", its id,
## for an attack in one.
signal attack_ready(ticket: Dictionary)
signal attack_failed(reason: String)
## An attack is over for the server: AttackRules' outcome with "deployed" and "abilities_used" (what the
## base was charged, {} for nothing), "corrected" (the result shown was not the server's) and "cut_short"
## (the game was gone before the battle was over, and showed none).
signal attack_settled(outcome: Dictionary)
signal log_changed
## The league's board has come (`board`), or could not be had for `reason` (refresh_board).
signal board_changed
signal board_failed(reason: String)
## The server's replay: {"attack_id", "attacker", "defender", "setup", "result", "battle_rules"}.
signal replay_ready(replay: Dictionary)
signal replay_failed(attack_id: String, reason: String)
## The player's own alliance, their role in it or what they have asked to join is not what it was, whoever
## changed it (`alliance`, `alliance_requests`); or somebody changed something of it that none of these shows, a
## member's role or who asks to join. What was last seen of it (alliance_seen) is then behind: whoever is showing it
## looks again (show_alliance), and whoever is not does nothing that costs. The changes of others are told LOOK_MSEC
## at the least after it last came, whatever for. One that shows in `alliance` too is told once more when the next
## beat brings that.
signal alliance_changed
## A search has more to show (alliances_found), or an alliance asked for has come (alliance_seen).
signal alliances_searched
signal alliance_shown(alliance_id: String)
## What the player asked of an alliance is done, or was refused for `reason`: `action` is the call's name
## without its "alliance_" ("found", "join", ...).
signal alliance_done(action: String)
signal alliance_failed(action: String, reason: String)
## What others have done to the player's alliance or to them in it, each told once and in order, after
## `alliance` says how it stands: [{"id", "subject" (AllianceRules.TOLD_*), "code", "content",
## "create_time"}, ...].
signal noticed(notices: Array)
## The raid asked for with raid_me is over and in the base, or was refused for `reason`.
signal raided(reason: String)

## No backend; signing in; in a session; out of one, trying again later.
enum Status { OFF, CONNECTING, ONLINE, OFFLINE }

const BEAT_SECONDS := 45
## Refusals of a sync that say nothing about its base (_stop).
const NOT_OF_THE_BASE: Array[String] = [OnlineApi.ERR_UPDATE, AttackRules.ERR_NO_RULES]
## Less than any count of the bases put at a server (_known), and one JSON holds exactly.
const NEVER_KNOWN := -9007199254740991
const RETRY_MIN_SECONDS := 2
const RETRY_MAX_SECONDS := 60
## A token this close to its end is renewed before a call uses it.
const RENEW_SECONDS := 10
## _next_at while an attempt or a beat is under way.
const UNSET := -1
## How long a command waits for others before the base is sent.
const DIRTY_SECONDS := 10
## How long until the raids of a time away are asked for again while the server is at them (ms).
const RAIDS_MSEC := 500
## How often a call is made before its answers are given up on; one that changes something always with
## the one request_id.
const TRIES := 3
## A sync that has not ended after so many exchanges is left for the next beat, those that brought a full page
## of events not counted.
const ROUNDS := 5
## The most full pages of events one sync takes: ten thousand events are more than any base is behind by.
const PAGES := 20
## How often one asking for the board waits for raids that it was refused for.
const BOARD_WAITS := 3
## The least time from one alliance_changed to the next that only says that others changed the alliance (ms): a burst
## of changes is one look.
const LOOK_MSEC := 2000
## A time that never comes, by the engine's counter.
const NEVER := 1 << 62
## The least time between two writes of a battle's commands to the device's file.
const JOURNAL_MSEC := 1000

var status: Status = Status.OFF
## Why the client is OFFLINE when there is more to say than that no server was found: OnlineApi.ERR_CLOCK;
## else "". Set before status_changed.
var offline_reason: String = ""
## Who is signed in; kept while offline, null before the first sign-in.
var session: OnlineSession
## Why the base is no longer kept in step; "" while it is.
var stopped: String = ""
## The player's own card and the unix time their shield ends, as last heard; {} and 0 before.
var player: Dictionary = {}
var shield_until: int = 0
## The players offered (cards with their planets' seeds), and when a new set may be asked for.
var targets: Array = []
var targets_refresh_at: int = 0
## The rows of the player's battles, newest first.
var battle_log: Array = []
## The league's board as it last came: LeagueRules.board's answer, {} before.
var board: Dictionary = {}
## The defenses the player has been told of (told_defenses), by attack id, as far as the log still has them; and
## what the base lost to each they have not (note_losses), by attack id, oldest first. In the device's file.
var _told: Array = []
var _losses: Dictionary = {}

## The player's alliance as its member sees it (AllianceRules.standing), {} for none, and the ids of those
## they have asked to join.
var alliance: Dictionary = {}
var alliance_requests: Array = []
## When it is next told that others have changed the alliance (the engine's counter, ms), NEVER with nothing to tell;
## and when alliance_changed last came, whatever for.
var _nudge_at: int = NEVER
var _nudged_at: int = -LOOK_MSEC
## The last search: the alliances so far, by name, and whether there are more (search_more).
var alliances_found: Array = []
var _search: String = ""
var _search_cursor: String = ""
## The alliances looked at, by id, as they were then.
var _alliances: Dictionary[String, Dictionary] = {}
## The chat of the player's alliance.
var chat: OnlineChat = OnlineChat.new(self)
## The units its members ask for and give.
var donations: OnlineDonations = OnlineDonations.new(self)
## Its wars.
var wars: OnlineWars = OnlineWars.new(self)
## The notices told of that the server may still have, by id, in the device's file.
var _noticed: Array = []
## Notices listed and not told yet: how the player stands has to be heard again first.
var _news: Array = []

var _backend: Backend
var _time: TimeSource
var _device_id: String = ""
## When the next beat or attempt is due (the engine's counter, ms).
var _next_at: int = 0
var _retry_seconds: int = RETRY_MIN_SECONDS
## A request, an attempt or a beat is under way.
var _busy: bool = false
## The socket closed under what is under way, which may still find the server there.
var _socket_lost: bool = false
## Requests waiting for the one under way, oldest first; each a coroutine.
var _waiting: Array[Callable] = []
var _device_path: String = ""
## Gives the BaseState as it is now; invalid when there is no base to keep in step.
var _base: Callable
var _stamp: String = ""
## The base has changed since it was last sent; the revision the server gave it; whether this is the
## first sync of this run, which makes this device the active one; whether this base is to be the
## account's whatever the server holds (take_over).
var _dirty: bool = true
var _rev: int = -1
var _first_sync: bool = true
var _taking_over: bool = false
## The take-over the server has not answered: {"sector": the seed of the base's sector, which says which base it is,
## "known": _known as it was asked for}, {} for none. In the device's file, so that a game closed before the server heard
## goes on taking over at the next start: this base never led to the stored one, and an ordinary sync would say that it
## does. Two bases made within one second share a seed: were the game killed within that second, before the second one was
## saved, the first would be taken for it and lose what a base that takes over loses. That is accepted.
var _claim: Dictionary = {}
## Whether that is one of a run before this. The account may have gone on elsewhere since, so the server is told what
## was known when it was asked for, and holds it to that; one asked for in this run replaces whatever there is.
var _is_claim_kept: bool = false
## How often a device had put a base at the server (its `rev` less its `seq`) when this one was last in step, below 0
## where the server had lost the one before; NEVER_KNOWN for never. In the device's file.
var _known: int = NEVER_KNOWN
## Raids of the time away are still being fought at the server (_set_raided); and there may be defenses that the
## log here has not.
var _raided: bool = false
var _log_behind: bool = false
var _scouted: Dictionary[String, Dictionary] = {}
## The board was refused while raids are being fought and is asked for once they are over; how often it was so far.
var _board_due: bool = false
var _board_waits: int = 0
var _requests: int = 0
## Unique to this run, so no request_id of an earlier one is met again.
var _run_id: String = Crypto.new().generate_random_bytes(8).hex_encode()
## The attack open: {} or {"attack_id", "commands", "claimed"}, as the device's file has it once
## written, `claimed` empty until the battle is over, and "charged" once the server has settled it
## (_note_charge); whether its battle is still being fought here; whether the file is behind it, and
## when it may next be written (ms).
var _attack: Dictionary = {}
var _fighting: bool = false
var _unwritten: bool = false
var _write_at: int = 0


func _ready() -> void:
	set_process(_backend != null)


## Before adding to the tree. `backend` becomes this node's child; null for none. `device_path` is
## this device's own file, which holds its id and is made on the first run.
func setup(backend: Backend, time: TimeSource, device_path: String) -> void:
	_backend = backend
	_time = time
	if backend == null:
		return
	_device_path = device_path
	_load_device()
	add_child(backend)
	backend.socket_closed.connect(_on_socket_closed)
	backend.notification_received.connect(_on_notice)
	# What was pushed while there was no socket is lost.
	backend.socket_opened.connect(_nudge)
	chat.listen(backend)
	donations.listen(backend)
	wars.listen(backend)


## The base to keep in step, before adding to the tree: `base` gives the BaseState as it is now.
## `battle_rules` is the stamp of the rules its battles are played by (BattleSim.rules_stamp).
func keep_base(base: Callable, battle_rules: String) -> void:
	_base = base
	_stamp = battle_rules


func backend() -> Backend:
	return _backend


func is_online() -> bool:
	return status == Status.ONLINE


## Beats, or tries to connect, now rather than when it is next due.
func wake() -> void:
	_next_at = 0


func _process(_delta: float) -> void:
	tick(Time.get_ticks_msec())


## What is due at `msec` (the engine's counter) begins.
func tick(msec: int) -> void:
	if _unwritten and msec >= _write_at:
		_write_device()
	if msec >= _nudge_at:
		_tell_nudge()
	if _busy or msec < _next_at or _backend == null:
		return
	_next_at = UNSET
	_run(_beat)


## Runs `request` once those before it are done, and then what waits. The one place anything of the
## client's is awaited.
func _run(request: Callable) -> void:
	if _busy:
		_waiting.append(request)
		return
	_busy = true
	await request.call()
	while _socket_lost or chat.is_behind() or donations.is_behind() or wars.is_behind() or not _waiting.is_empty() or _board_due and not _raided:
		if _socket_lost:
			await _open_socket_again()
			continue
		if chat.is_behind():
			await chat.follow()
			continue
		if donations.is_behind():
			await donations.follow()
			continue
		if wars.is_behind():
			await wars.follow()
			continue
		if _board_due and not _raided:
			await _read_board()
			continue
		var next: Callable = _waiting.pop_front()
		await next.call()
	_busy = false
	# Set meanwhile by wake() or by a command, that stands.
	if _next_at == UNSET:
		_next_at = Time.get_ticks_msec() + (RAIDS_MSEC if _raided and status == Status.ONLINE else _wait() * 1000)
	if chat.wanted_in() > 0 and status == Status.ONLINE:
		_next_at = mini(_next_at, Time.get_ticks_msec() + chat.wanted_in() * 1000)


## Seconds until the next beat or attempt.
func _wait() -> int:
	if status == Status.ONLINE:
		return DIRTY_SECONDS if _dirty and stopped == "" and _base.is_valid() else BEAT_SECONDS
	var wait := _retry_seconds
	_retry_seconds = mini(_retry_seconds * 2, RETRY_MAX_SECONDS)
	return wait


func _beat() -> void:
	chat.try_again()
	if status != Status.ONLINE:
		await _connect_session()
	elif stopped == "" and _base.is_valid():
		var was_raided := _raided
		if await _sync() == "":
			if _is_left_over():
				await _submit()
			elif was_raided:
				# Refused while the raids were being fought.
				await _find_targets(false)
	else:
		await _call_rpc("ping")


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED:
			if _unwritten:
				_write_device()
			if _dirty and status == Status.ONLINE:
				wake()
				tick(Time.get_ticks_msec())
		NOTIFICATION_APPLICATION_RESUMED:
			# A phone may have slept for hours, its counter standing still: the time is asked for at once.
			wake()


func _connect_session() -> void:
	offline_reason = ""
	_set_status(Status.CONNECTING)
	var result := await _sign_in()
	if result.ok:
		result = await _call_rpc("ping", {}, TRIES)
	if result.ok:
		result = await _tried(_backend.open_socket, TRIES)
	_socket_lost = false
	if not result.ok:
		_lose_session(offline_reason)
		return
	offline_reason = ""
	_set_status(Status.ONLINE)
	var held := alliance
	await _begin_session()
	# The standing says nothing of what others did to it while there was no session; one that changed has been told.
	if alliance == held:
		_nudge()
	# Only now: a server that takes every sign-in and answers nothing after it is one to ask less and less.
	if status == Status.ONLINE:
		_retry_seconds = RETRY_MIN_SECONDS


## What a session starts with: the base in step, an attack left over, the players to attack and the log.
func _begin_session() -> void:
	if not _base.is_valid() or stopped != "":
		return
	var reason := await _sync()
	if reason != "" and reason != OnlineApi.ERR_RAIDED:
		return
	if _is_left_over():
		await _submit()
	if reason == "":
		await _find_targets(false)
	await _read_log()


func _sign_in() -> BackendResult:
	return _take_session(await _tried(_backend.authenticate.bind(_device_id), TRIES))


## What `call` gives, made `tries` times at most while no answer comes: for a call that may safely be
## repeated. One request lost on a phone's network is not a server gone.
func _tried(call: Callable, tries: int) -> BackendResult:
	var result: BackendResult = await call.call()
	while tries > 1 and _is_unheard(result):
		tries -= 1
		result = await call.call()
	return result


static func _is_unheard(result: BackendResult) -> bool:
	return result.code == BackendResult.OFFLINE or result.code == BackendResult.TIMEOUT


## The socket has closed while the session goes on: opened again, or the session is over.
func _open_socket_again() -> void:
	_socket_lost = false
	if status == Status.ONLINE and not (await _tried(_backend.open_socket, TRIES)).ok:
		_lose_session()


## Every RPC goes through here: the token renewed first when it is about to expire, a call the
## server does not know the token of made once more after signing in again, the server's time taken
## from the answer, and the session given up when the server was not reached, did not answer or
## would not sign this device in again. It is made `tries` times at most while no answer comes (_tried). An
## answer that is not of its function's shape (OnlineShapes) is `internal`, and nothing of it is taken. So is
## one with a time not to be believed (TimeSource.heard), its `message` OnlineApi.ERR_CLOCK, and a server that
## gives one is not played on.
func _call_rpc(id: String, body: Dictionary = {}, tries: int = 1) -> BackendResult:
	var result := await _called(_backend.call_rpc.bind(id, body))
	if result.code == BackendResult.UNAUTHENTICATED:
		result = await _sign_in()
		if not result.ok:
			_lose_session()
			return result
		result = await _backend.call_rpc(id, body)
	if tries > 1 and _is_unheard(result):
		result = await _tried(_backend.call_rpc.bind(id, body), tries - 1)
	if result.ok and not OnlineShapes.is_answer(id, result.payload):
		result = BackendResult.failure(BackendResult.INTERNAL, "that is no answer of '%s'" % id)
	if result.ok and not _time.heard(result.server_time):
		result = BackendResult.failure(BackendResult.INTERNAL, OnlineApi.ERR_CLOCK)
		_lose_session(OnlineApi.ERR_CLOCK)
	elif _is_unheard(result) or result.code == BackendResult.UNAUTHENTICATED:
		_lose_session()
	return result


## What `call` gives, the token renewed first when it is about to expire.
func _called(call: Callable) -> BackendResult:
	if session.expires_at - _time.now() <= RENEW_SECONDS:
		var renewed := await _backend.refresh_session(session.refresh_token)
		_take_session(renewed)
	return await call.call()


## A call that changes something: made again, with the one request_id, while no answer comes, since the
## one that never came may have been to a call that took effect. So may one whose answer is refused for its
## time, which is a `timeout` too.
func _change(id: String, body: Dictionary) -> BackendResult:
	_requests += 1
	body["request_id"] = "%s-%d" % [_run_id, _requests]
	var result := await _call_rpc(id, body, TRIES)
	if result.code == BackendResult.INTERNAL and result.message == OnlineApi.ERR_CLOCK:
		return BackendResult.failure(BackendResult.TIMEOUT, OnlineApi.ERR_CLOCK)
	return result


## The session an answer gives; the answer, `internal` when it gives none.
func _take_session(result: BackendResult) -> BackendResult:
	if not result.ok:
		return result
	if not OnlineShapes.fits(result.payload, OnlineShapes.SESSION):
		return BackendResult.failure(BackendResult.INTERNAL, "that is no session")
	session = OnlineSession.from_payload(result.payload)
	_backend.token = session.token
	return result


func _on_socket_closed(_reason: String) -> void:
	if status != Status.ONLINE:
		return
	if _busy:
		# What is under way may be made again and get through, and then the session goes on.
		_socket_lost = true
		return
	_lose_session()
	_next_at = Time.get_ticks_msec() + _retry_seconds * 1000


func _lose_session(reason: String = "") -> void:
	offline_reason = reason
	_nudge_at = NEVER
	_time.session_lost()
	_set_status(Status.OFFLINE)
	_give_up_board(BackendResult.OFFLINE)
	if _busy and _next_at > 0:
		# The next attempt comes with the back-off, not when the next beat was due.
		_next_at = UNSET


func _set_status(new_status: Status) -> void:
	if status != new_status:
		status = new_status
		status_changed.emit(status)


func _on_notice(notice: Dictionary) -> void:
	if typeof(notice.get("code")) == TYPE_INT and OnlineApi.ALLIANCE_NOTICES.values().has(notice["code"]):
		# What it says is read with the rest that is kept, once the alliance stands as it says.
		wake()
	if typeof(notice.get("code")) == TYPE_INT and notice["code"] == OnlineApi.NOTICE_ATTACKED:
		_dirty = true
		wake()
	if typeof(notice.get("code")) == TYPE_INT and notice["code"] == OnlineApi.NOTICE_ALLIANCE \
			and OnlineShapes.fits(notice.get("content"), OnlineShapes.NUDGE) \
			and notice["content"]["alliance_id"] == alliance.get("alliance_id"):
		_nudge()
	if typeof(notice.get("code")) == TYPE_INT and notice["code"] == OnlineApi.NOTICE_WAR \
			and OnlineShapes.fits(notice.get("content"), OnlineShapes.NUDGE):
		wars.heard(notice["content"]["alliance_id"])


## Others have changed the player's alliance, or may have: told with the next frame, or LOOK_MSEC after
## alliance_changed last came, however many changes there are until then.
func _nudge() -> void:
	if _nudge_at == NEVER and not alliance.is_empty() and _unready() == "":
		_nudge_at = maxi(Time.get_ticks_msec(), _nudged_at + LOOK_MSEC)


func _tell_nudge() -> void:
	_nudge_at = NEVER
	if not alliance.is_empty() and _unready() == "":
		_tell_alliance()


## A change that waits to be told waits on from here. It is not taken as told: whoever acts just now looks at
## nothing, and the answer they wait for may be older than the change.
func _tell_alliance() -> void:
	_nudged_at = Time.get_ticks_msec()
	if _nudge_at != NEVER:
		_nudge_at = _nudged_at + LOOK_MSEC
	alliance_changed.emit()


# --- The base --------------------------------------------------------------------

## A command of the player's was applied (PlacementController.command_applied).
func note_command(_command: Dictionary, _at: int) -> void:
	mark_changed()


## The base changed in some other way: another took its place, its clock was set back.
func mark_changed() -> void:
	_dirty = true
	if not _busy and status == Status.ONLINE:
		_next_at = mini(_next_at, Time.get_ticks_msec() + DIRTY_SECONDS * 1000)


## Makes the base there is the account's, in the place of whatever the server holds, and this device the
## active one: the way out of a sync that has stopped, and how a new base replaces the last. What the
## server did to the other base stays with it, and so does an attack it had open: that is over here
## (attack_failed), and the server closes it as one never fought.
func take_over() -> void:
	if _base.is_valid():
		_claim = {"sector": (_base.call() as BaseState).sector.sector_seed, "known": _known}
		_is_claim_kept = false
	_end_attack(OnlineApi.TAKEN_OVER)
	donations.let_go()
	stopped = ""
	_taking_over = true
	_dirty = true
	if _backend != null:
		_write_device()
	if status == Status.ONLINE:
		wake()


## Brings the server's copy in step with the base; "" once it is, else why not.
func _sync() -> String:
	var left := ROUNDS
	var pages := 0
	var has_listed := false
	while left > 0:
		left -= 1
		var state: BaseState = _base.call()
		if _taking_over and _claim.get("sector") != state.sector.sector_seed:
			# Noted for a base that was never saved, the game closed first: the one before it is here still.
			_taking_over = false
			_claim = {}
			_write_device()
		var claiming := _taking_over
		var body := {"battle_rules": _stamp, "device": _device_id.sha256_text().left(16), "account": state.online_account,
			"seq": state.online_seq, "rev": _rev, "starting": _first_sync, "take_over": claiming}
		if claiming and _is_claim_kept:
			body["known"] = _claim["known"]
		# None is taken while raids are still being fought.
		if _dirty and (claiming or not _raided):
			var save := state.to_dict()
			save.erase("raids")
			body["base"] = save
			_dirty = false
		var result := await _change("base_sync", body)
		var answered := result.ok or result.code == BackendResult.REJECTED
		if answered and _taking_over and not claiming:
			# Asked for while this was on its way: whatever this says is of the base before.
			_dirty = true
			continue
		if not result.ok:
			_dirty = true
			if result.code == BackendResult.REJECTED and result.message != BaseState.ERR_BAD_CLOCK:
				_stop(result.message)
			return result.message if result.code == BackendResult.REJECTED else result.code
		_first_sync = false
		match str(result.payload["status"]):
			OnlineApi.OK:
				_rev = result.payload["rev"]
				if _known != _rev - int(body["seq"]):
					_known = _rev - int(body["seq"])
					_unwritten = true
				player = result.payload["player"]
				shield_until = result.payload["shield_until"]
				_set_raided(false)
				donations.in_step()
				if _log_behind:
					await _read_log()
				_take_standing(result.payload)
				if result.payload.has("war"):
					wars.follows(result.payload["war"])
				await _tell_news()
				if result.payload["notices"] and not has_listed:
					has_listed = true
					await _list_news()
					if not _news.is_empty():
						# What they tell of may have happened since this answer. The next one shows it.
						left = maxi(left, 1)
						continue
				return ""
			OnlineApi.EVENTS:
				_set_raided(result.payload["more"])
				if claiming and not _raided:
					# Before the base has the events: should the game be closed in between, the server tells it again.
					_taking_over = false
					_claim = {}
					_write_device()
				if not _apply(result.payload["events"]):
					return "events_not_applied"
				# A full page, and the base further on for it: the rest is asked for now and not at the beat.
				if (result.payload["events"] as Array).size() >= OnlineApi.EVENTS_SENT \
						and (_base.call() as BaseState).online_seq > int(body["seq"]):
					pages += 1
					# One that never runs out of them is no reason to do nothing else.
					left = ROUNDS if pages < PAGES else 0
				elif _raided:
					_dirty = true
					return OnlineApi.ERR_RAIDED
			var status_name:
				_stop(status_name)
				return status_name
	return "not_in_step"


## Whether raids are still being fought. As the last is over the log is behind, whatever came of them here: a base
## that takes another's place gets no event of the raids on that one.
func _set_raided(raided_still: bool) -> void:
	_log_behind = _log_behind or _raided and not raided_still
	_raided = raided_still


## Hands the base the events it has not had, and says whether it took them all.
func _apply(events: Array) -> bool:
	var state: BaseState = _base.call()
	# A `link` ties the base anew, at a number of its own, and what follows it goes on from there.
	var fresh := events
	if events.is_empty() or events[0]["op"] != "link":
		fresh = events.filter(func(event: Dictionary) -> bool: return event["seq"] > state.online_seq)
	if fresh.is_empty():
		return true
	_dirty = true
	_log_behind = _log_behind or fresh.any(func(event: Dictionary) -> bool: return event["op"] == "defense_loss")
	_note_charge(fresh)
	base_events.emit(fresh)
	# Another base may have taken its place in between.
	state = _base.call()
	return state.online_seq >= fresh[-1]["seq"] and state.online_account != ""


## Notes in the device's file what the server charged for the attack that is open, when `events` have it: the
## event's number, and the units and abilities it takes. Before the base has the event, so that a game
## killed between the two finds either the base without it or the note with it, never the base charged and
## the units still counted as out (committed).
func _note_charge(events: Array) -> void:
	for event: Dictionary in events:
		if event["op"] == "attack_settled" and event["attack_id"] == _attack.get("attack_id"):
			_attack["charged"] = {"seq": event["seq"], "deployed": event["deployed"],
				"abilities_used": event["abilities_used"]}
			_write_device()


## The base is not kept in step anymore, for `reason`. A take-over that waits (_claim) has its answer when the reason
## speaks of the base, and the next start is an ordinary one: `conflict`, `superseded`, `bad_base`, `no_base`, and any this
## game does not know. The others (NOT_OF_THE_BASE) are said before the server has looked at it, `update_required` and
## `no_online_rules`, so it is asked again at the next start. `bad_clock` stops nothing.
func _stop(reason: String) -> void:
	stopped = reason
	_taking_over = false
	if not _claim.is_empty() and not NOT_OF_THE_BASE.has(reason):
		_claim = {}
		_write_device()
	_raided = false
	push_warning("The base is no longer kept in step with the server: " + reason)
	# Nothing more can be sent of an attack that is open, nor heard of a gift.
	_end_attack(reason)
	donations.let_go()
	_give_up_board(reason)
	sync_stopped.emit(reason)


## Ends the attack that is open, if one is, for this device.
func _end_attack(reason: String) -> void:
	if not is_attacking():
		return
	_attack = {}
	_fighting = false
	_write_device()
	attack_failed.emit(reason)


# --- Players to attack --------------------------------------------------------------

## Asks for the players offered, or, `refresh`, for new ones if a new set is due (targets_changed).
func find_targets(refresh: bool = false) -> void:
	_run(_find_targets.bind(refresh))


func _find_targets(refresh: bool) -> void:
	if _unready() != "":
		return
	var result := await _change("targets_find", {"refresh": refresh})
	if result.ok:
		targets = result.payload["targets"]
		targets_refresh_at = result.payload["refresh_at"]
		targets_changed.emit()


## Asks what can be seen of a player's base (scouted, scout_failed): one offered, or, with the id of a defense in
## `revenge`, whoever made that attack: then it is refused for all an attack on them would be now but a missing army
## (a shield, the Command Center range, ...), and the revenge is left; or, with a war's id in `war`, one of the other
## side's in it, as it stands now or, once the battle has begun, as it was frozen.
func scout(user_id: String, revenge: String = "", war: String = "") -> void:
	_run(_scout.bind(user_id, revenge, war))


func _scout(user_id: String, revenge: String, war: String) -> void:
	var reason := _unready()
	if reason == "":
		var result := await _call_rpc("target_scout", _aimed({"user_id": user_id}, revenge, war), TRIES)
		if result.ok:
			_scouted[user_id] = result.payload
			scouted.emit(user_id)
			return
		reason = _reason(result)
	scout_failed.emit(user_id, reason)
	await _renew_offer(reason, revenge, war)


## A target refused as not offered means the set shown here is not the one that stands: the one that does
## is asked for, and told (targets_changed). A revenge refused may be one the log shown here has wrong: that is
## read again. So is the war, for a base of one.
func _renew_offer(reason: String, revenge: String, war: String) -> void:
	if war != "":
		wars.refresh()
	elif revenge != "":
		await _read_log()
	elif reason == Matchmaking.ERR_NOT_OFFERED:
		await _find_targets(false)


## `body` with the defense to avenge, or the war it is of, when there is one.
static func _aimed(body: Dictionary, revenge: String, war: String) -> Dictionary:
	if revenge != "":
		body["revenge"] = revenge
	if war != "":
		body["war"] = war
	return body


## What was last seen of a player's base: {"card", "defender"}, {} before it was scouted.
func scouted_base(user_id: String) -> Dictionary:
	return _scouted.get(user_id, {})


## Why nothing can be asked of the server now; "" when it can.
func _unready() -> String:
	if status != Status.ONLINE:
		return BackendResult.OFFLINE
	return stopped


static func _reason(result: BackendResult) -> String:
	return result.message if result.code == BackendResult.REJECTED else result.code


# --- An attack -------------------------------------------------------------------

## Whether an attack of this device's is open: from attack_ready until attack_settled, or attack_failed
## when the sync stops in the middle of one. The army is in it, so no other battle should take it
## meanwhile.
func is_attacking() -> bool:
	return not _attack.is_empty()


## What the attack that is open has deployed of the army and used, by the commands it holds, and the base still shows:
## {"units": {unit: count}, "abilities": {ability: count}}. A battle begun meanwhile must leave them out. Of the units it
## deployed the reinforcements were the first (AttackRules.settle), and those are not of the army. Units on their way to
## another member (OnlineDonations) are out too.
## Nothing once the base has the event that takes them (_note_charge), which may be before the submission
## is answered.
func committed() -> Dictionary:
	var spent := {"units": donations.on_their_way().duplicate(), "abilities": {}}
	var charged := _charged()
	if not charged.is_empty() and (_base.call() as BaseState).online_seq >= int(charged["seq"]):
		return spent
	var kept: Variant = _attack.get("reinforcements")
	var lent: Dictionary = (kept as Dictionary).duplicate() if OnlineShapes.fits(kept, OnlineShapes.AMOUNTS) else {}
	for command: Variant in _attack.get("commands", []):
		# From the device's file they may be anything.
		if typeof(command) != TYPE_DICTIONARY:
			continue
		var op := str(command.get("op"))
		if op == "deploy" or op == "ability":
			var part: Dictionary = spent["units" if op == "deploy" else "abilities"]
			var type := str(command.get("unit" if op == "deploy" else "ability"))
			if op == "deploy" and int(lent.get(type, 0)) > 0:
				lent[type] -= 1
				continue
			part[type] = int(part.get(type, 0)) + 1
	return spent


## What _note_charge noted for the attack that is open, {} for nothing whole: the device's file may hold
## anything.
func _charged() -> Dictionary:
	var charged: Variant = _attack.get("charged")
	if typeof(charged) != TYPE_DICTIONARY or typeof(charged.get("seq")) != TYPE_INT \
			or typeof(charged.get("deployed")) != TYPE_DICTIONARY or typeof(charged.get("abilities_used")) != TYPE_DICTIONARY:
		return {}
	return charged


## Begins an attack on a player (attack_ready, attack_failed), the base sent first so the server knows
## the army. With the id of a defense in `revenge` it avenges that one, which is used up as it begins; with a
## war's id in `war` it is one of the player's attacks in it, and the ticket and the outcome have a "war".
func begin_attack(user_id: String, revenge: String = "", war: String = "") -> void:
	_run(_begin.bind(user_id, revenge, war))


func _begin(user_id: String, revenge: String, war: String) -> void:
	var reason := _unready()
	if reason == "" and is_attacking():
		reason = AttackRules.ERR_ATTACKING
	if reason == "":
		_dirty = true
		reason = await _sync()
	if reason == "":
		var result := await _change("attack_begin", _aimed({"battle_rules": _stamp, "user_id": user_id}, revenge, war))
		if result.ok and _taking_over:
			# Asked for meanwhile: the attack is the last base's, and closes with it.
			attack_failed.emit(OnlineApi.TAKEN_OVER)
			return
		# One whose time is up is no battle anymore, however its answer came to be so late.
		if result.ok and int(result.payload["expires_at"]) <= _time.now():
			result = BackendResult.failure(BackendResult.TIMEOUT, "the attack is over already")
		if result.ok:
			var ticket := result.payload
			if war != "":
				ticket["war"] = war
			_attack = {"attack_id": ticket["attack_id"], "commands": [], "claimed": {}}
			if ticket["setup"]["attacker"].has("reinforcements"):
				_attack["reinforcements"] = ticket["setup"]["attacker"]["reinforcements"]
			_fighting = true
			_write_device()
			attack_ready.emit(ticket)
			if revenge != "":
				await _read_log()
			if war != "":
				wars.refresh()
			return
		reason = _reason(result)
	attack_failed.emit(reason)
	await _renew_offer(reason, revenge, war)


## A command the battle has accepted, with the tick it was given at, as BattleSim logs it.
func note_attack_command(command: Dictionary) -> void:
	if _fighting:
		_attack["commands"].append(command.duplicate(true))
		_unwritten = true


## The battle is over with `result` (BattleSim.result()): sent now, or once there is a session again.
func submit_attack(result: Dictionary) -> void:
	if not _fighting:
		return
	_fighting = false
	_attack["commands"] = result["commands"]
	_attack["claimed"] = {}
	for part: String in BattleVerify.CLAIMED:
		_attack["claimed"][part] = result[part]
	_write_device()
	_run(_submit)


## The battle cannot be fought here: the attack is sent as one nobody was deployed in, for the server to
## close (attack_settled), so that it does not stay open.
func give_up_attack() -> void:
	if not _fighting:
		return
	_fighting = false
	_attack["commands"] = []
	_write_device()
	_run(_submit)


## Whether an attack waits to be submitted that is not being fought here.
func _is_left_over() -> bool:
	return not _attack.is_empty() and not _fighting


## Sends the attack noted. One cut short, the game killed in mid-battle, is sent as far as it got, and
## the server fights it on to its end with what was deployed.
func _submit() -> void:
	if _unready() != "" or _attack.is_empty():
		return
	var sent := _attack
	var result := await _change("attack_submit", {"attack_id": sent["attack_id"], "commands": sent["commands"],
		"claimed": sent["claimed"]})
	if not is_same(_attack, sent):
		# Another base took over meanwhile, and what this says is of the last one.
		return
	if [BackendResult.OFFLINE, BackendResult.TIMEOUT, BackendResult.UNAUTHENTICATED].has(result.code) \
			or _reason(result) == OnlineApi.ERR_RAIDED:
		return
	var cut_short: bool = sent["claimed"].is_empty()
	if result.ok:
		_apply(result.payload["events"])
	var charged := _charged()
	_attack = {}
	_write_device()
	if not result.ok:
		attack_failed.emit(_reason(result))
		return
	var outcome: Dictionary = result.payload["outcome"]
	outcome["corrected"] = result.payload["corrected"] and not cut_short
	outcome["cut_short"] = cut_short
	outcome["deployed"] = charged.get("deployed", {})
	outcome["abilities_used"] = charged.get("abilities_used", {})
	attack_settled.emit(outcome)
	if outcome.has("war"):
		wars.refresh()
	await _sync()
	await _find_targets(false)
	await _read_log()


# --- Battles past ------------------------------------------------------------------

## Asks for the log again (log_changed).
func refresh_log() -> void:
	_run(_read_log)


func _read_log() -> void:
	if _unready() != "":
		return
	var result := await _tried(
		_backend.list_objects.bind(AttackRules.BATTLE_LOG, session.user_id, OnlineApi.LOG_KEPT), TRIES)
	if not result.ok or not OnlineShapes.fits(result.payload, OnlineShapes.LOG):
		return
	var rows: Array = result.payload["objects"].map(func(object: Dictionary) -> Dictionary: return object["value"])
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["at"] > b["at"] or a["at"] == b["at"] and a["attack_id"] < b["attack_id"])
	# A defense is told of even when the log had it before the base did.
	if rows != battle_log or _log_behind:
		_log_behind = false
		battle_log = rows
		log_changed.emit()


## Whether the server is still fighting raids that fell while the player was away, so more may come.
func is_raided() -> bool:
	return _raided


## The log's rows of attacks on this player that they have not been told of (told_defenses), newest first, each
## with "lost": what this base lost to it (note_losses), {} when it never had the event, another having taken
## its place. The row's own "loot" is what the raider took, by the server's reckoning.
func untold_defenses() -> Array:
	return battle_log.filter(func(row: Dictionary) -> bool:
		return row["side"] == "defense" and not _told.has(row["attack_id"])).map(
		func(row: Dictionary) -> Dictionary: return row.merged({"lost": _losses.get(row["attack_id"], {})}, true))


## What the base lost to each defense it has just been given the event of, {attack id: {resource: amount}}, as it
## was measured: kept in the device's file until the player is told. Before the base is saved with the
## events: a game killed in between finds the base without them and measures again.
func note_losses(losses: Dictionary) -> void:
	_losses.merge(losses, true)
	for id: String in _losses.keys().slice(0, maxi(0, _losses.size() - OnlineApi.LOG_KEPT)):
		_losses.erase(id)
	_write_device()


## The player has been told of `rows` (untold_defenses gave them) and of no other, however many more the log
## has by now: kept in the device's file, so that no later start tells of one again.
func told_defenses(rows: Array) -> void:
	var ids := rows.map(func(row: Dictionary) -> String: return row["attack_id"])
	for id: String in ids:
		_losses.erase(id)
	var logged := battle_log.map(func(row: Dictionary) -> String: return row["attack_id"])
	_told = _told.filter(func(id: Variant) -> bool: return logged.has(id) and not ids.has(id)) + ids
	_write_device()


## Asks the in-process fake for a raid on this player now (Backend.raid_now), the base sent first so it is
## the one raided: for whoever is building the game (raided).
func raid_me() -> void:
	_run(_raid_me)


func _raid_me() -> void:
	var reason := _unready()
	if reason == "":
		_dirty = true
		reason = await _sync()
	if reason == "":
		var result := await _backend.raid_now()
		reason = await _sync() if result.ok else _reason(result)
	raided.emit(reason)


# --- The league ---------------------------------------------------------------------

## Asks for the league's board (board_changed, board_failed). While raids of a time away are being fought the server
## gives none; then it is asked for again by itself once they are over, BOARD_WAITS times at most, and nobody is told
## of a failure that was only a wait.
func refresh_board() -> void:
	_board_waits = 0
	_run(_read_board)


func _read_board() -> void:
	_board_due = false
	var reason := _unready()
	while reason == "":
		var result := await _call_rpc("league_board", {}, TRIES)
		if result.ok:
			board = result.payload
			board_changed.emit()
			return
		reason = _reason(result)
		if reason != OnlineApi.ERR_RAIDED or _board_waits == BOARD_WAITS:
			break
		_board_waits += 1
		# The sync that hears of the raids asks for them until there are no more (_wait), and _run comes back here.
		reason = await _sync()
		if reason == OnlineApi.ERR_RAIDED:
			_board_due = true
			wake()
			return
	board_failed.emit(reason)


## The board that waits for raids will not come.
func _give_up_board(reason: String) -> void:
	if _board_due:
		_board_due = false
		board_failed.emit(reason)


# --- Alliances --------------------------------------------------------------------

## Looks for alliances with `name` in theirs, "" for all of them (alliances_searched).
func search_alliances(name: String) -> void:
	_run(_search_alliances.bind(name, false))


## The next page of the last search.
func search_more() -> void:
	if has_more_alliances():
		_run(_search_alliances.bind(_search, true))


func has_more_alliances() -> bool:
	return _search_cursor != ""


func _search_alliances(name: String, more: bool) -> void:
	var reason := _unready()
	# Another search may have been made since this page was asked for.
	if more and (name != _search or _search_cursor == ""):
		return
	if reason == "":
		var result := await _call_rpc("alliance_search", {"name": name, "cursor": _search_cursor if more else ""}, TRIES)
		if result.ok:
			alliances_found = (alliances_found if more else []) + result.payload["alliances"]
			_search = name
			_search_cursor = result.payload["cursor"]
			alliances_searched.emit()
			return
		reason = _reason(result)
	alliance_failed.emit("search", reason)


## Asks for an alliance with its members and, for its officers and leader, those who have asked to join
## (alliance_shown).
func show_alliance(alliance_id: String) -> void:
	_run(_show_alliance.bind(alliance_id))


func _show_alliance(alliance_id: String) -> void:
	var reason := _unready()
	if reason == "":
		var result := await _call_rpc("alliance_get", {"alliance_id": alliance_id}, TRIES)
		if result.ok:
			_see(result.payload["view"])
			return
		reason = _reason(result)
	alliance_failed.emit("get", reason)


## An alliance as it was last looked at, with "roster" and "asking"; {} before it was.
func alliance_seen(alliance_id: String) -> Dictionary:
	return _alliances.get(alliance_id, {})


## Founds an alliance (alliance_done, alliance_failed), the base sent first so the server knows the Beacon and
## the stores; what it costs comes as an event. `emblem` is {"shape", "color"}.
func found_alliance(name: String, description: String, open: bool, emblem: Dictionary) -> void:
	_run(_act.bind("found", {"name": name, "description": description, "open": open, "emblem": emblem}, true))


## Joins an open alliance, or asks to join one that is not; the base is sent first.
func join_alliance(alliance_id: String) -> void:
	_run(_act.bind("join", {"alliance_id": alliance_id}, true))


## Takes a request to join back.
func cancel_request(alliance_id: String) -> void:
	_run(_act.bind("cancel", {"alliance_id": alliance_id}))


func leave_alliance() -> void:
	_run(_act.bind("leave", {}))


## What an officer or the leader does with one who has asked, and with a member. `role` is
## AllianceRules.LEADER, OFFICER or PLAIN.
func accept_member(user_id: String) -> void:
	_run(_act.bind("accept", {"user_id": user_id}))


func decline_member(user_id: String) -> void:
	_run(_act.bind("decline", {"user_id": user_id}))


func kick_member(user_id: String) -> void:
	_run(_act.bind("kick", {"user_id": user_id}))


func set_member_role(user_id: String, role: int) -> void:
	_run(_act.bind("set_role", {"user_id": user_id, "role": role}))


func change_alliance(description: String, open: bool) -> void:
	_run(_act.bind("settings", {"description": description, "open": open}))


func _act(action: String, body: Dictionary, needs_base: bool = false) -> void:
	var reason := _unready()
	if reason == "" and needs_base:
		_dirty = true
		reason = await _sync()
	if reason == "":
		var result: BackendResult
		if action == "found":
			result = await _found(body)
		else:
			result = await _change("alliance_" + action, body)
		if result.ok:
			# Another base has taken the place of the one it was asked for meanwhile: what the server did to that
			# one stays with it. The alliance is the account's, whatever its base.
			if not _taking_over:
				_apply(result.payload.get("events", []))
			_take_standing(result.payload)
			if not (result.payload["view"] as Dictionary).is_empty():
				_see(result.payload["view"])
			if action == "join":
				chat.come_in_again()
			alliance_done.emit(action)
			if _dirty:
				await _sync()
			return
		reason = _reason(result)
		if result.code == BackendResult.REJECTED:
			# What is shown here may be why, or an earlier try took effect with its answers lost: the next beat
			# brings how the player stands, and their alliance is looked at again.
			wake()
			alliance_failed.emit(action, reason)
			if not alliance.is_empty():
				await _show_alliance(alliance["alliance_id"])
			return
	alliance_failed.emit(action, reason)


## Founds an alliance for the base there is. When an event has reached the base since the sync, it is brought in
## step and the founding asked for once more: a request of its own, since a refusal is the answer that nothing was
## done, and kept as such. Not for a base that has taken the place of the one it was asked for.
func _found(body: Dictionary) -> BackendResult:
	var base: BaseState = _base.call()
	body["seq"] = base.online_seq
	var result := await _change("alliance_found", body)
	if result.code == BackendResult.REJECTED and result.message == AllianceRules.ERR_MOVED_ON:
		_dirty = true
		if await _sync() == "" and _base.call() == base:
			body["seq"] = base.online_seq
			result = await _change("alliance_found", body)
	return result


func _take_standing(payload: Dictionary) -> void:
	if payload["alliance"] == alliance and payload["alliance_requests"] == alliance_requests:
		return
	alliance = payload["alliance"]
	alliance_requests = payload["alliance_requests"]
	chat.belong(alliance.get("alliance_id", ""))
	donations.belong(alliance.get("alliance_id", ""))
	wars.belong(alliance.get("alliance_id", ""))
	_tell_alliance()


func _see(view: Dictionary) -> void:
	_alliances[view["alliance_id"]] = view
	alliance_shown.emit(view["alliance_id"])


## Lists the notices the server has kept, to be told once a sync later than the list says how the player
## stands: so whatever they tell of, `alliance` shows it by then.
func _list_news() -> void:
	var result := await _tried(_backend.list_notifications, TRIES)
	if result.ok and OnlineShapes.fits(result.payload, OnlineShapes.NOTICES):
		_news = result.payload["notifications"]


## Tells of the notices listed, and has the server let go of them. Those told of are noted until it has, so
## that one whose deletion was lost is not told again.
func _tell_news() -> void:
	if _news.is_empty():
		return
	var ids := _news.map(func(notice: Dictionary) -> String: return notice["id"])
	var fresh := _news.filter(func(notice: Dictionary) -> bool:
		return not _noticed.has(notice["id"]) and OnlineShapes.fits(notice["content"], OnlineShapes.ALLIANCE_NEWS))
	_news = []
	if not fresh.is_empty():
		_noticed = ids
		_write_device()
		if fresh.any(func(notice: Dictionary) -> bool: return notice["subject"] == AllianceRules.TOLD_ACCEPTED):
			chat.come_in_again()
		noticed.emit(fresh)
	if (await _tried(_backend.delete_notifications.bind(ids), TRIES)).ok:
		_noticed = []
		_write_device()


# --- Battles again ---------------------------------------------------------------------

## Asks for a battle to be shown again (replay_ready, replay_failed).
func fetch_replay(attack_id: String) -> void:
	_run(_fetch_replay.bind(attack_id))


func _fetch_replay(attack_id: String) -> void:
	var reason := _unready()
	if reason == "":
		var result := await _call_rpc("replay_get", {"attack_id": attack_id}, TRIES)
		if result.ok:
			replay_ready.emit(result.payload)
			return
		reason = _reason(result)
	replay_failed.emit(attack_id, reason)


# --- The device's file ---------------------------------------------------------------

## This device's id, random and kept, since the operating system's own is missing or shared on some
## devices, the attack it has open and the defenses it has told of. A file that cannot be read, or holds an id no server would
## take, gets a new one, which is a new account; an attack that is not one is dropped.
func _load_device() -> void:
	var data := {}
	if FileAccess.file_exists(_device_path):
		data = Backend.read_json(FileAccess.get_file_as_string(_device_path))
		if not Backend.is_text(data.get("device_id"), Backend.DEVICE_ID_MIN):
			push_warning("The device's file is unreadable, starting a new one")
			data = {}
	if data.is_empty():
		_device_id = Crypto.new().generate_random_bytes(16).hex_encode()
		_write_device()
		return
	_device_id = data["device_id"]
	var attack: Variant = data.get("attack")
	if typeof(attack) == TYPE_DICTIONARY and Backend.is_text(attack.get("attack_id")) \
			and typeof(attack.get("commands")) == TYPE_ARRAY and typeof(attack.get("claimed")) == TYPE_DICTIONARY:
		_attack = attack
	chat.load_read(data.get("chat_read"))
	donations.load_gift(data.get("gift"))
	if OnlineShapes.is_whole(data.get("known")):
		_known = data["known"]
	if OnlineShapes.fits(data.get("taking_over"), {"sector": TYPE_INT, "known": TYPE_INT}) \
			and OnlineShapes.is_whole(data["taking_over"]["known"]):
		_claim = data["taking_over"]
		_is_claim_kept = true
		_taking_over = true
	if typeof(data.get("noticed")) == TYPE_ARRAY:
		_noticed = data["noticed"]
	if typeof(data.get("told")) == TYPE_ARRAY:
		_told = data["told"]
	if typeof(data.get("losses")) == TYPE_DICTIONARY \
			and (data["losses"] as Dictionary).values().all(OnlineShapes.fits.bind(OnlineShapes.AMOUNTS)):
		_losses = data["losses"]


func _write_device() -> void:
	var data := {"device_id": _device_id}
	if not _attack.is_empty():
		data["attack"] = _attack
	if _known != NEVER_KNOWN:
		data["known"] = _known
	if not _claim.is_empty():
		data["taking_over"] = _claim
	if not _noticed.is_empty():
		data["noticed"] = _noticed
	if not chat.kept_read().is_empty():
		data["chat_read"] = chat.kept_read()
	if not donations.kept_gift().is_empty():
		data["gift"] = donations.kept_gift()
	if not _told.is_empty():
		data["told"] = _told
	if not _losses.is_empty():
		data["losses"] = _losses
	var error := AtomicFile.write(_device_path, JSON.stringify(data))
	if error != OK:
		push_warning("Could not save the device's file: %s" % error_string(error))
	_unwritten = error != OK
	_write_at = Time.get_ticks_msec() + JOURNAL_MSEC
