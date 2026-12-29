extends SceneTree
## Batch battles for balance (docs/reference/battle.md, **Tools**): runs a scripted attack for N
## seeds against a layout on the shipped data, headless, and writes one CSV row per seed. Run it
## after an import (tools/gates.sh does one), from the project root:
##
##   $GODOT --headless --path . -s res://tools/sim_battles.gd -- [--seeds=10] \
##       [--army=ranger:100,brawler:40] [--level=3] [--cc=5] [--band=even | --outpost=2] \
##       [--strategy=random] [--abilities=repair_swarm:2,emp_burst:1] [--garrison=ranger:40] \
##       [--layout=<save.json>] [--out=<file.csv>]
##
## The layout is the debug build's template base (TemplateBase: every type at its Command Center
## 10 count, at its top level, every resource at its cap) unless --layout names a save file,
## which is only read, or --band names an expedition band or --outpost a field index: then each seed
## lays out that band's first field (or field --outpost) of sector seed `seed`, epoch 0, with
## OutpostGenerator against a player of Command Center
## --cc (5 by default) holding the capacity of every storage at its count and top allowed level,
## as tools/gen_outposts.gd does. An epoch's field count and bands vary with the seed
## (docs/reference/expeditions.md), so a seed whose epoch 0 has no such field is skipped, and the
## summary says how many were. --cc also sets every unit's and ability's level to the highest
## a base of that level can have researched (its best Research Lab's), unless --level gives one
## level for all (3 by default without --cc; clamped to each).
##
## Each seed's attack is ScriptedAttack's (src/core/battle/scripted_attack.gd), drawn from the seed;
## the sim itself draws nothing. --strategy picks one of its strategies: random (the default),
## edge, two_edges or waves. --garrison gives the defender units of its own (battle.md, **The garrison**), none
## by default, at levels set as the army's are. Without --out the CSV goes to stdout; a
## summary line (the stars and the mean destruction) goes to stderr. The design and variant columns
## are the outpost's design and its variant (expeditions.md), empty for the template base or a save; garrison_out and
## garrison_lost are how many of the garrison came out and fell. The ms column is
## the wall time of the battle's first run, stepped tick by tick with each step timed (a little
## more than a bare BattleSim.run), and max_tick_ms its slowest tick, each tick the faster of two
## runs (as the battle scenario times them, so a moment the machine spent elsewhere does not
## count), both read here, in the tool, never in the sim: they are how the performance budget is
## measured.

const DEFAULT_ARMY := "ranger:100,brawler:40,jet_trooper:20,hover_tank:5,gunship:2"


func _init() -> void:
	var options := _options()
	var catalog := Catalog.load_default()
	if catalog.load_error != "":
		printerr("sim_battles: the data does not load: ", catalog.load_error)
		quit(1)
		return
	var strategy := str(options.get("strategy", "random"))
	if not ScriptedAttack.STRATEGIES.has(strategy):
		printerr("sim_battles: --strategy is one of ", ", ".join(ScriptedAttack.STRATEGIES))
		quit(1)
		return
	var outpost := int(options.get("outpost", "-1"))
	var band := str(options.get("band", ""))
	var cc := clampi(int(options.get("cc", "5")), 1, catalog.max_cc_level())
	if outpost >= catalog.expedition_max_fields():
		printerr("sim_battles: %d is not a field" % outpost)
		quit(1)
		return
	if band != "" and not catalog.expedition_bands().any(func(entry: Dictionary) -> bool: return entry["id"] == band):
		printerr("sim_battles: %s is not a band" % band)
		quit(1)
		return
	if band != "" and outpost >= 0:
		printerr("sim_battles: --band and --outpost are one or the other")
		quit(1)
		return
	var capacity := _capacity(catalog, cc)
	var defender := {}
	if outpost < 0 and band == "":
		defender = _defender(catalog, str(options.get("layout", "")))
		if defender.is_empty():
			quit(1)
			return
	var army := _army(str(options.get("army", DEFAULT_ARMY)))
	var abilities := _army(str(options.get("abilities", "")))
	var garrison := _army(str(options.get("garrison", "")))
	var lab := _best_level(catalog, catalog.research_type, cc)
	var levels := {}
	for unit: String in army.merged(garrison):
		levels[unit] = _researched(catalog, unit, false, lab) if _by_cc(options) else int(options.get("level", "3"))
	var ability_levels := {}
	for ability: String in abilities:
		ability_levels[ability] = _researched(catalog, ability, true, lab) if _by_cc(options) \
			else int(options.get("level", "3"))
	var seeds := int(options.get("seeds", "10"))
	var lines := PackedStringArray()
	var header := PackedStringArray(["seed", "ticks", "destruction", "stars"])
	for res: String in catalog.resources:
		header.append("loot_" + res)
	header.append_array(PackedStringArray(["deployed", "abilities", "ms", "max_tick_ms", "design", "variant",
		"garrison_out", "garrison_lost"]))
	lines.append(",".join(header))
	var star_counts := [0, 0, 0, 0]
	var destruction_sum := 0
	var fought := 0
	var defended := {"units": garrison, "unit_levels": levels}
	for seed_value: int in range(1, seeds + 1):
		var design := ""
		var variant := ""
		if outpost >= 0 or band != "":
			var index := outpost if band == "" else _first_of(catalog, seed_value, band)
			var field := OutpostGenerator.generate_field(catalog, seed_value, 0, index, cc, capacity)
			if field.is_empty():
				continue
			defender = field["defender"]
			design = field["design"]
			variant = str(field["variant"])
		fought += 1
		var setup := _setup(seed_value, army, levels, abilities, ability_levels,
			defender if garrison.is_empty() else defender.merged({"garrison": defended}))
		var refused := BattleSim.create(catalog, setup).setup_error
		if refused != "":
			printerr("sim_battles: ", refused)
			quit(1)
			return
		setup["commands"] = ScriptedAttack.commands(catalog, setup, strategy, seed_value)
		var ticks := PackedInt32Array()
		var started := Time.get_ticks_usec()
		var sim := _timed_run(catalog, setup, ticks)
		var result := sim.result()
		var ms := (Time.get_ticks_usec() - started) / 1000
		_timed_run(catalog, setup, ticks)
		var slowest := 0
		for t: int in ticks.size():
			slowest = maxi(slowest, ticks[t])
		var deployed := 0
		var deployed_dict: Dictionary = result["deployed"]
		for unit: Variant in deployed_dict:
			deployed += int(deployed_dict[unit])
		var used := 0
		var used_dict: Dictionary = result["abilities_used"]
		for ability: Variant in used_dict:
			used += int(used_dict[ability])
		var stars: int = result["stars"]
		star_counts[stars] += 1
		destruction_sum += int(result["destruction"])
		var row := PackedStringArray([str(seed_value), str(result["ticks"]), str(result["destruction"]),
			str(stars)])
		var loot: Dictionary = result["loot"]
		for res: String in catalog.resources:
			row.append(str(loot[res]))
		row.append_array(PackedStringArray([str(deployed), str(used), str(ms), "%.3f" % (slowest / 1000.0),
			design, variant, str(sim.garrison_count()), str(sim.garrison_count() - sim.garrison_alive())]))
		lines.append(",".join(row))
	var skipped := "" if fought == seeds else " (%d skipped: no such field)" % (seeds - fought)
	printerr("sim_battles: %s, %d seeds%s: stars 0/1/2/3 %d/%d/%d/%d, mean destruction %d%%" % [
		strategy, fought, skipped, star_counts[0], star_counts[1], star_counts[2], star_counts[3],
		destruction_sum / maxi(fought, 1)])
	var text := "\n".join(lines) + "\n"
	var out := str(options.get("out", ""))
	if out == "":
		print(text)
	else:
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file == null:
			printerr("sim_battles: cannot write ", out)
			quit(1)
			return
		file.store_string(text)
		print("sim_battles: %d battles written to %s" % [fought, out])
	quit(0)


## Runs a battle to its end tick by tick, as BattleSim.run does, keeping in `ticks` each tick's
## step time in microseconds, the lower of this run's and what is there; returns the battle.
func _timed_run(catalog: Catalog, setup: Dictionary, ticks: PackedInt32Array) -> BattleSim:
	var sim := BattleSim.create(catalog, setup)
	while not sim.is_over():
		var at := Time.get_ticks_usec()
		sim.step()
		var spent := Time.get_ticks_usec() - at
		if sim.tick > ticks.size():
			ticks.append(spent)
		elif spent < ticks[sim.tick - 1]:
			ticks[sim.tick - 1] = spent
	return sim


## --key=value user arguments.
func _options() -> Dictionary:
	var options := {}
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--") and argument.contains("="):
			var parts := argument.substr(2).split("=", true, 1)
			options[parts[0]] = parts[1]
	return options


## Whether the levels come from --cc: it is given and --level is not.
func _by_cc(options: Dictionary) -> bool:
	return options.has("cc") and not options.has("level")


func _army(spec: String) -> Dictionary:
	var army := {}
	for part: String in spec.split(",", false):
		var pair := part.split(":")
		army[pair[0]] = int(pair[1]) if pair.size() > 1 else 1
	return army


## The highest level of `type` whose `requires_cc` a Command Center of level `cc` allows; 0 when
## none does.
func _best_level(catalog: Catalog, type: String, cc: int) -> int:
	var best := 0
	for level: int in range(1, catalog.max_level(type) + 1):
		if int(catalog.level_stats(type, level).get("requires_cc", 1)) <= cc:
			best = level
	return best


## The highest level of a unit (or an ability) a Research Lab of level `lab` can have researched.
func _researched(catalog: Catalog, id: String, ability: bool, lab: int) -> int:
	var top := catalog.ability_max_level(id) if ability else catalog.unit_max_level(id)
	var best := 1
	for level: int in range(2, top + 1):
		var stats := catalog.ability_level_stats(id, level) if ability else catalog.unit_level_stats(id, level)
		if int(stats.get("requires_lab", 0)) <= lab:
			best = level
	return best


## A base of that level (its Command Center at it) with every storage at its count and its top
## allowed level.
func _capacity(catalog: Catalog, cc: int) -> Dictionary[String, int]:
	var capacity: Dictionary[String, int] = {}
	for res: String in catalog.resources:
		capacity[res] = 0
	for type: String in catalog.types():
		# The Command Center's level k requires k - 1, so a base of level cc has it at cc.
		var best := cc if type == Catalog.HQ_TYPE else maxi(_best_level(catalog, type, cc), 1)
		var storage: Dictionary = catalog.level_stats(type, best).get("storage", {})
		for res: Variant in storage:
			capacity[str(res)] += int(storage[res]) * catalog.max_count(type, cc)
	return capacity


## The first field of band `band` in sector seed `seed_value`'s epoch 0; -1 when it has none.
func _first_of(catalog: Catalog, seed_value: int, band: String) -> int:
	for index: int in Sector.field_count_of(catalog, seed_value, 0):
		if Sector.band_of(catalog, seed_value, 0, index)["id"] == band:
			return index
	return -1


## {"buildings", "resources"} of the template base or of a save file.
func _defender(catalog: Catalog, path: String) -> Dictionary:
	var data: Dictionary = {}
	if path == "":
		data = TemplateBase.build(catalog, catalog.grid_size, 0)
	else:
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if typeof(parsed) != TYPE_DICTIONARY:
			printerr("sim_battles: cannot read the layout ", path)
			return {}
		data = parsed
	return {"buildings": data.get("buildings", []), "resources": data.get("resources", {})}


func _setup(seed_value: int, army: Dictionary, levels: Dictionary, abilities: Dictionary,
		ability_levels: Dictionary, defender: Dictionary) -> Dictionary:
	return {
		"seed": seed_value,
		"attacker": {"army": army, "unit_levels": levels, "abilities": abilities,
			"ability_levels": ability_levels},
		"defender": defender,
		"commands": [],
	}
