class_name SimulatedWorld
extends RefCounted
## The players a server is filled with (docs/reference/online.md, **The simulated world**), so
## there is somebody to attack before there is anybody else. Each account finds POPULATION of its own,
## made from its user id alone, so the same account always meets the same ones. To the server they are
## players like any other: a card, a guard and, once somebody looks, a base.
##
## A base is an expedition's outpost (OutpostGenerator) lived in: laid out at the player's Command
## Center level, linked to their account, and holding a share of what it can store. It is made only
## when first scouted or attacked, about 10 ms each on the development Mac, where the cards of them
## all take a fraction of one.

const POPULATION := 60
## How far a simulated player's points lie from a new player's, either way.
const POINTS_SPREAD := 300
## What a base holds of its storage, in percent.
const STORED_MIN := 30
const STORED_MAX := 80
## The expedition band whose outposts are at the level asked for, neither thinned nor strengthened.
const BAND := "even"
const SALT := 0x51B0A7D3
const PREFIX := "sim-"
## The battles a simulated player's log keeps: nobody reads it.
const LOG_KEPT := 2
## A player's name, a first and a second part: 256 in all.
const NAME_FIRST := ["Big", "Cosmic", "Dark", "Iron", "Its", "King", "Lazy", "Lil", "Mad", "Moon", "Mr", "Red", "Sir",
	"Sneaky", "The", "Turbo"]
const NAME_SECOND := ["Boss", "Dave", "goose", "Fox", "Ghost", "Jake", "Leo", "Ninja", "Panda", "Pilot", "Rex", "Tank",
	"toast", "Viper", "wolf", "Zed"]

var _catalog: Catalog
## Held here: a Callable keeps nothing.
var _garrisons: SimulatedGarrisons


func _init(catalog: Catalog) -> void:
	_catalog = catalog
	_garrisons = SimulatedGarrisons.new(catalog)


## Has a server's functions find its players here.
func fill(rpcs: OnlineRpcs) -> void:
	rpcs.newcomers = newcomers
	rpcs.missing_base = base_of
	rpcs.is_raider = is_simulated
	rpcs.garrison_of = _garrisons.garrison_of
	rpcs.alliances.bots = SimulatedAlliances.new(_catalog)
	rpcs.league.bots = SimulatedLeague.new(_catalog)
	rpcs.chat.fill()
	rpcs.donations.bots = SimulatedDonations.new(_catalog)
	rpcs.wars.bots = SimulatedWars.new(_catalog)


## The id of an account's simulated player `index`, from 0.
static func id_of(user_id: String, index: int) -> String:
	return "%s%02d-%s" % [PREFIX, index, ("%s:%d" % [user_id, index]).md5_text().left(12)]


## Whether the player whose card this is is one of these: only they raid a player who is away.
static func is_simulated(card: Dictionary) -> bool:
	return (card["user_id"] as String).begins_with(PREFIX)


## The simulated players a new account finds: [{"player": card, "guard": guard}, ...], spread evenly
## over the Command Center levels that can be attacked, nobody shielded or about.
func newcomers(user_id: String, at: int) -> Array[Dictionary]:
	var rng := SeededRng.new(_seed_of(user_id))
	var lowest: int = _catalog.online["matchmaking"]["min_cc"]
	var levels := _catalog.max_cc_level() - lowest + 1
	var names := {}
	var found: Array[Dictionary] = []
	for i: int in POPULATION:
		var name := ""
		while name == "" or names.has(name):
			name = "%s%s" % [NAME_FIRST[rng.range_int(0, NAME_FIRST.size() - 1)],
				NAME_SECOND[rng.range_int(0, NAME_SECOND.size() - 1)]]
		names[name] = true
		var points := maxi(0, int(_catalog.online["league"]["start_points"]) + rng.range_int(-POINTS_SPREAD, POINTS_SPREAD))
		var id := id_of(user_id, i)
		var guard := AttackRules.new_guard(_catalog, id, "none", at)
		guard["shield_until"] = 0
		guard["last_seen"] = 0
		found.append({"player": {"user_id": id, "name": name, "cc": lowest + i % levels, "points": points,
			"tier": LeagueRules.tier_of(_catalog, points)}, "guard": guard})
	return found


## The base of the simulated player whose card this is, as it stands at `at`; null for anybody else, or
## when the catalog lays out no outposts.
func base_of(card: Dictionary, at: int) -> BaseState:
	var user_id: String = card["user_id"]
	if not user_id.begins_with(PREFIX):
		return null
	var seed_value := _seed_of(user_id)
	var index := 0
	while true:
		var band := Sector.band_of(_catalog, seed_value, 0, index)
		if band.is_empty():
			return null
		if band["id"] == BAND:
			break
		index += 1
	var nothing: Dictionary[String, int] = {}
	var field := OutpostGenerator.generate_field(_catalog, seed_value, 0, index, card["cc"], nothing)
	var buildings := []
	for entry: Dictionary in field["defender"]["buildings"]:
		# An outpost's Command Center stands one level over the level it is laid out for.
		var level: int = card["cc"] if entry["type"] == Catalog.HQ_TYPE else entry["level"]
		buildings.append({"id": entry["id"], "type": entry["type"], "cell": entry["cell"], "level": level,
			"target_level": level, "finish_at": 0})
	var state := BaseState.from_dict(_catalog, {"version": BaseState.SAVE_VERSION, "now": at, "buildings": buildings})
	var rng := SeededRng.new(seed_value)
	for res: String in _catalog.resources:
		state.resources[res] = state.capacity(res) * rng.range_int(STORED_MIN, STORED_MAX) / 100
	state.apply({"op": "link", "account": user_id, "seq": 0}, at)
	return state


## Lets go of what the simulated players would never look at, so a server that is a file on a phone stays
## small: their logs but the newest rows, a battle its attacker has let go of, the talk in alliances no player is
## in and their wars, and the events no client of theirs will ever ask for.
func tidy(storage: HostStorage, rpcs: OnlineRpcs) -> void:
	var kept := {}
	var rows := storage.all(AttackRules.BATTLE_LOG).filter(func(row: Dictionary) -> bool:
		return (row["user_id"] as String).begins_with(PREFIX))
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["key"] < b["key"])
	for row: Dictionary in rows:
		var user: String = row["user_id"]
		kept[user] = kept.get(user, 0) + 1
		if kept[user] > LOG_KEPT or storage.find(AttackRules.BATTLE_LOG, row["key"], row["value"]["opponent"]).is_empty():
			rpcs.forget(row)
	rpcs.chat.tidy()
	rpcs.wars.tidy()
	if rpcs.donations.bots != null:
		rpcs.donations.bots.tidy(storage, rpcs.alliances)
	for inbox: Dictionary in storage.all(OnlineRpcs.INBOX):
		if (inbox["user_id"] as String).begins_with(PREFIX):
			storage.remove(OnlineRpcs.INBOX, inbox["key"], inbox["user_id"])


static func _seed_of(user_id: String) -> int:
	return Sector.mix(SALT, user_id.md5_text().left(8).hex_to_int())
