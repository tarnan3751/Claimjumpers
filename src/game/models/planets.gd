extends RefCounted
## Models of the planets of the system screen (docs/reference/art-style.md, **Planets**): the home
## planet, whose colony grows with the Command Center, and the target planets: ten bodies, each with
## a palette drawn from anywhere round the hue wheel but the home planet's violet, and modifiers drawn
## on their own (rings or a debris belt, moons, clouds, polar caps, an axial tilt), their rival
## colonies. PlanetModels turns what these build into nodes.
##
## A planet is a geodesic shell: an icosahedron whose faces are cut into `frequency` squared
## triangles and pushed out onto the sphere, each face painted on its own from the body's palette
## by the features placed on it (bands, patches, craters, caps, cracks, seas, dots), so its colours
## meet along facet edges, the geometric comic look; a rocky one's corners are pushed in and out a
## little, the same for every face that shares one. What stands on it (the colony, crater rims,
## spires, shards, cones, mushrooms, trees) is built of LowPolyMesh parts turned onto the surface's
## normal, and every part of it turns with the shell about +Y, slowly, in the vertex shader
## (Surf.MOVE): the colony stands round the north pole, so it turns in place and stays in view of a
## camera looking down. Rings and belts drift about their own axis, moons, chunks and satellites
## orbit about theirs and clouds drift round faster than the ground, likewise in the shaders; a
## target's axial tilt is its node's (Built.tilt).
##
## Builders read only their arguments: every random choice comes from SeededRng on the seed, so the
## same arguments always give the same planet. They make no node and no resource but Surfs, so they
## may run on a worker thread. A target's plan (plan()), its body, size, palette and modifiers, is
## the stream's first draws, so its size and reach are known without building it.

## A target planet's body, picked by its seed.
enum Body { ROCK, DESERT, OCEAN, JUNGLE, GIANT, ICE, MOLTEN, CRYSTAL, SHATTERED, FUNGAL }
const BODY_NAMES: Array[String] = ["rock", "desert", "ocean", "jungle", "giant", "ice", "molten", "crystal",
	"shattered", "fungal"]

## How a planet is drawn (PlanetModels.Look): its shell's frequency at home, on a target and on a
## moon, the ink of the shell and of what stands on it (LowPolyMesh.ink), and whether the shell is
## shaded smooth (its normals pointed out from the centre) or keeps a normal per facet.
class Style:
	var home_frequency := 6
	var target_frequency := 5
	var moon_frequency := 2
	var ink := 1.0
	var colony_ink := 0.7
	var smooth := false


## What a builder made: the planet's own parts, on the plain body material, and a target's colony,
## drawn on the rival colony's material (MaterialKit.rival), null on the home planet. Every part
## moves about the planet's centre, so how far it reaches is how far its vertices lie from it
## (PlanetModels works it out).
class Built:
	var world := LowPolyMesh.new()
	var colony: LowPolyMesh = null
	## The whole planet's axial tilt, for its node to wear: none at home.
	var tilt := Basis()


## The geodesic shells' frequencies built when the script loads, so a builder on a worker thread
## only reads them (1, the bare icosahedron, for a shattered world's broken chunk).
const FREQUENCIES: Array[int] = [1, 2, 3, 4, 5, 6]
## Seconds a planet takes to turn once (a shattered world does not); a ring's drift, a
## belt's, a target's clouds', the satellites' orbits and a target's moons' laps, each dividing the
## animation clock's hour (Motion.WRAP_SECONDS), so no turn jumps when it wraps (the planet_gallery
## scenario reads every period back from the meshes).
const SPIN_SECONDS := 120.0
const RING_SECONDS := 90.0
const ORBIT_SECONDS: Array[float] = [24.0, 30.0, 36.0, 40.0, 45.0]
const BELT_SECONDS := 72.0
const CLOUD_SECONDS := 80.0
const MOON_SECONDS: Array[float] = [20.0, 24.0, 30.0, 36.0, 40.0, 45.0, 60.0]
## The home planet's features come from this seed: it is the same planet in every save.
const HOME_SEED := 0x51A7E7
## A target's colony stands within this many degrees of its north pole, and no feature but the
## shell's paint comes nearer than PLATEAU_DEGREES, where the ground is level.
const COLONY_DEGREES := 22.0
const PLATEAU_DEGREES := 30.0
## A target's standout features stand between these many degrees from its north pole: off the
## colony's plateau, and within the band a camera looking down sees all round.
const FEATURE_CLEAR := 34.0
const FEATURE_LIMIT := 66.0
## How far from its centre anything of a planet reaches at most, over its whole motion: a target's
## as a share of its radius (its moons' orbits; plan() works out each target's own), the home
## planet's in world units at radius 1 (its ring, its satellites, the halo). PlanetModels exports both.
const MAX_TARGET_REACH := 2.2
## The most body triangles a target may have, everything on it counted (its features and clouds are
## added only while there is room).
const TARGET_TRIANGLES := 2200
## The most body triangles the home planet may have, at its fullest.
const HOME_TRIANGLES := 3000
const HOME_REACH := 1.6
## The most body triangles another player's planet may have, at any level, and its shell's frequency:
## what three of them, with their outlines, may add to the system scene (docs/reference/hud.md, **Known
## cost**).
const PLAYER_TRIANGLES := 1400
const PLAYER_FREQUENCY := 4
## The players' mark's inner and outer edge, clear of the built ring and within HOME_REACH.
const MARK_RADII := Vector2(1.51, 1.59)
## The home planet's domes, [colat, lon, size, the level each comes at], and the axes of its
## satellites' orbits.
const DOMES: Array[Vector4] = [Vector4(12.0, 215.0, 0.15, 1), Vector4(13.0, 75.0, 0.13, 2), Vector4(15.0, 320.0, 0.12, 3),
	Vector4(25.0, 150.0, 0.12, 7), Vector4(27.0, 15.0, 0.11, 7)]
const SATELLITE_AXES: Array[Vector3] = [Vector3(0.5, 1.0, -0.2), Vector3(-0.3, 1.0, 0.6), Vector3(0.1, 1.0, 0.9)]
## The home planet's orbital ring (its inner and outer edge and its modules' circle) and its
## satellites' orbit, within HOME_REACH with everything on them.
const RING_INNER := 1.32
const RING_OUTER := 1.44
const RING_MIDDLE := 1.38
const SATELLITE_ORBIT := 1.53
## The orbital ring's station modules, degrees round it: unevenly apart, so its drift shows.
const MODULES: Array[float] = [0.0, 70.0, 150.0, 215.0, 290.0]

## Each body's radius, world units, drawn evenly between these: giants large, rocks and shattered
## worlds small, a wide overlap, the mean of all about 0.8.
const BODY_SIZES: Array[Vector2] = [Vector2(0.45, 0.8), Vector2(0.6, 1.0), Vector2(0.7, 1.1), Vector2(0.65, 1.05),
	Vector2(0.9, 1.25), Vector2(0.55, 1.0), Vector2(0.55, 0.95), Vector2(0.55, 0.95), Vector2(0.45, 0.75),
	Vector2(0.6, 1.05)]
## Each body's base colour: its saturation from x to y, its value from z to w.
const BODY_TONES: Array[Vector4] = [Vector4(0.45, 0.75, 0.65, 0.9), Vector4(0.5, 0.8, 0.8, 0.97),
	Vector4(0.55, 0.85, 0.65, 0.92), Vector4(0.5, 0.8, 0.55, 0.85), Vector4(0.4, 0.68, 0.86, 1.0),
	Vector4(0.1, 0.22, 0.95, 1.0), Vector4(0.6, 0.85, 0.52, 0.66), Vector4(0.5, 0.78, 0.62, 0.82),
	Vector4(0.45, 0.75, 0.6, 0.82), Vector4(0.42, 0.66, 0.88, 1.0)]
## The least luminance (Color.get_luminance) of a body's base colour, the one its lit band shows most:
## a darker one is raised in value, then paled, until it reaches it (_lit), so no hue makes a murky
## planet. A molten world's lava is at least LAVA_LEAD brighter than its crust, at full value and
## paled towards white-hot where it is not (_hot).
const LIT_LEAST := 0.3
const LAVA_LEAD := 0.25
## How far each body's own features stand from its centre at most, as a share of its radius (a
## shattered world's chunks included; the planet_budget scenario checks it): a ring, a belt and the
## moons lie outside it, the clouds just over it.
const BODY_TOP: Array[float] = [1.175, 1.075, 1.07, 1.175, 1.105, 1.25, 1.295, 1.265, 1.48, 1.315]
## How far a rival colony reaches, as a share of the radius, at most over the bands, cleared or not
## (an even or hard colony's tower, a cleared one's smoke).
const COLONY_REACH := 1.335
## The palette families: a family's feature and second colours lie these hue shares from the base.
enum Family { COMPLEMENT, SPLIT, TRIAD, SQUARE, ANALOGOUS }
const FAMILY_NAMES: Array[String] = ["complement", "split", "triad", "square", "analogous"]
const FAMILY_HUES: Array[Vector2] = [Vector2(0.5, 0.08), Vector2(0.42, 0.58), Vector2(0.333, 0.667),
	Vector2(0.25, 0.75), Vector2(0.14, -0.1)]
## The home planet's violet (its hues run 0.62 to 0.69): no target's colour more saturated than PALE
## takes a hue between these. Every colour is at least DEEPEST in value and, darker than BRIGHT, at
## least VIVID in saturation (PALE_LEAST brighter), so no planet is grey or grim.
const HOME_HUES := Vector2(0.6, 0.82)
const PALE := 0.18
const PALE_LEAST := 0.06
const VIVID := 0.3
const BRIGHT := 0.88
const DEEPEST := 0.32
## Mixed with a target's seed for its stream, and the draws thrown away at its start (_stream).
const PLAN_SALT := 0x91A4E75
const PLAN_WARM := 4
## The modifiers' odds, in percent: a ring; a debris belt, of those without a ring; no moon, one,
## two; clouds on the CLOUDED bodies (CLOUDS of them); polar caps on the CAPPED.
const RING_CHANCE := 25
const BELT_CHANCE := 12
const MOON_ODDS: Array[int] = [55, 30, 15]
const CLOUD_CHANCE := 40
const CLOUDED: Array[int] = [Body.ROCK, Body.DESERT, Body.OCEAN, Body.JUNGLE]
const CLOUDS := Vector2i(3, 5)
const CAP_CHANCE := 35
const CAPPED: Array[int] = [Body.ROCK, Body.DESERT, Body.OCEAN, Body.JUNGLE, Body.CRYSTAL, Body.SHATTERED, Body.FUNGAL]
## A target's axial tilt, degrees at most, any way.
const TILT_DEGREES := 25.0
## A ring's (or belt's) tilt from the planet's equator, degrees, towards -z (away from a camera
## looking down from +z), at most RING_TILT_CLOUDED over clouds; how far past the body's features
## it starts, its thickness and its sides, all shares of the radius; the least width it keeps for
## moons; and a belt's rocks, and the margin its reach keeps past its outer edge.
const RING_TILT := Vector2(18.0, 40.0)
const RING_TILT_CLOUDED := 26.0
const RING_CLEAR := 0.06
const RING_THICKNESS := 0.02
const RING_SIDES := 18
const RING_LEAST := 0.1
const BELT_ROCKS := Vector2i(9, 13)
const BELT_MARGIN := 0.01
## A moon's radius as a share of the planet's: the least on the largest planets (x) and on the
## smallest (y), the most alone (z) and in a pair (MOON_PAIR_MOST); where a ring leaves too little
## room, moons shrink, and a pair that would shrink under MOON_SHRUNK keeps one. Orbits, shares of the radius:
## the nearest moon's at least MOON_LEAST, every moon wholly within MOON_LIMIT, MOON_CLEAR clear of
## a ring and MOON_APART clear of the other; an orbit tilts up to MOON_TILT degrees.
const MOON_SIZES := Vector3(0.16, 0.22, 0.32)
const MOON_PAIR_MOST := 0.24
const MOON_SHRUNK := 0.12
const MOON_LEAST := 1.5
const MOON_LIMIT := 2.19
const MOON_CLEAR := 0.06
const MOON_APART := 0.06
const MOON_TILT := 25.0
## A shattered world's break: the hole's middle, degrees from the pole and at most BITE_TURN degrees
## round from +z, and its angular radius, radians; the glowing core it shows, a share of the radius;
## the broken chunk's radius and where its middle floats, out over the hole (x) and to one side of
## its middle (y), shares of the radius, so the hole glows beside it, and how jagged it is; its
## fragments' radius.
const BITE_BAND := Vector2(68.0, 74.0)
const BITE_TURN := 30.0
const BITE_SIZES := Vector2(0.44, 0.5)
const CORE_SHARE := 0.86
const CHUNK_SIZES := Vector2(0.16, 0.2)
const CHUNK_OUT := Vector2(1.22, 0.18)
const CHUNK_JAG := 0.15
const FRAGMENT_SIZES := Vector2(0.04, 0.07)
## Clouds: their band, degrees from the pole (clear of a ring's plane and of the colony), how far
## over the body's features they float, and how far they then reach past the features, shares of
## the radius.
const CLOUD_BAND := Vector2(36.0, 52.0)
const CLOUD_LIFT := 0.03
const CLOUD_TOP := 0.08
## A polar cap's reach from its pole, degrees.
const CAP_DEGREES := Vector2(22.0, 38.0)
## Below this radius a rival colony spreads no further round its pole.
const COLONY_SPREAD_LEAST := 0.55

## The unit icosahedron's shells by frequency: their corners, and three indices into them a face,
## counter-clockwise seen from outside.
static var _shells: Dictionary[int, PackedVector3Array] = {}
static var _faces: Dictionary[int, PackedInt32Array] = {}

## The colonies' surfaces: the lamps, the player's orange, a cleared colony's dark hull, gunmetal,
## scorched ground, a hard colony's defence ring and turrets, the landing pads and
## the satellites' wings. A target's colony is drawn on the rival material, which turns its orange
## teal and its gold verdigris.
static var LAMP := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.UNLIT | Surf.BLINK, true)
static var GOLD_LAMP := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.CORE_GOLD, 1.0, Surf.UNLIT | Surf.BLINK, true)
static var ORANGE := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.ARMY, 1.0, Surf.LIT, true)
static var DEAD_SHELL := Surf.make(MaterialKit.Layer.HULL, MaterialKit.HULL_DARK, 1.0, Surf.LIT, true)
static var DEAD_BAND := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.GUNMETAL, 1.0, Surf.LIT, true)
## A cleared colony's smoke: comic puffs, opaque and inked, pale grey-violet.
static var SMOKE := Surf.make(MaterialKit.Layer.FLAT, Color("cdc8da"), 1.0, Surf.LIT, true)
static var SCORCH := Surf.make(MaterialKit.Layer.FLAT, Color("33292b"))
static var DEFENCE_RING := Surf.make(MaterialKit.Layer.HAZARD, Color.WHITE, 2.0)
static var TURRET := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.DEFENCE, 1.0, Surf.LIT, true)
static var PAD := Surf.make(MaterialKit.Layer.CONCRETE, MaterialKit.CONCRETE, 2.0)
static var PAD_RING := Surf.make(MaterialKit.Layer.HAZARD, Color.WHITE, 4.0)
static var SOLAR := Surf.make(MaterialKit.Layer.SOLAR, Color.WHITE, 3.0)
## The home planet's ground, in the base's own roles (MaterialKit, **Colour**): its dust, its light
## and dark tones, the crater floors and rims, the rock of its mesas, and the plain the colony
## stands on.
static var HOME_DUST := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.TERRAIN)
static var HOME_LIGHT := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.TERRAIN_LIGHT)
static var HOME_DARK := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.TERRAIN_DARK)
static var HOME_FIELD_LIGHT := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.FIELD_LIGHT)
static var HOME_FIELD_DARK := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.FIELD_DARK)
static var HOME_ROCK := Surf.make(MaterialKit.Layer.ROCK, MaterialKit.ROCK, 3.0)
static var HOME_ROCK_LIT := Surf.make(MaterialKit.Layer.ROCK, MaterialKit.ROCK_LIT, 3.0)
## The ground build_home paints with, in Ground's order: the home planet's; player_ground() makes
## another player's.
enum Ground { DUST, LIGHT, DARK, PLAIN_LIGHT, PLAIN_DARK, ROCK, ROCK_LIT }
static var HOME_GROUND: Array[Surf] = [HOME_DUST, HOME_LIGHT, HOME_DARK, HOME_FIELD_LIGHT, HOME_FIELD_DARK, HOME_ROCK,
	HOME_ROCK_LIT]
## The base's outcrops on the home planet, in the resources' kit colours (as BaseView's).
static var OUTCROPS: Array[Surf] = [
	Surf.make(MaterialKit.Layer.CRYSTAL, MaterialKit.CRYSTAL, 2.0, Surf.GLOSSY),
	Surf.make(MaterialKit.Layer.CRYSTAL, MaterialKit.METAL, 2.0, Surf.GLOSSY),
	Surf.make(MaterialKit.Layer.CRYSTAL, MaterialKit.ANTIMATTER, 2.0, Surf.GLOSSY),
]
## The halo hovering over the Obsidian colony, bobbing; the Crown ring's light band; the bright
## violet of the Obsidian ring's band and the Crown ring's beads.
static var HALO := Surf.make(MaterialKit.Layer.GLOW, Parts.CORE_GLOW_TINT, 1.0, Surf.UNLIT | Surf.PULSE | Surf.BOB, true, true, 0.3)
## The landing pad's beacon from the second level, a cone of light: cyan, then gold from Gold.
static var BEACON_BEAM := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.UNLIT | Surf.PULSE, true)
static var BEACON_GOLD := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.CORE_GOLD, 1.0, Surf.UNLIT | Surf.PULSE, true)
static var BRIGHT_CORE := Surf.make(MaterialKit.Layer.GLOW, Color("c9a2ff"), 1.0, Surf.UNLIT | Surf.PULSE, true)

## The home planet's landing pad's place, its ring's axis and its Crown's second ring's.
static var PAD_AT := _dir(24.0, 255.0)
static var RING_NORMAL := Vector3(0.28, 1.0, 0.12).normalized()
static var CROWN_NORMAL := Vector3(-0.55, 1.0, -0.3).normalized()
## The players' mark: its axis, towards the system's camera, and its colour, their labels'.
static var MARK_NORMAL := Vector3(0.0, 0.866, 0.5)
static var PLAYER_MARK := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.NANITE_GREEN, 1.0, Surf.UNLIT, true)

static var _spin := Motion.spin(Vector3.UP, TAU / SPIN_SECONDS)


static func _static_init() -> void:
	for frequency: int in FREQUENCIES:
		var corners := _geodesic(frequency)
		var points := PackedVector3Array()
		var faces := PackedInt32Array()
		var index: Dictionary[Vector3i, int] = {}
		for corner: Vector3 in corners:
			var key := Vector3i(roundi(corner.x * 100000.0), roundi(corner.y * 100000.0), roundi(corner.z * 100000.0))
			if not index.has(key):
				index[key] = points.size()
				points.append(corner)
			faces.append(index[key])
		_shells[frequency] = points
		_faces[frequency] = faces


# --- The home planet ------------------------------------------------------------------------

## The home planet at Command Center `cc` (1 to 10), drawn in `style`, built at radius 1
## (PlanetModels scales it to HOME_RADIUS): the base's violet ground, and on it round the north pole
## the colony, a step a level (art-style.md, **Planets**).
static func build_home(cc: int, style: Style) -> Built:
	var built := Built.new()
	var m := built.world
	var tier := BuildingModels.tier_for_cc(cc)
	_home_ground(m, style, style.home_frequency, HOME_SEED, HOME_GROUND, 2)
	m.ink = style.colony_ink
	_home_colony(built, cc, tier)
	m.set_motion(Vector3.ZERO, null)
	m.ink = style.ink
	_home_orbit(built, cc, tier)
	m.ink = 1.0
	assert(m.triangle_count() <= HOME_TRIANGLES, "the home planet is over %d triangles" % HOME_TRIANGLES)
	return built


## Another player's planet at Command Center `cc`, drawn in `style`, built at radius 1: the home
## planet's design in a lighter build, on `ground` laid out by `seed`, within PLAYER_TRIANGLES at every
## level, inside the players' own mark, a slim lime orbit (_player_mark). It keeps what reads as a home from afar: the domes and the tower, the beacon, the dock and
## then the built ring with its band of light and modules, the satellites, the halo, the crown's
## second ring. It leaves out what does not show at a target's size: the lamps, the sheds, the tubes,
## the mast and the cannon.
static func build_player(cc: int, style: Style, seed: int, ground: Array[Surf]) -> Built:
	var built := Built.new()
	var m := built.world
	var tier := BuildingModels.tier_for_cc(cc)
	_home_ground(m, style, PLAYER_FREQUENCY, seed, ground, 1)
	m.ink = style.colony_ink
	_player_colony(m, cc, tier)
	m.ink = style.ink
	_player_orbit(m, cc, tier)
	m.set_motion(Vector3.ZERO, null)
	_player_mark(m)
	m.ink = 1.0
	assert(m.triangle_count() <= PLAYER_TRIANGLES, "a player's planet is over %d triangles" % PLAYER_TRIANGLES)
	return built


## A player's colony round the pole, where the home planet's stands (_home_colony), of fewer sides.
static func _player_colony(m: LowPolyMesh, cc: int, tier: int) -> void:
	var look := _tier_surfaces(tier)
	for dome: Vector4 in DOMES:
		if cc < int(dome.w):
			continue
		var d := _dir(dome.x, dome.y)
		var size := dome.z * 1.1
		# The drum has no lid: the dome covers it.
		var foot := d * (1.0 - size * 0.12)
		m.lathe(PackedVector2Array([Vector2(size, 0), Vector2(size, size * 0.4)]), 8, foot, look[1], Parts.facing(d))
		m.dome(size * 0.94, size * 0.78, 8, 2, foot + d * size * 0.4, look[0], Parts.facing(d))
	m.prism(0.085, 0.085, 0.02, 8, PAD_AT * 0.998, PAD_RING, Parts.facing(PAD_AT))
	if cc >= 2:
		m.cone(0.045, 0.3, 6, PAD_AT * 1.01, BEACON_BEAM if tier < Parts.Tier.GOLD else BEACON_GOLD, Parts.facing(PAD_AT))
	var height := 0.13 if cc < 4 else (0.2 if tier < Parts.Tier.CHROME else 0.27)
	m.lathe(PackedVector2Array([Vector2(0.09, 0), Vector2(0.072, height)]), 8, Vector3(0, 0.99, 0), look[0])
	m.dome(0.08, 0.065, 8, 2, Vector3(0, 0.99 + height, 0), look[1])
	_ridge(m, 0.07, 0.104, 0.025, 6, Vector3(0, 0.99 + height, 0), Parts.GOLD_ROUND)
	if tier >= Parts.Tier.CROWN:
		m.orb(0.06, 6, 3, Vector3(0, 1.12 + height, 0), Parts.CORE_GLOW)
	elif cc >= 9:
		m.cone(0.035, 0.22, 6, Vector3(0, 1.03 + height, 0), Parts.GOLD_ROUND)
	if tier >= Parts.Tier.OBSIDIAN:
		_ridge(m, 0.235, 0.295, 0.03, 8, Vector3(0, 1.42, 0), HALO)


## The mark every player's planet carries, at every level: one slim lit orbit in the colour of the
## players' labels, outside the built ring and facing the system's camera, so it is a whole circle round
## the planet that crosses nothing on it. Open underneath, which that camera never sees.
static func _player_mark(m: LowPolyMesh) -> void:
	_ridge(m, MARK_RADII.x, MARK_RADII.y, 0.03, 22, Vector3.ZERO, PLAYER_MARK, Parts.facing(MARK_NORMAL))


## A slim ring `inner` to `outer` across, a ridge `height` tall, open underneath: two faces a side where
## a ring has three.
static func _ridge(m: LowPolyMesh, inner: float, outer: float, height: float, sides: int, pos: Vector3, surface: Surf,
		rot: Vector3 = Vector3.ZERO) -> void:
	m.lathe(PackedVector2Array([Vector2(outer, 0), Vector2((inner + outer) * 0.5, height), Vector2(inner, 0)]), sides, pos,
		surface, rot)


## A band of a player's ring, `inner` to `outer`, open underneath as the camera looks down on it.
static func _player_band(m: LowPolyMesh, normal: Vector3, inner: float, outer: float, thickness: float, surface: Surf,
		sides: int, to_deg: float = 360.0) -> void:
	m.ring(inner, outer, thickness, sides, -normal * thickness * 0.5, surface, Parts.facing(normal), 0.0, to_deg)


## What orbits a player's planet, as the home planet's (_home_orbit), of fewer sides.
static func _player_orbit(m: LowPolyMesh, cc: int, tier: int) -> void:
	m.set_motion(Vector3.ZERO, Motion.spin(RING_NORMAL, TAU / RING_SECONDS))
	if cc == 4:
		_player_band(m, RING_NORMAL, RING_INNER, RING_OUTER, 0.05, ORANGE, 18, 110.0)
		_player_module(m, 55.0, Parts.HULL_LIGHT)
	if tier >= Parts.Tier.GOLD:
		# At Crown the ring and its band are both gold, so one wide ring stands for them.
		var crown := tier >= Parts.Tier.CROWN
		_player_band(m, RING_NORMAL, RING_INNER, RING_OUTER + (0.05 if crown else 0.0), 0.05, _ring_surface(tier), 18)
		if tier >= Parts.Tier.CHROME and not crown:
			_ridge(m, RING_OUTER + 0.01, RING_OUTER + (0.05 if tier != Parts.Tier.OBSIDIAN else 0.09), 0.03, 18,
				-RING_NORMAL * 0.015, _ring_trim(tier), Parts.facing(RING_NORMAL))
		for degrees: float in MODULES:
			_player_module(m, degrees, Parts.CHROME if tier >= Parts.Tier.CHROME else Parts.HULL_LIGHT)
	if tier >= Parts.Tier.CROWN:
		m.set_motion(Vector3.ZERO, Motion.spin(CROWN_NORMAL, -TAU / RING_SECONDS))
		_ridge(m, 1.17, 1.25, 0.045, 14, -CROWN_NORMAL * 0.022, Parts.FILIGREE, Parts.facing(CROWN_NORMAL))
	for k: int in _satellites(cc, tier):
		var axis := SATELLITE_AXES[k].normalized()
		m.set_motion(Vector3.ZERO, Motion.spin(axis, TAU / ORBIT_SECONDS[k + 1] * (1.0 if k % 2 == 0 else -1.0)))
		var at := _on_ring(axis, SATELLITE_ORBIT, 40.0 + 120.0 * k)
		var along := axis.cross(at).normalized()
		m.box(Vector3(0.09, 0.08, 0.09), at - axis * 0.04, Parts.CHROME if tier < Parts.Tier.CROWN else Parts.GOLD_TRIM,
			Parts.facing(axis))
		# Both wings in one panel through the hull.
		m.box(Vector3(0.1, 0.38, 0.014), at - along * 0.19, SOLAR, Parts.facing(along))


## A station module on a player's ring, `degrees` round it.
static func _player_module(m: LowPolyMesh, degrees: float, surface: Surf) -> void:
	m.box(Vector3(0.13, 0.09, 0.1), _on_ring(RING_NORMAL, RING_MIDDLE, degrees) - RING_NORMAL * 0.045, surface,
		Parts.facing(RING_NORMAL))


## The ground of the home planet, or of a player's: the shell of `frequency` painted with `ground`, its
## craters, mesas and plains laid out by `seed`, and the base's outcrops, `shards` a cluster, turning
## with it.
static func _home_ground(m: LowPolyMesh, style: Style, frequency: int, seed: int, ground: Array[Surf], shards: int) -> void:
	var rng := SeededRng.new(seed)
	var land := Waves.of(rng, 5, 1.6, 3.6)
	var craters: Array[Vector4] = _spots(rng, 7, 0.2, 0.36, PLATEAU_DEGREES + 4.0, 150.0, 0.4)
	var mesas: Array[Vector4] = _spots(rng, 3, 0.16, 0.22, PLATEAU_DEGREES + 8.0, 150.0, 0.5)
	m.set_motion(Vector3.ZERO, _spin)
	m.ink = style.ink
	var paint := func(d: Vector3) -> Surf:
		var colat := rad_to_deg(acos(clampf(d.y, -1.0, 1.0)))
		if colat < PLATEAU_DEGREES - 6.0:
			return ground[Ground.DUST]
		for c: Vector4 in craters:
			var share := _share(d, c)
			if share < 0.72:
				return ground[Ground.DARK]
			if share < 1.0:
				return ground[Ground.LIGHT]
		for s: Vector4 in mesas:
			var share := _share(d, s)
			if share < 0.6:
				return ground[Ground.ROCK_LIT]
			if share < 1.0:
				return ground[Ground.ROCK]
		var w := land.at(d)
		if w > 0.42:
			return ground[Ground.PLAIN_LIGHT]
		if w < -0.42:
			return ground[Ground.PLAIN_DARK]
		return ground[Ground.DUST]
	var bump := func(d: Vector3) -> float:
		var lift := 0.0
		for c: Vector4 in craters:
			lift -= 0.035 * (1.0 - smoothstep(0.55, 0.95, _share(d, c)))
		for s: Vector4 in mesas:
			lift += 0.05 * (1.0 - smoothstep(0.75, 1.0, _share(d, s)))
		return lift * _off_plateau(d)
	_shell(m, 1.0, frequency, style.smooth, paint, bump)
	# The base's outcrops: a cluster of shards of each resource out on the plains.
	for k: int in OUTCROPS.size():
		_shards(m, _dir(44.0 + 8.0 * k, 35.0 + 120.0 * k), 1.0, shards, 0.07, 0.13, OUTCROPS[k], rng)


## Another player's ground of `hue`, in HOME_GROUND's roles: the hue bright and saturated, its light
## and dark tones leaning a little either way round the wheel, its rock paler, all kept to the
## planets' rules (_tone, _lit).
static func player_ground(hue: float) -> Array[Surf]:
	var flat := MaterialKit.Layer.FLAT
	return [Surf.make(flat, _lit(_tone(hue, 0.68, 0.96))), Surf.make(flat, _tone(hue + 0.02, 0.4, 1.0)),
		Surf.make(flat, _tone(hue - 0.03, 0.8, 0.68)), Surf.make(flat, _lit(_tone(hue + 0.03, 0.5, 1.0))),
		Surf.make(flat, _tone(hue - 0.02, 0.78, 0.82)), Surf.make(MaterialKit.Layer.ROCK, _tone(hue - 0.05, 0.5, 0.74), 3.0),
		Surf.make(MaterialKit.Layer.ROCK, _tone(hue - 0.04, 0.4, 0.92), 3.0)]


## The colony round the home planet's pole at Command Center `cc`, in `tier`'s paint: from the first
## level the Command Center's tower at the pole with its gold ring, a dome and a landing pad; at the
## second a dome more and the pad's beacon, a tall cone of light; at the third a third dome and tubes
## linking them; at the fourth a mast, a ring of lamps chasing round the colony and the tower taller;
## then at Chrome's second level two more domes out on the plain, at Obsidian the halo hovering over
## the pole, and at Obsidian's second the tower's spire, the Crown's core and crown on it at Crown.
## Each of the first four levels' cues that reads when the planet is small is in _home_orbit or here:
## the beacon at 2, the first satellite at 3, the dock's arc of ring at 4, the whole ring at 5.
static func _home_colony(built: Built, cc: int, tier: int) -> void:
	var m := built.world
	var look := _tier_surfaces(tier)
	var shell: Surf = look[0]
	var band: Surf = look[1]
	var lamp: Surf = look[2]
	for dome: Vector4 in DOMES:
		if cc >= int(dome.w):
			_dome(m, _dir(dome.x, dome.y), 1.0, dome.z, shell, band, lamp)
	var pad_at := PAD_AT
	_pad(m, pad_at, 1.0, 0.085, lamp)
	# Sheds by the domes: one at the second level, two more at the fourth, two more at Chrome.
	var sheds: Array[Vector3] = [Vector3(19.0, 180.0, 2), Vector3(18.0, 30.0, 4), Vector3(20.0, 290.0, 4),
		Vector3(30.0, 120.0, 6), Vector3(29.0, 340.0, 6)]
	for shed: Vector3 in sheds:
		if cc >= int(shed.z):
			var at := _dir(shed.x, shed.y)
			m.box_chamfered(Vector3(0.09, 0.055, 0.065), 0.015, at * 0.996, band, Parts.facing(at))
	if cc >= 2:
		var beam := BEACON_BEAM if tier < Parts.Tier.GOLD else BEACON_GOLD
		m.cone(0.045, 0.3, 8, pad_at * 1.01, beam, Parts.facing(pad_at))
	if cc >= 3:
		var from := _dir(12.0, 215.0) * 1.02
		Parts.pipe(m, from, _dir(15.0, 320.0) * 1.02, 0.024, band, 8, false)
		Parts.pipe(m, from, _dir(13.0, 75.0) * 1.02, 0.024, band, 8, false)
	if cc >= 4:
		_mast(m, _dir(22.0, 110.0), 1.0, 0.2 if cc < 6 else 0.26, band, lamp)
		for k: int in 8:
			var lamp_at := _dir(31.0, 45.0 * k + 10.0)
			m.box(Vector3(0.05, 0.04, 0.05), lamp_at * 0.995, lamp.phased(Parts.chase(k, 8)), Parts.facing(lamp_at))
	var height := 0.13
	if cc >= 4:
		height = 0.2
	if tier >= Parts.Tier.CHROME:
		height = 0.27
	_tower(m, height, shell, band, lamp, cc >= 9, tier)
	if tier >= Parts.Tier.OBSIDIAN:
		m.ring(0.24, 0.29, 0.025, 10, Vector3(0, 1.42, 0), HALO)


## What orbits the home planet, all within HOME_REACH: at the fourth level the orbital dock, an arc
## of the ring under construction with its first module; from Gold the whole orbital ring with three
## station modules and, at Obsidian's second level, the orbital cannon riding it; the satellites, one
## from the third level, two from Chrome, three at Crown; and the Crown's second ring, inside the
## first and crossing it.
static func _home_orbit(built: Built, cc: int, tier: int) -> void:
	var m := built.world
	var normal := RING_NORMAL
	if cc == 4:
		m.set_motion(Vector3.ZERO, Motion.spin(normal, TAU / RING_SECONDS))
		_band(m, normal, RING_INNER, RING_OUTER, 0.05, ORANGE, 20, 0.0, 110.0)
		var dock := _on_ring(normal, RING_MIDDLE, 55.0)
		m.box_chamfered(Vector3(0.13, 0.09, 0.1), 0.02, dock - normal * 0.045, Parts.HULL_LIGHT, Parts.facing(normal))
		m.box(Vector3(0.06, 0.02, 0.035), dock + normal * 0.045, LAMP, Parts.facing(normal))
	if tier >= Parts.Tier.GOLD:
		m.set_motion(Vector3.ZERO, Motion.spin(normal, TAU / RING_SECONDS))
		_band(m, normal, RING_INNER, RING_OUTER, 0.05, _ring_surface(tier), 20)
		# From Chrome a band of light along its outer edge, broader at Obsidian.
		if tier >= Parts.Tier.CHROME:
			_band(m, normal, RING_OUTER + 0.01, RING_OUTER + (0.05 if tier != Parts.Tier.OBSIDIAN else 0.09), 0.03,
				_ring_trim(tier), 16)
		var module := Parts.CHROME if tier >= Parts.Tier.CHROME else Parts.HULL_LIGHT
		for k: int in MODULES.size():
			var at := _on_ring(normal, RING_MIDDLE, MODULES[k])
			m.box_chamfered(Vector3(0.13, 0.09, 0.1), 0.02, at - normal * 0.045, module, Parts.facing(normal))
			m.box(Vector3(0.06, 0.02, 0.035), at + normal * 0.045, LAMP.phased(float(k) / MODULES.size()), Parts.facing(normal))
		# Running lights between the modules, chasing round the ring.
		for k: int in 6:
			var at := _on_ring(normal, RING_OUTER - 0.01, 35.0 + 60.0 * k)
			m.box(Vector3(0.035, 0.03, 0.035), at + normal * 0.02, LAMP.phased(Parts.chase(k, 6)), Parts.facing(normal))
		if cc >= 9:
			_cannon(m, normal, RING_MIDDLE, 60.0, tier)
	if tier >= Parts.Tier.CROWN:
		var crown := CROWN_NORMAL
		m.set_motion(Vector3.ZERO, Motion.spin(crown, -TAU / RING_SECONDS))
		_band(m, crown, 1.18, 1.24, 0.045, Parts.FILIGREE, 14)
		for k: int in 3:
			var at := _on_ring(crown, 1.21, Parts.SPIN_MARKS[k])
			m.box(Vector3(0.06, 0.05, 0.06), at - crown * 0.025, BRIGHT_CORE, Parts.facing(crown))
	for k: int in _satellites(cc, tier):
		var axis := SATELLITE_AXES[k].normalized()
		m.set_motion(Vector3.ZERO, Motion.spin(axis, TAU / ORBIT_SECONDS[k + 1] * (1.0 if k % 2 == 0 else -1.0)))
		_satellite(m, _on_ring(axis, SATELLITE_ORBIT, 40.0 + 120.0 * k), axis, tier)
	m.set_motion(Vector3.ZERO, null)


# --- Target planets ---------------------------------------------------------------------------

## What a target's seed decides before anything is built (plan()): its body, its size, its palette,
## its tilt and its modifiers, the rings or belt, the moons, the clouds and the caps, each placed in
## shares of its radius. target_radius() and target_reach() replay only this, so they build nothing.
class Plan:
	var body := 0
	## The radius the seed gives, world units (BODY_SIZES).
	var size := 0.8
	var family := 0
	## [base, light, dark, feature, second]: the body's three tones, then two contrasting colours
	## for its standout features and its second ground.
	var colours: Array[Color] = []
	## The whole planet's axial tilt, which the node wears (PlanetModels.node).
	var tilt := Basis()
	## The ring's bands, (inner, outer) as shares of the radius, none for no ring; its normal and
	## each band's colour.
	var rings: Array[Vector2] = []
	var ring_normal := Vector3.UP
	var ring_colours: Array[Color] = []
	## The debris belt's (inner, outer) share, zero for none; it lies square to ring_normal.
	var belt := Vector2.ZERO
	## Per moon: (its radius, its orbit's radius, both shares of the planet's; where it starts,
	## degrees round its orbit; seconds a lap, negative going the other way), its orbit's axis, and two
	## colours, its ground and its dark.
	var moons: Array[Vector4] = []
	var moon_axes: Array[Vector3] = []
	var moon_colours: Array[Color] = []
	var clouds := 0
	var caps := false
	## How far anything of the planet reaches, as a share of its radius (MAX_TARGET_REACH at most).
	var reach := 1.0


## The satellites round a home planet at Command Center `cc`: one from the third level, two from
## Chrome, three at Crown.
static func _satellites(cc: int, tier: int) -> int:
	if tier >= Parts.Tier.CROWN:
		return 3
	if tier >= Parts.Tier.CHROME:
		return 2
	return 1 if cc >= 3 else 0


## A target planet of `radius` from `seed`: its plan (plan()), then its rival colony fortified by
## `band` and dark and smoking when `cleared`, its rings or belt and moons, its shell and its body's
## features, and its clouds, drawn in `style`. What the plan promises is always built; the body's
## features and the clouds take what the triangle budget leaves, in order.
static func build_target(seed: int, radius: float, band: String, cleared: bool, style: Style) -> Built:
	var built := Built.new()
	var rng := _stream(seed)
	var plan := _plan(rng)
	built.tilt = plan.tilt
	var palette: Array[Surf] = []
	for colour: Color in plan.colours:
		palette.append(Surf.make(MaterialKit.Layer.FLAT, colour))
	# A shattered world does not turn, so its break always faces the camera's side.
	var turn: Motion = null if plan.body == Body.SHATTERED else _spin
	built.colony = LowPolyMesh.new()
	built.colony.set_motion(Vector3.ZERO, turn)
	built.colony.ink = style.colony_ink
	_rival_colony(built.colony, rng, radius, band, cleared)
	built.colony.set_motion(Vector3.ZERO, null)
	var m := built.world
	m.ink = style.ink
	_orbiters(m, rng, radius, plan, palette, style)
	m.set_motion(Vector3.ZERO, turn)
	_body(built, rng, radius, plan, palette, style)
	m.set_motion(Vector3.ZERO, null)
	_clouds(built, rng, radius, plan, style)
	m.set_motion(Vector3.ZERO, null)
	assert(built.world.triangle_count() + built.colony.triangle_count() <= TARGET_TRIANGLES,
		"a target planet is over %d triangles" % TARGET_TRIANGLES)
	return built


## A target's body as `plan` says, of `radius` in `palette` (Surfs of plan.colours): its shell,
## polar caps if any, and its features while the budget has room, turning with the planet.
static func _body(built: Built, rng: SeededRng, radius: float, plan: Plan, palette: Array[Surf], style: Style) -> void:
	var caps: Surf = null
	if plan.caps:
		caps = Surf.make(MaterialKit.Layer.FLAT, _tone(plan.colours[3].h, 0.1, 1.0))
	match plan.body:
		Body.ROCK:
			_rock(built, rng, radius, palette, caps, style)
		Body.DESERT:
			_desert(built, rng, radius, palette, caps, style)
		Body.OCEAN:
			_ocean(built, rng, radius, palette, caps, style)
		Body.JUNGLE:
			_jungle(built, rng, radius, palette, caps, style)
		Body.GIANT:
			_giant(built, rng, radius, palette, style)
		Body.ICE:
			_ice(built, rng, radius, palette, style)
		Body.MOLTEN:
			_molten(built, rng, radius, palette, style)
		Body.CRYSTAL:
			_crystal(built, rng, radius, palette, caps, style)
		Body.SHATTERED:
			_shattered(built, rng, radius, palette, caps, style)
		_:
			_fungal(built, rng, radius, palette, caps, style)


## The colours of a target's ground from `plan`, as a battlefield on it takes them: [ground,
## second, glow]. The ground is its base colour, the one most of its surface shows (an ocean world's
## sea, a giant's main band). The second is its second surface (patches, bands, continents, swamps,
## dots), or where a body has none, an ice, molten or crystal world, its feature colour (the shards,
## the lava, the spires). The glow is its feature colour, what glows on it.
static func ground_colours(plan: Plan) -> PackedColorArray:
	var c := plan.colours
	if plan.body in [Body.ICE, Body.MOLTEN, Body.CRYSTAL]:
		return PackedColorArray([c[0], c[3], c[3]])
	return PackedColorArray([c[0], c[4], c[3]])


## What `seed` plans for a target (Plan): no mesh built, so cheap, and safe on any thread.
static func plan(seed: int) -> Plan:
	return _plan(_stream(seed))


## A target's stream of draws from its seed: mixed (Sector.mix) and run on PLAN_WARM draws, so
## neighbouring seeds' first draws are not alike.
static func _stream(seed: int) -> SeededRng:
	var rng := SeededRng.new(Sector.mix(PLAN_SALT, seed))
	for k: int in PLAN_WARM:
		rng.next_u32()
	return rng


## The plan's draws, in a fixed order, from `rng` (_stream's).
static func _plan(rng: SeededRng) -> Plan:
	var plan := Plan.new()
	plan.body = rng.range_int(0, Body.size() - 1)
	var sizes := BODY_SIZES[plan.body]
	plan.size = lerpf(sizes.x, sizes.y, _unit(rng))
	# The palette: a hue anywhere round the wheel but the home planet's violet, the body's tones of
	# it, and a family's two contrasting hues.
	plan.family = rng.range_int(0, FAMILY_HUES.size() - 1)
	var hue := HOME_HUES.y + _unit(rng) * (1.0 - (HOME_HUES.y - HOME_HUES.x))
	var tones := BODY_TONES[plan.body]
	var s := lerpf(tones.x, tones.y, _unit(rng))
	var v := lerpf(tones.z, tones.w, _unit(rng))
	var hues := FAMILY_HUES[plan.family]
	var base := _lit(_tone(hue, s, v))
	s = base.s
	v = base.v
	plan.colours = [base, _tone(hue + 0.025, s * 0.55, v + 0.2), _tone(hue - 0.03, s + 0.15, v * 0.66),
		_tone(hue + hues.x, lerpf(0.72, 0.92, _unit(rng)), lerpf(0.92, 1.0, _unit(rng))),
		_tone(hue + hues.y, lerpf(maxf(s, 0.45), 0.85, _unit(rng)), lerpf(0.72, 0.95, _unit(rng)))]
	if plan.body == Body.MOLTEN:
		plan.colours[3] = _hot(plan.colours[3], base)
	var lean := deg_to_rad(TILT_DEGREES * _unit(rng))
	var toward := TAU * _unit(rng)
	plan.tilt = Basis(Vector3(cos(toward), 0.0, sin(toward)), lean)
	# The modifiers, each drawn on its own.
	var ringed := rng.range_int(0, 99) < RING_CHANCE
	var belted := not ringed and rng.range_int(0, 99) < BELT_CHANCE
	var roll := rng.range_int(0, 99)
	var count := 0 if roll < MOON_ODDS[0] else (1 if roll < MOON_ODDS[0] + MOON_ODDS[1] else 2)
	if CLOUDED.has(plan.body) and rng.range_int(0, 99) < CLOUD_CHANCE:
		plan.clouds = rng.range_int(CLOUDS.x, CLOUDS.y)
	plan.caps = CAPPED.has(plan.body) and rng.range_int(0, 99) < CAP_CHANCE
	# Out from the body's features: the ring or belt, then the moons, within MOON_LIMIT.
	var top: float = BODY_TOP[plan.body]
	var inner := top + RING_CLEAR
	var widths: Array[float] = []
	if ringed:
		if rng.range_int(0, 1) == 1:
			widths = [lerpf(0.06, 0.14, _unit(rng)), lerpf(0.03, 0.07, _unit(rng)), lerpf(0.08, 0.2, _unit(rng))]
		else:
			widths = [lerpf(0.14, 0.34, _unit(rng))]
	elif belted:
		widths = [lerpf(0.12, 0.22, _unit(rng))]
	# Tilted away from the camera's side (-z) so it shows as a ring round the planet, not a halo;
	# less over clouds, which it would cut through.
	var tilt := deg_to_rad(lerpf(RING_TILT.x, RING_TILT.y if plan.clouds == 0 else RING_TILT_CLOUDED, _unit(rng)))
	var turn := PI + PI * _unit(rng)
	plan.ring_normal = Vector3(sin(tilt) * cos(turn), cos(tilt), sin(tilt) * sin(turn))
	var small := clampf((plan.size - BODY_SIZES[Body.ROCK].x) / 0.8, 0.0, 1.0)
	var least := lerpf(MOON_SIZES.y, MOON_SIZES.x, small)
	var sizes_m: Array[float] = []
	for k: int in count:
		sizes_m.append(lerpf(least, MOON_SIZES.z if count == 1 else MOON_PAIR_MOST, _unit(rng)))
	var width := 0.0
	for w: float in widths:
		width += w
	# The moons' room: both sides of each and MOON_APART between, from the nearer edge MOON_LEAST lets
	# the first one take or MOON_CLEAR past the ring, out to MOON_LIMIT. Where it is short the ring
	# gives up width first, down to RING_LEAST, then the moons shrink.
	var apart := MOON_APART * maxi(count - 1, 0)
	var bodies := 0.0
	for size: float in sizes_m:
		bodies += 2.0 * size
	var outside := inner + width if width > 0.0 else top
	if count > 0:
		var over := maxf(outside + MOON_CLEAR, MOON_LEAST - sizes_m[0]) + bodies + apart - MOON_LIMIT
		if over > 0.0 and width > 0.0:
			var give := minf(minf(over, maxf(0.0, width - RING_LEAST)),
				maxf(0.0, outside + MOON_CLEAR - (MOON_LEAST - sizes_m[0])))
			for i: int in widths.size():
				widths[i] *= (width - give) / width
			width -= give
			outside -= give
			over -= give
		if over > 0.0:
			var shrink := minf((MOON_LIMIT - outside - MOON_CLEAR - apart) / bodies,
				(MOON_LIMIT - MOON_LEAST - apart) / (bodies - sizes_m[0]))
			# A pair that would shrink past MOON_SHRUNK keeps its first moon alone.
			if count == 2 and sizes_m[1] * shrink < MOON_SHRUNK:
				count = 1
				sizes_m.resize(1)
				apart = 0.0
				bodies = 2.0 * sizes_m[0]
				shrink = minf(1.0, minf((MOON_LIMIT - outside - MOON_CLEAR) / bodies,
					(MOON_LIMIT - MOON_LEAST) / (bodies - sizes_m[0])))
			for k: int in count:
				sizes_m[k] *= shrink
			bodies *= shrink
	var at := inner
	for i: int in widths.size():
		if i != 1:
			if ringed:
				plan.rings.append(Vector2(at, at + widths[i]))
			else:
				plan.belt = Vector2(at, at + widths[i])
		at += widths[i]
	var colours: Array[Color] = [plan.colours[1], plan.colours[4], plan.colours[3].lerp(Color.WHITE, 0.35),
		plan.colours[0].lerp(Color.WHITE, 0.25)]
	var first := rng.range_int(0, colours.size() - 1)
	var second := (first + rng.range_int(1, colours.size() - 1)) % colours.size()
	for k: int in plan.rings.size():
		var colour := colours[first if k == 0 else second]
		plan.ring_colours.append(_tone(colour.h, colour.s, colour.v))
	# The moons, from just outside the ring (or MOON_LEAST) out, the slack shared between them.
	if count > 0:
		var start := maxf(outside + MOON_CLEAR, MOON_LEAST - sizes_m[0])
		var slack := maxf(0.0, MOON_LIMIT - start - apart - bodies)
		var edge := start
		var seconds: Array[float] = []
		for k: int in count:
			var share := slack * _unit(rng) * (0.5 if k < count - 1 else 1.0)
			slack -= share
			var distance := edge + share + sizes_m[k]
			edge = distance + sizes_m[k] + MOON_APART
			var lean_moon := deg_to_rad(MOON_TILT * _unit(rng))
			var round_moon := TAU * _unit(rng)
			plan.moon_axes.append(Vector3(sin(lean_moon) * cos(round_moon), cos(lean_moon),
				sin(lean_moon) * sin(round_moon)))
			seconds.append(MOON_SECONDS[rng.range_int(0, MOON_SECONDS.size() - 1)])
			var moon_hue := HOME_HUES.y + _unit(rng) * (1.0 - (HOME_HUES.y - HOME_HUES.x))
			var moon_s := lerpf(0.3, 0.6, _unit(rng))
			var moon_v := lerpf(0.78, 0.95, _unit(rng))
			plan.moon_colours.append(_tone(moon_hue, moon_s, moon_v))
			plan.moon_colours.append(_tone(moon_hue + 0.04, moon_s + 0.2, moon_v * 0.6))
			plan.moons.append(Vector4(sizes_m[k], distance, 360.0 * _unit(rng), 0.0))
		# The inner moon laps faster, as an orbit's would; one in four goes the other way.
		seconds.sort()
		for k: int in count:
			var moon := plan.moons[k]
			moon.w = seconds[k] * (1.0 if rng.range_int(0, 3) > 0 else -1.0)
			plan.moons[k] = moon
	plan.reach = maxf(BODY_TOP[plan.body], COLONY_REACH)
	for edges: Vector2 in plan.rings:
		plan.reach = maxf(plan.reach, Vector2(edges.y, RING_THICKNESS * 0.5).length())
	if plan.belt != Vector2.ZERO:
		plan.reach = maxf(plan.reach, plan.belt.y + BELT_MARGIN)
	for moon: Vector4 in plan.moons:
		plan.reach = maxf(plan.reach, moon.y + moon.x)
	if plan.clouds > 0:
		plan.reach = maxf(plan.reach, BODY_TOP[plan.body] + CLOUD_TOP)
	return plan


## A colour of hue `h`, saturation `s` and value `v`, kept to the planets' rules: never darker than
## DEEPEST, never greyer than VIVID unless as bright as BRIGHT, and out of the home planet's violet
## (HOME_HUES) unless paler than PALE, pushed to the nearer edge.
static func _tone(h: float, s: float, v: float) -> Color:
	h = fposmod(h, 1.0)
	v = clampf(v, DEEPEST, 1.0)
	s = clampf(maxf(s, VIVID if v < BRIGHT else PALE_LEAST), 0.0, 1.0)
	if s > PALE and h > HOME_HUES.x and h < HOME_HUES.y:
		h = HOME_HUES.x if h < (HOME_HUES.x + HOME_HUES.y) * 0.5 else HOME_HUES.y
	return Color.from_hsv(h, s, v)


## `colour` raised in value, then paled, until its luminance reaches LIT_LEAST: a base colour whose
## hue is dark (a blue, a violet-blue) still reads as a bright comic planet in its lit band.
static func _lit(colour: Color) -> Color:
	var lit := colour
	while lit.get_luminance() < LIT_LEAST and lit.v < 1.0:
		lit = _tone(lit.h, lit.s, minf(1.0, lit.v + 0.02))
	while lit.get_luminance() < LIT_LEAST and lit.s > VIVID:
		lit = _tone(lit.h, lit.s - 0.02, lit.v)
	return lit


## A molten world's lava from its feature colour `lava`: as it is where it outshines the crust
## (`crust`) by LAVA_LEAD in luminance, else at full value and paled, white-hot, until it does.
static func _hot(lava: Color, crust: Color) -> Color:
	var hot := lava
	while hot.get_luminance() < crust.get_luminance() + LAVA_LEAD and hot.s > PALE_LEAST:
		hot = _tone(hot.h, hot.s - 0.03, 1.0)
	return hot


## How many more triangles a target may take, everything built so far counted.
static func _room(built: Built) -> int:
	return TARGET_TRIANGLES - (built.world.vertex_count() + built.colony.vertex_count()) / 3


## A target's shell of radius `r`: `paint` over it, its polar caps in `caps` (none when null), each
## reaching CAP_DEGREES from its pole, ragged by a field from `rng`, and `bump` its relief.
static func _target_shell(m: LowPolyMesh, rng: SeededRng, r: float, style: Style, paint: Callable, bump: Callable,
		caps: Surf) -> void:
	if caps == null:
		_shell(m, r, style.target_frequency, style.smooth, paint, bump)
		return
	var ragged := Waves.of(rng, 2, 3.0, 5.0)
	var reach := lerpf(CAP_DEGREES.x, CAP_DEGREES.y, _unit(rng))
	var capped := func(d: Vector3) -> Surf:
		var colat := rad_to_deg(acos(clampf(absf(d.y), 0.0, 1.0)))
		if colat < reach + 6.0 * ragged.at(d):
			return caps
		return paint.call(d)
	_shell(m, r, style.target_frequency, style.smooth, capped, bump)


## A cratered rock: patched in its three tones, its corners pushed in and out, three to six craters,
## each a raised rim round a glowing pool in the feature colour (some floored in the second colour
## instead), and two to four small dry ones.
static func _rock(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var land := Waves.of(rng, 4, 1.8, 4.0)
	var relief := lerpf(0.03, 0.05, _unit(rng))
	var paint := func(d: Vector3) -> Surf:
		var w := land.at(d)
		return p[1] if w > 0.35 else (p[2] if w < -0.35 else p[0])
	var bump := func(d: Vector3) -> float: return relief * land.at(d) * _off_plateau(d)
	_target_shell(m, rng, r, style, paint, bump, caps)
	var pool := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var craters := _spots(rng, rng.range_int(3, 6), 0.15, 0.3, FEATURE_CLEAR, FEATURE_LIMIT, 0.3)
	for k: int in craters.size():
		var glowing := rng.range_int(0, 9) < 7
		if _room(built) < 56:
			break
		_crater(m, craters[k], r, r * (1.0 + relief * land.at(_spot_dir(craters[k]))), p[1],
			pool.phased(k * 0.27) if glowing else p[4], 0.04)
	for c: Vector4 in _spots(rng, rng.range_int(2, 4), 0.08, 0.13, FEATURE_CLEAR, FEATURE_LIMIT + 6.0, 0.15):
		if _room(built) < 48:
			break
		_crater(m, c, r, r * (1.0 + relief * land.at(_spot_dir(c))), p[2], null, 0.025)


## A desert: wavering bands of its tones and its second colour, cut by canyons pressed in along a
## ridged field, two to four flat-topped mesas and up to two oases glowing in the feature colour in a
## ring of the second.
static func _desert(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var waver := Waves.of(rng, 3, 1.5, 3.5)
	var ridges := Waves.of(rng, 3, 3.0, 6.0)
	var count := rng.range_int(5, 9)
	var amount := lerpf(0.1, 0.25, _unit(rng))
	var order: Array[int] = [0, 1, 0, 4, 1, 0, 2]
	var shift := rng.range_int(0, order.size() - 1)
	var paint := func(d: Vector3) -> Surf:
		if absf(ridges.at(d)) < 0.08 and _off_plateau(d) > 0.5:
			return p[2]
		var k := clampi(int((d.y + amount * waver.at(d) + 1.0) * 0.5 * count), 0, count - 1)
		return p[order[(k + shift) % order.size()]]
	var bump := func(d: Vector3) -> float:
		return -0.03 * (1.0 - smoothstep(0.0, 0.12, absf(ridges.at(d)))) * _off_plateau(d)
	_target_shell(m, rng, r, style, paint, bump, caps)
	for spot: Vector4 in _spots(rng, rng.range_int(2, 4), 0.07, 0.12, FEATURE_CLEAR, FEATURE_LIMIT, 0.3):
		if _room(built) < 24:
			break
		var at := _spot_dir(spot)
		var width := r * sin(spot.w)
		var height := r * lerpf(0.05, 0.09, _unit(rng))
		m.lathe(PackedVector2Array([Vector2(width, 0), Vector2(width * 0.78, height), Vector2(0, height)]), 8,
			at * (r * cos(spot.w) - 0.03 * r), p[1], Parts.facing(at))
	var glow := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true)
	for c: Vector4 in _spots(rng, rng.range_int(0, 2), 0.1, 0.14, FEATURE_CLEAR, FEATURE_LIMIT, 0.2):
		if _room(built) < 56:
			break
		_crater(m, c, r, r, p[4], glow, 0.02)


## An ocean world: a glossy sea in its base colour, deeper in its dark, continents and islands in its
## second colour rising a little from it, beaches in its light, the colony on land at the pole, and
## one to three atolls, a glossy reef round a lagoon glowing in the feature colour.
static func _ocean(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var land := Waves.of(rng, 4, 1.4, 3.2)
	var deep := Waves.of(rng, 2, 1.0, 2.0)
	var shore := lerpf(0.0, 0.45, _unit(rng))
	var sea := Surf.make(MaterialKit.Layer.FLAT, p[0].tint, 1.0, Surf.GLOSSY)
	var trench := Surf.make(MaterialKit.Layer.FLAT, p[2].tint, 1.0, Surf.GLOSSY)
	var paint := func(d: Vector3) -> Surf:
		if _off_plateau(d) < 0.5:
			return p[4]
		var w := land.at(d)
		if w > shore + 0.12:
			return p[4]
		if w > shore:
			return p[1]
		return trench if deep.at(d) < -0.45 else sea
	var bump := func(d: Vector3) -> float: return 0.025 * smoothstep(shore, shore + 0.3, land.at(d)) * _off_plateau(d)
	_target_shell(m, rng, r, style, paint, bump, caps)
	var reef := Surf.make(MaterialKit.Layer.FLAT, p[1].tint, 1.0, Surf.GLOSSY)
	var lagoon := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true)
	for c: Vector4 in _spots(rng, rng.range_int(1, 3), 0.09, 0.15, FEATURE_CLEAR, FEATURE_LIMIT, 0.3):
		if _room(built) < 56:
			break
		_crater(m, c, r, r * (1.0 + float(bump.call(_spot_dir(c)))), reef, lagoon, 0.02)


## A jungle or swamp world: patched in its tones, glossy swamps in its second colour, and four to
## seven clumps of two or three round tree tops in its dark and light, shaded smooth.
static func _jungle(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var land := Waves.of(rng, 4, 2.0, 4.5)
	var swamp := Waves.of(rng, 3, 1.5, 3.0)
	var wet := lerpf(0.45, 0.75, _unit(rng))
	var pool := Surf.make(MaterialKit.Layer.FLAT, p[4].tint, 1.0, Surf.GLOSSY)
	var paint := func(d: Vector3) -> Surf:
		if _off_plateau(d) > 0.5 and swamp.at(d) > wet:
			return pool
		var w := land.at(d)
		return p[2] if w > 0.4 else (p[1] if w < -0.35 else p[0])
	var bump := func(d: Vector3) -> float: return 0.025 * land.at(d) * _off_plateau(d)
	_target_shell(m, rng, r, style, paint, bump, caps)
	var tops: Array[Surf] = [Surf.make(MaterialKit.Layer.FLAT, p[2].tint, 1.0, Surf.LIT, true),
		Surf.make(MaterialKit.Layer.FLAT, p[1].tint, 1.0, Surf.LIT, true)]
	for spot: Vector4 in _spots(rng, rng.range_int(4, 7), 0.09, 0.12, FEATURE_CLEAR, FEATURE_LIMIT, 0.25):
		var at := _spot_dir(spot)
		var east := at.cross(Vector3.UP).normalized() if absf(at.y) < 0.99 else Vector3.RIGHT
		var north := east.cross(at).normalized()
		for k: int in rng.range_int(2, 3):
			if _room(built) < 18:
				break
			var angle := TAU * (k / 3.0 + 0.2 * _unit(rng))
			var place := (at + (east * cos(angle) + north * sin(angle)) * sin(spot.w) * 0.6 * float(k > 0)).normalized()
			var size := r * lerpf(0.06, 0.09, _unit(rng))
			m.lathe(PackedVector2Array([Vector2(size * 0.4, 0), Vector2(size, size * 0.7), Vector2(0, size * 1.5)]), 6,
				place * (r * (1.0 + 0.025 * land.at(place)) - size * 0.2), tops[k % 2], Parts.facing(place))


## A banded giant: seven to eleven wavering bands of its tones and its second colour, no relief, and
## its storm eye, a great storm glowing in the feature colour in a rim of its dark or second, with up
## to two smaller ones.
static func _giant(built: Built, rng: SeededRng, r: float, p: Array[Surf], style: Style) -> void:
	var m := built.world
	var waver := Waves.of(rng, 3, 2.0, 4.0)
	var count := rng.range_int(7, 11)
	var amount := lerpf(0.06, 0.2, _unit(rng))
	var order: Array[int] = [0, 1, 0, 2, 4, 1, 0, 2]
	var shift := rng.range_int(0, order.size() - 1)
	var paint := func(d: Vector3) -> Surf:
		var k := clampi(int((d.y + amount * waver.at(d) + 1.0) * 0.5 * count), 0, count - 1)
		return p[order[(k + shift) % order.size()]]
	_shell(m, r, style.target_frequency, style.smooth, paint, _level)
	var lon := 360.0 * _unit(rng)
	var eye := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var rim := p[2] if rng.range_int(0, 1) == 0 else p[4]
	_storm(m, _dir(lerpf(46.0, 56.0, _unit(rng)), lon), r, lerpf(0.26, 0.36, _unit(rng)), 12, rim, eye)
	for k: int in rng.range_int(0, 2):
		if _room(built) < 90:
			break
		_storm(m, _dir(lerpf(40.0, 62.0, _unit(rng)), lon + 120.0 + 110.0 * k), r, lerpf(0.12, 0.2, _unit(rng)), 10,
			p[1], eye.phased(0.4 + 0.3 * k))


## An ice world: glossy, its polar caps in its light, its plains cracked in its dark, and four to six
## clusters of two or three ice shards in the feature colour.
static func _ice(built: Built, rng: SeededRng, r: float, p: Array[Surf], style: Style) -> void:
	var m := built.world
	var cracks := Waves.of(rng, 3, 3.0, 6.0)
	var cap := lerpf(0.7, 0.85, _unit(rng))
	var glossy: Array[Surf] = []
	for surface: Surf in p:
		glossy.append(Surf.make(surface.layer, surface.tint, surface.uv_scale, Surf.GLOSSY))
	var paint := func(d: Vector3) -> Surf:
		if absf(d.y) > cap:
			return glossy[1]
		return glossy[2] if absf(cracks.at(d)) < 0.1 else glossy[0]
	var bump := func(d: Vector3) -> float: return 0.015 * cracks.at(d) * _off_plateau(d)
	_shell(m, r, style.target_frequency, style.smooth, paint, bump)
	var shard := Surf.make(MaterialKit.Layer.CRYSTAL, p[3].tint, 2.0, Surf.GLOSSY)
	for spot: Vector4 in _spots(rng, rng.range_int(4, 6), 0.08, 0.12, FEATURE_CLEAR, FEATURE_LIMIT, 0.35):
		var count := rng.range_int(2, 3)
		if _room(built) < 18 * count:
			break
		_shards(m, _spot_dir(spot), r, count, 0.12 * r, 0.26 * r, shard, rng)


## A molten world: a crust of its tones cracked and pooled with lava glowing in its feature colour,
## two to four volcanoes, their calderas glowing likewise and plumes over them in its second colour,
## and one or two lava lakes.
static func _molten(built: Built, rng: SeededRng, r: float, p: Array[Surf], style: Style) -> void:
	var m := built.world
	var crust := Waves.of(rng, 4, 2.0, 5.0)
	var seas := Waves.of(rng, 3, 1.2, 2.4)
	var flood := lerpf(1.15, 1.4, _unit(rng))
	var lava := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var plume := Surf.make(MaterialKit.Layer.GLOW, p[4].tint, 1.0, Surf.UNLIT | Surf.PULSE, true, true, 0.4)
	var paint := func(d: Vector3) -> Surf:
		if _off_plateau(d) > 0.5 and (seas.at(d) > flood or absf(crust.at(d)) < 0.07):
			return lava
		return p[1] if crust.at(d) > 0.5 else (p[2] if crust.at(d) < -0.3 else p[0])
	var bump := func(d: Vector3) -> float: return 0.03 * crust.at(d) * _off_plateau(d)
	_shell(m, r, style.target_frequency, style.smooth, paint, bump)
	for spot: Vector4 in _spots(rng, rng.range_int(2, 4), 0.19, 0.25, FEATURE_CLEAR, FEATURE_LIMIT, 0.3):
		if _room(built) < 88:
			break
		var at := _spot_dir(spot)
		var size := r * spot.w
		var ground := r * (1.0 + 0.03 * crust.at(at)) - 0.02 * r
		var rot := Parts.facing(at)
		m.lathe(PackedVector2Array([Vector2(size, 0), Vector2(size * 0.5, size * 0.55), Vector2(size * 0.42, size * 0.55),
			Vector2(size * 0.42, size * 0.48), Vector2(0, size * 0.48)]), 8, at * ground, p[2], rot)
		m.disc(size * 0.42, 8, at * (ground + size * 0.5), lava, rot)
		m.orb(size * 0.24, 6, 3, at * (ground + size * 0.78), plume, rot)
	for c: Vector4 in _spots(rng, rng.range_int(1, 2), 0.16, 0.2, FEATURE_CLEAR, FEATURE_LIMIT, 0.2):
		if _room(built) < 56:
			break
		_crater(m, c, r, r * (1.0 + 0.03 * crust.at(_spot_dir(c))), p[2], lava, 0.03)


## A crystal world: rock of its tones veined in its dark, and three to six clusters of three or four
## crystal spires, in its feature colour or its second.
static func _crystal(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var land := Waves.of(rng, 4, 2.0, 4.5)
	var paint := func(d: Vector3) -> Surf:
		var w := land.at(d)
		if absf(w) < 0.07 and _off_plateau(d) > 0.5:
			return p[2]
		return p[1] if w > 0.45 else (p[2] if w < -0.4 else p[0])
	var bump := func(d: Vector3) -> float: return 0.04 * land.at(d) * _off_plateau(d)
	_target_shell(m, rng, r, style, paint, bump, caps)
	var spires: Array[Surf] = [Surf.make(MaterialKit.Layer.CRYSTAL, p[3].tint, 1.5, Surf.GLOSSY),
		Surf.make(MaterialKit.Layer.CRYSTAL, p[4].tint, 1.5, Surf.GLOSSY)]
	var mixed := rng.range_int(0, 1) == 1
	var spots := _spots(rng, rng.range_int(3, 6), 0.08, 0.12, FEATURE_CLEAR, FEATURE_LIMIT, 0.4)
	for k: int in spots.size():
		var count := rng.range_int(3, 4)
		if _room(built) < 18 * count:
			break
		_shards(m, _spot_dir(spots[k]), r, count, 0.14 * r, 0.28 * r, spires[k % 2 if mixed else 0], rng)


## A shattered world: its rock of its tones split by glowing faults in its feature colour along dark
## chasms, and broken open: a hole out of its shell, BITE_BAND degrees from its pole on the side a
## camera looking down from +z sees (BITE_TURN degrees either way of +z; the world does not turn),
## rimmed in its dark, shows its core glowing in its feature colour, and the chunk that broke away
## floats out over the hole, clear of it all round, its broken face glowing, with a fragment or two.
static func _shattered(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var land := Waves.of(rng, 4, 1.6, 3.6)
	var faults := Waves.of(rng, 3, 2.5, 4.5)
	var relief := lerpf(0.04, 0.06, _unit(rng))
	var bite_at := _dir(lerpf(BITE_BAND.x, BITE_BAND.y, _unit(rng)), 90.0 + BITE_TURN * (2.0 * _unit(rng) - 1.0))
	var bite := lerpf(BITE_SIZES.x, BITE_SIZES.y, _unit(rng))
	var fault := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var paint := func(d: Vector3) -> Surf:
		var off := acos(clampf(d.dot(bite_at), -1.0, 1.0))
		if off < bite:
			return null
		if off < bite + 0.14:
			return p[2]
		var f := absf(faults.at(d))
		if _off_plateau(d) > 0.5:
			if f < 0.08:
				return fault
			if f < 0.18:
				return p[2]
		var w := land.at(d)
		return p[1] if w > 0.3 else (p[4] if w < -0.45 else p[0])
	# Never pressed in so far that the core shows through anywhere but the hole.
	var bump := func(d: Vector3) -> float:
		return maxf(-0.1, (relief * land.at(d) - 0.08 * (1.0 - smoothstep(0.0, 0.18, absf(faults.at(d))))) * _off_plateau(d))
	_target_shell(m, rng, r, style, paint, bump, caps)
	var core := Surf.make(MaterialKit.Layer.GLOW, p[3].tint, 1.0, Surf.UNLIT | Surf.PULSE, true, false)
	_shell_at(m, Vector3.ZERO, r * CORE_SHARE, 2, false, func(_d: Vector3) -> Surf: return core, _level)
	var size := r * lerpf(CHUNK_SIZES.x, CHUNK_SIZES.y, _unit(rng))
	var jag := Waves.of(rng, 2, 2.0, 4.0)
	var tones: Array[Surf] = [p[0], p[1], p[2]]
	var paint_chunk := func(d: Vector3) -> Surf:
		if d.dot(-bite_at) > 0.45:
			return fault
		return tones[clampi(int(jag.at(d) + 1.5), 0, 2)]
	var bump_chunk := func(d: Vector3) -> float: return CHUNK_JAG * jag.at(d) * 0.5
	var east := bite_at.cross(Vector3.UP).normalized()
	_shell_at(m, (bite_at * CHUNK_OUT.x + east * CHUNK_OUT.y) * r, size, 1, false, paint_chunk, bump_chunk)
	# Fragments on the hole's other side, one over its rim and one higher.
	for k: int in rng.range_int(1, 2):
		var fragment := r * lerpf(FRAGMENT_SIZES.x, FRAGMENT_SIZES.y, _unit(rng))
		m.orb(fragment, 4, 2, (bite_at * (1.12 + 0.1 * k) - east * (0.32 - 0.12 * k)) * r, p[1],
			Vector3(360.0 * _unit(rng), 360.0 * _unit(rng), 0.0))


## A fungal world, frankly comic: pale ground in its tones spotted with big polka dots of its second
## colour rimmed in its light, and three to five giant mushrooms, stalks in its light under caps in
## its feature colour.
static func _fungal(built: Built, rng: SeededRng, r: float, p: Array[Surf], caps: Surf, style: Style) -> void:
	var m := built.world
	var land := Waves.of(rng, 3, 1.6, 3.2)
	var dots := _spots(rng, rng.range_int(7, 11), 0.16, 0.26, PLATEAU_DEGREES - 6.0, 140.0, 0.12)
	var paint := func(d: Vector3) -> Surf:
		for dot: Vector4 in dots:
			var share := _share(d, dot)
			if share < 0.72:
				return p[4]
			if share < 1.0:
				return p[1]
		return p[2] if land.at(d) > 0.55 else p[0]
	var bump := func(d: Vector3) -> float: return 0.02 * land.at(d) * _off_plateau(d)
	_target_shell(m, rng, r, style, paint, bump, caps)
	var cap_surface := Surf.make(MaterialKit.Layer.FLAT, p[3].tint, 1.0, Surf.LIT, true)
	for spot: Vector4 in _spots(rng, rng.range_int(3, 5), 0.14, 0.18, FEATURE_CLEAR, FEATURE_LIMIT, 0.1):
		if _room(built) < 64:
			break
		var at := _spot_dir(spot)
		var rot := Parts.facing(at)
		var height := r * lerpf(0.12, 0.2, _unit(rng))
		var width := r * sin(spot.w) * lerpf(0.85, 1.0, _unit(rng))
		var foot := at * (r * (1.0 + 0.02 * land.at(at)) - 0.01 * r)
		m.prism(width * 0.32, width * 0.24, height, 8, foot, p[1], rot)
		m.dome(width, width * 0.62, 10, 2, foot + at * height * 0.92, cap_surface, rot)
		m.disc(width * 0.96, 10, foot + at * height * 0.91, p[2], Parts.facing(-at))


## What orbits a target as its plan says, each in a motion of its own about the planet's centre: the
## ring's bands drifting, glossy, in their colours; the debris belt, rocks in its tones; the moons,
## each a small shell of its own colours with dark spots and craters.
static func _orbiters(m: LowPolyMesh, rng: SeededRng, r: float, plan: Plan, p: Array[Surf], style: Style) -> void:
	m.set_motion(Vector3.ZERO, Motion.spin(plan.ring_normal, TAU / RING_SECONDS))
	for k: int in plan.rings.size():
		var edges := plan.rings[k]
		_band(m, plan.ring_normal, r * edges.x, r * edges.y, RING_THICKNESS * r,
			Surf.make(MaterialKit.Layer.FLAT, plan.ring_colours[k], 1.0, Surf.GLOSSY), RING_SIDES)
	if plan.belt != Vector2.ZERO:
		m.set_motion(Vector3.ZERO, Motion.spin(plan.ring_normal, TAU / BELT_SECONDS))
		var count := rng.range_int(BELT_ROCKS.x, BELT_ROCKS.y)
		for k: int in count:
			var size := r * minf(lerpf(0.05, 0.08, _unit(rng)), (plan.belt.y - plan.belt.x) * 0.45)
			var distance := lerpf(r * plan.belt.x + size, r * plan.belt.y - size, _unit(rng))
			var at := _on_ring(plan.ring_normal, distance, 360.0 * (k + 0.6 * _unit(rng)) / count)
			at += plan.ring_normal * r * 0.02 * (_unit(rng) * 2.0 - 1.0)
			m.orb(size, 4, 2, at, p[2] if k % 3 == 0 else p[0], Vector3(360.0 * _unit(rng), 360.0 * _unit(rng), 0.0))
	for k: int in plan.moons.size():
		var moon := plan.moons[k]
		var axis := plan.moon_axes[k]
		m.set_motion(Vector3.ZERO, Motion.spin(axis, TAU / moon.w))
		var centre := _on_ring(axis, r * moon.y, moon.z)
		var ground := Surf.make(MaterialKit.Layer.FLAT, plan.moon_colours[k * 2])
		var light := Surf.make(MaterialKit.Layer.FLAT, plan.moon_colours[k * 2].lerp(Color.WHITE, 0.35))
		var dark := Surf.make(MaterialKit.Layer.FLAT, plan.moon_colours[k * 2 + 1])
		var patches := Waves.of(rng, 2, 2.0, 3.5)
		var craters := _spots(rng, rng.range_int(1, 2), 0.6, 0.85, 0.0, 180.0, 0.2)
		var paint := func(d: Vector3) -> Surf:
			for c: Vector4 in craters:
				var share := _share(d, c)
				if share < 0.7:
					return dark
				if share < 1.0:
					return light
			return light if patches.at(d) > 0.6 else ground
		_shell_at(m, centre, r * moon.x, style.moon_frequency, style.smooth, paint, _level)
	m.set_motion(Vector3.ZERO, null)


## A target's clouds, as many as its plan says and the budget allows: each a streak of two or three
## flat, faceted, inked lenses along its latitude, near white with a hint of the feature colour,
## just over the body's features between CLOUD_BAND degrees from its pole, drifting round it faster
## than it turns.
static func _clouds(built: Built, rng: SeededRng, r: float, plan: Plan, style: Style) -> void:
	if plan.clouds == 0:
		return
	var m := built.world
	m.ink = style.ink
	m.set_motion(Vector3.ZERO, Motion.spin(Vector3.UP, TAU / CLOUD_SECONDS))
	var white := Surf.make(MaterialKit.Layer.FLAT, _tone(plan.colours[3].h, 0.08, 1.0))
	var height := r * (BODY_TOP[plan.body] + CLOUD_LIFT)
	for k: int in plan.clouds:
		var colat := lerpf(CLOUD_BAND.x, CLOUD_BAND.y, _unit(rng))
		var lon := 360.0 * (k + 0.5 * _unit(rng)) / plan.clouds
		for j: int in rng.range_int(2, 3):
			if _room(built) < 24:
				break
			var at := _dir(colat + lerpf(-2.0, 2.0, _unit(rng)), lon + 10.0 * j)
			var size := r * lerpf(0.07, 0.1, _unit(rng)) * (1.2 if j == 1 else 1.0)
			m.lathe(PackedVector2Array([Vector2(0, -size * 0.08), Vector2(size, 0), Vector2(size * 0.55, size * 0.18),
				Vector2(0, size * 0.24)]), 6, at * (height + size * 0.08), white, Parts.facing(at))


## A storm on a sphere of `radius` at `d`, `share` of the radius across, in `sides`: a glowing dome
## of `eye` in a ring of `rim`.
static func _storm(m: LowPolyMesh, d: Vector3, radius: float, share: float, sides: int, rim: Surf, eye: Surf) -> void:
	var rot := Parts.facing(d)
	var size := radius * share
	var foot := radius * cos(share) - 0.01 * radius
	m.ring(size * 0.8, size, radius - foot + 0.03 * radius, sides, d * foot, rim, rot)
	m.dome(size * 0.82, 0.05 * radius, sides, 2, d * (radius - 0.005 * radius), eye, rot)


## A crater at `spot` on a sphere of radius `r` whose ground lies `middle` from the centre at its
## middle: a raised rim of `rim` standing on the chord across it, high enough to rise past the ground,
## `rise` of the radius more, round a floor of `bed` just over the ground (none when null).
static func _crater(m: LowPolyMesh, spot: Vector4, r: float, middle: float, rim: Surf, bed: Surf, rise: float) -> void:
	var at := _spot_dir(spot)
	var size := r * sin(spot.w)
	var foot := middle * cos(spot.w) - 0.01 * r
	var rot := Parts.facing(at)
	m.ring(size * 0.7, size, middle - foot + rise * r, 8, at * foot, rim, rot)
	if bed != null:
		m.disc(size * 0.72, 8, at * (middle + 0.012 * r), bed, rot)


## The direction of a spot (_spots).
static func _spot_dir(spot: Vector4) -> Vector3:
	return Vector3(spot.x, spot.y, spot.z)


## A rival colony round a target's pole: two domes, a mast and two sheds on an easy target; three
## domes, a tower, the sheds, a landing pad and a turret on an even one; and on a hard one three
## turrets and a defence ring round them as well; in the Base tier's paint (the rival material tints
## it); dark, its lamps out and smoke over it when `cleared`.
static func _rival_colony(m: LowPolyMesh, rng: SeededRng, r: float, band: String, cleared: bool) -> void:
	var shell := ORANGE if not cleared else DEAD_SHELL
	var trim := Parts.HULL_LIGHT_ROUND if not cleared else DEAD_BAND
	# A cleared colony's lamps are out: none built.
	var lamp: Surf = LAMP if not cleared else null
	var domes := 2 if band == "easy" else 3
	# Everything of the colony is sized by the radius, so it keeps its proportion on every planet; on
	# the smallest planets it spreads no further round the pole than on one of COLONY_SPREAD_LEAST.
	var scale := r / 0.65
	var turn := 360.0 * _unit(rng)
	var spread := COLONY_DEGREES * 0.6 / maxf(scale, COLONY_SPREAD_LEAST / 0.65)
	for k: int in domes:
		var at := _dir(spread * (0.75 + 0.25 * (k % 2)), turn + 360.0 * k / domes)
		_dome(m, at, r, 0.085 * scale, shell, trim, lamp, 2)
	if domes >= 3:
		_tower_at(m, Vector3.UP, r, 0.15 * scale, 0.05 * scale, trim, shell, lamp)
	else:
		_mast(m, Vector3.UP, r, 0.12 * scale, trim, lamp)
	# Sheds between the domes, a landing pad from the even band, and turrets by band: none on an easy
	# colony, one on an even, three on a hard one inside its defence ring.
	for k: int in 2:
		var at := _dir(spread * 1.5, turn + 180.0 / domes + 360.0 * k / domes)
		m.box_chamfered(Vector3(0.07, 0.045, 0.05) * scale, 0.012 * scale, at * (r - 0.006 * scale), trim, Parts.facing(at))
	if band != "easy":
		_pad(m, _dir(spread * 1.7, turn + 300.0), r, 0.05 * scale, lamp)
	var turrets := 0 if band == "easy" else (1 if band == "even" else 3)
	for k: int in turrets:
		var at := _dir(spread * 1.9, turn + 90.0 + 360.0 * k / turrets)
		_turret(m, at, r, 0.055 * scale, TURRET if not cleared else DEAD_BAND)
	if band == "hard":
		var ring_colat := deg_to_rad(spread * 2.5)
		m.ring(r * sin(ring_colat) - 0.02 * scale, r * sin(ring_colat) + 0.015 * scale, 0.03 * scale, 14,
			Vector3(0, r * cos(ring_colat) - 0.015 * scale, 0), DEFENCE_RING if not cleared else DEAD_BAND)
	if cleared:
		var scorch := deg_to_rad(spread * 2.2)
		m.dome(r * sin(scorch), r * (1.0 - cos(scorch)) + 0.004, 10, 2, Vector3(0, r * cos(scorch), 0), SCORCH)
		# Smoke over it: two still plumes of comic puffs, each puff drifting further to one side as it
		# rises, short enough to stay within COLONY_REACH (Parts.puffs climbs a fixed 0.7 world units,
		# more than a small planet's whole radius).
		for k: int in 2:
			var at := _dir(spread * 0.8, turn + 180.0 * k)
			var side := at.cross(Vector3.FORWARD).normalized() if absf(at.z) < 0.99 else Vector3.RIGHT
			for p: int in 3 - k:
				var start := m.vertex_count()
				var centre := at * (r * (1.07 + 0.08 * p)) + side * (0.07 * p * r)
				m.orb((0.07 + 0.012 * p) * r, 6, 3, centre, SMOKE)
				m.round_normals(start, centre)


# --- Shared shapes ----------------------------------------------------------------------------

## A geodesic shell of `radius` about the origin, `frequency` cuts to an edge: every face painted
## `paint.call(its middle's direction)` and every corner pushed out by `bump.call(its direction)`
## times the radius; shaded smooth when `smooth`.
static func _shell(m: LowPolyMesh, radius: float, frequency: int, smooth: bool, paint: Callable, bump: Callable) -> void:
	_shell_at(m, Vector3.ZERO, radius, frequency, smooth, paint, bump)


static func _shell_at(m: LowPolyMesh, centre: Vector3, radius: float, frequency: int, smooth: bool, paint: Callable,
		bump: Callable) -> void:
	var points: PackedVector3Array = _shells[frequency]
	var faces: PackedInt32Array = _faces[frequency]
	var placed := PackedVector3Array()
	placed.resize(points.size())
	for i: int in points.size():
		placed[i] = centre + points[i] * radius * (1.0 + float(bump.call(points[i])))
	var start := m.vertex_count()
	for f: int in faces.size() / 3:
		var a := faces[f * 3]
		var b := faces[f * 3 + 1]
		var c := faces[f * 3 + 2]
		var surface: Surf = paint.call((points[a] + points[b] + points[c]).normalized())
		if surface != null:
			m.triangle(placed[a], placed[b], placed[c], surface)
	if smooth:
		m.round_normals(start, centre)


## The unit sphere's geodesic shell: each of the icosahedron's twenty faces cut into `frequency`
## squared triangles, their corners pushed onto the sphere, three corners a face, counter-clockwise
## seen from outside.
static func _geodesic(frequency: int) -> PackedVector3Array:
	var t := (1.0 + sqrt(5.0)) * 0.5
	var v: Array[Vector3] = [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var faces: Array[Vector3i] = [
		Vector3i(0, 11, 5), Vector3i(0, 5, 1), Vector3i(0, 1, 7), Vector3i(0, 7, 10), Vector3i(0, 10, 11),
		Vector3i(1, 5, 9), Vector3i(5, 11, 4), Vector3i(11, 10, 2), Vector3i(10, 7, 6), Vector3i(7, 1, 8),
		Vector3i(3, 9, 4), Vector3i(3, 4, 2), Vector3i(3, 2, 6), Vector3i(3, 6, 8), Vector3i(3, 8, 9),
		Vector3i(4, 9, 5), Vector3i(2, 4, 11), Vector3i(6, 2, 10), Vector3i(8, 6, 7), Vector3i(9, 8, 1),
	]
	var out := PackedVector3Array()
	var n := float(frequency)
	for face: Vector3i in faces:
		var a := v[face.x]
		var b := v[face.y]
		var c := v[face.z]
		for i: int in frequency:
			for j: int in frequency - i:
				var p0 := (a + (b - a) * (i / n) + (c - a) * (j / n)).normalized()
				var p1 := (a + (b - a) * ((i + 1) / n) + (c - a) * (j / n)).normalized()
				var p2 := (a + (b - a) * (i / n) + (c - a) * ((j + 1) / n)).normalized()
				_outward(out, p0, p1, p2)
				if i + j < frequency - 1:
					var p3 := (a + (b - a) * ((i + 1) / n) + (c - a) * ((j + 1) / n)).normalized()
					_outward(out, p1, p3, p2)
	return out


## Appends the triangle `a`, `b`, `c` wound counter-clockwise seen from outside the origin.
static func _outward(out: PackedVector3Array, a: Vector3, b: Vector3, c: Vector3) -> void:
	if (b - a).cross(c - a).dot(a + b + c) < 0.0:
		out.append_array([a, c, b])
	else:
		out.append_array([a, b, c])


## No relief: a shell's bump everywhere 0.
static func _level(_d: Vector3) -> float:
	return 0.0


## The unit direction `colat` degrees from the north pole, `lon` degrees round it (from +X towards +Z).
static func _dir(colat: float, lon: float) -> Vector3:
	var down := deg_to_rad(colat)
	var east := deg_to_rad(lon)
	return Vector3(sin(down) * cos(east), cos(down), sin(down) * sin(east))


## A random share, 0 to 1, from `rng`, in 1/65535 steps.
static func _unit(rng: SeededRng) -> float:
	return rng.range_int(0, 65535) / 65535.0


## `count` round features on the sphere from `rng`: (direction, angular radius in radians), radii
## from `least` to `most`, wholly between `clear` and `limit` degrees from the north pole (a camera
## looking down sees a band to about 70 degrees all round, so a feature there is always in view as the
## planet turns), their middles at least `apart` radians plus both radii from each other where a few
## tries allow.
static func _spots(rng: SeededRng, count: int, least: float, most: float, clear: float, limit: float,
		apart: float) -> Array[Vector4]:
	var spots: Array[Vector4] = []
	var tries := 0
	while spots.size() < count and tries < count * 16:
		tries += 1
		var size := lerpf(least, most, _unit(rng))
		var high := cos(deg_to_rad(clear) + size)
		var low := cos(minf(deg_to_rad(limit) - size, PI))
		var z := lerpf(low, high, _unit(rng))
		var east := TAU * _unit(rng)
		var d := Vector3(sqrt(1.0 - z * z) * cos(east), z, sqrt(1.0 - z * z) * sin(east))
		var crowded := false
		for other: Vector4 in spots:
			if acos(clampf(d.dot(Vector3(other.x, other.y, other.z)), -1.0, 1.0)) < apart * 0.5 + size + other.w:
				crowded = true
				break
		if not crowded:
			spots.append(Vector4(d.x, d.y, d.z, size))
	return spots


## How far `d` lies from the middle of `spot`, as a share of its angular radius: under 1 inside it.
static func _share(d: Vector3, spot: Vector4) -> float:
	return acos(clampf(d.dot(Vector3(spot.x, spot.y, spot.z)), -1.0, 1.0)) / spot.w


## 0 on the level plateau round the north pole, rising to 1 from PLATEAU_DEGREES out: relief fades
## out under the colony.
static func _off_plateau(d: Vector3) -> float:
	var colat := rad_to_deg(acos(clampf(d.y, -1.0, 1.0)))
	return smoothstep(PLATEAU_DEGREES - 8.0, PLATEAU_DEGREES + 4.0, colat)


## The colony's surfaces at `tier`: [dome, band, lamp]. Base: the player's orange domes on cream
## drums; Gold: orange on gold; Chrome: chrome domes on cyan strips; Obsidian: chrome domes on violet
## veins, so the colony stays bright on the violet ground; Crown: gold domes on filigree.
static func _tier_surfaces(tier: int) -> Array[Surf]:
	var surfaces: Array[Surf] = [Parts.GOLD_ROUND, Parts.FILIGREE, GOLD_LAMP]
	match tier:
		Parts.Tier.BASE:
			surfaces = [ORANGE, Parts.HULL_LIGHT_ROUND, LAMP]
		Parts.Tier.GOLD:
			surfaces = [ORANGE, Parts.GOLD_ROUND, GOLD_LAMP]
		Parts.Tier.CHROME:
			surfaces = [Parts.CHROME_ROUND, Parts.CYAN_STRIP, LAMP]
		Parts.Tier.OBSIDIAN:
			surfaces = [Parts.CHROME_ROUND, Parts.VEINS, GOLD_LAMP]
	return surfaces


## The orbital ring's light band at `tier`, from Chrome: cyan strips, the bright violet of the
## antimatter cores, then gold.
static func _ring_trim(tier: int) -> Surf:
	match tier:
		Parts.Tier.CHROME:
			return Parts.CYAN_STRIP
		Parts.Tier.OBSIDIAN:
			return BRIGHT_CORE
	return BEACON_GOLD


## The orbital ring's surface at `tier`: gold, chrome (at Obsidian too, so the ring stays bright on
## the violet planet, its band of light violet), then gold filigree.
static func _ring_surface(tier: int) -> Surf:
	match tier:
		Parts.Tier.GOLD:
			return Parts.GOLD_ROUND
		Parts.Tier.CHROME:
			return Parts.CHROME_ROUND
		Parts.Tier.OBSIDIAN:
			return Parts.CHROME_ROUND
	return Parts.FILIGREE


## A dome on the surface of a sphere of `radius` at direction `d`, `size` across its radius: a short
## drum in `band`, a dome of `shell` in `rings` bands over it and a lamp on its crown (none when
## `lamp` is null).
static func _dome(m: LowPolyMesh, d: Vector3, radius: float, size: float, shell: Surf, band: Surf, lamp: Surf,
		rings: int = 3) -> void:
	var rot := Parts.facing(d)
	var foot := d * (radius - size * 0.12)
	m.prism(size, size, size * 0.4, 10, foot, band, rot)
	m.dome(size * 0.94, size * 0.78, 10, rings, foot + d * size * 0.4, shell, rot)
	if lamp != null:
		m.orb(size * 0.15, 6, 2, foot + d * (size * 0.4 + size * 0.8), lamp, rot)


## A landing pad on a sphere of `radius` at `d`, `size` across its radius: a concrete disc in a
## hazard ring, a lamp at its edge.
static func _pad(m: LowPolyMesh, d: Vector3, radius: float, size: float, lamp: Surf) -> void:
	var rot := Parts.facing(d)
	var foot := d * (radius - size * 0.05)
	m.prism(size, size, size * 0.19, 10, foot, PAD, rot)
	m.ring(size * 0.6, size * 0.8, size * 0.24, 8, foot, PAD_RING, rot)
	if lamp != null:
		m.box(Vector3(0.3, 0.35, 0.3) * size, foot + LowPolyMesh.turn(Vector3(size * 0.92, 0.0, 0), rot), lamp, rot)


## A mast on a sphere of `radius` at `d`, `height` tall, in `band`, with a lamp on its top.
static func _mast(m: LowPolyMesh, d: Vector3, radius: float, height: float, band: Surf, lamp: Surf) -> void:
	var rot := Parts.facing(d)
	var foot := d * (radius - height * 0.025)
	m.prism(height * 0.1, height * 0.07, height, 8, foot, band, rot)
	m.orb(height * 0.14, 6, 3, foot + d * height * 1.075, lamp if lamp != null else band, rot)


## The home colony's Command Center at the pole: a tapered tower `height` tall with a glass dome
## and its gold ring, a spire over it when `spire`, and at Crown the violet core in a crown.
static func _tower(m: LowPolyMesh, height: float, shell: Surf, band: Surf, lamp: Surf, spire: bool, tier: int) -> void:
	_tower_at(m, Vector3.UP, 1.0, height, 0.085, band, shell, lamp)
	var top := 1.0 + height + 0.085 * 0.7
	if tier >= Parts.Tier.CROWN:
		m.orb(0.06, 10, 4, Vector3(0, top + 0.06, 0), Parts.CORE_GLOW)
		for k: int in 4:
			m.cone(0.022, 0.08, 6, Parts.around(0.075, 90.0 * k + 45.0, top + 0.03), Parts.GOLD_ROUND)
	elif spire:
		m.lathe(PackedVector2Array([Vector2(0.035, 0), Vector2(0.014, 0.2), Vector2(0, 0.23)]), 8,
			Vector3(0, top - 0.02, 0), Parts.GOLD_ROUND)


## A tower on a sphere of `radius` at `d`: a tapered drum `height` tall and `width` across its
## radius in `band`, a dome of `shell` on it, the Command Center's gold ring round the dome and a
## lamp on top.
static func _tower_at(m: LowPolyMesh, d: Vector3, radius: float, height: float, width: float, shell: Surf, band: Surf,
		lamp: Surf) -> void:
	var rot := Parts.facing(d)
	var foot := d * (radius - 0.01)
	m.prism(width, width * 0.8, height, 10, foot, band, rot)
	m.dome(width * 0.85, width * 0.7, 10, 3, foot + d * height, shell, rot)
	m.ring(width * 0.82, width * 1.08, width * 0.2, 8, foot + d * (height + width * 0.02), Parts.GOLD_ROUND, rot)
	if lamp != null:
		m.orb(width * 0.2, 6, 2, foot + d * (height + width * 0.75), lamp, rot)


## A small turret on a sphere of `radius` at `d`: a drum with a barrel, `size` across its radius.
static func _turret(m: LowPolyMesh, d: Vector3, radius: float, size: float, surface: Surf) -> void:
	var rot := Parts.facing(d)
	var foot := d * (radius - 0.006)
	m.prism(size, size * 0.8, size * 0.8, 8, foot, surface, rot)
	var side := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.99 else Vector3.RIGHT
	Parts.pipe(m, foot + d * size * 0.6, foot + d * size * 1.3 + side * size * 1.1, size * 0.22, Parts.GUNMETAL, 6)


## A cluster of `count` shards on a sphere of `radius` at `d`, from `least` to `most` tall, leaning
## out a little, on `surface`.
static func _shards(m: LowPolyMesh, d: Vector3, radius: float, count: int, least: float, most: float, surface: Surf,
		rng: SeededRng) -> void:
	var east := d.cross(Vector3.UP).normalized() if absf(d.y) < 0.99 else Vector3.RIGHT
	var north := east.cross(d).normalized()
	for k: int in count:
		var angle := TAU * (k / float(count) + 0.2 * _unit(rng))
		var offset := (east * cos(angle) + north * sin(angle)) * most * 0.35 * (0.4 + 0.6 * float(k > 0))
		var up := (d + offset.normalized() * 0.3 * float(k > 0)).normalized()
		var height := lerpf(least, most, _unit(rng)) * (1.0 if k == 0 else 0.75)
		var width := height * 0.28
		var foot := (d * radius + offset).normalized() * (radius - width * 0.4)
		m.lathe(PackedVector2Array([Vector2(width, 0), Vector2(width, height * 0.72), Vector2(0, height)]), 6, foot,
			surface, Parts.facing(up))


## A flat band of a ring about the origin, square to `normal`, from `inner` to `outer`, `thickness`
## thick, closed above and below so it reads from either side; swept from `from_deg` to `to_deg`.
static func _band(m: LowPolyMesh, normal: Vector3, inner: float, outer: float, thickness: float, surface: Surf,
		sides: int, from_deg: float = 0.0, to_deg: float = 360.0) -> void:
	m.tube(inner, outer, thickness, sides, -normal * thickness * 0.5, surface, Parts.facing(normal), from_deg, to_deg)


## The point `distance` from the origin on the circle square to `axis`, `degrees` round it.
static func _on_ring(axis: Vector3, distance: float, degrees: float) -> Vector3:
	return Basis.from_euler(Vector3(deg_to_rad(Parts.facing(axis).x), deg_to_rad(Parts.facing(axis).y), 0.0)) \
		* Parts.around(distance, degrees, 0.0)


## A satellite at `at`, its panels square to the orbit's `axis`: a chamfered body in the tier's hull,
## two solar wings and a lamp.
static func _satellite(m: LowPolyMesh, at: Vector3, axis: Vector3, tier: int) -> void:
	var hull := Parts.CHROME if tier < Parts.Tier.CROWN else Parts.GOLD_TRIM
	var rot := Parts.facing(axis)
	var along := axis.cross(at).normalized()
	m.box_chamfered(Vector3(0.09, 0.08, 0.09), 0.02, at - axis * 0.04, hull, rot)
	for side: float in [-1.0, 1.0]:
		m.box(Vector3(0.1, 0.14, 0.014), at + along * side * 0.05, SOLAR, Parts.facing(along * side))
	m.box(Vector3(0.03, 0.03, 0.03), at + axis * 0.035, LAMP, rot)


## The orbital cannon on the home ring (square to `normal`, `distance` out) at `degrees` round it:
## a gun house and a long barrel pointing out from the planet, in the tier's paint.
static func _cannon(m: LowPolyMesh, normal: Vector3, distance: float, degrees: float, tier: int) -> void:
	var at := _on_ring(normal, distance, degrees)
	var out := at.normalized()
	var house := Parts.OBSIDIAN_ROUND if tier < Parts.Tier.CROWN else Parts.GOLD_ROUND
	m.prism(0.075, 0.06, 0.1, 12, at - normal * 0.05, house, Parts.facing(normal))
	Parts.pipe(m, at + normal * 0.03, at + normal * 0.03 + out * 0.15, 0.022, Parts.GOLD_ROUND, 10)
	m.orb(0.03, 8, 3, at + normal * 0.06, Parts.CORE_GLOW)


## A sum of a few plane waves over the sphere, from SeededRng: a smooth field from -1 to 1 for
## patches, bands' wavering, cracks and relief, the same at the same point every time.
class Waves:
	var dirs := PackedVector3Array()
	var freqs := PackedFloat32Array()
	var phases := PackedFloat32Array()

	static func of(rng: SeededRng, count: int, low: float, high: float) -> Waves:
		var waves := Waves.new()
		for k: int in count:
			var z := rng.range_int(0, 65535) / 65535.0 * 2.0 - 1.0
			var east := TAU * rng.range_int(0, 65535) / 65535.0
			waves.dirs.append(Vector3(sqrt(1.0 - z * z) * cos(east), z, sqrt(1.0 - z * z) * sin(east)))
			waves.freqs.append(lerpf(low, high, rng.range_int(0, 65535) / 65535.0))
			waves.phases.append(TAU * rng.range_int(0, 65535) / 65535.0)
		return waves

	## The field at the unit direction `d`.
	func at(d: Vector3) -> float:
		var sum := 0.0
		for k: int in dirs.size():
			sum += sin(d.dot(dirs[k]) * freqs[k] + phases[k])
		return sum / sqrt(float(dirs.size()))
