extends "res://test/support/online_world.gd"
## Players of OnlineWorld in alliances that fight wars, for tests. The fixture's rules: 1 to 3 a side, 1000 s to prepare,
## 5000 s of battle, two attacks each, 10 metal and 5 crystal a star at level 1.
## Use with: const WarWorld := preload("res://test/support/war_world.gd")

const PREP := 1000
const BATTLE := 5000


## A changing call of a user's: "" or why not.
func act(user: String, id: String, body: Dictionary = {}, request: String = "") -> String:
	var result := tried(user, id, body, request)
	return "" if result.ok else result.message if result.code == BackendResult.REJECTED else result.code


func tried(user: String, id: String, body: Dictionary = {}, request: String = "") -> BackendResult:
	_asked += 1
	return ask(user, id, {"request_id": request if request != "" else "act-%d" % _asked}.merged(body))


## An open alliance of `people`, the first its leader: its id.
func alliance(name: String, people: Array) -> String:
	var founded := tried(people[0], "alliance_found", {"name": name, "description": "", "open": true, "emblem": {"shape": 1, "color": 2},
		"seq": stored("base", people[0], people[0])["seq"]})
	assert(founded.ok, founded.message)
	var id: String = founded.payload["alliance"]["alliance_id"]
	for user: String in people.slice(1):
		var error := act(user, "alliance_join", {"alliance_id": id})
		assert(error == "", error)
	return id


func state(user: String) -> Dictionary:
	return ask(user, "war_get", {}).payload


func phase(user: String) -> String:
	return state(user).get("phase", "")


func record(alliance_id: String) -> Dictionary:
	return stored("alliance_war", alliance_id, "")


## The war an alliance is in or was in last.
func war(alliance_id: String) -> Dictionary:
	return stored("war", record(alliance_id).get("war_id", ""), "")


func frozen(war_id: String, user: String) -> Dictionary:
	return stored("war_base", "%s:%s" % [war_id, user], "")


## Something of the server's own, done as whatever runs the host has it done: work(at: int) -> Dictionary.
func own(work: Callable) -> BackendResult:
	return BackendResult.parse(host.run_own(work, at))


## The war of a user's alliance moved on at once: "" or why not.
func skip(user: String) -> String:
	var skipped := own(func(now: int) -> Dictionary: return rpcs.wars.skip_now(user, now))
	return "" if skipped.ok else skipped.message


## An attack whose result is put into the war behind the host's back.
func hit(war_id: String, user: String, target: String, stars: int, destruction: int = 60) -> void:
	var objects := OnlineObjects.new(host.storage)
	var before := objects.read("war", war_id, "")
	var id := "hit-%s-%s" % [user, target]
	var answer := WarRules.enter(before, [WarRules.new_entry(id, WarRules.side_with(before, user), user, target, at, at, WarRules.DONE).merged(
		{"stars": stars, "destruction": destruction}, true)])
	assert(objects.commit(answer["writes"], [], at) == "")


## A request for units, asked right after the last: what makes it one is its time alone.
func ask_units(user: String) -> int:
	var asked := tried(user, "units_ask")
	assert(asked.ok, asked.message)
	return asked.payload["request"]["asked_at"]


func give(user: String, to: String, asked_at: int, units: Dictionary) -> String:
	return act(user, "units_give", {"user_id": to, "asked_at": asked_at, "units": units, "rev": stored("base", user, user)["rev"]})


## A user's attack on a base of a war.
func war_begin(user: String, war_id: String, target: String, request: String = "") -> BackendResult:
	return tried(user, "attack_begin", {"battle_rules": BattleSim.rules_stamp(catalog), "user_id": target, "war": war_id}, request)


## The same fought and submitted: the outcome.
func war_attack(user: String, war_id: String, target: String) -> Dictionary:
	var ticket := war_begin(user, war_id, target)
	assert(ticket.ok, ticket.message)
	var settled := submit(user, ticket.payload, fight(ticket.payload))
	assert(settled.ok, settled.message)
	return settled.payload["outcome"]


## Reinforcements in a user's base, as others' gifts would have left them, and its client told.
func lend(user: String, count: int) -> void:
	var objects := OnlineObjects.new(host.storage)
	var held := objects.read("base", user, user)
	var state_now := BaseState.from_dict(catalog, held)
	var event := {"op": "reinforced", "from": "somebody", "units": {"melee": count}, "seq": state_now.online_seq + 1}
	assert(state_now.apply(event, state_now.now) == "")
	assert(objects.commit([{"collection": "base", "key": user, "user_id": user,
		"value": BaseSnapshot.stored_state(state_now, held["rev"] + 1, held["device"])}], [{"user_id": user, "event": event}], at) == "")
	assert(sync(user)["status"] == OnlineApi.OK)


## Everything there is, to be put back (put_back) as often as it takes.
func kept() -> Dictionary:
	var saves := {}
	for user: String in bases:
		saves[user] = bases[user].to_dict()
	return {"file": host.to_text(), "tokens": host._tokens, "saves": saves, "at": at, "asked": _asked}


## The world as `whole` has it, on a host started from its file, among simulated players who raid nobody.
func put_back(whole: Dictionary) -> void:
	host = OnlineHost.from_dict(Backend.read_json(whole["file"], Backend.MAX_HOST_DEPTH))
	host._tokens = whole["tokens"]
	rpcs = OnlineRpcs.new(host, catalog)
	fill()
	rpcs.is_raider = Callable()
	for user: String in whole["saves"]:
		bases[user] = BaseState.from_dict(catalog, whole["saves"][user])
	at = whole["at"]
	_asked = whole["asked"]


## A look that asks for nothing.
func look() -> void:
	host.answer(JSON.stringify({"token": "", "call": "nothing", "args": {}}), at)
