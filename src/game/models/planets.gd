extends RefCounted
## Models of the planets of the system screen (docs/reference/art-style.md, **Planets**): the home
## planet, whose colony grows with the Command Center, and the target planets' six archetypes, their
## rival colonies, moons and rings. PlanetModels turns what these build into nodes.
##
## A planet is a geodesic shell: an icosahedron whose faces are cut into `frequency` squared
## triangles and pushed out onto the sphere, each face painted on its own from the archetype's
## palette by the features placed on it (bands, patches, craters, caps, cracks, seas), so its colours
## meet along facet edges, the geometric comic look; a rocky one's corners are pushed in and out a
## little, the same for every face that shares one. What stands on it (the colony, crater rims,
## spires, shards, cones) is built of LowPolyMesh parts turned onto the surface's normal, and every
## part of it turns with the shell about +Y, slowly, in the vertex shader (Surf.MOVE): the colony
## stands round the north pole, so it turns in place and stays in view of a camera looking down.
## Rings drift about their own axis and moons orbit about theirs, likewise in the shaders.
##
## Builders read only their arguments: every random choice comes from SeededRng on the seed, so the
## same arguments always give the same planet. They make no node and no resource but Surfs, so they
## may run on a worker thread.

## A target planet's archetype, picked by its seed.
enum Archetype { ROCK, GIANT, ICE, MOLTEN, RINGED, CRYSTAL }
const ARCHETYPE_NAMES: Array[String] = ["rock", "giant", "ice", "molten", "ringed", "crystal"]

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


## The geodesic shells' frequencies built when the script loads, so a builder on a worker thread
## only reads them.
const FREQUENCIES: Array[int] = [2, 3, 4, 5, 6]
## Seconds a planet takes to turn once; a ring's drift and the moons' and satellites' orbits, each
## dividing the animation clock's hour (Motion.WRAP_SECONDS), so no turn jumps when it wraps.
const SPIN_SECONDS := 120.0
const RING_SECONDS := 90.0
const ORBIT_SECONDS: Array[float] = [24.0, 30.0, 36.0, 40.0, 45.0]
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
## as a share of its radius (its ring, its moons' orbits, its colony's smoke), the home planet's in
## world units at radius 1 (its ring, its satellites, the halo). PlanetModels exports both.
const TARGET_REACH := 1.35
## The most body triangles a target may have, everything on it counted (moons are added only while
## there is room).
const TARGET_TRIANGLES := 1800
## The most body triangles the home planet may have, at its fullest.
const HOME_TRIANGLES := 3000
const HOME_REACH := 1.6
## The home planet's orbital ring (its inner and outer edge and its modules' circle) and its
## satellites' orbit, within HOME_REACH with everything on them.
const RING_INNER := 1.32
const RING_OUTER := 1.44
const RING_MIDDLE := 1.38
const SATELLITE_ORBIT := 1.53
## The orbital ring's station modules, degrees round it: unevenly apart, so its drift shows.
const MODULES: Array[float] = [0.0, 70.0, 150.0, 215.0, 290.0]
## The hue distance (0 to 0.5) a target's body palette keeps from its accent, so the accent stands
## out. No palette is violet, so no target is taken for the home planet.
const ACCENT_HUE_GAP := 0.08

## The unit icosahedron's shells by frequency: their corners, and three indices into them a face,
## counter-clockwise seen from outside.
static var _shells: Dictionary[int, PackedVector3Array] = {}
static var _faces: Dictionary[int, PackedInt32Array] = {}

## Every target archetype's palettes: [base, light, dark], none of them violet.
static var PALETTES: Array = [
	# ROCK: ochre, rust, sage, rose sand.
	[[Color("d9a45e"), Color("f0ca8a"), Color("a8703c")], [Color("cc6e45"), Color("eb9a6c"), Color("94492f")],
		[Color("7fb5a0"), Color("abd8c4"), Color("4f857a")], [Color("d99089"), Color("f2b8a9"), Color("a8625f")]],
	# GIANT: cream and orange, mint and teal, peach and coral, butter and tangerine.
	[[Color("f2d9a8"), Color("fff0cc"), Color("d98a4e")], [Color("bdebd5"), Color("e4fff2"), Color("4fae99")],
		[Color("ffcfb3"), Color("fff0e0"), Color("e0736b")], [Color("f7e08a"), Color("fff5c8"), Color("f0943c")]],
	# ICE: white and cyan, mint ice, pale sky.
	[[Color("e4f4fb"), Color("ffffff"), Color("8fc4dd")], [Color("dcf7ec"), Color("ffffff"), Color("7cc2ae")],
		[Color("dfe9fb"), Color("ffffff"), Color("8ea7d6")]],
	# MOLTEN: maroon crust, ember brown, rust red.
	[[Color("8c3d3a"), Color("b85e4a"), Color("5c2630")], [Color("7a4a32"), Color("a86d48"), Color("4d2a22")],
		[Color("9e4a2e"), Color("c97046"), Color("612a22")]],
	# RINGED: peach, mint, butter, coral, sky.
	[[Color("f6c8a0"), Color("ffe6cc"), Color("d99a6c")], [Color("a8e6cf"), Color("d4fff0"), Color("6fb89c")],
		[Color("f7e3a1"), Color("fff6d4"), Color("ccb066")], [Color("f4a3a3"), Color("ffd0c8"), Color("c86e78")],
		[Color("a8d8f0"), Color("d8f0ff"), Color("6fa4c8")]],
	# CRYSTAL: deep teal, sand gold, rust.
	[[Color("3f9e8f"), Color("66c2b0"), Color("27665f")], [Color("c9a54e"), Color("e6c779"), Color("8f7030")],
		[Color("b0573a"), Color("d6805c"), Color("73332a")]],
]

## The colonies' surfaces: the lamps, the player's orange, a cleared colony's dark hull, gunmetal,
## scorched ground, a hard colony's defence ring and turrets, the landing pads and
## the satellites' wings. A target's colony is drawn on the rival material, which turns its orange
## teal and its gold verdigris.
static var LAMP := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.UNLIT | Surf.BLINK, true)
static var GOLD_LAMP := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.CORE_GOLD, 1.0, Surf.UNLIT | Surf.BLINK, true)
static var ORANGE := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.ARMY, 1.0, Surf.LIT, true)
static var DEAD_SHELL := Surf.make(MaterialKit.Layer.HULL, MaterialKit.HULL_DARK, 1.0, Surf.LIT, true)
static var DEAD_BAND := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.GUNMETAL, 1.0, Surf.LIT, true)
## A molten world's lava, a hot orange whatever its loot.
static var LAVA := Surf.make(MaterialKit.Layer.GLOW, Color("ff7a2e"), 1.0, Surf.UNLIT | Surf.PULSE, true)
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
	var rng := SeededRng.new(HOME_SEED)
	var land := Waves.of(rng, 5, 1.6, 3.6)
	var craters: Array[Vector4] = _spots(rng, 7, 0.2, 0.36, PLATEAU_DEGREES + 4.0, 150.0, 0.4)
	var mesas: Array[Vector4] = _spots(rng, 3, 0.16, 0.22, PLATEAU_DEGREES + 8.0, 150.0, 0.5)
	m.set_motion(Vector3.ZERO, _spin)
	m.ink = style.ink
	var paint := func(d: Vector3) -> Surf:
		var colat := rad_to_deg(acos(clampf(d.y, -1.0, 1.0)))
		if colat < PLATEAU_DEGREES - 6.0:
			return HOME_DUST
		for c: Vector4 in craters:
			var share := _share(d, c)
			if share < 0.72:
				return HOME_DARK
			if share < 1.0:
				return HOME_LIGHT
		for s: Vector4 in mesas:
			var share := _share(d, s)
			if share < 0.6:
				return HOME_ROCK_LIT
			if share < 1.0:
				return HOME_ROCK
		var w := land.at(d)
		if w > 0.42:
			return HOME_FIELD_LIGHT
		if w < -0.42:
			return HOME_FIELD_DARK
		return HOME_DUST
	var bump := func(d: Vector3) -> float:
		var lift := 0.0
		for c: Vector4 in craters:
			lift -= 0.035 * (1.0 - smoothstep(0.55, 0.95, _share(d, c)))
		for s: Vector4 in mesas:
			lift += 0.05 * (1.0 - smoothstep(0.75, 1.0, _share(d, s)))
		return lift * _off_plateau(d)
	_shell(m, 1.0, style.home_frequency, style.smooth, paint, bump)
	# The base's outcrops: a cluster of shards of each resource out on the plains.
	for k: int in OUTCROPS.size():
		_shards(m, _dir(44.0 + 8.0 * k, 35.0 + 120.0 * k), 1.0, 2, 0.07, 0.13, OUTCROPS[k], rng)
	m.ink = style.colony_ink
	_home_colony(built, cc, tier)
	m.set_motion(Vector3.ZERO, null)
	m.ink = style.ink
	_home_orbit(built, cc, tier)
	m.ink = 1.0
	assert(m.triangle_count() <= HOME_TRIANGLES, "the home planet is over %d triangles" % HOME_TRIANGLES)
	return built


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
	# [colat, lon, size, the level it comes at] of each dome.
	var domes: Array[Vector4] = [
		Vector4(12.0, 215.0, 0.15, 1), Vector4(13.0, 75.0, 0.13, 2), Vector4(15.0, 320.0, 0.12, 3),
		Vector4(25.0, 150.0, 0.12, 7), Vector4(27.0, 15.0, 0.11, 7),
	]
	for dome: Vector4 in domes:
		if cc >= int(dome.w):
			_dome(m, _dir(dome.x, dome.y), 1.0, dome.z, shell, band, lamp)
	var pad_at := _dir(24.0, 255.0)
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
	var normal := Vector3(0.28, 1.0, 0.12).normalized()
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
		var crown := Vector3(-0.55, 1.0, -0.3).normalized()
		m.set_motion(Vector3.ZERO, Motion.spin(crown, -TAU / RING_SECONDS))
		_band(m, crown, 1.18, 1.24, 0.045, Parts.FILIGREE, 14)
		for k: int in 3:
			var at := _on_ring(crown, 1.21, Parts.SPIN_MARKS[k])
			m.box(Vector3(0.06, 0.05, 0.06), at - crown * 0.025, BRIGHT_CORE, Parts.facing(crown))
	var satellites := 0
	if cc >= 3:
		satellites = 1
	if tier >= Parts.Tier.CHROME:
		satellites = 2
	if tier >= Parts.Tier.CROWN:
		satellites = 3
	var orbits: Array[Vector3] = [Vector3(0.5, 1.0, -0.2), Vector3(-0.3, 1.0, 0.6), Vector3(0.1, 1.0, 0.9)]
	for k: int in satellites:
		var axis := orbits[k].normalized()
		m.set_motion(Vector3.ZERO, Motion.spin(axis, TAU / ORBIT_SECONDS[k + 1] * (1.0 if k % 2 == 0 else -1.0)))
		_satellite(m, _on_ring(axis, SATELLITE_ORBIT, 40.0 + 120.0 * k), axis, tier)
	m.set_motion(Vector3.ZERO, null)


# --- Target planets ---------------------------------------------------------------------------

## A target planet of `radius` from `seed`: its archetype, palette and features, its accent the
## colour `accent` (its dominant loot's), its colony fortified by `band` and dark and smoking when
## `cleared`, drawn in `style`.
static func build_target(seed: int, radius: float, accent: Color, band: String, cleared: bool,
		style: Style) -> Built:
	var built := Built.new()
	var rng := SeededRng.new(seed)
	var archetype: int = rng.range_int(0, Archetype.size() - 1)
	var palette := _palette(archetype, rng, accent)
	var m := built.world
	m.set_motion(Vector3.ZERO, _spin)
	m.ink = style.ink
	match archetype:
		Archetype.ROCK:
			_rock(m, rng, radius, palette, accent, style)
		Archetype.GIANT:
			_giant(m, rng, radius, palette, accent, style)
		Archetype.ICE:
			_ice(m, rng, radius, palette, accent, style)
		Archetype.MOLTEN:
			_molten(m, rng, radius, palette, accent, style)
		Archetype.RINGED:
			_ringed(m, rng, radius, palette, accent, style)
		_:
			_crystal(m, rng, radius, palette, accent, style)
	m.set_motion(Vector3.ZERO, null)
	built.colony = LowPolyMesh.new()
	built.colony.set_motion(Vector3.ZERO, _spin)
	built.colony.ink = style.colony_ink
	_rival_colony(built.colony, rng, radius, band, cleared)
	built.colony.set_motion(Vector3.ZERO, null)
	# The planet and its colony must fit the budget by themselves; moonlets only fill what is left.
	assert(built.world.triangle_count() + built.colony.triangle_count() <= TARGET_TRIANGLES,
		"a target planet and its colony are over %d triangles" % TARGET_TRIANGLES)
	_moons(built, rng, radius, archetype, palette, style)
	return built


## The archetype a seed gives: what build_target draws for it.
static func archetype_of(seed: int) -> int:
	return SeededRng.new(seed).range_int(0, Archetype.size() - 1)


## A cratered rock: patched in its palette's three tones, its corners pushed in and out, four or five
## craters, each a raised rim round a pool glowing in the accent, and two or three small dry ones.
static func _rock(m: LowPolyMesh, rng: SeededRng, r: float, palette: Array[Surf], accent: Color, style: Style) -> void:
	var land := Waves.of(rng, 4, 1.8, 4.0)
	var paint := func(d: Vector3) -> Surf:
		var w := land.at(d)
		return palette[1] if w > 0.35 else (palette[2] if w < -0.35 else palette[0])
	var bump := func(d: Vector3) -> float: return 0.045 * land.at(d) * _off_plateau(d)
	_shell(m, r, style.target_frequency, style.smooth, paint, bump)
	var pool := Surf.make(MaterialKit.Layer.GLOW, accent, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var craters := _spots(rng, rng.range_int(4, 5), 0.22, 0.32, FEATURE_CLEAR, FEATURE_LIMIT, 0.3)
	for k: int in craters.size():
		var c := craters[k]
		var at := Vector3(c.x, c.y, c.z)
		# The rim stands on the chord across the crater, high enough to rise past the surface at its
		# middle; the pool lies just over that surface, inside the rim.
		var size := r * sin(c.w)
		var middle := r * (1.0 + 0.045 * land.at(at))
		var foot := middle * cos(c.w) - 0.01 * r
		var rot := Parts.facing(at)
		m.ring(size * 0.7, size, middle - foot + 0.04 * r, 8, at * foot, palette[1], rot)
		m.disc(size * 0.72, 8, at * (middle + 0.012 * r), pool.phased(k * 0.27), rot)
	# Small dry craters between them: a rim in the dark tone, no pool.
	for c: Vector4 in _spots(rng, rng.range_int(2, 3), 0.09, 0.13, FEATURE_CLEAR, FEATURE_LIMIT + 6.0, 0.15):
		var at := Vector3(c.x, c.y, c.z)
		var middle := r * (1.0 + 0.045 * land.at(at))
		var foot := middle * cos(c.w) - 0.01 * r
		m.ring(r * sin(c.w) * 0.68, r * sin(c.w), middle - foot + 0.025 * r, 8, at * foot, palette[2], Parts.facing(at))


## A banded giant: bands of its palette round it, wavering, and three storms in the accent, a great
## one and two smaller, ringed in its tones. No relief.
static func _giant(m: LowPolyMesh, rng: SeededRng, r: float, palette: Array[Surf], accent: Color, style: Style) -> void:
	var waver := Waves.of(rng, 3, 2.0, 4.0)
	var count := rng.range_int(7, 9)
	var order: Array[int] = [0, 1, 0, 2, 1, 0, 2, 1]
	var shift := rng.range_int(0, 2)
	var paint := func(d: Vector3) -> Surf:
		var k := clampi(int((d.y + 0.12 * waver.at(d) + 1.0) * 0.5 * count), 0, count - 1)
		return palette[order[(k + shift) % order.size()]]
	_shell(m, r, style.target_frequency, style.smooth, paint, _level)
	var lon := TAU * _unit(rng)
	_storm(m, _dir(48.0, rad_to_deg(lon)), r, 0.34, palette[2], accent)
	_storm(m, _dir(62.0, rad_to_deg(lon) + 150.0), r, 0.2, palette[2], accent)
	_storm(m, _dir(40.0, rad_to_deg(lon) + 245.0), r, 0.13, palette[1], accent)


## An ice world: polar caps and plains cracked in its dark tone, glossy, and clusters of ice shards
## in the accent.
static func _ice(m: LowPolyMesh, rng: SeededRng, r: float, palette: Array[Surf], accent: Color, style: Style) -> void:
	var cracks := Waves.of(rng, 3, 3.0, 6.0)
	var glossy: Array[Surf] = []
	for surface: Surf in palette:
		glossy.append(Surf.make(surface.layer, surface.tint, surface.uv_scale, Surf.GLOSSY))
	var paint := func(d: Vector3) -> Surf:
		if absf(d.y) > 0.78:
			return glossy[1]
		return glossy[2] if absf(cracks.at(d)) < 0.1 else glossy[0]
	var bump := func(d: Vector3) -> float: return 0.015 * cracks.at(d) * _off_plateau(d)
	_shell(m, r, style.target_frequency, style.smooth, paint, bump)
	var shard := Surf.make(MaterialKit.Layer.CRYSTAL, accent, 2.0, Surf.GLOSSY)
	for spot: Vector4 in _spots(rng, rng.range_int(5, 6), 0.08, 0.12, FEATURE_CLEAR, FEATURE_LIMIT, 0.35):
		_shards(m, Vector3(spot.x, spot.y, spot.z), r, rng.range_int(2, 3), 0.12 * r, 0.28 * r, shard, rng)


## A molten world: a dark crust cracked with lava and pooled in lava seas, the lava glowing a hot
## orange, three or four volcanoes, their calderas and the glowing plumes over them in the accent, and
## two magma lakes in the accent.
static func _molten(m: LowPolyMesh, rng: SeededRng, r: float, palette: Array[Surf], accent: Color, style: Style) -> void:
	var crust := Waves.of(rng, 4, 2.0, 5.0)
	var seas := Waves.of(rng, 3, 1.2, 2.4)
	var lava := LAVA
	var caldera := Surf.make(MaterialKit.Layer.GLOW, accent, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var plume := Surf.make(MaterialKit.Layer.GLOW, accent, 1.0, Surf.UNLIT | Surf.PULSE, true, true, 0.4)
	var paint := func(d: Vector3) -> Surf:
		if _off_plateau(d) > 0.5 and (seas.at(d) > 0.55 or absf(crust.at(d)) < 0.08):
			return lava
		return palette[1] if crust.at(d) > 0.5 else (palette[2] if crust.at(d) < -0.3 else palette[0])
	var bump := func(d: Vector3) -> float: return 0.03 * crust.at(d) * _off_plateau(d)
	_shell(m, r, style.target_frequency, style.smooth, paint, bump)
	for spot: Vector4 in _spots(rng, rng.range_int(3, 4), 0.19, 0.25, FEATURE_CLEAR, FEATURE_LIMIT, 0.3):
		var at := Vector3(spot.x, spot.y, spot.z)
		var size := r * spot.w
		var ground := r * (1.0 + 0.03 * crust.at(at)) - 0.02 * r
		var rot := Parts.facing(at)
		m.lathe(PackedVector2Array([Vector2(size, 0), Vector2(size * 0.5, size * 0.55), Vector2(size * 0.42, size * 0.55),
			Vector2(size * 0.42, size * 0.48), Vector2(0, size * 0.48)]), 8, at * ground, palette[2], rot)
		m.disc(size * 0.42, 8, at * (ground + size * 0.5), caldera, rot)
		m.orb(size * 0.24, 6, 3, at * (ground + size * 0.78), plume, rot)
	# Magma lakes on the lava seas, glowing in the accent in a dark rim, as the rock's pools.
	for c: Vector4 in _spots(rng, 2, 0.16, 0.2, FEATURE_CLEAR, FEATURE_LIMIT, 0.2):
		var at := Vector3(c.x, c.y, c.z)
		var middle := r * (1.0 + 0.03 * crust.at(at))
		var foot := middle * cos(c.w) - 0.01 * r
		var rot := Parts.facing(at)
		m.ring(r * sin(c.w) * 0.72, r * sin(c.w), middle - foot + 0.03 * r, 8, at * foot, palette[2], rot)
		m.disc(r * sin(c.w) * 0.74, 8, at * (middle + 0.012 * r), caldera, rot)


## A ringed world: a pastel body banded softly, a storm in the accent on it, and a natural ring of
## dust and ice round it, tilted by the seed, in two bands of the body's own tones with a gap between,
## drifting round: never in the accent, never segmented like the home planet's built ring.
static func _ringed(m: LowPolyMesh, rng: SeededRng, r: float, palette: Array[Surf], accent: Color, style: Style) -> void:
	var waver := Waves.of(rng, 2, 1.5, 3.0)
	var paint := func(d: Vector3) -> Surf:
		var y := d.y + 0.1 * waver.at(d)
		return palette[1] if y > 0.55 else (palette[2] if absf(y + 0.15) < 0.14 else palette[0])
	_shell(m, r, style.target_frequency, style.smooth, paint, _level)
	_storm(m, _dir(50.0, 360.0 * _unit(rng)), r, 0.3, palette[2], accent)
	var tilt := deg_to_rad(14.0 + 14.0 * _unit(rng))
	var turn := TAU * _unit(rng)
	var normal := Vector3(sin(tilt) * cos(turn), cos(tilt), sin(tilt) * sin(turn))
	var dust := Surf.make(MaterialKit.Layer.FLAT, palette[1].tint, 1.0, Surf.GLOSSY)
	var ice := Surf.make(MaterialKit.Layer.FLAT, palette[2].tint.lerp(palette[1].tint, 0.35), 1.0, Surf.GLOSSY)
	m.set_motion(Vector3.ZERO, Motion.spin(normal, TAU / RING_SECONDS))
	_band(m, normal, r * 1.12, r * 1.22, 0.02 * r, ice, 16)
	_band(m, normal, r * 1.25, r * (TARGET_REACH - 0.01), 0.016 * r, dust, 16)


## A crystal world: a rocky body veined in its dark tone and four or five clusters of three or four
## crystal spires in the accent.
static func _crystal(m: LowPolyMesh, rng: SeededRng, r: float, palette: Array[Surf], accent: Color, style: Style) -> void:
	var land := Waves.of(rng, 4, 2.0, 4.5)
	var vein := palette[2]
	var paint := func(d: Vector3) -> Surf:
		var w := land.at(d)
		if absf(w) < 0.07 and _off_plateau(d) > 0.5:
			return vein
		return palette[1] if w > 0.45 else (palette[2] if w < -0.4 else palette[0])
	var bump := func(d: Vector3) -> float: return 0.04 * land.at(d) * _off_plateau(d)
	_shell(m, r, style.target_frequency, style.smooth, paint, bump)
	var spire := Surf.make(MaterialKit.Layer.CRYSTAL, accent, 1.5, Surf.GLOSSY)
	for spot: Vector4 in _spots(rng, rng.range_int(4, 5), 0.08, 0.12, FEATURE_CLEAR, FEATURE_LIMIT, 0.4):
		_shards(m, Vector3(spot.x, spot.y, spot.z), r, rng.range_int(3, 4), 0.14 * r, 0.3 * r, spire, rng)


## A storm on a sphere of `radius` at `d`, `share` of the radius across: a glowing dome in the accent
## in a ring of `rim`.
static func _storm(m: LowPolyMesh, d: Vector3, radius: float, share: float, rim: Surf, accent: Color) -> void:
	var rot := Parts.facing(d)
	var size := radius * share
	var foot := radius * cos(share) - 0.01 * radius
	m.ring(size * 0.8, size, radius - foot + 0.03 * radius, 12, d * foot, rim, rot)
	m.dome(size * 0.82, 0.05 * radius, 12, 2, d * (radius - 0.005 * radius), Surf.make(MaterialKit.Layer.GLOW, accent, 1.0,
		Surf.UNLIT | Surf.PULSE, true), rot)


## Zero to two moonlets orbiting a target (none round a ringed world, whose ring is there), each a
## small shell in a tone of its palette on an orbit of its own near the equator, below the features'
## band, within TARGET_REACH of its radius.
static func _moons(built: Built, rng: SeededRng, r: float, archetype: int, palette: Array[Surf], style: Style) -> void:
	var count := rng.range_int(0, 2) if archetype != Archetype.RINGED else 0
	var m := built.world
	# As many as the triangle budget leaves room for.
	var room := TARGET_TRIANGLES - m.triangle_count() - built.colony.triangle_count()
	count = mini(count, room / (20 * style.moon_frequency * style.moon_frequency))
	m.ink = style.ink
	for k: int in count:
		var size := r * (0.075 + 0.02 * _unit(rng))
		var distance := r * (1.2 + 0.03 * k)
		var tilt := deg_to_rad(3.0 + 7.0 * _unit(rng))
		var turn := TAU * _unit(rng)
		var axis := Vector3(sin(tilt) * cos(turn), cos(tilt), sin(tilt) * sin(turn))
		var seconds := ORBIT_SECONDS[rng.range_int(0, ORBIT_SECONDS.size() - 1)]
		m.set_motion(Vector3.ZERO, Motion.spin(axis, TAU / seconds * (1.0 if k == 0 else -1.0)))
		var centre := _on_ring(axis, distance, 360.0 * _unit(rng))
		var tone: Surf = palette[1] if k == 0 else palette[2]
		var light := Surf.make(MaterialKit.Layer.FLAT, tone.tint.lerp(Color.WHITE, 0.35))
		var spots := Waves.of(rng, 2, 2.0, 3.0)
		var paint := func(d: Vector3) -> Surf: return tone if spots.at(d) > 0.3 else light
		_shell_at(m, centre, size, style.moon_frequency, style.smooth, paint, _level)
	m.set_motion(Vector3.ZERO, null)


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
	# Everything of the colony is sized by the radius, so it keeps its proportion on every planet.
	var scale := r / 0.65
	var turn := 360.0 * _unit(rng)
	var spread := COLONY_DEGREES * 0.6 / scale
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
		# rises, short enough to stay within TARGET_REACH (Parts.puffs climbs a fixed 0.7 world units,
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


## The palette for a target of `archetype`: one of its palettes from `rng`, passing over those whose
## base lies within ACCENT_HUE_GAP of the accent's hue (unless the accent is pale), as flat surfaces.
static func _palette(archetype: int, rng: SeededRng, accent: Color) -> Array[Surf]:
	var choices: Array = PALETTES[archetype]
	var pick := rng.range_int(0, choices.size() - 1)
	for k: int in choices.size():
		var row: Array = choices[(pick + k) % choices.size()]
		var base: Color = row[0]
		if accent.s < 0.25 or _hue_gap(base.h, accent.h) >= ACCENT_HUE_GAP or base.s < 0.2:
			pick = (pick + k) % choices.size()
			break
	var row: Array = choices[pick]
	var surfaces: Array[Surf] = []
	for tone: Color in row:
		surfaces.append(Surf.make(MaterialKit.Layer.FLAT, tone))
	return surfaces


## The distance between two hues (0 to 1) round the hue circle: 0 to 0.5.
static func _hue_gap(a: float, b: float) -> float:
	var gap := absf(a - b)
	return minf(gap, 1.0 - gap)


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
