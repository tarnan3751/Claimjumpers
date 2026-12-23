class_name TemplateBase
extends RefCounted
## The debug build's showcase base (the HUD's Template base, main._template_base): every type in
## the catalog, hidden ones included, as many of each as the top Command Center level allows
## (Catalog.max_count at max_cc_level), all at their top level and finished, and every resource at
## its cap. build() returns a save dictionary in to_dict()'s shape (docs/reference/data-format.md,
## **The save file**) for main.gd to load through BaseState.from_dict; it never touches the save
## itself.
##
## For the shipped roster the layout is DESIGN, a base designed against the battle sim's attackers
## (docs/reference/battle.md; the design and its checks are in docs/reference/input-camera.md,
## **The template base**): one character a cell, LEGEND naming the type, a building's footprint
## filled with its character, so the first cell of a character met reading row by row from the top
## left is a building's cell. A walled core (the Command Center, both Antimatter Vaults, a silo of
## each, the Orbital Cannon, a Railgun, a Plasma Mortar, a Shield Generator and a Drone Bay)
## inside a ring of eight rooms, each closed by walls of its own, the spokes between them turned
## like a pinwheel, so a breach opens one room; the silos against the core; the guns spread so no
## Orbital Strike or EMP Burst takes more than two of the key defences and every stretch of the
## outer wall is under two ground guns; the collectors and most army buildings outside the walls
## as a buffer ring, the Drone Bays and the Alliance Beacon inside; the traps where attackers were
## traced walking.
## DESIGN is read only when the catalog is the one it was drawn for: a 48x48 field, and every type
## it names at its count and size, and no other. Otherwise (the tests' fixture catalog, a changed
## roster) build() logs an error naming the first type that does not match and lays the base out
## by category instead, in rows:
##
## The bands are catalog.categories in tab order, from the top of the field (cell y 0) down, with
## the Command Center ("core") leading the first; the walls are left out of their category's band.
## In a band, the types in menu order run left to right from x 0, each type's copies side by side,
## GAP cells between footprints; one that would pass the field's right edge starts a new row GAP
## below the tallest footprint of the row before. The row under each band is a fence: walls, one
## per cell from x 0 rightwards until they run out, and the next band starts on the row after
## it, so buildings touch the fence on both sides. Walls left over once every band has its fence
## carry on in further rows below. A building that does not fit is left out, with an error naming
## the first, rather than overlap.

## The designed base, row 0 at the top (cell y 0), column 0 at the left (cell x 0); "." is open
## ground. The template_base scenario checks it: every room closed, what stands in the rooms and
## what outside, no two defences of a type side by side, the open ground round the edge.
const DESIGN: Array[String] = [
	"................................................",
	"................................................",
	"..HHHHH..................................HHHHH..",
	"..HHHHH.....ccc.....aaa.....XXX.....DDDD.HHHHH..",
	"..HHHHH.mmm.ccc.YYY.aaa.mmm.XXX.ccc.DDDD.HHHHH..",
	"..HHHHH.mmm.ccc.YYY.aaa.mmm.XXX.ccc.DDDD.HHHHH..",
	"..HHHHH.mmm.....YYY.....mmm..ee.ccc.DDDD.HHHHH..",
	"..............p...........f..ee......p..........",
	"..........############################....ccc...",
	"..YYY....##...FFF#.LLL.TTT#.LLL.SSS..##.gpccc...",
	"..YYY..g##.dd.FFF#.LLL.TTT#.LLL.SSS...##..ccc...",
	"..YYY..##..dd.FFF#.LLLfTTT#.LLL.SSS.VV.##.......",
	".......#.........#....II..##...WW...VV..#g.aaa..",
	"...mmm.#.SSS..PPP#....II...#...WW.......#..aaa..",
	"...mmm.#.SSS..PPP#.TTT.KKK.#KKK.SSS.OOO.#..aaa..",
	"...mmm.#.SSSVVPPP#.TTT.KKK.#KKK.SSS.OOO.#.......",
	".......#....VV...#.TTT.KKK.#KKK.SSS.OOO.#.RRR...",
	"..XXX..#.EEE..MMM########################.RRR...",
	"..XXX..#.EEE..MMM#MMM.OOO.QQQQ#.........#fRRR...",
	"..XXX..#.EEE..MMM#MMM.OOO.QQQQ#GGG..FFF.#ee.....",
	".......#.........#MMM.OOO.QQQQ#GGG..FFF.#eemmm..",
	"...aaa.###########........QQQQ#GGG..FFF.#..mmm..",
	"...aaa.#.SSS..GGG#AAA.CCCC....#.........#..mmm..",
	"...aaa.#.SSS..GGG#AAA.CCCC.AAA#MMMddSSS.#.......",
	".......#.SSSddGGG#AAA.CCCC.AAA#MMMddSSS.#.ccc...",
	"..ccc..#....dd...#....CCCC.AAA#MMM..SSS.#.ccc...",
	"..ccc..#.TTT..OOO#.......dd...###########.ccc...",
	"..ccc..#.TTT..OOO#KKK.PPPddGGG#.........#.......",
	"......p#.TTT..OOO#KKK.PPP..GGG#MMM..EEE.#..ZZZ..",
	"...ZZZ.#.........#KKK.PPP..GGG#MMM..EEE.#..ZZZ..",
	"..fZZZ.########################MMM..EEE.#p.ZZZ..",
	"...ZZZ.#.TTT.BBB.PPP#.KKK.FFF.#...VV....#.......",
	".......#.TTT.BBB.PPP#.KKK.FFF.#PPPVVLLL.#.mmm...",
	"..mmmee#.TTT.BBB.PPP#.KKK.FFF.#PPP..LLL.#.mmm...",
	"..mmmee#.......WW...#...dd....#PPP..LLL.#.mmm...",
	"..mmm..#..VV...WW...##..dd....#.........#.......",
	".......##.VV.SSS.LLL.#FFF.LLL.#LLL.II..##.......",
	"...YYY.g##...SSS.LLL.#FFF.LLL.#LLL.II.##g.......",
	"...YYY...##..SSS.LLL.#FFF.LLL.#LLL...##.........",
	"...YYY....############################..........",
	"............p....fee..g.........................",
	"..HHHHH......ccc..ee.aaa.....ccc.....mmm.HHHHH..",
	"..HHHHH......ccc.XXX.aaa.NNN.ccc.YYY.mmm.HHHHH..",
	"..HHHHH......ccc.XXX.aaa.NNN.ccc.YYY.mmm.HHHHH..",
	"..HHHHH..........XXX.....NNN.....YYY.....HHHHH..",
	"..HHHHH..................................HHHHH..",
	"................................................",
	"................................................",
]
## DESIGN's characters: upper case the core and the storages, the army buildings and the defences;
## lower case the collectors, the Drone Bay and the traps; "#" the wall.
const LEGEND: Dictionary[String, String] = {
	"C": "command_center", "M": "metal_silo", "K": "crystal_silo", "A": "antimatter_vault",
	"m": "metal_extractor", "c": "crystal_harvester", "a": "antimatter_siphon", "d": "drone_bay",
	"H": "hangar", "Y": "cadet_academy", "X": "fabricator", "Z": "heavy_fabricator",
	"R": "research_lab", "N": "nanite_foundry", "D": "drydock", "B": "alliance_beacon",
	"L": "laser_turret", "S": "missile_battery", "P": "plasma_mortar", "O": "shield_generator",
	"F": "flak_cannon", "T": "arc_tower", "V": "cloaked_sentry", "W": "gravity_well",
	"E": "emp_tower", "G": "railgun", "I": "ion_beam", "Q": "orbital_cannon",
	"p": "proximity_mine", "g": "grav_trap", "f": "flak_mine", "e": "mega_mine",
	"#": "barrier_wall",
}

const GAP := 1

var _catalog: Catalog
## What is laid out so far, so nothing overlaps or leaves the field.
var _grid: BaseGrid
var _buildings: Array[Dictionary] = []
## The wall pieces still to lay in fences, one type per piece.
var _walls := PackedStringArray()
## The first type that did not fit; "" while everything has.
var _left_out: String = ""


func _init(catalog: Catalog, grid: Vector2i) -> void:
	_catalog = catalog
	_grid = BaseGrid.new(grid.x, grid.y)


static func build(catalog: Catalog, grid: Vector2i, now: int) -> Dictionary:
	var template := TemplateBase.new(catalog, grid)
	var mismatch := template._lay_design()
	if mismatch != "":
		push_error("The template base's design does not match the catalog (%s): laid out in rows instead"
			% mismatch)
		template._lay_rows()

	var amounts := {}
	var remainders := {}
	for res: String in catalog.resources:
		amounts[res] = 0
		remainders[res] = 0
	var data := {
		"version": BaseState.SAVE_VERSION,
		"grid": {"width": grid.x, "height": grid.y},
		"now": now,
		"next_id": template._buildings.size() + 1,
		"resources": amounts,
		"remainders": remainders,
		"buildings": template._buildings,
	}
	# Every resource at the cap of the base as laid out, which BaseState works out.
	var laid_out := BaseState.from_dict(catalog, data)
	for res: String in catalog.resources:
		amounts[res] = laid_out.capacity(res)
	return data


## Lays DESIGN out; returns "" or, with nothing laid out, the first thing in it that does not
## match the catalog, naming the type.
func _lay_design() -> String:
	if _grid.width != DESIGN[0].length() or _grid.height != DESIGN.size():
		return "a %dx%d field, the design's %dx%d" % [_grid.width, _grid.height, DESIGN[0].length(),
			DESIGN.size()]
	var named := PackedStringArray(LEGEND.values())
	for type: String in _catalog.types():
		if not named.has(type):
			return "%s is not in the design" % type
	var drawn := BaseGrid.new(_grid.width, _grid.height)
	var types := PackedStringArray()
	var cells: Array[Vector2i] = []
	var counts: Dictionary[String, int] = {}
	for y: int in DESIGN.size():
		for x: int in DESIGN[y].length():
			var mark := DESIGN[y][x]
			if mark == "." or drawn.occupant_at(Vector2i(x, y)) != 0:
				continue
			var type: String = LEGEND.get(mark, "")
			if not _catalog.has_type(type):
				return "%s is not in the catalog" % (type if type != "" else "\"%s\"" % mark)
			var size := _catalog.size_of(type)
			var cell := Vector2i(x, y)
			if not drawn.in_bounds(cell, size):
				return "the %s at %s passes the field's edge" % [type, cell]
			for dy: int in size:
				for dx: int in size:
					if DESIGN[y + dy][x + dx] != mark or drawn.occupant_at(cell + Vector2i(dx, dy)) != 0:
						return "the %s at %s does not fill its %dx%d footprint" % [type, cell, size, size]
			drawn.occupy(types.size() + 1, cell, size)
			types.append(type)
			cells.append(cell)
			counts[type] = counts.get(type, 0) + 1
	var cc_level := _catalog.max_cc_level()
	for type: String in _catalog.types():
		if counts.get(type, 0) != _catalog.max_count(type, cc_level):
			return "%s: %d in the design, %d allowed" % [type, counts.get(type, 0),
				_catalog.max_count(type, cc_level)]
	for i: int in types.size():
		_add(types[i], cells[i])
	return ""


## Lays every building out in bands by category, with walls as fences (the header's fallback).
func _lay_rows() -> void:
	var order := PackedStringArray(_catalog.menu_order)
	for type: String in _catalog.types():
		if not order.has(type):
			order.append(type)
	var cc_level := _catalog.max_cc_level()
	for i: int in _catalog.max_count(PlacementController.PAINT_TYPE, cc_level):
		_walls.append(PlacementController.PAINT_TYPE)
	var y := 0
	var leading := PackedStringArray([Catalog.CORE_CATEGORY])
	for category: String in _catalog.categories:
		leading.append(category)
		var types := PackedStringArray()
		for band_category: String in leading:
			for type: String in order:
				if _catalog.category_of(type) == band_category and type != PlacementController.PAINT_TYPE:
					for i: int in _catalog.max_count(type, cc_level):
						types.append(type)
		leading.clear()
		if types.is_empty():
			continue
		y = _fence(_band(types, y))
	while not _walls.is_empty():
		y = _fence(y)
	if _left_out != "":
		push_error("The template base does not fit the field: %s and any later building that did not fit are left out"
			% _left_out)


## Lays `types` out in rows from (0, y), a type's copies side by side; returns the row under
## the band.
func _band(types: PackedStringArray, y: int) -> int:
	var x := 0
	var depth := 0
	for type: String in types:
		var size := _catalog.size_of(type)
		if x > 0 and x + size > _grid.width:
			y += depth + GAP
			x = 0
			depth = 0
		_add(type, Vector2i(x, y))
		x += size + GAP
		depth = maxi(depth, size)
	return y + depth


## A fence along row y from x 0, as many of the walls still to lay as the row holds; returns
## the first row of the next band.
func _fence(y: int) -> int:
	var count := mini(_walls.size(), _grid.width)
	for x: int in count:
		_add(_walls[x], Vector2i(x, y))
	_walls = _walls.slice(count)
	return y + GAP


func _add(type: String, cell: Vector2i) -> void:
	var size := _catalog.size_of(type)
	if not _grid.is_free(cell, size):
		if _left_out == "":
			_left_out = type
		return
	var id := _buildings.size() + 1
	_grid.occupy(id, cell, size)
	var level := _catalog.max_level(type)
	_buildings.append({"id": id, "type": type, "cell": [cell.x, cell.y], "level": level,
		"target_level": level, "finish_at": 0})
