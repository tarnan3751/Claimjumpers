extends SceneTree
## Simulated raids for balance (docs/reference/online-rules.md, **Raids by simulated players**): fights the same raids on
## the simulated bases of a Command Center level twice, against a base with no reinforcements and against one with a full
## Beacon, on the shipped data, and prints a line a level. Run it through its wrapper, after an import (tools/gates.sh does
## one):
##
##   tools/sim_matrix.sh --raids [--seeds=100] [cc ...]
##
## Everything follows from a raid's seed, 0 to seeds - 1. The bases are those of ACCOUNT's simulated players of the level, the
## seed picking one in turn; the raider is one of a level below, the same and a level above in turn, none below
## matchmaking.min_cc or above the top; the raider's army and its script are RaidRules' draw from the seed, and the units in
## the Beacon SimulatedGarrisons.units_of's from it, filling its whole room.

const ACCOUNT := "raids"
const AT := 2_000_000


func _init() -> void:
	var catalog := Catalog.load_default()
	if catalog.load_error != "":
		printerr("sim_raids: the data does not load: ", catalog.load_error)
		quit(1)
		return
	var seeds := 100
	var levels := PackedStringArray()
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--seeds="):
			seeds = maxi(1, int(arg.trim_prefix("--seeds=")))
		elif arg.is_valid_int():
			levels.append(arg)
	var world := SimulatedWorld.new(catalog)
	var people := {}
	for player: Dictionary in world.newcomers(ACCOUNT, AT):
		people.get_or_add(player["player"]["cc"], []).append(player)
	for level: String in levels:
		if not people.has(int(level)):
			printerr("sim_raids: no simulated player is of Command Center ", level)
			quit(1)
			return
		for full: bool in [false, true]:
			print("CC %s %s: %s" % [level, "full Beacon" if full else "no reinforcements", _raids(catalog, world, people, int(level), seeds, full)])
	quit()


## The raids of a level's seeds: the stars, the mean destruction, and with a garrison what of it fell.
func _raids(catalog: Catalog, world: SimulatedWorld, people: Dictionary, cc: int, seeds: int, full: bool) -> String:
	var stars := [0, 0, 0, 0]
	var destruction := 0
	var brought := 0
	var fell := 0
	var raids_with_losses := 0
	for seed_value: int in seeds:
		var by := clampi(cc - 1 + seed_value % 3, int(catalog.online["matchmaking"]["min_cc"]), catalog.max_cc_level())
		var raider := _side(world, people[by][(seed_value + 1) % people[by].size()])
		var target := _side(world, people[cc][seed_value % people[cc].size()])
		if full:
			var room := DonationRules.capacity(BaseState.from_dict(catalog, target["base"]))
			target["base"].merge(SimulatedGarrisons.units_of(catalog, cc, room, seed_value), true)
		var answer := RaidRules.raid_now(catalog, raider, target, "raid", OnlineRpcs.planet_seed(target["player"]["user_id"]),
			seed_value, AT, "")
		if answer["error"] != "":
			return "seed %d was not fought: %s" % [seed_value, answer["error"]]
		stars[answer["outcome"]["stars"]] += 1
		destruction += answer["outcome"]["destruction"]
		var lost := _total(answer["events"][1]["event"].get("reinforcements", {}))
		brought += _total(target["base"]["reinforcements"])
		fell += lost
		raids_with_losses += 1 if lost > 0 else 0
	var line := "stars 0/1/2/3 %d/%d/%d/%d, mean destruction %d%%" % (stars + [destruction / seeds])
	if full:
		line += ", some fell in %d raids, %d%% of the units" % [raids_with_losses, fell * 100 / maxi(1, brought)]
	return line


## A simulated player as RaidRules takes a side, their base made anew.
func _side(world: SimulatedWorld, player: Dictionary) -> Dictionary:
	return {"player": player["player"], "guard": player["guard"],
		"base": BaseSnapshot.stored_state(world.base_of(player["player"], AT), 1, "none")}


static func _total(units: Dictionary) -> int:
	var total := 0
	for unit: String in units:
		total += int(units[unit])
	return total
