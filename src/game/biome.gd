class_name Biome
extends RefCounted
## What a landscape is made of (BaseView; docs/reference/art-style.md, **A planet's land**): the
## kind of land, its relief and the numbers of its rule, its features (mesas, craters, channels,
## cones), any liquid round it, its ground's pattern (the marks' atlas, wind ripples, veins and
## cracks) and its scenery's counts. new() is the home's, the numbers BaseView has always drawn the
## base's landscape with, so the base and the practice raid are what they were; of_planet() is a
## target planet's, by its kind (PlanetModels.body_kind, the ten bodies of the planets' builders),
## so the player recognises the planet they tapped, with the numbers of its rule drawn from the
## planet's seed, so two planets of a kind differ too. The colours are GroundPalette's.
##
## The kinds, each from what its planet shows from space:
## - rock: low rolling hills pocked with many craters, a lone mesa or none, boulders; the home's
##   crater-marked ground.
## - desert: long dune ridges across the wind, a gentle windward side and a steep slip face, and
##   flat-topped mesas standing out of them; gritty ground with wind ripples along the dunes.
## - ocean: the field on an island, its shore wandering a few units past the kerb, the sea round it
##   with sea stacks standing in it; sand with tide lines.
## - jungle: hills cut into terraces of real steps, gullies cut down them with streams in their
##   deepest; leaf litter and roots.
## - giant: the field on a shelf of cloud, soft billows round it and a banded cloud sea below;
##   streaked ground.
## - ice: glacier plates at steps, split by crevasses in the ice's own deep shade and crossed by
##   pressure ridges; cracked ice.
## - molten: basalt plates, lava channels and pools round them, volcanic cones with craters on top;
##   crust split by glowing seams.
## - crystal: stepped terraces round the field, faceted geode pits glowing in their floors, crystal
##   clusters over them; faceted ground.
## - shattered: blocks broken at faults into ledges, chasms between them, craters and broken mesas;
##   the home's crater marks, cracked.
## - fungal: fat swollen mounds, bulging ridges like something growing underneath, sunken hollows
##   rimmed softly with spore pools in them; spore litter and broad mycelium veins.

enum Relief { DUNES, RIDGES, SHORE, TERRACES, BILLOWS, GLACIER, BASALT, GEODE, FAULTS, MOUNDS }
enum Liquid { NONE, WATER, LAVA, CLOUD }
## What a vein is drawn in: the ink, a light tone, or the palette's glow (lit from within).
enum Vein { INK, LIGHT, GLOW }

## The atlases of marks the ground and the terrain are drawn from, each imported as an Image
## (tools/gen_textures.gd) and only the land's own loaded: the home's craters, for the crater worlds
## alone; grit (grains, pebbles, shards, short cracks); litter (leaves, twigs, spores); fractures
## (angular plates, crack stars, shards). Only the home's has bowls, rings or pits.
const CRATERS := "res://assets/textures/field.png"
const GRIT := "res://assets/textures/ground_grit.png"
const LITTER := "res://assets/textures/ground_litter.png"
const FRACTURES := "res://assets/textures/ground_fractures.png"
## Mixed with a planet's seed for the stream its numbers are drawn from, apart from the landscape's.
const SALT := 0x0B10E5
## The kinds of land another player's planet may have: the dry ones whose ground is dust and rock, as every
## player's planet looks from space (the home planet's design, a hue of its own). No sea, lava, ice or
## cloud, which it does not show. And what is mixed with the seed that picks one.
const PLAYER_KINDS: Array[String] = ["rock", "desert", "shattered"]
const PLAYER_SALT := 0x0B1A4D

## "home", or the planet's kind.
var kind := "home"
var relief := Relief.DUNES
## The relief's height where it is full, and its rule's other numbers: the scale of its pattern
## (lattice noise frequency, 1 the home's dunes'), the spacing of its ridges or steps, and the
## direction of its wind or grain, across the ground.
var relief_height := 5.0
var relief_scale := 1.0
var spacing := 9.0
var wind := Vector2(1.0, 0.0)
## A second set of lines cut into or raised on the relief (crevasses, chasms, pressure ridges):
## (depth of the cuts, height of the ridges, their noise's scale).
var cuts := Vector3.ZERO
## The features: how many mesas (min, max), their radii and their tops' rise above the ground, in
## tenths of a unit; whether they stand towards the far edge of the view, as the home's do, or
## anywhere (sea stacks). How many craters (min, max), channels, and cones (volcanoes) and their
## radius range and height.
var mesas := Vector2i(2, 2)
var mesa_radius := Vector2i(50, 75)
var mesa_rise := Vector2i(40, 60)
var mesa_far := true
var craters := Vector2i(3, 5)
var channels := 1
var channel_width := 2.2
var channel_depth := 1.2
var cones := Vector2i.ZERO
var cone_radius := Vector2(5.0, 8.0)
var cone_height := Vector2(3.0, 5.0)
## A liquid round the field: what, its surface's height, and how far out the land gives way to it
## (the shore, wandering between these, units past the field's edge) and how deep it drops.
var liquid := Liquid.NONE
var liquid_level := 0.0
var shore := Vector2(6.0, 12.0)
var shore_drop := 2.5
## The ground's pattern (ground_pattern.gdshaderinc): the marks' atlas, their strength and the
## units a tile of them spans on the land; wind ripples (strength, spacing in units, the dark band's
## share of the period, how many periods they wander) along `wind`; veins (strength, the noise's
## scale in units, the line's width as a share of it) drawn in `vein`.
var atlas := CRATERS
var marks := 1.0
var mark_tile := 6.0
## How much of the rock texture's strata steep faces show (1 the home's).
var strata := 1.0
var ripples := Vector4.ZERO
var veins := Vector3.ZERO
var vein := Vein.INK
## The scenery: how many rocks, how many small ones beside the curb, and how many crystal clusters
## (min, max) and their size.
var rocks := 88
var rubble := 44
var outcrops := Vector2i(6, 10)
var outcrop_scale := 1.0
## A planet's props (SceneryModels.props_of its kind: landmark, mid, small, low): how many of each,
## and where each stands (BaseView._suits: "flat", "high", "low", "shore", "lava_edge", "sea", "any").
## The home has none.
var props := PackedInt32Array()
var prop_sites := PackedStringArray()
## Whether the craters are a crystal world's faceted pits (six-sided, stepped walls, no rim) rather
## than the home's round bowls.
var faceted := false


## The land of a battle on `seed`'s target planet: its kind's rule, its numbers from the seed.
static func of_planet(seed: int) -> Biome:
	return _of_kind(PlanetModels.body_kind(seed), seed)


## The land of a battle on another player's planet, one of PLAYER_KINDS drawn from the battle's `seed`,
## which is that player's alone: the same land every time, and with the crystal outcrops of a home world.
static func of_player(seed: int) -> Biome:
	var pick := SeededRng.new(Sector.mix(PLAYER_SALT, seed)).range_int(0, PLAYER_KINDS.size() - 1)
	var made := _of_kind(PLAYER_KINDS[pick], seed)
	made.outcrops = Biome.new().outcrops
	return made


static func _of_kind(land: String, seed: int) -> Biome:
	var made := Biome.new()
	made.kind = land
	var rng := SeededRng.new(Sector.mix(SALT, seed))
	var turn := TAU * rng.range_int(0, 359) / 360.0
	made.wind = Vector2(cos(turn), sin(turn))
	match made.kind:
		"rock":
			made.relief_height = _between(rng, 2.0, 3.2)
			made.mesas = Vector2i(0, 1)
			made.craters = Vector2i(6, 8)
			made.channels = rng.range_int(0, 1)
			made.rocks = 80
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([3, 14, 40, 6])
			made.prop_sites = PackedStringArray(["high", "any", "any", "flat"])
		"desert":
			made.relief = Relief.RIDGES
			made.relief_height = _between(rng, 2.6, 4.2)
			made.spacing = _between(rng, 9.0, 14.0)
			made.mesas = Vector2i(2, 3)
			made.mesa_radius = Vector2i(40, 65)
			made.craters = Vector2i.ZERO
			made.channels = 0
			made.atlas = GRIT
			made.ripples = Vector4(_between(rng, 0.6, 0.8), _between(rng, 0.9, 1.3), 0.14, 1.2)
			made.rocks = 16
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([3, 10, 30, 5])
			made.prop_sites = PackedStringArray(["flat", "flat", "any", "flat"])
		"ocean":
			made.relief = Relief.SHORE
			made.relief_height = _between(rng, 0.6, 1.1)
			made.mesas = Vector2i(3, 5)
			made.mesa_radius = Vector2i(24, 34)
			made.mesa_rise = Vector2i(30, 55)
			made.mesa_far = false
			made.craters = Vector2i.ZERO
			made.channels = 0
			made.liquid = Liquid.WATER
			made.liquid_level = -0.4
			made.shore = Vector2(_between(rng, 3.5, 5.0), _between(rng, 13.0, 18.0))
			made.shore_drop = 2.6
			made.atlas = GRIT
			made.marks = 0.6
			made.ripples = Vector4(0.5, _between(rng, 1.4, 2.0), 0.07, 2.5)
			made.rocks = 10
			made.rubble = 30
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([3, 6, 14, 12])
			made.prop_sites = PackedStringArray(["sea", "shore", "shore", "shore"])
		"jungle":
			made.relief = Relief.TERRACES
			made.relief_height = _between(rng, 8.0, 11.0)
			made.relief_scale = _between(rng, 0.4, 0.55)
			made.spacing = _between(rng, 1.9, 2.5)
			made.mesas = Vector2i.ZERO
			made.craters = Vector2i.ZERO
			made.channels = rng.range_int(2, 3)
			made.channel_width = 3.4
			made.liquid = Liquid.WATER
			made.liquid_level = -0.6
			made.atlas = LITTER
			made.mark_tile = 4.0
			made.veins = Vector3(0.5, _between(rng, 2.2, 3.0), 0.06)
			made.rocks = 10
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([8, 16, 34, 8])
			made.prop_sites = PackedStringArray(["flat", "any", "any", "any"])
		"giant":
			made.relief = Relief.BILLOWS
			made.relief_height = _between(rng, 2.0, 3.2)
			made.relief_scale = _between(rng, 0.9, 1.3)
			made.mesas = Vector2i.ZERO
			made.craters = Vector2i.ZERO
			made.channels = 0
			made.liquid = Liquid.CLOUD
			made.liquid_level = -0.8
			made.shore = Vector2(_between(rng, 4.0, 6.0), _between(rng, 14.0, 20.0))
			made.shore_drop = 46.0
			made.atlas = GRIT
			made.marks = 0.35
			made.ripples = Vector4(0.4, _between(rng, 2.6, 3.6), 0.3, 0.6)
			made.rocks = 0
			made.rubble = 0
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([3, 10, 36, 8])
			made.prop_sites = PackedStringArray(["any", "any", "any", "any"])
		"ice":
			made.relief = Relief.GLACIER
			made.relief_height = _between(rng, 4.0, 6.0)
			made.relief_scale = _between(rng, 0.3, 0.45)
			made.spacing = _between(rng, 1.0, 1.5)
			made.cuts = Vector3(_between(rng, 1.8, 2.6), _between(rng, 1.0, 1.5), _between(rng, 0.55, 0.75))
			made.mesas = Vector2i(0, 1)
			made.craters = Vector2i.ZERO
			made.channels = 0
			made.atlas = FRACTURES
			made.veins = Vector3(0.55, _between(rng, 3.0, 4.0), 0.03)
			made.rocks = 15
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([4, 12, 30, 8])
			made.prop_sites = PackedStringArray(["high", "any", "any", "flat"])
		"molten":
			made.relief = Relief.BASALT
			made.relief_height = _between(rng, 1.8, 2.8)
			made.relief_scale = _between(rng, 0.6, 0.8)
			made.spacing = _between(rng, 0.7, 1.0)
			made.mesas = Vector2i.ZERO
			made.craters = Vector2i.ZERO
			made.channels = rng.range_int(2, 3)
			made.channel_width = 2.6
			made.channel_depth = 3.0
			made.cones = Vector2i(2, 3)
			made.liquid = Liquid.LAVA
			made.liquid_level = -0.5
			made.atlas = FRACTURES
			made.veins = Vector3(0.85, _between(rng, 3.5, 4.5), 0.025)
			made.vein = Vein.GLOW
			made.rocks = 30
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([4, 12, 34, 10])
			made.prop_sites = PackedStringArray(["high", "lava_edge", "any", "lava_edge"])
		"crystal":
			made.relief = Relief.GEODE
			made.relief_height = _between(rng, 6.5, 8.0)
			made.spacing = _between(rng, 3.0, 4.5)
			made.mesas = Vector2i.ZERO
			made.craters = Vector2i(2, 4)
			made.faceted = true
			made.channels = 0
			made.liquid = Liquid.LAVA
			made.liquid_level = -1.0
			made.atlas = FRACTURES
			made.veins = Vector3(0.3, _between(rng, 1.4, 1.8), 0.04)
			made.vein = Vein.LIGHT
			made.rocks = 15
			made.outcrops = Vector2i(10, 14)
			made.outcrop_scale = 1.4
			made.props = PackedInt32Array([3, 10, 30, 6])
			made.prop_sites = PackedStringArray(["high", "any", "any", "low"])
		"shattered":
			made.relief = Relief.FAULTS
			made.relief_height = _between(rng, 4.0, 6.0)
			made.relief_scale = _between(rng, 0.4, 0.55)
			made.spacing = _between(rng, 1.6, 2.4)
			made.cuts = Vector3(_between(rng, 3.0, 4.0), 0.0, _between(rng, 1.0, 1.4))
			made.mesas = Vector2i(1, 2)
			made.craters = Vector2i(2, 4)
			made.channels = 0
			made.veins = Vector3(0.45, _between(rng, 2.2, 3.0), 0.03)
			made.rocks = 60
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([3, 10, 34, 8])
			made.prop_sites = PackedStringArray(["high", "any", "any", "any"])
		_:
			made.relief = Relief.MOUNDS
			made.strata = 0.0
			made.relief_height = _between(rng, 2.6, 3.4)
			made.relief_scale = _between(rng, 0.55, 0.7)
			made.mesas = Vector2i.ZERO
			made.craters = Vector2i.ZERO
			made.channels = 0
			made.liquid = Liquid.WATER
			made.liquid_level = -0.5
			made.atlas = LITTER
			made.mark_tile = 4.0
			made.veins = Vector3(0.75, _between(rng, 5.0, 6.5), 0.05)
			made.vein = Vein.LIGHT
			made.rocks = 0
			made.rubble = 0
			made.outcrops = Vector2i.ZERO
			made.props = PackedInt32Array([5, 12, 34, 8])
			made.prop_sites = PackedStringArray(["any", "any", "any", "any"])
	return made


static func _between(rng: SeededRng, low: float, high: float) -> float:
	return lerpf(low, high, rng.range_int(0, 1000) / 1000.0)
