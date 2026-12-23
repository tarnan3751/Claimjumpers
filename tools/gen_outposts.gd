extends SceneTree
## Expedition outposts for inspection (docs/reference/expeditions.md): lays out the sector's fields
## with OutpostGenerator on the shipped data, headless, and writes them as JSON. Run it after an
## import (tools/gates.sh does one), from the project root:
##
##   $GODOT --headless --path . -s res://tools/gen_outposts.gd -- [--cc=5] [--seed=1] \
##       [--epoch=0] [--index=2] [--out=<file.json>] [--ascii]
##   $GODOT --headless --path . -s res://tools/gen_outposts.gd -- --sweep=1-200 [--cc=5]
##
## --cc is the player's Command Center level (the scan's), --seed the sector seed; the player's
## capacity is what a base of that level holds with every storage at its count and top allowed
## level. Without --index every field of the sector is laid out. The JSON is {"fields": [...]},
## each field as OutpostGenerator.generate_field returns it; without --out it goes to stdout.
## --ascii also prints each field as a map (H the Command Center, S storage, C collector, O other,
## D defence, T trap, # wall, . free, a space inside the margin). A summary line per field goes to
## stderr with its band, design and variant (design/variant) and wall time, read here, in the tool,
## never in the generator.
##
## --sweep=<first>-<last> lays out every field of sector seeds first to last, epoch 0, at every
## player Command Center level (or --cc's alone), and checks the generator's guarantees on each
## (_faults): nothing dropped; no defences sharing an edge or a corner; no closed room inside the
## hulls without a building, a court apart; no belt building or forward defence in a hull, a pod
## or a court; every storage but the deposits inside a hull; no more defences outside than the
## band's forward_pct and EXTRA_FORWARD_PCT of them beyond it (the compact and the ring apart);
## every court with a ground trap where the outpost has two or more; a pinwheel's every straight
## line in from the field's edge to the Command Center across two wall lines, a citadel's across
## three from three sides. It prints each fault and a summary line, and exits 1 on any fault.

const MARKS := {"hq": "H", "storage": "S", "collector": "C", "other": "O", "defense": "D", "trap": "T",
	"wall": "#"}


func _init() -> void:
	var options := _options()
	var catalog := Catalog.load_default()
	if catalog.load_error != "":
		printerr("gen_outposts: the data does not load: ", catalog.load_error)
		quit(1)
		return
	if options.has("sweep"):
		quit(_sweep(catalog, options))
		return
	var cc := clampi(int(options.get("cc", "5")), 1, catalog.max_cc_level())
	var sector_seed := int(options.get("seed", "1"))
	var epoch := int(options.get("epoch", "0"))
	var capacity := _capacity(catalog, cc)
	var indices: Array[int] = []
	if options.has("index"):
		indices.append(int(options["index"]))
	else:
		for i: int in Sector.field_count_of(catalog, sector_seed, epoch):
			indices.append(i)
	var fields := []
	var total_ms := 0
	for index: int in indices:
		var started := Time.get_ticks_usec()
		var field := OutpostGenerator.generate_field(catalog, sector_seed, epoch, index, cc, capacity)
		var ms := (Time.get_ticks_usec() - started) / 1000
		total_ms += ms
		if field.is_empty():
			printerr("gen_outposts: %d is not a field" % index)
			quit(1)
			return
		var defender: Dictionary = field["defender"]
		var buildings: Array = defender["buildings"]
		printerr("field %d: %s, %s/%d, outpost CC %d, %d buildings, %d rings, dropped %d, loot %s, %d ms" % [
			index, field["band"], field["design"], field["variant"], field["cc"], buildings.size(), (field["rings"] as Array).size(),
			field["dropped"], field["loot"], ms])
		if options.has("ascii"):
			print(_ascii(catalog, field))
		fields.append(field)
	printerr("gen_outposts: %d fields in %d ms" % [fields.size(), total_ms])
	var text := JSON.stringify({"fields": fields}, "  ")
	var out := str(options.get("out", ""))
	if out == "":
		if not options.has("ascii"):
			print(text)
	else:
		var file := FileAccess.open(out, FileAccess.WRITE)
		if file == null:
			printerr("gen_outposts: cannot write ", out)
			quit(1)
			return
		file.store_string(text + "\n")
	quit(0)


## A base of that level (its Command Center at it) with every storage at its count and its top
## allowed level.
func _capacity(catalog: Catalog, cc: int) -> Dictionary[String, int]:
	var capacity: Dictionary[String, int] = {}
	for res: String in catalog.resources:
		capacity[res] = 0
	for type: String in catalog.types():
		# The Command Center's level k requires k - 1, so a base of level cc has it at cc.
		var best := cc if type == Catalog.HQ_TYPE else 1
		if type != Catalog.HQ_TYPE:
			for level: int in range(1, catalog.max_level(type) + 1):
				if int(catalog.level_stats(type, level).get("requires_cc", 1)) <= cc:
					best = level
		var storage: Dictionary = catalog.level_stats(type, best).get("storage", {})
		for res: Variant in storage:
			capacity[str(res)] += int(storage[res]) * catalog.max_count(type, cc)
	return capacity


func _ascii(catalog: Catalog, field: Dictionary) -> String:
	var size := catalog.grid_size
	var margin: int = catalog.expedition["margin"]
	var rows: Array[PackedStringArray] = []
	for y: int in size.y:
		var row := PackedStringArray()
		for x: int in size.x:
			var inside := x >= margin and y >= margin and x < size.x - margin and y < size.y - margin
			row.append("." if inside else " ")
		rows.append(row)
	var defender: Dictionary = field["defender"]
	for building: Dictionary in defender["buildings"]:
		var type: String = building["type"]
		var cell: Array = building["cell"]
		var mark: String = MARKS.get(_role_name(catalog, type, int(building["level"])), "?")
		var deposits: Array = field["deposits"]
		var hazards: Array = field["hazards"]
		if deposits.has(building["id"]):
			mark = "$"
		elif hazards.has(building["id"]):
			mark = "!"
		for dy: int in catalog.size_of(type):
			for dx: int in catalog.size_of(type):
				rows[int(cell[1]) + dy][int(cell[0]) + dx] = mark
	var lines := PackedStringArray(["field %d (%s, %s/%d, CC %d)" % [field["index"], field["band"],
		field["design"], field["variant"], field["cc"]]])
	for row: PackedStringArray in rows:
		lines.append("".join(row))
	return "\n".join(lines)


func _role_name(catalog: Catalog, type: String, level: int) -> String:
	var cls := catalog.battle_class(type)
	if cls == Catalog.CLASS_RESOURCE:
		var storage: Dictionary = catalog.level_stats(type, level).get("storage", {})
		return "storage" if not storage.is_empty() else "collector"
	return cls


func _options() -> Dictionary:
	var options := {}
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--"):
			var parts := arg.substr(2).split("=", true, 1)
			options[parts[0]] = parts[1] if parts.size() > 1 else ""
	return options


## The sweep (--sweep): every field of the seed range at the levels asked, checked; 1 on a fault.
func _sweep(catalog: Catalog, options: Dictionary) -> int:
	var bounds := str(options["sweep"]).split("-")
	var first := int(bounds[0])
	var last := int(bounds[bounds.size() - 1])
	var levels: Array[int] = []
	if options.has("cc"):
		levels.append(clampi(int(options["cc"]), 1, catalog.max_cc_level()))
	else:
		for cc: int in range(1, catalog.max_cc_level() + 1):
			levels.append(cc)
	var fields := 0
	var faults := 0
	for cc: int in levels:
		var capacity := _capacity(catalog, cc)
		for sector_seed: int in range(first, last + 1):
			for index: int in Sector.field_count_of(catalog, sector_seed, 0):
				var field := OutpostGenerator.generate_field(catalog, sector_seed, 0, index, cc, capacity)
				fields += 1
				for fault: String in _faults(catalog, field, Sector.band_of(catalog, sector_seed, 0, index)):
					faults += 1
					printerr("fault: cc %d seed %d field %d (%s, %s/%d): %s" % [cc, sector_seed, index, field["band"],
						field["design"], field["variant"], fault])
	printerr("gen_outposts: sweep of %d fields, %d faults" % [fields, faults])
	return 1 if faults > 0 else 0


## What breaks the generator's guarantees in `field` (--sweep); empty when none does.
func _faults(catalog: Catalog, field: Dictionary, band: Dictionary) -> PackedStringArray:
	var faults := PackedStringArray()
	var design: String = field["design"]
	if int(field["dropped"]) > 0:
		faults.append("%d dropped" % int(field["dropped"]))
	var size := catalog.grid_size
	var rects: Array[Rect2i] = []
	for ring: Dictionary in field["rings"]:
		rects.append(_rect(ring["rect"]))
	var hulls: Array[Rect2i] = []
	for rect: Rect2i in rects:
		var nested := false
		for other: Rect2i in rects:
			if other != rect and other.encloses(rect):
				nested = true
		if not nested:
			hulls.append(rect)
	var court := Rect2i()
	var court_list: Array = field["court"]
	if not court_list.is_empty():
		court = _rect(court_list)
	var walled: Array[Rect2i] = rects.duplicate()
	if court.has_area():
		walled.append(court.grow(1))
	var wall := PackedByteArray()
	wall.resize(size.x * size.y)
	var occupied := PackedByteArray()
	occupied.resize(size.x * size.y)
	var deposits: Array = field["deposits"]
	var hazards: Array = field["hazards"]
	var defences: Array[Rect2i] = []
	var counted := 0
	var outside := 0
	var ground := 0
	var court_traps := 0
	var hq := Rect2i()
	var buildings: Array = (field["defender"] as Dictionary)["buildings"]
	for building: Dictionary in buildings:
		var type: String = building["type"]
		var side := catalog.size_of(type)
		var rect := Rect2i(int(building["cell"][0]), int(building["cell"][1]), side, side)
		var battle_class := catalog.battle_class(type)
		if battle_class == Catalog.CLASS_WALL:
			wall[rect.position.y * size.x + rect.position.x] = 1
			continue
		if battle_class == Catalog.CLASS_TRAP:
			if catalog.targets_of(type) != "air":
				ground += 1
				if court.has_area() and court.intersects(rect):
					court_traps += 1
			continue
		for y: int in range(rect.position.y, rect.end.y):
			for x: int in range(rect.position.x, rect.end.x):
				occupied[y * size.x + x] = 1
		if type == Catalog.HQ_TYPE:
			hq = rect
			continue
		var inside := false
		for hull: Rect2i in hulls:
			if hull.grow(-1).encloses(rect):
				inside = true
		var in_walls := false
		for area: Rect2i in walled:
			if area.intersects(rect):
				in_walls = true
		var storage := battle_class == Catalog.CLASS_RESOURCE \
			and catalog.level_stats(type, int(building["level"])).has("storage")
		if battle_class == Catalog.CLASS_DEFENSE:
			defences.append(rect)
			if hazards.has(building["id"]):
				if in_walls and design != "ring":
					faults.append("hazard %s in the walls" % type)
			else:
				counted += 1
				if not inside:
					outside += 1
					if in_walls and design != "ring":
						faults.append("forward %s at %s in the walls" % [type, rect.position])
		elif storage and not deposits.has(building["id"]):
			if not inside and design != "ring":
				faults.append("storage %s at %s outside" % [type, rect.position])
		elif in_walls and design != "ring":
			faults.append("belt %s at %s in the walls" % [type, rect.position])
	for i: int in defences.size():
		for j: int in range(i + 1, defences.size()):
			if defences[i].grow(1).intersects(defences[j]):
				faults.append("defences touching at %s and %s" % [defences[i].position, defences[j].position])
	if design != "compact" and design != "ring":
		var share: int = band["forward_pct"]
		var bound := (counted * share + 50) / 100 + (counted * OutpostGenerator.EXTRA_FORWARD_PCT + 99) / 100
		if outside > bound:
			faults.append("%d of %d defences outside, at most %d" % [outside, counted, bound])
	if court.has_area() and ground >= 2 and court_traps == 0:
		faults.append("a court with no trap")
	var empty := _empty_rooms(size, hulls, wall, occupied, field["rings"], court)
	if empty > 0:
		faults.append("%d empty rooms" % empty)
	if hq.has_area() and (design == "pinwheel" or design == "citadel"):
		var lanes := _lanes(size, wall, hq)
		var deep := 0
		for lane: int in lanes:
			if lane >= 3:
				deep += 1
		if design == "pinwheel" and lanes.min() < 2:
			faults.append("a straight lane across %s wall lines" % lanes)
		if design == "citadel" and deep < 3:
			faults.append("three lines from %d sides only (%s)" % [deep, lanes])
	return faults


static func _rect(list: Array) -> Rect2i:
	return Rect2i(int(list[0]), int(list[1]), int(list[2]), int(list[3]))


## The closed regions inside the hulls holding no building, a court and a region by a mouth apart.
static func _empty_rooms(size: Vector2i, hulls: Array[Rect2i], wall: PackedByteArray, occupied: PackedByteArray,
		rings: Array, court: Rect2i) -> int:
	var mouths: Array[Vector2i] = []
	for ring: Dictionary in rings:
		if ring.has("mouth"):
			mouths.append(Vector2i(int(ring["mouth"][0]), int(ring["mouth"][1])))
	var seen := PackedByteArray()
	seen.resize(size.x * size.y)
	var empty := 0
	for hull: Rect2i in hulls:
		var inner := hull.grow(-1)
		for y: int in range(inner.position.y, inner.end.y):
			for x: int in range(inner.position.x, inner.end.x):
				var at := y * size.x + x
				if seen[at] == 1 or wall[at] == 1:
					continue
				var queue: Array[Vector2i] = [Vector2i(x, y)]
				seen[at] = 1
				var holds := false
				var by_mouth := false
				var head := 0
				while head < queue.size():
					var cell := queue[head]
					head += 1
					if occupied[cell.y * size.x + cell.x] == 1:
						holds = true
					for mouth: Vector2i in mouths:
						if absi(mouth.x - cell.x) + absi(mouth.y - cell.y) <= 1:
							by_mouth = true
					for step: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
						var next: Vector2i = cell + step
						if not inner.has_point(next):
							continue
						var next_at := next.y * size.x + next.x
						if seen[next_at] == 1 or wall[next_at] == 1:
							continue
						seen[next_at] = 1
						queue.append(next)
				if not holds and not by_mouth and not court.has_point(Vector2i(x, y)):
					empty += 1
	return empty


## By side (top, right, bottom, left): the fewest wall cells a straight line in from the field's
## edge crosses to reach the Command Center's footprint `hq`.
static func _lanes(size: Vector2i, wall: PackedByteArray, hq: Rect2i) -> Array[int]:
	var lanes: Array[int] = [1 << 20, 1 << 20, 1 << 20, 1 << 20]
	for x: int in range(hq.position.x, hq.end.x):
		var top := 0
		for y: int in hq.position.y:
			top += wall[y * size.x + x]
		var bottom := 0
		for y: int in range(hq.end.y, size.y):
			bottom += wall[y * size.x + x]
		lanes[0] = mini(lanes[0], top)
		lanes[2] = mini(lanes[2], bottom)
	for y: int in range(hq.position.y, hq.end.y):
		var left := 0
		for x: int in hq.position.x:
			left += wall[y * size.x + x]
		var right := 0
		for x: int in range(hq.end.x, size.x):
			right += wall[y * size.x + x]
		lanes[3] = mini(lanes[3], left)
		lanes[1] = mini(lanes[1], right)
	return lanes
