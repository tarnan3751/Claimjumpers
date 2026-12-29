class_name SimulatedAlliances
extends RefCounted
## The alliances of the simulated players (docs/reference/online.md, **The simulated world**), so there is one
## to find and to join before there are other people. Each account finds a handful made of its own simulated
## players (SimulatedWorld), of every size and openness, the first time it asks about alliances; the players
## left over are in none, and may ask to join one the account leads.
##
## Nobody plays them, and nothing here runs by itself. What a simulated leader answers to a request, and who
## asks to join the player's alliance, is drawn from a seed with the time it falls at, and done when the
## player's next call finds that time past (catch_up), as if it had been done then. A simulated player
## changes nobody's role and puts nobody out.

## Each alliance's share of the member limit in percent, and whether it is open.
const SIZES_PCT := [100, 40, 27, 10]
const OPEN := [true, true, false, false]
## A member in so many is an officer.
const MEMBERS_PER_OFFICER := 6
## How long a leader takes to answer a request, and how many in a hundred they accept.
const ANSWER_SECONDS := [60, 600]
const ACCEPTED_PCT := 75
## How long until the next simulated player asks to join the alliance a player leads, and the most who do
## between two of the player's calls.
const ASK_SECONDS := [120, 900]
const ASKS_AT_ONCE := 5
const SALT := 0x3D8E61C7
const NAME_FIRST := ["Blue", "Dark", "Elite", "Gold", "Iron", "Lost", "Mad", "Nova", "Red", "Royal", "Space", "Star"]
const NAME_SECOND := ["Bears", "Crew", "Foxes", "Kings", "Legion", "Rebels", "Rogues", "Sharks", "Squad", "United",
	"Vipers", "Wolves"]
const DESCRIPTIONS := ["active every day, donate when you can", "new players welcome :)", "chill alliance, no drama",
	"Small crew, actives only"]

## How many names of words are drawn before one that is a number is looked for, and how many of those.
const NAME_DRAWS := 24
const NAME_NUMBERS := 1000

var _catalog: Catalog


func _init(catalog: Catalog) -> void:
	_catalog = catalog


## The id of the alliance `index`, from 0, of those made for an account.
static func id_of(user_id: String, index: int) -> String:
	return ("simulated:%s:%d" % [user_id, index]).md5_text()


## Makes an account's alliances, the first time.
func settle(rpcs: AllianceRpcs, user_id: String, at: int) -> void:
	if not _bots(rpcs, user_id).is_empty():
		return
	var rng := SeededRng.new(_seed_of("alliances", user_id))
	var people: Array[String] = []
	for i: int in SimulatedWorld.POPULATION:
		var id := SimulatedWorld.id_of(user_id, i)
		if not rpcs.card_of(id).is_empty() and rpcs.member_of(id)["alliance_id"] == "":
			people.append(id)
	for i: int in SIZES_PCT.size():
		var size := maxi(1, int(_catalog.online["alliance"]["members"]) * SIZES_PCT[i] / 100)
		if people.size() < size:
			break
		var members := []
		for k: int in size:
			var card := rpcs.card_of(people.pop_at(rng.range_int(0, people.size() - 1)))
			var role := AllianceRules.LEADER if k == 0 else AllianceRules.OFFICER if k * MEMBERS_PER_OFFICER <= size \
				else AllianceRules.PLAIN
			members.append({"card": card, "role": role})
		var rules: Dictionary = _catalog.online["alliance"]
		var name := _free_name(rpcs, rng)
		if name == "":
			break
		var wanted := {"name": name, "open": OPEN[i],
			"description": (DESCRIPTIONS[i] as String).left(int(rules["description_max"])),
			"emblem": {"shape": rng.range_int(0, int(rules["emblem_shapes"]) - 1), "color": rng.range_int(0, int(rules["emblem_colors"]) - 1)}}
		var id := id_of(user_id, i)
		if rpcs.alliance_of(id).is_empty():
			rpcs.store(AllianceRules.made(wanted, id, members, at), at)
	_keep(rpcs, {"user_id": user_id, "alliance_id": "", "asks": 0, "next_at": 0}, at)


## Does what simulated players would have done by `at` that the player's own alliance or requests would show,
## the earliest first.
func catch_up(rpcs: AllianceRpcs, user_id: String, at: int) -> void:
	var bots := _bots(rpcs, user_id)
	if bots.is_empty():
		return
	while _answer_one(rpcs, user_id, at):
		pass
	var alliance := rpcs.alliance_of(rpcs.member_of(user_id)["alliance_id"])
	if AllianceRules.role_of(alliance, user_id) != AllianceRules.LEADER:
		return
	if bots["alliance_id"] != alliance["alliance_id"]:
		bots = {"user_id": user_id, "alliance_id": alliance["alliance_id"], "asks": 0, "next_at": at + _ask_wait(alliance, 0)}
		_keep(rpcs, bots, at)
	var asked := 0
	while asked < ASKS_AT_ONCE and int(bots["next_at"]) <= at:
		_ask(rpcs, user_id, bots["alliance_id"], bots["asks"], bots["next_at"])
		asked += 1
		bots["asks"] += 1
		# After a long absence the rest begin anew from here.
		bots["next_at"] = (bots["next_at"] if asked < ASKS_AT_ONCE else at) + _ask_wait(alliance, bots["asks"])
		_keep(rpcs, bots, at)


## Answers the earliest of the player's requests that a simulated leader would have answered by `at`; whether
## there was one.
func _answer_one(rpcs: AllianceRpcs, user_id: String, at: int) -> bool:
	var member := rpcs.member_of(user_id)
	var first := {}
	for alliance: Dictionary in rpcs.asked_by(member):
		var leader: String = alliance["members"][alliance["members"].find_custom(func(entry: Dictionary) -> bool:
			return entry["role"] == AllianceRules.LEADER)]["user_id"]
		if not SimulatedWorld.is_simulated({"user_id": leader}):
			continue
		for request: Dictionary in alliance["requests"]:
			if request["user_id"] == user_id:
				var rng := SeededRng.new(_seed_of("answer:%s:%d" % [alliance["alliance_id"], request["at"]], user_id))
				var due: int = request["at"] + rng.range_int(ANSWER_SECONDS[0], ANSWER_SECONDS[1])
				if due <= at and (first.is_empty() or due < first["due"]):
					first = {"due": due, "alliance": alliance, "leader": leader, "accepts": rng.range_int(0, 99) < ACCEPTED_PCT}
	if first.is_empty():
		return false
	var answer := {"error": AllianceRules.ERR_FULL}
	if first["accepts"]:
		answer = AllianceRules.accept(_catalog, first["leader"], first["alliance"], member, rpcs.card_of(user_id),
			rpcs.asked_by(member), first["due"])
	if answer["error"] != "":
		answer = AllianceRules.decline(first["leader"], first["alliance"], member, rpcs.card_of(user_id))
	return rpcs.store(answer, at, first["leader"]) == ""


## One of the account's simulated players who are in no alliance comes to the player's, or asks to.
func _ask(rpcs: AllianceRpcs, user_id: String, alliance_id: String, number: int, at: int) -> void:
	var free: Array[String] = []
	for i: int in SimulatedWorld.POPULATION:
		var id := SimulatedWorld.id_of(user_id, i)
		var member := rpcs.member_of(id)
		if member["alliance_id"] == "" and not (member["requests"] as Array).has(alliance_id) and not rpcs.card_of(id).is_empty():
			free.append(id)
	if free.is_empty():
		return
	var rng := SeededRng.new(_seed_of("who:%s:%d" % [alliance_id, number], user_id))
	var id := free[rng.range_int(0, free.size() - 1)]
	var member := rpcs.member_of(id)
	var answer := AllianceRules.enter(_catalog, rpcs.alliance_of(alliance_id), member, rpcs.card_of(id), rpcs.asked_by(member), at)
	if answer["error"] == "":
		rpcs.store(answer, at, id)


static func _ask_wait(alliance: Dictionary, number: int) -> int:
	return SeededRng.new(_seed_of("ask:%d" % number, alliance["alliance_id"])).range_int(ASK_SECONDS[0], ASK_SECONDS[1])


## A name nobody has: two words, or, when none of the draws will do, the first number that does; "" when no
## number does either, by the catalog's own rules.
func _free_name(rpcs: AllianceRpcs, rng: SeededRng) -> String:
	for i: int in NAME_DRAWS:
		var name := "%s %s" % [NAME_FIRST[rng.range_int(0, NAME_FIRST.size() - 1)], NAME_SECOND[rng.range_int(0, NAME_SECOND.size() - 1)]]
		if _is_free(rpcs, name):
			return name
	for i: int in NAME_NUMBERS:
		var name := str(i + 1).pad_zeros(int(_catalog.online["alliance"]["name_min"]))
		if _is_free(rpcs, name):
			return name
	return ""


func _is_free(rpcs: AllianceRpcs, name: String) -> bool:
	return AllianceRules.check_name(_catalog, name) == "" \
		and rpcs.objects().read(AllianceRules.NAME, AllianceRules.folded(name), "").is_empty()


func _bots(rpcs: AllianceRpcs, user_id: String) -> Dictionary:
	return rpcs.objects().read(OnlineObjects.ALLIANCE_BOTS, user_id, user_id)


func _keep(rpcs: AllianceRpcs, bots: Dictionary, at: int) -> void:
	rpcs.objects().commit([{"collection": OnlineObjects.ALLIANCE_BOTS, "key": bots["user_id"], "user_id": bots["user_id"],
		"value": bots}], [], at)


static func _seed_of(what: String, user_id: String) -> int:
	return Sector.mix(SALT, ("%s:%s" % [what, user_id]).md5_text().left(8).hex_to_int())
