extends RefCounted
## Players on an OnlineHost serving the online game, for tests: each call goes through the host's door
## as a client's does, text in and text out. The catalog is the expedition fixture's with the online
## fixture's rules (Fixtures.online_catalog says their numbers) and the battle fixture's garrison, so simulated players
## can be laid out and reinforcements defend a base.
## Use with: const World := preload("res://test/support/online_world.gd")

const Fixtures := preload("res://test/support/fixtures.gd")
const START := 1_000_000

var catalog: Catalog
var host: OnlineHost
var rpcs: OnlineRpcs
var at: int = START
## User id -> the session's token, and the base as the player's client has it.
var tokens: Dictionary[String, String] = {}
var bases: Dictionary[String, BaseState] = {}
var _asked: int = 0
## Held here: a Callable keeps nothing.
var _simulated: SimulatedWorld


func _init(change: Callable = Callable()) -> void:
	catalog = online_catalog(change)
	host = OnlineHost.new("the test's secret")
	rpcs = OnlineRpcs.new(host, catalog)


## Fills the world with simulated players, who raid whoever is away: for each player from now on.
func fill() -> void:
	_simulated = SimulatedWorld.new(catalog)
	_simulated.fill(rpcs)


## Fights `count` of the raids due, as whatever runs the host does between requests; how many there were.
func work(count: int = 1 << 20) -> int:
	var fought := 0
	while rpcs.has_raids() and fought < count:
		assert(BackendResult.parse(host.run_own(rpcs.work_raid, at)).ok)
		fought += 1
	return fought


## The host stopped and started again from its file, its players signed in anew.
func restart() -> void:
	host = OnlineHost.from_dict(Backend.read_json(host.to_text(), Backend.MAX_HOST_DEPTH))
	var was := rpcs
	rpcs = OnlineRpcs.new(host, catalog)
	if was.is_raider.is_valid():
		fill()
	for device: String in host._devices:
		sign_in(device)


## The expedition fixture with the online fixture's rules, edited first by `change`.
static func online_catalog(change: Callable = Callable()) -> Catalog:
	var online: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.ONLINE))
	if change.is_valid():
		change.call(online)
	var units: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.UNITS))
	units.merge(JSON.parse_string(FileAccess.get_file_as_string(Fixtures.BATTLE_UNITS)))
	var rules: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.EXPEDITION_RULES))
	var battle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Fixtures.RULES))["battle"]
	rules["battle"]["garrison"] = battle["garrison"]
	return Catalog.from_json(JSON.stringify(rules, "", false),
		FileAccess.get_file_as_string(Fixtures.EXPEDITION_BUILDINGS), JSON.stringify(units), "{}", JSON.stringify(online))


## A base with a hangar, ten of melee in it, and half of what its Command Center stores.
static func base(with_catalog: Catalog, now: int) -> BaseState:
	var state := BaseState.create_new(with_catalog, now)
	for res: String in with_catalog.resources:
		state.resources[res] = state.capacity(res)
	state.apply({"op": "place", "type": "hangar", "cell": [2, 2]}, now)
	state.advance_to(now + 100_000)
	for res: String in with_catalog.resources:
		state.resources[res] = state.capacity(res) / 2
	state.army["melee"] = 10
	return state


## A device signed in for the first time, its base sent and linked: the user id.
func player(name: String) -> String:
	var user := sign_in("the-device-of-" + name)
	bases[user] = base(catalog, at - 100_000)
	assert(sync(user)["status"] == OnlineApi.OK)
	return user


func sign_in(device: String) -> String:
	var text := JSON.stringify({"call": "authenticate", "args": {"device_id": device, "create": true}})
	var session := BackendResult.parse(host.answer(text, at)).payload
	tokens[session["user_id"]] = session["token"]
	host._tokens[session["token"]]["expires_at"] = 1 << 50
	return session["user_id"]


## One RPC of a user's through the door.
func ask(user: String, id: String, body: Dictionary) -> BackendResult:
	return BackendResult.parse(host.answer(JSON.stringify({"token": tokens[user], "call": "rpc",
		"args": {"id": id, "payload": body}}), at))


## base_sync's arguments as a client sends them, its base with them.
func sync_body(user: String, change: Dictionary = {}) -> Dictionary:
	var state := bases[user]
	state.advance_to(at)
	var save := state.to_dict()
	save.erase("raids")
	_asked += 1
	var body := {"request_id": "sync-%d" % _asked, "battle_rules": BattleSim.rules_stamp(catalog), "device": "device-" + user,
		"account": state.online_account, "seq": state.online_seq, "rev": -1, "starting": false,
		"take_over": false, "base": save}
	body.merge(change, true)
	return body


## Sends a user's base until it is in step, its events applied as a client applies them: the last
## answer's payload.
func sync(user: String, change: Dictionary = {}) -> Dictionary:
	for i: int in 5:
		var result := ask(user, "base_sync", sync_body(user, change))
		if not result.ok or result.payload["status"] != OnlineApi.EVENTS:
			return result.payload if result.ok else {"status": result.message}
		for event: Dictionary in result.payload["events"]:
			if event["op"] == "link" or event["seq"] > bases[user].online_seq:
				var error := bases[user].apply(event, at)
				assert(error == "", error)
	return {"status": "never in step"}


## Puts a player among those a user is offered, as the last set they were given.
func offer(user: String, target: String) -> void:
	var offers := stored("offers", user, user)
	if Matchmaking.check_offered(catalog, offers, target, at) != "":
		host.storage.put("offers", user, user, {"user_id": user, "offered_at": at, "attacked_at": 0,
			"fought": false, "targets": [target]}, 0, 0, "", at)


## A user's attack on a player they have been offered.
func begin(user: String, target: String, request: String = "") -> BackendResult:
	offer(user, target)
	_asked += 1
	return ask(user, "attack_begin", {"request_id": request if request != "" else "begin-%d" % _asked,
		"battle_rules": BattleSim.rules_stamp(catalog), "user_id": target})


## The battle a scripted attack makes of a ticket: BattleSim's result.
func fight(ticket: Dictionary) -> Dictionary:
	var setup: Dictionary = ticket["setup"].duplicate(true)
	setup["commands"] = ScriptedAttack.commands(catalog, setup, "edge", 5)
	return BattleSim.run(catalog, setup)


func submit(user: String, ticket: Dictionary, result: Dictionary, request: String = "") -> BackendResult:
	_asked += 1
	var claimed := result.duplicate()
	claimed.erase("commands")
	return ask(user, "attack_submit", {"request_id": request if request != "" else "submit-%d" % _asked,
		"attack_id": ticket["attack_id"], "commands": result["commands"], "claimed": claimed})


## A stored object's value.
func stored(collection: String, key: String, user: String) -> Dictionary:
	return host.storage.find(collection, key, user).get("value", {})


## Changes a player's guard behind the host's back.
func set_guard(user: String, change: Dictionary) -> void:
	var guard := stored("guard", user, user).merged(change, true)
	host.storage.put("guard", user, user, guard, 0, 0, "", at)
