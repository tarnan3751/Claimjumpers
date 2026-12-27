extends HarnessScenario
## The expedition outposts as the player sees them (docs/reference/expeditions.md, **The
## designs**): each field below laid out by OutpostGenerator on the shipped data and opened in the
## battle view as a rival colony (a practice, so nothing is applied), framed on the whole field
## from the battle's camera angle, shot, then left by surrendering. First the first field of each
## band of sector seeds SEEDS for a player of each level in LEVELS (the same fields before and
## after a change to the generator); then, where the generator names designs, one field of each
## variant of each of Catalog.OUTPOST_DESIGNS, the first found for a player of the levels in
## VARIANT_LEVELS in sector seeds 1 to VARIANT_SEEDS, side by side in design order; then, where it
## draws variants, one of each of the compact's, the first found at COMPACT_LEVELS. The log gives each shot's field,
## band, design, variant and counts. Headless, the outposts are laid out, opened and checked (a
## battle sets up, nothing dropped, every variant found) and the shots skipped. Then the EXTRA
## fields. Screenshots: cc<level>-s<seed>-<band>, then design-<name>-<variant> (compact-<variant>
## for the compact's), then the EXTRA fields' cc<level>-s<seed>-<band>.

const SEEDS: Array[int] = [1, 2]
const LEVELS: Array[int] = [3, 5, 10]
const VARIANT_LEVELS: Array[int] = [8, 10]
const VARIANT_SEEDS := 60
const COMPACT_LEVELS: Array[int] = [3, 4]
## Read by path, so the scenario also runs on a generator from before the variants.
const DESIGNS_SCRIPT := "res://src/core/expedition/outpost_designs.gd"
## Fields shot last, each [level, sector seed, band]: the first field of the band (after the
## design examples, so the shots before keep their numbers).
const EXTRA: Array[Array] = [[7, 1, "easy"]]
## The camera's size framing the whole 48x48 field.
const FIELD_ZOOM := 40.0
## The cell framed at the screen's middle: a little below the field's, so the deploy tray hides
## less of its near corner.
const FRAMED := Vector2i(26, 26)


func run(main: MainScript) -> void:
	var catalog: Catalog = main.catalog
	for cc: int in LEVELS:
		for seed_value: int in SEEDS:
			for band: Dictionary in catalog.expedition_bands():
				var index := _first_of(catalog, seed_value, str(band["id"]))
				if index < 0:
					continue
				await _show(main, seed_value, index, cc, "cc%d-s%d-%s" % [cc, seed_value, band["id"]])
	var designs: Array[String] = []
	# Read by name, so the scenario also runs on a generator from before the designs.
	designs.assign((Catalog as Script).get_script_constant_map().get("OUTPOST_DESIGNS", []))
	var variants := 0
	if ResourceLoader.exists(DESIGNS_SCRIPT):
		variants = int((load(DESIGNS_SCRIPT) as Script).get_script_constant_map().get("VARIANTS", 0))
	if not designs.is_empty() and variants > 0:
		var wanted: Array[String] = []
		for design: String in designs:
			for variant: int in range(1, variants + 1):
				wanted.append("%s/%d" % [design, variant])
		var found := _find(catalog, wanted, VARIANT_LEVELS)
		for key: String in wanted:
			check(found.has(key), "a %s found at levels %s in seeds 1 to %d" % [key, VARIANT_LEVELS, VARIANT_SEEDS])
			if found.has(key):
				var at: Array = found[key]
				await _show(main, int(at[1]), int(at[2]), int(at[0]), "design-" + key.replace("/", "-"))
		var compacts: Array[String] = []
		for variant: int in range(1, variants + 1):
			compacts.append("compact/%d" % variant)
		var found_compact := _find(catalog, compacts, COMPACT_LEVELS)
		for key: String in compacts:
			check(found_compact.has(key), "a %s found at levels %s" % [key, COMPACT_LEVELS])
			if found_compact.has(key):
				var at: Array = found_compact[key]
				await _show(main, int(at[1]), int(at[2]), int(at[0]), key.replace("/", "-"))
	for extra: Array in EXTRA:
		var index := _first_of(catalog, int(extra[1]), str(extra[2]))
		if index >= 0:
			await _show(main, int(extra[1]), index, int(extra[0]), "cc%d-s%d-%s" % [extra[0], extra[1], extra[2]])


## Lays field `index` of sector seed `seed_value` out for a player of level `cc`, opens it as a
## rival colony, frames the whole field and shoots it as `name`; then surrenders and returns.
func _show(main: MainScript, seed_value: int, index: int, cc: int, name: String) -> void:
	var catalog: Catalog = main.catalog
	var field := OutpostGenerator.generate_field(catalog, seed_value, 0, index, cc, _capacity(catalog, cc))
	var buildings: Array = (field["defender"] as Dictionary)["buildings"]
	say("%s: seed %d field %d, %s band, design %s/%d, outpost CC %d, %d buildings, %d rings, dropped %d" % [
		name, seed_value, index, field["band"], field.get("design", "(none)"), int(field.get("variant", 0)),
		field["cc"], buildings.size(),
		(field["rings"] as Array).size(), field["dropped"]])
	check(int(field["dropped"]) == 0, "%s drops nothing" % name)
	var setup := OutpostGenerator.battle_setup(field, {"ranger": 1}, {})
	var error := main.open_battle(setup, BattleView.Mode.PRACTICE, {"epoch": 0, "index": index})
	check(error == "", "%s opens: '%s'" % [name, error])
	if error != "":
		return
	var view: BattleView = main.battle
	view.speed = 0
	frame_world(main, FIELD_ZOOM, view.field.cell_to_world(FRAMED, 1))
	await frames(6)
	await screenshot(name)
	var finished := [false]
	view.finished.connect(func(_s: Dictionary, _r: Dictionary) -> void: finished[0] = true)
	view.speed = 1
	view.surrender()
	while main.battle_hud == null or not main.battle_hud.is_result_open():
		await frames(1)
	main.battle_hud.return_button().pressed.emit()
	while not finished[0]:
		await frames(1)
	await frames(2)


## By "design/variant" of `wanted`: the first [level, sector seed, index] laying one out, the levels
## in turn, then the seeds 1 to VARIANT_SEEDS, then the fields.
func _find(catalog: Catalog, wanted: Array[String], levels: Array[int]) -> Dictionary:
	var found := {}
	for cc: int in levels:
		for seed_value: int in range(1, VARIANT_SEEDS + 1):
			for index: int in Sector.field_count_of(catalog, seed_value, 0):
				var field := OutpostGenerator.generate_field(catalog, seed_value, 0, index, cc, _capacity(catalog, cc))
				var key := "%s/%d" % [field.get("design", ""), int(field.get("variant", 0))]
				if wanted.has(key) and not found.has(key):
					found[key] = [cc, seed_value, index]
					if found.size() == wanted.size():
						return found
	return found


## The first field of band `band` in sector seed `seed_value`'s epoch 0; -1 when it has none.
func _first_of(catalog: Catalog, seed_value: int, band: String) -> int:
	for index: int in Sector.field_count_of(catalog, seed_value, 0):
		if Sector.band_of(catalog, seed_value, 0, index)["id"] == band:
			return index
	return -1


## A base of that level with every storage at its count and top allowed level (as
## tools/gen_outposts.gd and tools/sim_battles.gd give it).
func _capacity(catalog: Catalog, cc: int) -> Dictionary[String, int]:
	var capacity: Dictionary[String, int] = {}
	for res: String in catalog.resources:
		capacity[res] = 0
	for type: String in catalog.types():
		var best := cc if type == Catalog.HQ_TYPE else 1
		if type != Catalog.HQ_TYPE:
			for level: int in range(1, catalog.max_level(type) + 1):
				if int(catalog.level_stats(type, level).get("requires_cc", 1)) <= cc:
					best = level
		var storage: Dictionary = catalog.level_stats(type, best).get("storage", {})
		for res: Variant in storage:
			capacity[str(res)] += int(storage[res]) * catalog.max_count(type, cc)
	return capacity
