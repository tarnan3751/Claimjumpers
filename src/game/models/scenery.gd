class_name SceneryModels
extends RefCounted
## The scenery that stands on a planet's land round a battlefield (docs/reference/art-style.md,
## **Scenery**): three or four props for each of the ten kinds of target planet (the bodies of
## models/planets.gd), each prop a different role so a kind's land has rhythm: a LANDMARK the eye
## finds first, a MID prop repeated, a SMALL one scattered, and where it suits a LOW one lying on the
## ground. The props are the planet's in shape as well as colour: sandstone arches and bones on a
## desert, sea stacks and coral by an ocean, buttressed trees and giant ferns in a jungle, tethered
## floating shards and vents on a giant, seracs on ice, basalt and glowing vents on a molten world,
## crystal arches and geodes on a crystal one, thrust-up ledges and floating chunks on a shattered
## one, giant caps and puffballs on a fungal one; a rock world keeps the home's family of boulders.
##
## build(prop, variant, colours, seed, scale) makes one: VARIANTS shapes a prop (the variant picks
## the build, the seed varies it), the same arguments always the same mesh (SeededRng, no clock). Its
## colours come from the planet's landscape palette by rule (colours_of, from GroundPalette),
## so two jungles of different planets are different jungles. A prop is one body on the kit's toon
## material, its colours in the vertex data (Surf tints, as the rocks'), and its ink outline,
## upright: only ever turned about +Y and scaled evenly, so a MultiMesh of it, or its arrays merged
## into one mesh, draws it as built. Its origin is on the ground at its middle, +Y up; every part
## standing on the ground reaches SINK below it, so it sits into uneven ground, and nothing reaches
## lower. A floating part (FLOATS) bobs in the vertex shader (Surf.BOB); nothing else moves.
##
## Building is array work and makes no resource but Surfs, so build() may run on any thread;
## Prop.body_mesh() and Prop.outline_mesh() make the meshes, on the main thread.

enum Role { LANDMARK, MID, SMALL, LOW }
const ROLE_NAMES: Array[String] = ["landmark", "mid", "small", "low"]
## The body triangles a prop of each role stays under (the outline repeats them and is not counted).
const BUDGETS: Array[int] = [350, 150, 60, 150]
## How many shapes each prop builds (build's `variant`, 0 to VARIANTS - 1).
const VARIANTS := 3
## How far below its origin a prop's grounded parts reach, world units at scale 1: nothing of it is
## lower.
const SINK := 0.12
## The kinds, as the planets name their bodies (PlanetModels.body_kind), and each kind's props:
## landmark, mid, small, then low where it has one.
const KINDS: Array[String] = ["rock", "desert", "ocean", "jungle", "giant", "ice", "molten", "crystal",
	"shattered", "fungal"]
const PROPS := {
	"rock": ["split_monolith", "boulder_pile", "pebbles", "rock_slab"],
	"desert": ["sand_arch", "hoodoo", "spiny_plant", "bone_ribs"],
	"ocean": ["sea_stack", "coral", "shell", "reeds"],
	"jungle": ["jungle_tree", "giant_fern", "bloom", "vine_stump"],
	"giant": ["tethered_shard", "vent_stack", "cloud_puff", "storm_rods"],
	"ice": ["ice_spire", "frozen_boulder", "ice_slab", "snow_drift"],
	"molten": ["basalt_columns", "vent_cone", "obsidian_shard", "lava_rope"],
	"crystal": ["crystal_arch", "crystal_cluster", "shard_field", "geode"],
	"shattered": ["broken_ledge", "leaning_fragment", "debris", "floating_chunk"],
	"fungal": ["cap_mushroom", "puffballs", "spore_stalks", "shelf_stump"],
}
## Each prop: its role; whether it may stand on a slope (its foot is narrow or rough enough that a
## tilt under it hides in SINK); whether it may stand in shallow liquid; the most its footprint
## reaches from its origin and the most it stands high, world units at scale 1, over every variant
## and seed (the scenery_gallery scenario checks both).
const INFO := {
	"split_monolith": [Role.LANDMARK, true, false, 2, 4.3],
	"boulder_pile": [Role.MID, true, false, 1.55, 1.2],
	"pebbles": [Role.SMALL, true, false, 0.7, 0.35],
	"rock_slab": [Role.LOW, false, false, 1.85, 0.6],
	"sand_arch": [Role.LANDMARK, false, false, 2.85, 4],
	"hoodoo": [Role.MID, true, false, 1.45, 3.2],
	"spiny_plant": [Role.SMALL, true, false, 0.8, 1.45],
	"bone_ribs": [Role.MID, false, false, 2.2, 2.1],
	"sea_stack": [Role.LANDMARK, false, true, 1.9, 4.3],
	"coral": [Role.MID, true, true, 1, 1.35],
	"shell": [Role.SMALL, true, true, 1.05, 0.5],
	"reeds": [Role.SMALL, true, true, 0.5, 1.95],
	"jungle_tree": [Role.LANDMARK, false, false, 2.65, 5.35],
	"giant_fern": [Role.MID, true, false, 1.6, 1.95],
	"bloom": [Role.SMALL, true, false, 0.65, 1.05],
	"vine_stump": [Role.MID, true, false, 1.5, 1.35],
	"tethered_shard": [Role.LANDMARK, true, false, 2.35, 4.85],
	"vent_stack": [Role.MID, true, false, 1.3, 2.7],
	"cloud_puff": [Role.SMALL, true, false, 0.9, 0.45],
	"storm_rods": [Role.MID, true, false, 0.8, 2.5],
	"ice_spire": [Role.LANDMARK, true, false, 2.9, 4.1],
	"frozen_boulder": [Role.MID, true, false, 1.7, 1.2],
	"ice_slab": [Role.SMALL, true, true, 0.85, 0.35],
	"snow_drift": [Role.LOW, true, false, 1.6, 0.65],
	"basalt_columns": [Role.LANDMARK, false, false, 2.1, 3.65],
	"vent_cone": [Role.MID, true, false, 2.8, 1.1],
	"obsidian_shard": [Role.SMALL, true, false, 0.75, 1.05],
	"lava_rope": [Role.LOW, true, true, 1.55, 0.3],
	"crystal_arch": [Role.LANDMARK, true, false, 2.2, 4.3],
	"crystal_cluster": [Role.MID, true, false, 1.35, 2.35],
	"shard_field": [Role.SMALL, true, false, 0.7, 0.75],
	"geode": [Role.MID, true, false, 1.9, 1.05],
	"broken_ledge": [Role.LANDMARK, false, false, 3.15, 4.05],
	"leaning_fragment": [Role.MID, true, false, 1.4, 3.5],
	"debris": [Role.SMALL, true, false, 0.75, 0.7],
	"floating_chunk": [Role.MID, true, false, 1.25, 2.5],
	"cap_mushroom": [Role.LANDMARK, true, false, 2.5, 5],
	"puffballs": [Role.MID, true, false, 1.75, 0.7],
	"spore_stalks": [Role.SMALL, true, false, 0.7, 1.45],
	"shelf_stump": [Role.MID, true, false, 1.45, 1.55],
}
## Ice's hue, OK HSL: a pale blue whatever the planet's colours, so ice reads as ice.
const ICE_HUE := 0.66
## The props drawn larger than they are built, so they read at the battle's zoom: their size times
## this before the caller's scale.
const GROWN := {"spiny_plant": 1.3, "reeds": 1.25, "shell": 1.35}
## Mixed with a prop's index, its variant and the caller's seed for its stream.
const SALT := 0x5CE7E2
## A cloud bank (cloud_bank): mixed with its variant and the caller's seed for its stream; its lobes'
## height over their width, their sides and rings, and how far it sinks into the deck (its lobes
## sit BANK_SINK lower than built, and are cut off there).
const BANK_SALT := 0xC10DBA
const BANK_SQUASH := 0.8
const BANK_SIDES := 10
const BANK_RINGS := 4
const BANK_SINK := 0.15


## The colours a kind's props are painted in: the landscape's roles (GroundPalette: the terrain's
## ground and its light and dark, the rocks', the outcrops' three glows) and what the props need
## beyond them, derived from those by rule in OK HSL, the hue the planet's: `life`, foliage, coral and
## caps, the ground's hue vivid, and `life_dark` under it; `accent`, flowers and spots, the rocks' hue
## vivid and light; `pale`, bone, snow, shells and stalks, the ground's hue near white; `deep`, basalt,
## bark and cables, the rocks' hue dark but never grey; `ice`, pale blue-white whatever the planet
## (ICE_HUE), and `ice_shade` under it, a hint of the ground's hue in it; `lava`, the first glow's hue
## at full saturation and bright, and `hot`, its white-hot heart, near white: a molten world's lava may
## be any hue, so it reads hot by value and saturation, not by hue.
class Colours:
	var ground := Color.WHITE
	var ground_light := Color.WHITE
	var ground_dark := Color.WHITE
	var rock := Color.WHITE
	var rock_lit := Color.WHITE
	var glows: Array[Color] = []
	var life := Color.WHITE
	var life_dark := Color.WHITE
	var accent := Color.WHITE
	var pale := Color.WHITE
	var deep := Color.WHITE
	var ice := Color.WHITE
	var ice_shade := Color.WHITE
	var hot := Color.WHITE
	var lava := Color.WHITE


## One built prop: what it is, its body's and its outline's surface arrays (the kit's layout:
## vertex, normal, UV, UV2, colour), its body triangles, and its measures from its vertices: how far
## its footprint reaches from the origin, how high it stands, how low it reaches (-SINK times its
## scale at most), and whether any part floats (bobs).
class Prop:
	var name := ""
	var kind := ""
	var role := Role.MID
	var variant := 0
	var slope := false
	var wet := false
	var body: Array = []
	var outline: Array = []
	var triangles := 0
	var radius := 0.0
	var height := 0.0
	var bottom := 0.0
	var floats := false

	## The body on the kit's toon material. Main thread.
	func body_mesh() -> ArrayMesh:
		return LowPolyMesh.body_mesh(body, [])

	## The ink outline on the kit's ink material; null when nothing is outlined. Main thread.
	func outline_mesh() -> ArrayMesh:
		return LowPolyMesh.outline_mesh(outline)


## The props of `kind` (KINDS), landmark first.
static func props_of(kind: String) -> Array[String]:
	var names: Array[String] = []
	names.assign(PROPS.get(kind, []))
	return names


## The kind a prop belongs to, "" for no prop.
static func kind_of(prop: String) -> String:
	for kind: String in KINDS:
		if (PROPS[kind] as Array).has(prop):
			return kind
	return ""


static func role_of(prop: String) -> Role:
	return (INFO[prop] as Array)[0]


## The colours of the props on `seed`'s target planet: from its landscape (GroundPalette.of_planet).
static func colours_of(seed: int) -> Colours:
	return colours_from(GroundPalette.of_planet(seed))


## The props' colours from a landscape's palette, by the rule in Colours' header (the home's, from
## GroundPalette.new(), for a gallery).
static func colours_from(palette: GroundPalette) -> Colours:
	var c := Colours.new()
	c.ground = palette.terrain
	c.ground_light = palette.terrain_light
	c.ground_dark = palette.terrain_dark
	c.rock = palette.rock
	c.rock_lit = palette.rock_lit
	c.glows = palette.shards.duplicate()
	var land := palette.terrain.ok_hsl_h
	var stone := palette.rock.ok_hsl_h
	c.life = Color.from_ok_hsl(land, 0.82, 0.7)
	c.life_dark = Color.from_ok_hsl(land, 0.7, 0.5)
	c.accent = Color.from_ok_hsl(stone, 0.85, 0.68)
	c.pale = Color.from_ok_hsl(land, 0.32, 0.9)
	c.deep = Color.from_ok_hsl(stone, 0.42, 0.34)
	c.ice = Color.from_ok_hsl(ICE_HUE, 0.45, 0.9)
	c.ice_shade = Color.from_ok_hsl(ICE_HUE, 0.4, 0.76).lerp(Color.from_ok_hsl(land, 0.35, 0.76), 0.35)
	c.lava = Color.from_ok_hsl(c.glows[0].ok_hsl_h, 1.0, 0.62)
	c.hot = Color.from_ok_hsl(c.glows[0].ok_hsl_h, 0.75, 0.95)
	return c


## Prop `prop` (PROPS), its `variant` (0 to VARIANTS - 1) varied by `seed`, in `colours`, `scale`
## times its size. The same arguments always give the same prop. Any thread.
static func build(prop: String, variant: int, colours: Colours, seed: int = 0, scale: float = 1.0) -> Prop:
	var info: Array = INFO[prop]
	var made := Prop.new()
	made.name = prop
	made.kind = kind_of(prop)
	made.role = info[0]
	made.slope = info[1]
	made.wet = info[2]
	made.variant = posmod(variant, VARIANTS)
	var index := (INFO.keys() as Array).find(prop)
	var rng := SeededRng.new(Sector.mix(Sector.mix(Sector.mix(SALT, index), made.variant), seed))
	var m := LowPolyMesh.new()
	m.upright = true
	_build(m, prop, made.variant, rng, colours)
	made.body = m.to_arrays()
	made.outline = m.to_outline_arrays()
	made.triangles = m.triangle_count()
	made.floats = m.has_flag(Surf.BOB)
	var animated := m.has_flag(Surf.BOB) or m.has_flag(Surf.PULSE) or m.has_flag(Surf.FLOW) or m.has_flag(Surf.FLICKER)
	var grown: float = GROWN.get(prop, 1.0)
	for arrays: Array in [made.body, made.outline]:
		if grown != 1.0:
			_scale(arrays, grown)
		_floor(arrays)
		# Each instance's bob and pulse on a clock of its own, by where it stands (Surf.SPREAD), so a
		# field of one prop does not move in step.
		if animated:
			LowPolyMesh.stamp_flags(arrays, Surf.SPREAD)
	if scale != 1.0:
		for arrays: Array in [made.body, made.outline]:
			_scale(arrays, scale)
	var vertices: PackedVector3Array = made.body[Mesh.ARRAY_VERTEX]
	made.bottom = INF
	for v: Vector3 in vertices:
		made.radius = maxf(made.radius, Vector2(v.x, v.z).length())
		made.height = maxf(made.height, v.y)
		made.bottom = minf(made.bottom, v.y)
	return made


static func _build(m: LowPolyMesh, prop: String, v: int, rng: SeededRng, c: Colours) -> void:
	match prop:
		"split_monolith": _split_monolith(m, v, rng, c)
		"boulder_pile": _boulder_pile(m, v, rng, c)
		"pebbles": _pebbles(m, v, rng, c)
		"rock_slab": _rock_slab(m, v, rng, c)
		"sand_arch": _sand_arch(m, v, rng, c)
		"hoodoo": _hoodoo(m, v, rng, c)
		"spiny_plant": _spiny_plant(m, v, rng, c)
		"bone_ribs": _bone_ribs(m, v, rng, c)
		"sea_stack": _sea_stack(m, v, rng, c)
		"coral": _coral(m, v, rng, c)
		"shell": _shell(m, v, rng, c)
		"reeds": _reeds(m, v, rng, c)
		"jungle_tree": _jungle_tree(m, v, rng, c)
		"giant_fern": _giant_fern(m, v, rng, c)
		"bloom": _bloom(m, v, rng, c)
		"vine_stump": _vine_stump(m, v, rng, c)
		"tethered_shard": _tethered_shard(m, v, rng, c)
		"vent_stack": _vent_stack(m, v, rng, c)
		"cloud_puff": _cloud_puff(m, v, rng, c)
		"storm_rods": _storm_rods(m, v, rng, c)
		"ice_spire": _ice_spire(m, v, rng, c)
		"frozen_boulder": _frozen_boulder(m, v, rng, c)
		"ice_slab": _ice_slab(m, v, rng, c)
		"snow_drift": _snow_drift(m, v, rng, c)
		"basalt_columns": _basalt_columns(m, v, rng, c)
		"vent_cone": _vent_cone(m, v, rng, c)
		"obsidian_shard": _obsidian_shard(m, v, rng, c)
		"lava_rope": _lava_rope(m, v, rng, c)
		"crystal_arch": _crystal_arch(m, v, rng, c)
		"crystal_cluster": _crystal_cluster(m, v, rng, c)
		"shard_field": _shard_field(m, v, rng, c)
		"geode": _geode(m, v, rng, c)
		"broken_ledge": _broken_ledge(m, v, rng, c)
		"leaning_fragment": _leaning_fragment(m, v, rng, c)
		"debris": _debris(m, v, rng, c)
		"floating_chunk": _floating_chunk(m, v, rng, c)
		"cap_mushroom": _cap_mushroom(m, v, rng, c)
		"puffballs": _puffballs(m, v, rng, c)
		"spore_stalks": _spore_stalks(m, v, rng, c)
		"shelf_stump": _shelf_stump(m, v, rng, c)
		_:
			push_error("SceneryModels has no prop '%s'" % prop)


# --- Surfaces ------------------------------------------------------------------------

static func _rock(tint: Color, scale: float = 1.0) -> Surf:
	return Surf.make(MaterialKit.Layer.ROCK, tint, scale)


static func _flat(tint: Color, smooth: bool = false, flags: int = Surf.LIT) -> Surf:
	return Surf.make(MaterialKit.Layer.FLAT, tint, 1.0, flags, smooth)


static func _glow(tint: Color, phase: float = 0.0) -> Surf:
	return Surf.make(MaterialKit.Layer.GLOW, tint, 1.0, Surf.UNLIT | Surf.PULSE, true, true, phase)


static func _crystal(tint: Color, unlit: bool) -> Surf:
	return Surf.make(MaterialKit.Layer.CRYSTAL, tint, 0.7, Surf.UNLIT if unlit else Surf.GLOSSY)


## `surf` floating: the same with Surf.BOB, at `phase`.
static func _bob(surf: Surf, phase: float) -> Surf:
	return Surf.make(surf.layer, surf.tint, surf.uv_scale, surf.flags | Surf.BOB, surf.smooth, surf.outline, phase)


# --- Shapes --------------------------------------------------------------------------

## A uniform draw in [lo, hi], in thousandths.
static func _f(rng: SeededRng, lo: float, hi: float) -> float:
	return lerpf(lo, hi, rng.range_int(0, 1000) / 1000.0)


## One face, turned to face away from `inside`.
static func _tri(m: LowPolyMesh, a: Vector3, b: Vector3, c: Vector3, inside: Vector3, s: Surf) -> void:
	if (b - a).cross(c - a).dot((a + b + c) / 3.0 - inside) < 0.0:
		m.triangle(a, c, b, s)
	else:
		m.triangle(a, b, c, s)


## A ring of `sides` corners round `centre`, `radius` out, its corners' radii and angles jittered by
## `jitter` (a share), stretched by `stretch` along its own x and z, then turned `yaw` radians.
static func _ring(centre: Vector3, radius: float, sides: int, rng: SeededRng, jitter: float,
		stretch: Vector2 = Vector2.ONE, yaw: float = 0.0) -> PackedVector3Array:
	var ring := PackedVector3Array()
	for j: int in sides:
		var angle := TAU * (j + _f(rng, -0.5, 0.5) * jitter) / sides
		var r := radius * (1.0 + _f(rng, -1.0, 1.0) * jitter)
		var local := Vector2(cos(angle) * r * stretch.x, sin(angle) * r * stretch.y).rotated(-yaw)
		ring.append(centre + Vector3(local.x, 0.0, local.y))
	return ring


## The faces between two rings of a part (either a single point: a fan), turned away from `inside`.
static func _band(m: LowPolyMesh, lower: PackedVector3Array, upper: PackedVector3Array, s: Surf, inside: Vector3) -> void:
	if lower.size() == 1:
		for j: int in upper.size():
			_tri(m, lower[0], upper[(j + 1) % upper.size()], upper[j], inside, s)
		return
	for j: int in lower.size():
		var k := (j + 1) % lower.size()
		if upper.size() == 1:
			_tri(m, lower[j], lower[k], upper[0], inside, s)
		else:
			_tri(m, lower[j], lower[k], upper[k], inside, s)
			_tri(m, lower[j], upper[k], upper[j], inside, s)


## A column of jittered rings from `foot` up, flat shaded: each ring Vector4(radius, height, x, z),
## the last three from `foot` (turned `yaw` with the ring), a radius of 0 a point (a peak or a tip).
## Band i is painted surfs[i] (the last for the rest); a last ring that is not a point is capped in
## `top` (none when null).
static func _stack(m: LowPolyMesh, rng: SeededRng, foot: Vector3, rings: Array[Vector4], sides: int, jitter: float,
		surfs: Array[Surf], top: Surf, yaw: float = 0.0, stretch: Vector2 = Vector2.ONE) -> void:
	var made: Array[PackedVector3Array] = []
	var centres := PackedVector3Array()
	for ring: Vector4 in rings:
		var off := Vector2(ring.z, ring.w).rotated(-yaw)
		var centre := foot + Vector3(off.x, ring.y, off.y)
		centres.append(centre)
		if ring.x <= 0.0:
			made.append(PackedVector3Array([centre]))
		else:
			made.append(_ring(centre, ring.x, sides, rng, jitter, stretch, yaw))
	for i: int in made.size() - 1:
		_band(m, made[i], made[i + 1], surfs[mini(i, surfs.size() - 1)], (centres[i] + centres[i + 1]) * 0.5)
	if top != null and made[made.size() - 1].size() > 1:
		var last := centres[centres.size() - 1]
		_band(m, made[made.size() - 1], PackedVector3Array([last]), top, last - Vector3.UP)


## A rough lump on the ground at `foot`, as the base's rocks are: a jittered ring of corners SINK
## under the ground, a shoulder most of the way up, a top ring cut in, and a low peak; `sides` * 5
## faces. `small` drops the shoulder: `sides` * 3.
static func _lump(m: LowPolyMesh, rng: SeededRng, foot: Vector3, radius: float, height: float, sides: int, side: Surf,
		top: Surf, stretch: Vector2 = Vector2.ONE, small: bool = false) -> void:
	var yaw := _f(rng, 0.0, TAU)
	var lean := Vector2(_f(rng, -0.12, 0.12), _f(rng, -0.12, 0.12)) * radius
	var rings: Array[Vector4] = [Vector4(radius, -SINK, 0, 0)]
	if not small:
		rings.append(Vector4(radius * 0.92, height * 0.68, 0, 0))
	rings.append(Vector4(radius * 0.6, height * 0.94, lean.x * 0.5, lean.y * 0.5))
	rings.append(Vector4(0, height, lean.x, lean.y))
	var surfs: Array[Surf] = [side, top]
	_stack(m, rng, foot, rings, sides, 0.12, surfs, null, yaw, stretch)


## A tube along `points`, each `radii[i]` round (0: a point, a tip), `sides` round, its rings framed
## by carrying `hint` along it and squashed to `squash` of their width along it; segment i painted
## surfs[i % size]. Its last end is capped when it is not a point, its first when `cap_start`.
static func _tube(m: LowPolyMesh, points: PackedVector3Array, radii: PackedFloat32Array, sides: int, surfs: Array[Surf],
		hint: Vector3 = Vector3.UP, squash: float = 1.0, cap_start: bool = false) -> void:
	var rings: Array[PackedVector3Array] = []
	var normal := hint
	var count := points.size()
	var tangents := PackedVector3Array()
	for i: int in count:
		var t := (points[mini(i + 1, count - 1)] - points[maxi(i - 1, 0)]).normalized()
		tangents.append(t)
		normal = (normal - t * t.dot(normal))
		if normal.length() < 0.001:
			normal = t.cross(Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.FORWARD)
		normal = normal.normalized()
		var binormal := t.cross(normal)
		if radii[i] <= 0.0:
			rings.append(PackedVector3Array([points[i]]))
			continue
		var ring := PackedVector3Array()
		for j: int in sides:
			var a := TAU * (j + 0.5) / sides
			ring.append(points[i] + (normal * cos(a) * squash + binormal * sin(a)) * radii[i])
		rings.append(ring)
	for i: int in count - 1:
		_band(m, rings[i], rings[i + 1], surfs[i % surfs.size()], (points[i] + points[i + 1]) * 0.5)
	if rings[count - 1].size() > 1:
		_band(m, rings[count - 1], PackedVector3Array([points[count - 1]]), surfs[(count - 2) % surfs.size()],
			points[count - 1] - tangents[count - 1])
	if cap_start and rings[0].size() > 1:
		_band(m, rings[0], PackedVector3Array([points[0]]), surfs[0], points[0] + tangents[0])


## A leaf or a blade from `base` through `mid` to `tip`, `width` across at `mid`: a diamond in
## section (a ridge on top in `top`, a keel under it in `under`), 8 faces; `up` says which way its top faces.
static func _blade(m: LowPolyMesh, base: Vector3, mid: Vector3, tip: Vector3, width: float, up: Vector3, top: Surf,
		under: Surf) -> void:
	var along := (tip - base).normalized()
	var side := along.cross(up)
	if side.length() < 0.001:
		side = along.cross(Vector3.RIGHT)
	side = side.normalized() * width * 0.5
	var lift := side.cross(along).normalized()
	if lift.dot(up) < 0.0:
		lift = -lift
	var left := mid - side
	var right := mid + side
	var ridge := mid + lift * width * 0.2
	var keel := mid - lift * width * 0.12
	for end: Vector3 in [base, tip]:
		_tri(m, end, left, ridge, mid, top)
		_tri(m, end, ridge, right, mid, top)
		_tri(m, end, right, keel, mid, under)
		_tri(m, end, keel, left, mid, under)


## A crystal: `sides` round, `radius` wide, `length` long, its point cut at 0.68 of it, from `foot`
## SINK down, leaning `tilt` degrees towards `yaw` degrees.
static func _shard(m: LowPolyMesh, foot: Vector3, length: float, radius: float, sides: int, s: Surf, tilt: float,
		yaw: float) -> void:
	m.lathe(PackedVector2Array([Vector2(radius, 0), Vector2(radius, length * 0.68), Vector2(0, length)]), sides,
		foot - Vector3(0, SINK, 0), s, Vector3(tilt, yaw, 0))


## A point `distance` out at `degrees` round +Y from `centre`'s height `y`.
static func _at(distance: float, degrees: float, y: float) -> Vector3:
	return Parts.around(distance, degrees, y)


## A glowing crack in the ground from `from` to `to`: a zigzag strip `width` wide in its middle,
## tapering to nothing at both ends, lying just over the ground, unlit and not outlined (a line of
## light, not a cut-out), with a core of `core` along its middle when given (lava's white-hot heart),
## `core_share` of the strip's width; 2 faces a segment, twice that with a core.
static func _crack(m: LowPolyMesh, rng: SeededRng, from: Vector3, to: Vector3, width: float, segments: int,
		tint: Color, core: Color = Color(0, 0, 0, 0), core_share: float = 0.45) -> void:
	var s := Surf.make(MaterialKit.Layer.GLOW, tint, 1.0, Surf.UNLIT | Surf.PULSE, false, false)
	var hot := Surf.make(MaterialKit.Layer.GLOW, core, 1.0, Surf.UNLIT | Surf.PULSE, false, false)
	var along := to - from
	var side := Vector3(-along.z, 0, along.x).normalized()
	var middle := PackedVector3Array()
	for k: int in segments + 1:
		var t := float(k) / segments
		var zig := (0.0 if k == 0 or k == segments else _f(rng, 0.4, 1.0) * (1.0 if k % 2 == 0 else -1.0)) * width * 1.6
		middle.append(from + along * t + side * zig + Vector3.UP * 0.025)
	var passes := 2 if core.a > 0.0 else 1
	for p: int in passes:
		var share := 0.5 if p == 0 else 0.5 * core_share
		for k: int in segments:
			var a := middle[k] + Vector3.UP * 0.01 * p
			var b := middle[k + 1] + Vector3.UP * 0.01 * p
			var wa := width * share * sin(PI * k / segments)
			var wb := width * share * sin(PI * (k + 1) / segments)
			var under := (a + b) * 0.5 - Vector3.UP
			var surf := s if p == 0 else hot
			_tri(m, a - side * wa, a + side * wa, b + side * wb, under, surf)
			_tri(m, a - side * wa, b + side * wb, b - side * wb, under, surf)


## Lava, flat on the ground or down a slope, along `points`: a wide flat body in the lava's bright
## rim colour (`Colours.lava`, unlit, pulsing) `width` across, tapering round at both ends, a flat
## near-white core (`Colours.hot`) half as wide along its middle just over it, and dark crust only as
## a skirt down its two edges to the ground. `ups` is each point's up (the ground's normal there).
## 8 faces a segment.
static func _lava_strip(m: LowPolyMesh, points: PackedVector3Array, ups: PackedVector3Array, width: float,
		c: Colours, phase: float = 0.0) -> void:
	var body := Surf.make(MaterialKit.Layer.GLOW, c.lava, 1.0, Surf.UNLIT | Surf.PULSE, false, false, phase)
	var core := Surf.make(MaterialKit.Layer.GLOW, c.hot, 1.0, Surf.UNLIT | Surf.PULSE, false, false, phase)
	var crust := _rock(c.deep.darkened(0.3), 1.5)
	var count := points.size()
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	var core_left := PackedVector3Array()
	var core_right := PackedVector3Array()
	for k: int in count:
		var along := (points[mini(k + 1, count - 1)] - points[maxi(k - 1, 0)]).normalized()
		var side := along.cross(ups[k]).normalized()
		var t := float(k) / (count - 1)
		var w := width * 0.5 * (0.6 + 0.4 * sin(PI * clampf(t * 2.0, 0.0, 0.5)) * sin(PI * clampf((1.0 - t) * 2.0, 0.0, 0.5)))
		left.append(points[k] - side * w)
		right.append(points[k] + side * w)
		core_left.append(points[k] + ups[k] * 0.012 - side * w * 0.5)
		core_right.append(points[k] + ups[k] * 0.012 + side * w * 0.5)
	for k: int in count - 1:
		var below := (points[k] + points[k + 1]) * 0.5 - ups[k]
		_tri(m, left[k], right[k], right[k + 1], below, body)
		_tri(m, left[k], right[k + 1], left[k + 1], below, body)
		_tri(m, core_left[k], core_right[k], core_right[k + 1], below, core)
		_tri(m, core_left[k], core_right[k + 1], core_left[k + 1], below, core)
		for edge: Array in [[left[k], left[k + 1]], [right[k], right[k + 1]]]:
			var a: Vector3 = edge[0]
			var b: Vector3 = edge[1]
			var inside := (points[k] + points[k + 1]) * 0.5 - ups[k] * 0.1
			_tri(m, a, b, b - ups[k] * (0.1 + SINK), inside, crust)
			_tri(m, a, b - ups[k] * (0.1 + SINK), a - ups[k] * (0.1 + SINK), inside, crust)



## A glowing pool lying on the ground at `centre`: an irregular fan of `sides` corners about `radius`
## out (never a regular polygon), in `s`, just over the ground.
static func _pool(m: LowPolyMesh, rng: SeededRng, centre: Vector3, radius: float, sides: int, s: Surf) -> void:
	var ring := _ring(centre + Vector3.UP * 0.03, radius, sides, rng, 0.3, Vector2(1.0, _f(rng, 0.6, 0.85)),
		_f(rng, 0.0, TAU))
	_band(m, ring, PackedVector3Array([centre + Vector3.UP * 0.03]), s, centre - Vector3.UP)


# --- Rock: the home's family --------------------------------------------------------

## A split standing stone (two halves leaning apart over a pale mineral seam), a single leaning
## monolith with its broken piece at its foot, or three stones in a row; rubble at the foot.
static func _split_monolith(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock)
	var lit := _rock(c.rock_lit)
	var surfs: Array[Surf] = [side, side, lit]
	var tall := _f(rng, 3.2, 3.9)
	var width := _f(rng, 0.75, 0.95)
	var yaw := _f(rng, 0.0, TAU)
	var stones: Array[Vector4] = []
	match v:
		0:
			stones = [Vector4(-0.42 * width, -0.1, tall, width * 0.62), Vector4(0.42 * width, 0.1, tall * 0.9, width * 0.6)]
			# The seam between the halves: a slab of pale mineral standing in the split, its own vein.
			m.box_chamfered(Vector3(0.16, tall * 0.6, width * 0.9), 0.04, Vector3(0, -SINK, 0),
				_rock(c.pale.lerp(c.rock_lit, 0.3)), Vector3(0, rad_to_deg(yaw), 0))
		1:
			stones = [Vector4(0.0, 0.14, tall, width * 0.75)]
			_lump(m, rng, Vector3(cos(yaw) * 1.1, 0, -sin(yaw) * 1.1), 0.45, 0.4, 5, side, lit, Vector2(1.4, 0.8))
		_:
			stones = [Vector4(-1.0, 0.04, tall, width * 0.55), Vector4(0.0, -0.06, tall * 0.74, width * 0.5),
				Vector4(0.95, 0.08, tall * 0.5, width * 0.48)]
	for s: Vector4 in stones:
		var at := Vector2(s.x, 0).rotated(-yaw)
		var foot := Vector3(at.x, 0, at.y)
		var lean := Vector2(s.y * s.z, 0).rotated(-yaw)
		var r := s.w
		var rings: Array[Vector4] = [Vector4(r, -SINK, 0, 0), Vector4(r * 0.9, s.z * 0.45, lean.x * 0.45, lean.y * 0.45),
			Vector4(r * 0.78, s.z * 0.82, lean.x * 0.82, lean.y * 0.82), Vector4(0, s.z, lean.x, lean.y)]
		_stack(m, rng, foot, rings, 5, 0.12, surfs, null, yaw, Vector2(1.0, 0.62))
	_lump(m, rng, Vector3(-sin(yaw) * 0.9, 0, -cos(yaw) * 0.9), 0.38, 0.32, 5, side, lit)


## Three or four boulders, one leaning on the biggest.
static func _boulder_pile(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock)
	var lit := _rock(c.rock_lit)
	var big := _f(rng, 0.7, 0.85)
	_lump(m, rng, Vector3.ZERO, big, big * 1.05, 6, side, lit)
	var turn := _f(rng, 0.0, 360.0)
	_lump(m, rng, _at(big * 0.95, turn, 0.0), big * 0.6, big * 0.65, 6, side, lit)
	_lump(m, rng, _at(big * 0.9, turn + 130.0, 0.0), big * 0.45, big * 0.45, 5, side, lit)
	if v == 1:
		_lump(m, rng, _at(big * 0.35, turn + 40.0, big * 0.75), big * 0.42, big * 0.5, 5, side, lit)
	elif v == 2:
		_lump(m, rng, _at(big * 1.15, turn + 230.0, 0.0), big * 0.35, big * 0.3, 5, side, lit)


## Two or three small stones.
static func _pebbles(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock, 1.5)
	var lit := _rock(c.rock_lit, 1.5)
	var count := 2 + v % 2 + (1 if v == 2 else 0)
	var turn := _f(rng, 0.0, 360.0)
	for k: int in mini(count, 3):
		var r := _f(rng, 0.18, 0.28) * (1.0 if k == 0 else 0.75)
		_lump(m, rng, _at(0.0 if k == 0 else _f(rng, 0.3, 0.4), turn + 120.0 * k, 0.0), r, r * 1.1, 5, side, lit,
			Vector2.ONE, true)


## A tilted slab of rock half out of the ground, a second leaning on it or beside it.
static func _rock_slab(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var lit := _rock(c.rock_lit)
	var side := _rock(c.rock)
	var yaw := _f(rng, 0.0, 360.0)
	var size := Vector3(_f(rng, 1.8, 2.2), _f(rng, 0.28, 0.36), _f(rng, 1.1, 1.4))
	m.box_chamfered(size, 0.08, Vector3(0, -SINK, 0), lit, Vector3(_f(rng, 8.0, 14.0), yaw, _f(rng, -6.0, 6.0)))
	match v:
		0:
			m.box_chamfered(Vector3(1.0, 0.24, 0.8), 0.07, _at(0.6, -yaw + 30.0, 0.12), side,
				Vector3(-22.0, yaw + 25.0, 8.0))
		1:
			m.box_chamfered(Vector3(1.1, 0.26, 0.7), 0.07, _at(1.0, -yaw + 200.0, -SINK), side, Vector3(30.0, yaw - 40.0, 0.0))
		_:
			_lump(m, rng, _at(0.95, -yaw + 110.0, 0.0), 0.35, 0.35, 5, side, lit)


# --- Desert: sandstone, bones and spines -----------------------------------------------

## The sandstone's strata, from the ground up: the rocks' tone, the ground's light, the rocks' lit.
static func _strata(c: Colours) -> Array[Surf]:
	return [_rock(c.rock), _flat(c.ground_light.lerp(c.pale, 0.25)), _rock(c.rock_lit)]


## A wind-carved arch striped in strata, standing on two flared feet; a broken one (one leg and a stub
## overhang, its fallen block beside); or a thick arch under a darker caprock.
static func _sand_arch(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var strata := _strata(c)
	var span := _f(rng, 1.55, 1.85)
	var tall := _f(rng, 2.7, 3.2)
	var yaw := _f(rng, 0.0, TAU)
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	var plane := Vector3(sin(yaw), 0, cos(yaw))
	var end := 1.0 if v != 1 else 0.62
	var steps := 8 if v != 1 else 5
	var points := PackedVector3Array()
	var radii := PackedFloat32Array()
	var surfs: Array[Surf] = []
	for k: int in steps + 1:
		var t := PI * end * k / steps
		var y := tall * pow(sin(t), 0.7) - SINK * (1.0 if k == 0 or (k == steps and v != 1) else 0.0)
		points.append(-across * span * cos(t) + Vector3.UP * maxf(y, -SINK))
		var thick := lerpf(0.48, 0.3, sin(t)) * (1.25 if v == 2 else 1.0) * _f(rng, 0.9, 1.1)
		radii.append(thick)
		surfs.append(strata[clampi(int((y + 0.3) / 0.75) % 3, 0, 2)])
	_tube(m, points, radii, 6, surfs, plane, 0.8)
	var side := strata[0]
	var lit := strata[2]
	_lump(m, rng, -across * span * 1.05, 0.55, 0.6, 5, side, lit)
	if v == 1:
		m.box_chamfered(Vector3(0.8, 0.5, 0.6), 0.08, across * span * 1.1 + Vector3(0, -SINK, 0), side,
			Vector3(18.0, rad_to_deg(yaw) + 20.0, 10.0))
	else:
		_lump(m, rng, across * span * 1.05, 0.5, 0.5, 5, side, lit)
	if v == 2:
		_lump(m, rng, Vector3.UP * (tall + 0.12) - Vector3.UP * 0.15, 0.6, 0.38, 6, _rock(c.deep), _rock(c.rock),
			Vector2(1.3, 0.8))


## A hoodoo: a striped pillar necked under a wide dark caprock; two of them; or a tall slim one
## balancing a second cap.
static func _hoodoo(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var strata := _strata(c)
	var cap_side := _rock(c.deep)
	var cap_top := _rock(c.rock)
	var count := 2 if v == 1 else 1
	var turn := _f(rng, 0.0, 360.0)
	for k: int in count:
		var tall := _f(rng, 1.6, 2.0) * (1.0 if k == 0 else 0.7) * (1.2 if v == 2 else 1.0)
		var r := (0.42 if v != 2 else 0.32) * (1.0 if k == 0 else 0.8)
		var foot := _at(0.0 if k == 0 else 0.75, turn, 0.0)
		var rings: Array[Vector4] = [Vector4(r * 1.2, -SINK, 0, 0), Vector4(r, tall * 0.3, 0, 0),
			Vector4(r * 0.7, tall * 0.55, 0, 0), Vector4(r * 0.92, tall * 0.78, 0, 0), Vector4(r * 0.62, tall, 0, 0)]
		var surfs: Array[Surf] = [strata[0], strata[1], strata[2], strata[1]]
		_stack(m, rng, foot, rings, 5, 0.12, surfs, null, _f(rng, 0.0, TAU))
		var cap := r * 1.45
		_lump(m, rng, foot + Vector3.UP * (tall - 0.05 + SINK), cap, cap * 0.45, 5, cap_side, cap_top)
		if v == 2:
			_lump(m, rng, foot + Vector3.UP * (tall + cap * 0.3 + SINK), cap * 0.6, cap * 0.5, 5, cap_side, cap_top)


## A small spiny plant: a ribbed barrel cactus with a bud, a spiky agave, or three tall spines.
static func _spiny_plant(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var green := _flat(c.life.lightened(0.12))
	var dark := _flat(c.life)
	var bud := _flat(c.accent.lightened(0.15))
	match v:
		0:
			var r := _f(rng, 0.3, 0.36)
			var tall := _f(rng, 0.65, 0.8)
			m.lathe(PackedVector2Array([Vector2(r * 0.8, 0), Vector2(r, tall * 0.4), Vector2(r * 0.75, tall * 0.85),
				Vector2(0, tall)]), 8, Vector3(0, -SINK, 0), green)
			m.cone(0.13, 0.2, 4, Vector3(0, tall - SINK - 0.03, 0), bud)
		1:
			var turn := _f(rng, 0.0, 360.0)
			for k: int in 5:
				var dir := _at(1.0, turn + 72.0 * k, 0.0)
				var reach := _f(rng, 0.45, 0.55)
				var rise := _f(rng, 0.55, 0.8)
				_blade(m, Vector3(0, 0.0, 0), dir * reach * 0.45 + Vector3.UP * rise * 0.6, dir * reach + Vector3.UP * rise,
					0.24, Vector3.UP, green if k % 2 == 0 else dark, dark)
			m.cone(0.09, 0.65, 4, Vector3(0, -SINK, 0), bud)
		_:
			var turn := _f(rng, 0.0, 360.0)
			for k: int in 3:
				var lean := _at(_f(rng, 0.12, 0.3), turn + 120.0 * k, 0.0)
				var tall := _f(rng, 0.75, 1.0)
				_tube(m, PackedVector3Array([Vector3(0, -SINK, 0) + lean * 0.2, lean * 0.6 + Vector3.UP * tall * 0.5,
					lean + Vector3.UP * tall]), PackedFloat32Array([0.09, 0.07, 0.0]), 3,
					[green, bud] as Array[Surf])
			_lump(m, rng, Vector3.ZERO, 0.18, 0.13, 4, dark, green, Vector2.ONE, true)


## The half-buried ribcage of something huge, in bone: two pairs of ribs over a spine; one side's
## ribs with the skull; or one great curved tusk with two ribs.
static func _bone_ribs(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var bone := _flat(c.pale)
	var shade := _flat(c.pale.lerp(c.ground_light, 0.35))
	var bones: Array[Surf] = [bone, bone, shade]
	var yaw := _f(rng, 0.0, TAU)
	var along := Vector3(cos(yaw), 0, -sin(yaw))
	var out := Vector3(sin(yaw), 0, cos(yaw))
	var tall := _f(rng, 1.5, 1.9)
	if v == 2:
		var reach := _f(rng, 1.3, 1.5)
		var pts := PackedVector3Array()
		var radii := PackedFloat32Array()
		for k: int in 5:
			var t := k / 4.0
			pts.append(-along * reach + along * reach * 1.6 * t + Vector3.UP * (tall * sin(t * PI * 0.8) - SINK * (1.0 - t)))
			radii.append(lerpf(0.26, 0.02, t * t) if k < 4 else 0.0)
		_tube(m, pts, radii, 5, bones, out)
	var pairs: Array = [-0.45, 0.45] if v != 2 else [0.7]
	for x: float in pairs:
		var sides_of: Array = [1.0] if v == 1 else [-1.0, 1.0]
		for s: float in sides_of:
			var base := along * x + out * s * 0.85
			var h := tall * (0.85 if v == 2 else _f(rng, 0.9, 1.0))
			_tube(m, PackedVector3Array([base - Vector3.UP * SINK, base * 0.95 + out * s * 0.1 + Vector3.UP * h * 0.55,
				along * x + out * s * 0.3 + Vector3.UP * h]), PackedFloat32Array([0.13, 0.1, 0.0]), 4, bones, along)
	if v != 2:
		_tube(m, PackedVector3Array([-along * 1.1 - Vector3.UP * 0.05, along * 1.1 + Vector3.UP * 0.05]),
			PackedFloat32Array([0.16, 0.12]), 4, bones, Vector3.UP, 0.7, true)
	if v == 1:
		_lump(m, rng, along * 1.35 - out * 0.25, 0.42, 0.42, 5, bone, bone, Vector2(1.3, 0.9))


# --- Ocean: sea stacks, coral, shells and reeds ----------------------------------------

## A tall sea stack striped in strata, notched by the waves at its foot and tufted on top; two stacks;
## or a stack with a slim pinnacle beside it. Boulders at its foot.
static func _sea_stack(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var strata := _strata(c)
	var tuft := _flat(c.life, false)
	var count := 2 if v == 1 else 1
	var turn := _f(rng, 0.0, 360.0)
	for k: int in count:
		var tall := _f(rng, 3.0, 3.5) * (1.0 if k == 0 else 0.7)
		var r := (0.85 if count == 1 else 0.68) * (1.0 if k == 0 else 0.85)
		var foot := _at(0.0 if k == 0 else 1.05, turn, 0.0)
		var rings: Array[Vector4] = [Vector4(r * 0.9, -SINK, 0, 0), Vector4(r * 0.72, 0.4, 0, 0),
			Vector4(r, 0.75, 0, 0), Vector4(r * 0.92, tall * 0.5, 0.05, 0), Vector4(r * 0.8, tall * 0.78, 0.1, 0),
			Vector4(r * 0.72, tall, 0.12, 0)]
		var surfs: Array[Surf] = [strata[0], strata[2], strata[1], strata[0], strata[2]]
		_stack(m, rng, foot, rings, 6, 0.12, surfs, _rock(c.rock_lit), _f(rng, 0.0, TAU))
		_lump(m, rng, foot + Vector3(0.12, tall + SINK - 0.05, 0), r * 0.62, 0.3, 5, tuft, tuft)
	if v == 2:
		var foot := _at(1.0, turn + 150.0, 0.0)
		_stack(m, rng, foot, [Vector4(0.35, -SINK, 0, 0), Vector4(0.25, 1.2, 0, 0), Vector4(0, 2.1, 0.1, 0)] as Array[Vector4],
			5, 0.12, [strata[0], strata[2]] as Array[Surf], null, _f(rng, 0.0, TAU))
	_lump(m, rng, _at(1.15, turn + 250.0, 0.0), 0.4, 0.35, 5, strata[0], strata[2])


## Coral: two thick fans on a stalk beside a small brain coral; a lobed brain coral; or a branching
## staghorn with bright tips.
static func _coral(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var main := _flat(c.accent, false, Surf.GLOSSY)
	var second := _flat(c.life, false, Surf.GLOSSY)
	var dark := _flat(c.life_dark)
	var turn := _f(rng, 0.0, 360.0)
	match v:
		0:
			for k: int in 2:
				var tall := _f(rng, 0.95, 1.2) * (1.0 if k == 0 else 0.75)
				var spread := tall * 0.55
				var yaw := deg_to_rad(turn + 70.0 * k)
				var across := Vector3(cos(yaw), 0, -sin(yaw))
				var face := Vector3(sin(yaw), 0, cos(yaw)) * 0.06
				var foot := _at(0.25 * k, turn + 90.0, 0.0)
				var rim := PackedVector3Array()
				for j: int in 6:
					var a := lerpf(-1.1, 1.1, j / 5.0)
					rim.append(foot + across * sin(a) * spread + Vector3.UP * (tall * cos(a * 0.6) * _f(rng, 0.9, 1.0)))
				var stem := foot + Vector3.UP * 0.12
				var s := main if k == 0 else second
				for j: int in 5:
					_tri(m, stem + face, rim[j] + face, rim[j + 1] + face, stem - face * 3.0, s)
					_tri(m, stem - face, rim[j + 1] - face, rim[j] - face, stem + face * 3.0, s)
				for j: int in 5:
					var a := rim[j]
					var b := rim[j + 1]
					var mid := (a + b) * 0.5 - (a + b - stem * 2.0).normalized() * 0.2
					_tri(m, a + face, a - face, b - face, mid, s)
					_tri(m, a + face, b - face, b + face, mid, s)
				m.prism(0.09, 0.07, 0.25, 4, foot - Vector3(0, SINK, 0), dark)
			m.dome(0.32, 0.26, 8, 2, _at(0.55, turn - 60.0, -0.05), second)
		1:
			for k: int in 3:
				var r := _f(rng, 0.42, 0.55) * (1.0 if k == 0 else 0.7)
				m.dome(r, r * 0.8, 8, 3, _at(0.0 if k == 0 else 0.5, turn + 140.0 * k, -0.06),
					[main, second, main][k])
		_:
			var tips := _flat(c.accent.lerp(Color.WHITE, 0.35))
			_tube(m, PackedVector3Array([Vector3(0, -SINK, 0), Vector3(0, 0.35, 0)]), PackedFloat32Array([0.14, 0.12]), 5,
				[second] as Array[Surf])
			for k: int in 5:
				var dir := _at(1.0, turn + 72.0 * k + _f(rng, -15.0, 15.0), 0.0)
				var reach := _f(rng, 0.45, 0.7)
				var rise := _f(rng, 0.7, 1.15)
				_tube(m, PackedVector3Array([Vector3(0, 0.3, 0), dir * reach * 0.45 + Vector3.UP * rise * 0.55,
					dir * reach + Vector3.UP * rise]), PackedFloat32Array([0.09, 0.07, 0.05]), 4,
					[second, tips] as Array[Surf])


## A shell: a conch on its side, an open scallop, or two small conchs.
static func _shell(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var shell := _flat(c.pale.lerp(Color.WHITE, 0.3), false, Surf.GLOSSY)
	var band := _flat(c.accent.lightened(0.1), false, Surf.GLOSSY)
	var turn := _f(rng, 0.0, 360.0)
	match v:
		1:
			var r := _f(rng, 0.38, 0.45)
			m.dome(r, r * 0.35, 8, 2, Vector3(0, -0.04, 0), band, Vector3(0, turn, 0), 0.0, 180.0)
			m.dome(r, r * 0.4, 8, 2, Vector3(0, r * 0.05, 0), shell, Vector3(-35.0, turn, 0), 180.0, 360.0)
		_:
			var count := 1 if v == 0 else 2
			for k: int in count:
				var size := _f(rng, 0.6, 0.7) * (1.0 if k == 0 else 0.7) * (1.0 if v == 0 else 0.8)
				var at := _at(0.0 if k == 0 else 0.3, turn + 90.0, size * 0.16)
				m.lathe(PackedVector2Array([Vector2(0, 0), Vector2(size * 0.32, size * 0.2), Vector2(size * 0.22, size * 0.62),
					Vector2(0, size)]), 5 if v == 2 else 6, at - Vector3(0, 0.0, 0), shell,
					Vector3(0, turn + 160.0 * k, 90.0))
				if v == 0:
					m.cone(size * 0.12, size * 0.2, 4, at, band, Vector3(0, turn, 90.0))


## Reeds with a seed head, tall kelp fronds, or a tuft of sea grass.
static func _reeds(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var green := _flat(c.life.lightened(0.12))
	var dark := _flat(c.life)
	var head := _flat(c.accent)
	var turn := _f(rng, 0.0, 360.0)
	match v:
		1:
			for k: int in 3:
				var dir := _at(1.0, turn + 120.0 * k, 0.0)
				var tall := _f(rng, 1.0, 1.4)
				var joint := dir * 0.15 + Vector3.UP * tall * 0.5
				_blade(m, dir * 0.08 - Vector3.UP * SINK, dir * 0.05 + Vector3.UP * tall * 0.25 - dir.cross(Vector3.UP) * 0.08,
					joint, 0.2, dir, green, dark)
				_blade(m, joint, joint + Vector3.UP * tall * 0.25 + dir.cross(Vector3.UP) * 0.1,
					dir * 0.3 + Vector3.UP * tall, 0.18, dir, green, dark)
		_:
			var count := 5 if v == 0 else 6
			for k: int in count:
				var dir := _at(1.0, turn + 360.0 * k / count + _f(rng, -20.0, 20.0), 0.0)
				var tall := _f(rng, 0.8, 1.2) * (1.0 if v == 0 else 0.6)
				var lean := _f(rng, 0.15, 0.35)
				_blade(m, dir * 0.06 - Vector3.UP * SINK, dir * lean * 0.4 + Vector3.UP * tall * 0.5,
					dir * lean + Vector3.UP * tall, 0.16 if v == 0 else 0.18, dir, green, dark)
			if v == 0:
				m.prism(0.06, 0.05, 0.28, 4, Vector3(0, 0.75, 0), head)


# --- Jungle: buttressed trees, giant ferns, vines and fat flowers -----------------------

## A canopy blob: smooth, open underneath, round `at`, `r` wide.
static func _blob(m: LowPolyMesh, at: Vector3, r: float, s: Surf, sides: int = 8) -> void:
	m.lathe(PackedVector2Array([Vector2(r * 0.6, -r * 0.3), Vector2(r, 0.0), Vector2(r * 0.8, r * 0.42),
		Vector2(0, r * 0.62)]), sides, at, s)


## A broad-leaf tree on buttress roots: an umbrella of canopy blobs, a canopy in two tiers, or a crown
## of big drooping leaves.
static func _jungle_tree(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var bark := _rock(c.deep, 1.5)
	var bark_lit := _rock(c.deep.lerp(c.rock, 0.5), 1.5)
	var leaf := _flat(c.life, true)
	var leaf_dark := _flat(c.life_dark, true)
	var tall := _f(rng, 3.3, 3.8) * (1.1 if v == 2 else 1.0)
	var bend := Vector2(_f(rng, -0.4, 0.4), _f(rng, -0.4, 0.4))
	var rings: Array[Vector4] = [Vector4(0.42, -SINK, 0, 0), Vector4(0.3, 0.7, bend.x * 0.1, bend.y * 0.1),
		Vector4(0.24, tall * 0.55, bend.x * 0.5, bend.y * 0.5), Vector4(0.2, tall, bend.x, bend.y)]
	_stack(m, rng, Vector3.ZERO, rings, 6, 0.1, [bark, bark_lit, bark] as Array[Surf], null)
	var turn := _f(rng, 0.0, 360.0)
	for k: int in 4:
		var a := turn + 90.0 * k + _f(rng, -15.0, 15.0)
		var out := _at(_f(rng, 0.75, 0.95), a, -SINK)
		var up := _at(0.2, a, 0.85)
		var low := _at(0.2, a, -SINK)
		var side := _at(0.07, a + 90.0, 0.0)
		var inside := _at(0.0, a, 0.3)
		_tri(m, low + side, out, up + side, inside - side * 3.0, bark)
		_tri(m, low - side, up - side, out, inside + side * 3.0, bark)
		_tri(m, up + side, out, up - side, inside, bark_lit)
	var top := Vector3(bend.x, tall, bend.y)
	match v:
		0:
			_blob(m, top + Vector3(0, 0.1, 0), _f(rng, 1.3, 1.5), leaf)
			_blob(m, top + _at(0.95, turn + 40.0, -0.25), 0.85, leaf_dark)
			_blob(m, top + _at(0.9, turn + 200.0, -0.2), 0.8, leaf_dark)
		1:
			_blob(m, top + _at(0.3, turn, -0.75), _f(rng, 1.4, 1.6), leaf_dark)
			_blob(m, top + Vector3(0, 0.35, 0), _f(rng, 0.9, 1.05), leaf)
		_:
			_blob(m, top, 0.55, leaf_dark, 6)
			for k: int in 7:
				var dir := _at(1.0, turn + 360.0 * k / 7.0 + _f(rng, -10.0, 10.0), 0.0)
				var reach := _f(rng, 1.4, 1.75)
				_blade(m, top + Vector3.UP * 0.15, top + dir * reach * 0.5 + Vector3.UP * 0.55, top + dir * reach - Vector3.UP * 0.25,
					0.55, Vector3.UP, leaf if k % 2 == 0 else leaf_dark, leaf_dark)


## A giant fern: seven arching fronds round a curled fiddlehead; a tree fern on a short trunk; or a low
## spread of nine fronds.
static func _giant_fern(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var frond := _flat(c.life)
	var dark := _flat(c.life_dark)
	var trunk := _rock(c.deep, 1.5)
	var turn := _f(rng, 0.0, 360.0)
	var base := Vector3(0, 0.15, 0)
	var count := 7
	var reach := _f(rng, 1.15, 1.35)
	var rise := _f(rng, 0.9, 1.1)
	if v == 1:
		var tall := _f(rng, 0.8, 1.0)
		_stack(m, rng, Vector3.ZERO, [Vector4(0.24, -SINK, 0, 0), Vector4(0.18, tall * 0.6, 0, 0), Vector4(0.2, tall, 0, 0)]
			as Array[Vector4], 5, 0.1, [trunk] as Array[Surf], dark)
		base = Vector3(0, tall, 0)
		count = 6
		reach *= 0.9
		rise *= 0.6
	elif v == 2:
		count = 9
		rise *= 0.6
		reach *= 1.05
	else:
		_lump(m, rng, Vector3.ZERO, 0.28, 0.25, 5, dark, frond)
	for k: int in count:
		var dir := _at(1.0, turn + 360.0 * k / count + _f(rng, -12.0, 12.0), 0.0)
		var r := reach * _f(rng, 0.85, 1.0)
		_blade(m, base, base + dir * r * 0.5 + Vector3.UP * rise, base + dir * r + Vector3.UP * rise * 0.25 - Vector3.UP * 0.1,
			0.42, Vector3.UP, frond if k % 2 == 0 else dark, dark)
	if v == 0:
		_tube(m, PackedVector3Array([base, base + Vector3(0.05, 0.55, 0), base + Vector3(0.22, 0.75, 0),
			base + Vector3(0.3, 0.6, 0.0)]), PackedFloat32Array([0.07, 0.07, 0.08, 0.0]), 4, [dark, frond] as Array[Surf],
			Vector3.FORWARD)


## A fat flower: a rafflesia flat on the ground with a glowing well; a tall bulb on a stalk; or a
## pitcher plant with its lid.
static func _bloom(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var petal := _flat(c.accent)
	var petal_dark := _flat(c.accent.darkened(0.3))
	var leaf := _flat(c.life)
	var heart := Surf.make(MaterialKit.Layer.GLOW, c.glows[0], 1.0, Surf.UNLIT, true)
	var turn := _f(rng, 0.0, 360.0)
	match v:
		0:
			for k: int in 5:
				var dir := _at(1.0, turn + 72.0 * k, 0.0)
				var reach := _f(rng, 0.45, 0.55)
				_blade(m, dir * 0.08 + Vector3.UP * 0.12, dir * reach * 0.55 + Vector3.UP * 0.12, dir * reach + Vector3.UP * 0.1,
					0.36, Vector3.UP, petal, petal_dark)
			m.prism(0.15, 0.12, 0.2, 5, Vector3(0, -SINK, 0), heart)
		1:
			var tall := _f(rng, 0.5, 0.65)
			_tube(m, PackedVector3Array([Vector3(0, -SINK, 0), Vector3(0.05, tall * 0.5, 0), Vector3(0, tall, 0)]),
				PackedFloat32Array([0.05, 0.045, 0.045]), 3, [leaf] as Array[Surf])
			m.orb(0.17, 6, 3, Vector3(0, tall + 0.12, 0), petal)
			for k: int in 2:
				var dir := _at(1.0, turn + 180.0 * k, 0.0)
				_blade(m, Vector3(0, 0.02, 0), dir * 0.2 + Vector3.UP * 0.2, dir * 0.38 + Vector3.UP * 0.08, 0.16, Vector3.UP, leaf,
					leaf)
		_:
			var tall := _f(rng, 0.55, 0.7)
			m.lathe(PackedVector2Array([Vector2(0.12, 0), Vector2(0.21, tall * 0.4), Vector2(0.13, tall * 0.85),
				Vector2(0.17, tall)]), 6, Vector3(0, -SINK, 0), petal)
			var rim := Vector3(0, tall - SINK, 0)
			var dir := _at(1.0, turn, 0.0)
			_blade(m, rim - dir * 0.1, rim + dir * 0.05 + Vector3.UP * 0.2, rim + dir * 0.12 + Vector3.UP * 0.3, 0.26, dir,
				petal_dark, petal_dark)
			_blade(m, Vector3(0, 0.02, 0), -dir * 0.2 + Vector3.UP * 0.15, -dir * 0.4 + Vector3.UP * 0.04, 0.16, Vector3.UP,
				leaf, leaf)


## A vine-wrapped stump with a jagged broken top; a fallen log under vines; or a stump with a flower.
static func _vine_stump(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var bark := _rock(c.deep, 1.5)
	var wood := _flat(c.pale.lerp(c.ground_light, 0.4))
	var vine := _flat(c.life_dark)
	var leaf := _flat(c.life)
	var turn := _f(rng, 0.0, 360.0)
	var tall := _f(rng, 0.75, 0.95)
	if v == 1:
		var yaw := deg_to_rad(turn)
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		var length := _f(rng, 1.1, 1.3)
		_tube(m, PackedVector3Array([-along * length + Vector3.UP * 0.22, Vector3.UP * 0.27, along * length + Vector3.UP * 0.22]),
			PackedFloat32Array([0.34, 0.36, 0.32]), 6, [bark] as Array[Surf], Vector3.UP, 1.0, true)
		tall = 0.6
	else:
		var r := 0.45
		var lower := _ring(Vector3(0, -SINK, 0), r * 1.15, 7, rng, 0.1)
		var mid := _ring(Vector3(0, tall * 0.5, 0), r, 7, rng, 0.1)
		var top := PackedVector3Array()
		for j: int in 7:
			var p := _ring(Vector3(0, tall, 0), r * 0.95, 7, rng, 0.05)[j]
			top.append(p + Vector3.UP * (0.25 if j % 2 == 0 else -0.05) * _f(rng, 0.6, 1.0))
		_band(m, lower, mid, bark, Vector3(0, tall * 0.25, 0))
		_band(m, mid, top, bark, Vector3(0, tall * 0.75, 0))
		_band(m, top, PackedVector3Array([Vector3(0, tall - 0.1, 0)]), wood, Vector3(0, tall - 1.0, 0))
	for k: int in 2:
		var points := PackedVector3Array()
		var radii := PackedFloat32Array()
		var start := turn + 180.0 * k
		for j: int in 6:
			var t := j / 5.0
			var r := (0.55 if v != 1 else 0.4) - 0.05 * t
			points.append(_at(r, start + 200.0 * t, -0.05 + (tall + 0.05) * t))
			radii.append(0.07 if j < 5 else 0.0)
		_tube(m, points, radii, 3, [vine] as Array[Surf])
		_blade(m, points[2], points[2] + _at(0.2, start + 80.0, 0.15), points[2] + _at(0.4, start + 80.0, 0.05), 0.22,
			Vector3.UP, leaf, vine)
		_blade(m, points[4], points[4] + _at(0.2, start + 160.0, 0.15), points[4] + _at(0.4, start + 160.0, 0.05), 0.22,
			Vector3.UP, leaf, vine)
	if v == 2:
		var petal := _flat(c.accent)
		for k: int in 4:
			var dir := _at(1.0, turn + 90.0 * k + 45.0, 0.0)
			_blade(m, Vector3(0, tall + 0.08, 0), dir * 0.15 + Vector3.UP * (tall + 0.2), dir * 0.3 + Vector3.UP * (tall + 0.18),
				0.2, Vector3.UP, petal, petal)


# --- Giant: a world of cloud -----------------------------------------------------------

## A floating island of rock: a jagged cone hanging point down from a lit top, a crag of rock on the
## top and a tuft of cloud caught on it, bobbing, at `at` (its top's middle), `r` wide.
static func _island(m: LowPolyMesh, rng: SeededRng, at: Vector3, r: float, c: Colours, phase: float) -> Vector3:
	var side := _bob(_rock(c.rock), phase)
	var top := _bob(_rock(c.rock_lit), phase)
	var deep := r * _f(rng, 1.3, 1.6)
	var rings: Array[Vector4] = [Vector4(0, -deep, _f(rng, -0.15, 0.15), 0), Vector4(r * 0.55, -deep * 0.5, 0, 0),
		Vector4(r * 0.95, -0.12, 0, 0), Vector4(r * 0.85, 0.08, 0, 0)]
	_stack(m, rng, at, rings, 7, 0.14, [side, side, top] as Array[Surf], top, _f(rng, 0.0, TAU))
	_lump(m, rng, at + Vector3(r * 0.3, 0.08 + SINK, -r * 0.1), r * 0.32, r * 0.5, 5, side, top, Vector2.ONE, true)
	m.dome(r * 0.42, r * 0.3, 8, 2, at + Vector3(-r * 0.25, 0.05, r * 0.25), _bob(_flat(c.pale, true), phase))
	return at + Vector3(rings[0].z, -deep, 0)


## A tether from an anchor stone (a glowing pool at its foot) up to a floating island's point.
static func _tether(m: LowPolyMesh, rng: SeededRng, anchor: Vector3, to: Vector3, c: Colours) -> void:
	var cable := _flat(c.deep)
	var glow := _glow(c.glows[1])
	var mid := (anchor + to) * 0.5 + Vector3(0.15, 0, 0.1)
	_tube(m, PackedVector3Array([anchor + Vector3.UP * 0.25, mid, to + Vector3.UP * 0.15]),
		PackedFloat32Array([0.07, 0.07, 0.07]), 4, [cable, glow] as Array[Surf])
	_lump(m, rng, anchor, 0.32, 0.38, 5, _rock(c.rock), _rock(c.rock_lit))
	_pool(m, rng, anchor, 0.55, 6, glow)


## A shard of rock floating high and tethered to an anchor stone; two of them; or one great island
## with a crag of rock rising off it and a streamer of cloud.
static func _tethered_shard(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var turn := _f(rng, 0.0, 360.0)
	var high := _f(rng, 3.0, 3.4)
	if v == 1:
		var tip1 := _island(m, rng, _at(0.5, turn, high), 0.75, c, 0.0)
		_tether(m, rng, _at(1.3, turn + 20.0, 0.0), tip1, c)
		var tip2 := _island(m, rng, _at(0.8, turn + 180.0, high * 0.7), 0.5, c, 0.5)
		_tether(m, rng, _at(1.4, turn + 160.0, 0.0), tip2, c)
	else:
		var r := 1.0 if v == 0 else 1.15
		var tip := _island(m, rng, Vector3(0, high, 0), r, c, 0.25)
		_tether(m, rng, _at(1.2, turn, 0.0), tip, c)
		if v == 2:
			var crag: Array[Vector4] = [Vector4(0.3, 0.0, 0, 0), Vector4(0.2, 0.55, 0.05, 0), Vector4(0, 0.95, 0.12, 0.05)]
			_stack(m, rng, Vector3(-0.2, high + 0.05, -0.15), crag, 5, 0.15,
				[_bob(_rock(c.rock), 0.25), _bob(_rock(c.rock_lit), 0.25)] as Array[Surf], null, _f(rng, 0.0, TAU))
			m.dome(0.3, 0.22, 7, 2, Vector3(0.55, high + 0.35, 0.3), _bob(_flat(c.pale, true), 0.6))


## A gas vent: a banded chimney with an irregular glowing mouth under a puff of cloud; three vents; or a
## low ragged fumarole round a glowing pool.
static func _vent_stack(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var bands: Array[Surf] = [_rock(c.rock), _flat(c.ground_light), _rock(c.rock_lit)]
	var lip := _rock(c.rock_lit)
	var mouth := _glow(c.glows[0])
	var puff := _flat(c.pale, true)
	var turn := _f(rng, 0.0, 360.0)
	if v == 2:
		for k: int in 5:
			var a := turn + 72.0 * k + _f(rng, -15.0, 15.0)
			_lump(m, rng, _at(_f(rng, 0.6, 0.8), a, 0.0), _f(rng, 0.22, 0.32), _f(rng, 0.3, 0.55), 5, bands[0], lip,
				Vector2.ONE, true)
		_pool(m, rng, Vector3.ZERO, 0.55, 7, mouth)
		m.dome(0.3, 0.25, 7, 2, _at(0.2, turn + 60.0, 0.85), _bob(puff, 0.4))
		return
	var count := 3 if v == 1 else 1
	for k: int in count:
		var tall := _f(rng, 1.4, 1.7) * (1.0 if k == 0 else _f(rng, 0.45, 0.65))
		var r := 0.48 * (1.0 if k == 0 else 0.62)
		var foot := _at(0.0 if k == 0 else 0.75, turn + 150.0 * k, 0.0)
		var rings: Array[Vector4] = [Vector4(r * 1.15, -SINK, 0, 0), Vector4(r * 0.85, tall * 0.45, 0, 0),
			Vector4(r * 0.7, tall * 0.85, 0, 0), Vector4(r * 0.82, tall, 0, 0)]
		_stack(m, rng, foot, rings, 7, 0.12, [bands[0], bands[1], lip] as Array[Surf], null)
		_pool(m, rng, foot + Vector3(0, tall - 0.05, 0), r * 0.62, 6, mouth)
		if k == 0 and v == 0:
			m.dome(0.36, 0.3, 8, 2, foot + Vector3(0.2, tall + 0.45, 0.1), _bob(puff, 0.0))


## Comic cloud puffs lying on the ground: two, three, or a long low bank.
static func _cloud_puff(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var white := _flat(c.pale, true)
	var shade := _flat(c.pale.lerp(c.ground_light, 0.45), true)
	var turn := _f(rng, 0.0, 360.0)
	match v:
		0:
			m.dome(_f(rng, 0.5, 0.6), 0.5, 8, 2, Vector3(0, -SINK, 0), white)
			m.dome(0.36, 0.32, 8, 2, _at(0.45, turn, -SINK), shade)
		1:
			for k: int in 3:
				var r := [0.42, 0.34, 0.3][k] as float
				m.dome(r, r * 0.9, 6, 2, _at(0.0 if k == 0 else 0.42, turn + 140.0 * k, -SINK), white if k != 1 else shade)
		_:
			for k: int in 2:
				m.dome(0.4, 0.34, 7, 2, _at(0.32 * (2 * k - 1), turn, -SINK), white if k == 0 else shade)


## A bank of cloud standing proud of a cloud sea (BaseView._build_cloud_banks), not one of a kind's
## props: rounded lobes piled up, nearer and lower ones over further and higher ones, the lowest
## widest and sunk into the deck: a round pile (`variant` 0), a long bank (1) or a small knot (2),
## varied by `seed`. The lobes are tinted by their height in three steps from the deck's body tone
## `body` at the bottom to its billows' `top`, and the toon's bands shade each from the light; each
## bobs on a phase of its own. Its origin at the deck's surface, +Y up; it reaches BANK_SINK below,
## where its lowest lobes are cut off, open underneath.
## Any thread.
static func cloud_bank(variant: int, top: Color, body: Color, seed: int) -> Prop:
	var made := Prop.new()
	made.name = "cloud_bank"
	made.kind = "giant"
	made.role = Role.LANDMARK
	made.variant = posmod(variant, 3)
	var rng := SeededRng.new(Sector.mix(Sector.mix(BANK_SALT, made.variant), seed))
	# Each lobe: its middle and its radius.
	var lobes: Array[Vector4] = []
	match made.variant:
		0:
			var turn := _f(rng, 0.0, 360.0)
			for k: int in 6:
				lobes.append(_lobe_at(_at(_f(rng, 0.95, 1.15), turn + 60.0 * k, _f(rng, 0.0, 0.15)), _f(rng, 0.7, 0.9)))
			for k: int in 3:
				lobes.append(_lobe_at(_at(_f(rng, 0.4, 0.55), turn + 30.0 + 120.0 * k, _f(rng, 0.5, 0.65)), _f(rng, 0.65, 0.8)))
			lobes.append(_lobe_at(Vector3(_f(rng, -0.15, 0.15), _f(rng, 1.0, 1.15), _f(rng, -0.15, 0.15)), _f(rng, 0.6, 0.7)))
		1:
			var count := 7
			for k: int in count:
				var t := (k - (count - 1) * 0.5) / ((count - 1) * 0.5)
				var swell := 1.0 - t * t
				lobes.append(_lobe_at(Vector3(t * 2.4, 0.05 + 0.35 * swell, _f(rng, -0.2, 0.2)), 0.5 + 0.4 * swell))
			for k: int in 3:
				var t := (k - 1) * 0.55
				lobes.append(_lobe_at(Vector3(t * 1.6 + _f(rng, -0.2, 0.2), 0.75 + _f(rng, 0.0, 0.2), _f(rng, -0.3, 0.0)),
					_f(rng, 0.55, 0.7)))
		_:
			lobes.append(_lobe_at(Vector3(0.0, 0.35, 0.0), _f(rng, 0.65, 0.75)))
			var turn := _f(rng, 0.0, 360.0)
			for k: int in 3:
				lobes.append(_lobe_at(_at(_f(rng, 0.55, 0.7), turn + 120.0 * k, 0.0), _f(rng, 0.45, 0.55)))
	var highest := 0.0
	for lobe: Vector4 in lobes:
		highest = maxf(highest, lobe.y + lobe.w * BANK_SQUASH)
	var m := LowPolyMesh.new()
	m.upright = true
	for k: int in lobes.size():
		var lobe := lobes[k]
		var step := clampi(floori((lobe.y + lobe.w * BANK_SQUASH) / highest * 3.0), 0, 2)
		var tint := body.lerp(top, step / 2.0)
		# Cut off at BANK_SINK under the deck: nothing of it lower, so its outline never shows through.
		var middle := lobe.y - BANK_SINK
		var from := asin(clampf((-BANK_SINK - middle) / (lobe.w * BANK_SQUASH), -1.0, 1.0))
		var profile := PackedVector2Array()
		for r: int in BANK_RINGS + 1:
			var a := lerpf(from, PI * 0.5, float(r) / BANK_RINGS)
			profile.append(Vector2(lobe.w * cos(a), lobe.w * BANK_SQUASH * sin(a)))
		if from <= -PI * 0.5:
			profile[0].x = 0.0
		profile[BANK_RINGS].x = 0.0
		m.lathe(profile, BANK_SIDES, Vector3(lobe.x, middle, lobe.z),
			_bob(_flat(tint, true), float(k) / lobes.size()), Vector3(0.0, _f(rng, 0.0, 360.0), 0.0))
	made.body = m.to_arrays()
	made.outline = m.to_outline_arrays()
	made.triangles = m.triangle_count()
	made.floats = true
	for arrays: Array in [made.body, made.outline]:
		LowPolyMesh.stamp_flags(arrays, Surf.SPREAD)
	var vertices: PackedVector3Array = made.body[Mesh.ARRAY_VERTEX]
	made.bottom = INF
	for v: Vector3 in vertices:
		made.radius = maxf(made.radius, Vector2(v.x, v.z).length())
		made.height = maxf(made.height, v.y)
		made.bottom = minf(made.bottom, v.y)
	return made


static func _lobe_at(at: Vector3, radius: float) -> Vector4:
	return Vector4(at.x, at.y, at.z, radius)


## Storm rods, a storm world's lightning conductors: a thin bent spire of weathered rock banded in its
## strata, forked at the top, an arc crackling between the fork's tips; two bent spires with the arc
## between them; or a pair of thin wind-carved fins, curved like sails, the arc between their crests.
static func _storm_rods(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var weathered: Array[Surf] = [_rock(c.rock), _rock(c.rock_lit), _rock(c.deep.lerp(c.rock, 0.5)), _rock(c.rock_lit)]
	var spark := Parts.spark(c.glows[0].lerp(Color.WHITE, 0.4))
	var turn := _f(rng, 0.0, 360.0)
	_lump(m, rng, Vector3.ZERO, 0.5, 0.3, 5, _rock(c.rock), _rock(c.rock_lit))
	var tips: Array[Vector3] = []
	if v == 2:
		for k: int in 2:
			var a := turn + 180.0 * k
			var foot := _at(0.28, a, -SINK)
			var tall := _f(rng, 1.3, 1.6) * (1.0 if k == 0 else 0.8)
			var sweep := _at(0.25, a + 90.0, 0.0)
			var across := _at(0.32, a + 90.0, 0.0).normalized()
			var spine := PackedVector3Array()
			for j: int in 4:
				var t := j / 3.0
				spine.append(foot + Vector3.UP * tall * t + sweep * t * t + _at(0.12, a, 0.0) * sin(t * PI))
			# A fin: a thin slab round the spine, wide at its foot and narrowing to its crest.
			var widths: Array[float] = [0.34, 0.4, 0.34, 0.16]
			for j: int in 3:
				var w0 := widths[j]
				var w1 := widths[j + 1]
				var s := weathered[j % weathered.size()]
				var thin := _at(0.06, a, 0.0)
				var corners: Array[Vector3] = [spine[j] - across * w0, spine[j] + across * w0, spine[j + 1] + across * w1,
					spine[j + 1] - across * w1]
				for side: float in [1.0, -1.0]:
					var off := thin * side
					_tri(m, corners[0] + off, corners[1] + off, corners[2] + off, (spine[j] + spine[j + 1]) * 0.5 - off * 4.0, s)
					_tri(m, corners[0] + off, corners[2] + off, corners[3] + off, (spine[j] + spine[j + 1]) * 0.5 - off * 4.0, s)
				for e: int in 4:
					var p := corners[e]
					var q := corners[(e + 1) % 4]
					_tri(m, p + thin, p - thin, q - thin, (spine[j] + spine[j + 1]) * 0.5, s)
					_tri(m, p + thin, q - thin, q + thin, (spine[j] + spine[j + 1]) * 0.5, s)
			tips.append(spine[3])
	else:
		var count := 1 if v == 0 else 2
		for k: int in count:
			var a := turn + 180.0 * k
			var foot := _at(0.0 if count == 1 else 0.3, a, -SINK)
			var tall := _f(rng, 1.6, 1.9) * (1.0 if k == 0 else 0.8)
			var bend := _at(_f(rng, 0.12, 0.22), a + _f(rng, 60.0, 120.0), 0.0)
			var lean := _at(0.15 if count == 2 else 0.0, a, 0.0)
			var spine := PackedVector3Array([foot, foot + Vector3.UP * tall * 0.35 + bend * 0.6,
				foot + Vector3.UP * tall * 0.7 + bend + lean * 0.5, foot + Vector3.UP * tall + bend * 0.6 + lean])
			_tube(m, spine, PackedFloat32Array([0.16, 0.11, 0.09, 0.08]), 5, weathered, Vector3.UP)
			if count == 1:
				# The fork: two short prongs out of the top, apart along the bend's side.
				var top := spine[3]
				for s: float in [1.0, -1.0]:
					var prong := top + _at(0.22, a + 90.0 * s, 0.35)
					_tube(m, PackedVector3Array([top - Vector3.UP * 0.05, top + _at(0.1, a + 90.0 * s, 0.18), prong]),
						PackedFloat32Array([0.07, 0.06, 0.0]), 4, [weathered[3]] as Array[Surf])
					tips.append(prong)
			else:
				_tube(m, PackedVector3Array([spine[3], spine[3] + Vector3.UP * 0.25]), PackedFloat32Array([0.08, 0.0]), 4,
					[weathered[3]] as Array[Surf])
				tips.append(spine[3] + Vector3.UP * 0.2)
	Parts.arc(m, tips[0], tips[1], 3, 0.06, spark)


# --- Ice --------------------------------------------------------------------------------

## Ice: pale blue-white whatever the planet, a hint of its hue in the shadows, flat painted (no glow,
## no crystal facets), glossy.
static func _ice_surf(c: Colours) -> Surf:
	return Surf.make(MaterialKit.Layer.FLAT, c.ice, 1.0, Surf.GLOSSY)


static func _ice_shade(c: Colours) -> Surf:
	return Surf.make(MaterialKit.Layer.FLAT, c.ice_shade, 1.0, Surf.GLOSSY)



## A cluster of seracs: blocky columns of ice, cut flat or stepped on top and capped in snow, their
## feet in the shade's tone; in a ring, a row, or round one tall block; a drift at their feet.
static func _ice_spire(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var ice := _ice_surf(c)
	var shade := _ice_shade(c)
	var snow := _flat(c.pale.lerp(Color.WHITE, 0.6))
	var turn := _f(rng, 0.0, 360.0)
	var count := [4, 5, 4][v] as int
	for k: int in count:
		var tall := _f(rng, 2.6, 3.4) * (1.0 if k == 0 else _f(rng, 0.45, 0.8))
		var dist := 0.0 if k == 0 else (_f(rng, 0.65, 0.9) if v != 1 else 0.62 * k - 0.3)
		var foot := _at(dist, turn + (360.0 * k / count if v != 1 else 0.0), 0.0)
		var r := _f(rng, 0.42, 0.52) * (1.0 if k == 0 else 0.75)
		var slant := _f(rng, -0.25, 0.25) * r
		var rings: Array[Vector4] = [Vector4(r, -SINK, 0, 0), Vector4(r * 0.92, tall * 0.4, 0, 0),
			Vector4(r * 0.85, tall * 0.88, 0.04, 0), Vector4(r * 0.8, tall + slant, 0.06, 0)]
		var yaw := _f(rng, 0.0, TAU)
		_stack(m, rng, foot, rings, 4, 0.1, [shade, ice, ice] as Array[Surf], null, yaw)
		# The snow cap: a low rounded lump over the block's top.
		_lump(m, rng, foot + Vector3(0.05, tall + slant * 0.5 - 0.05 + SINK, 0), r * 0.95, r * 0.35, 5, snow, snow,
			Vector2.ONE, true)
	_lump(m, rng, _at(0.8, turn + 200.0, 0.0), 0.75, 0.35, 6, snow, snow, Vector2(1.4, 0.8))


## A boulder under a snow cap with icicles; a boulder in a rounded wind-cut shell of ice; or two
## capped boulders.
static func _frozen_boulder(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock)
	var lit := _rock(c.rock_lit)
	var snow := _flat(c.pale.lerp(Color.WHITE, 0.6))
	var ice := _ice_surf(c)
	var r := _f(rng, 0.7, 0.85)
	var turn := _f(rng, 0.0, 360.0)
	if v == 1:
		m.lathe(PackedVector2Array([Vector2(r * 1.15, 0), Vector2(r * 1.1, r * 0.55), Vector2(r * 0.7, r * 1.0),
			Vector2(0, r * 1.12)]), 10, Vector3(0, -SINK, 0), Surf.make(MaterialKit.Layer.FLAT, c.ice, 1.0, Surf.GLOSSY, true))
		_lump(m, rng, _at(r * 0.85, turn, 0.0), r * 0.4, r * 0.4, 5, side, lit)
		_lump(m, rng, Vector3(0.05, r * 1.0 + SINK - 0.08, 0), r * 0.5, r * 0.2, 5, snow, snow, Vector2.ONE, true)
		return
	var count := 1 if v == 0 else 2
	for k: int in count:
		var size := r * (1.0 if k == 0 else 0.6)
		var foot := _at(0.0 if k == 0 else r * 1.15, turn, 0.0)
		_lump(m, rng, foot, size, size * 0.95, 6, side, lit)
		_lump(m, rng, foot + Vector3(0, size * 0.62 + SINK, 0), size * 0.78, size * 0.42, 6, snow, snow)
	for k: int in 2:
		var at := _at(r * 0.85, turn + 70.0 + 50.0 * k, r * 0.55)
		m.lathe(PackedVector2Array([Vector2(0.08, 0), Vector2(0, 0.35)]), 4, at, ice, Vector3(180.0, 0, 0))


## A slab of clear ice tilted out of the ground, snow on its top edge; two leaning together; or a
## cracked flat slab with a block of ice.
static func _ice_slab(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var ice := _ice_surf(c)
	var shade := _ice_shade(c)
	var snow := _flat(c.pale.lerp(Color.WHITE, 0.6))
	var yaw := _f(rng, 0.0, 360.0)
	match v:
		0:
			m.box_chamfered(Vector3(0.8, 0.2, 0.75), 0.05, Vector3(0, -SINK, 0), ice, Vector3(_f(rng, 50.0, 62.0), yaw, 0))
			_lump(m, rng, _at(0.4, -yaw + 90.0, 0.0), 0.2, 0.2, 4, snow, snow, Vector2.ONE, true)
		1:
			m.box(Vector3(0.75, 0.16, 0.8), _at(0.22, -yaw, -SINK), ice, Vector3(-50.0, yaw + 90.0, 0))
			m.box(Vector3(0.7, 0.16, 0.75), _at(0.22, -yaw + 180.0, -SINK), shade, Vector3(-50.0, yaw + 270.0, 0))
		_:
			m.box(Vector3(0.6, 0.2, 0.9), _at(0.32, -yaw, -SINK), ice, Vector3(6.0, yaw, 4.0))
			m.box(Vector3(0.5, 0.18, 0.8), _at(0.32, -yaw + 180.0, -SINK), shade, Vector3(-8.0, yaw + 10.0, 0))
			m.box_chamfered(Vector3(0.3, 0.32, 0.3), 0.05, Vector3(0, -SINK, 0), ice, Vector3(8, yaw + 30.0, 0))


## A wind-carved snow drift with a cornice; two drifts; or a drift with a block of ice frozen in it.
static func _snow_drift(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var snow := _flat(c.pale.lerp(Color.WHITE, 0.6))
	var shade := _flat(c.ice_shade)
	var yaw := _f(rng, 0.0, TAU)
	var count := 2 if v == 1 else 1
	for k: int in count:
		var length := _f(rng, 1.1, 1.3) * (1.0 if k == 0 else 0.6)
		var foot := Vector3(sin(yaw), 0, cos(yaw)) * 0.75 * k
		var rings: Array[Vector4] = [Vector4(length, -SINK, 0, 0), Vector4(length * 0.85, 0.25, 0, 0),
			Vector4(length * 0.5, 0.5 * (1.0 if k == 0 else 0.7), 0, 0), Vector4(0, 0.55 * (1.0 if k == 0 else 0.7), 0.2, 0)]
		_stack(m, rng, foot, rings, 7, 0.1, [shade, snow, snow] as Array[Surf], null, yaw, Vector2(1.0, 0.42))
	m.wedge(Vector3(1.1, 0.16, 0.3), Vector3(cos(yaw) * 0.1, 0.42, -sin(yaw) * 0.1) - Vector3(sin(yaw), 0, cos(yaw)) * 0.1,
		snow, Vector3(-8.0, rad_to_deg(yaw), 0))
	if v == 2:
		m.box_chamfered(Vector3(0.4, 0.5, 0.35), 0.05, Vector3(cos(yaw) * 0.6, -SINK, -sin(yaw) * 0.6), _ice_surf(c),
			Vector3(18.0, rad_to_deg(yaw) + 30.0, 0))


# --- Molten -----------------------------------------------------------------------------

## A cluster of hexagonal basalt columns of stepped heights, dark, their tops lit, lava in the cracks
## at their foot (a bright body, a white-hot core); in a tight honeycomb, a stepped line, or a ring
## round a lava pool.
static func _basalt_columns(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.deep.darkened(0.3))
	var top := _rock(c.deep.lerp(c.rock_lit, 0.5))
	var turn := _f(rng, 0.0, 360.0)
	var r := 0.3
	var spots: Array[Vector2] = []
	match v:
		0:
			spots = [Vector2.ZERO]
			for k: int in 6:
				spots.append(Vector2.from_angle(deg_to_rad(turn + 60.0 * k + 30.0)) * r * 1.75)
			spots.append(Vector2.from_angle(deg_to_rad(turn + 30.0)) * r * 3.5)
		1:
			for k: int in 7:
				spots.append(Vector2.from_angle(deg_to_rad(turn)) * (k - 3) * r * 1.75
					+ Vector2.from_angle(deg_to_rad(turn + 90.0)) * (r * 0.9 if k % 2 == 1 else 0.0))
		_:
			for k: int in 7:
				spots.append(Vector2.from_angle(deg_to_rad(turn + 360.0 * k / 7.0)) * r * 2.9)
			_pool(m, rng, Vector3.ZERO, 0.72, 7, Surf.make(MaterialKit.Layer.GLOW, c.lava, 1.0, Surf.UNLIT | Surf.PULSE, false))
			_pool(m, rng, Vector3.UP * 0.012, 0.42, 6, Surf.make(MaterialKit.Layer.GLOW, c.hot, 1.0, Surf.UNLIT | Surf.PULSE,
				false))
	for k: int in spots.size():
		var s := spots[k]
		var tall := 0.0
		match v:
			0:
				tall = 3.2 - 1.6 * s.length() / (r * 3.5) + _f(rng, -0.35, 0.2)
			1:
				tall = 3.0 - absf(k - 3.0) * 0.55 + _f(rng, -0.25, 0.25)
			_:
				tall = _f(rng, 1.2, 3.0)
		var foot := Vector3(s.x, -SINK, s.y)
		m.lathe(PackedVector2Array([Vector2(r, 0), Vector2(r, tall)]), 6, foot, side, Vector3(0, turn, 0))
		m.disc(r, 6, foot + Vector3(0, tall, 0), top, Vector3(_f(rng, -6.0, 6.0), turn, _f(rng, -6.0, 6.0)))
	if v != 2:
		for k: int in 2:
			var a := turn + 150.0 * k + 30.0
			_crack(m, rng, _at(0.55, a, 0.0), _at(1.75, a + 15.0, 0.0), 0.55, 4, c.lava, c.hot, 0.55)


## A cinder cone of dark crust with a throat of lava white-hot at its heart, a broad lava run down its
## side and out over the ground; a pair of cones; or a squat cone breached on one side.
static func _vent_cone(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var crust := _rock(c.deep.darkened(0.3))
	var rim := _rock(c.deep)
	var lava := Surf.make(MaterialKit.Layer.GLOW, c.lava, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var heart := Surf.make(MaterialKit.Layer.GLOW, c.hot, 1.0, Surf.UNLIT | Surf.PULSE, true)
	var turn := _f(rng, 0.0, 360.0)
	var count := 2 if v == 1 else 1
	for k: int in count:
		var r := _f(rng, 0.95, 1.1) * (1.0 if k == 0 else 0.55) * (1.15 if v == 2 else 1.0)
		var tall := r * (0.95 if v != 2 else 0.6)
		var foot := _at(0.0 if k == 0 else 1.0, turn + 120.0, -SINK)
		var sides := 8 if k == 0 else 6
		m.lathe(PackedVector2Array([Vector2(r, 0), Vector2(r * 0.7, tall * 0.45)]), sides, foot, crust)
		m.lathe(PackedVector2Array([Vector2(r * 0.7, tall * 0.45), Vector2(r * 0.44, tall), Vector2(r * 0.3, tall * 0.92)]),
			sides, foot, rim)
		m.disc(r * 0.38, sides, foot + Vector3(0, tall * 0.9, 0), lava)
		m.disc(r * 0.24, sides - 2, foot + Vector3(0, tall * 0.9 + 0.02, 0), heart)
		if k == 0:
			# The run: from the throat's lip down the cone's flank and out over the ground, lying on the
			# cone's surface (its height at each distance out) a little over it.
			var dir := _at(1.0, turn, 0.0)
			var points := PackedVector3Array()
			var ups := PackedVector3Array()
			var outs: Array[float] = [0.5, 0.72, 1.0, 1.3, 1.6]
			for d: float in outs:
				var y := 0.0
				if d < 0.7:
					y = lerpf(tall, tall * 0.45, (d - 0.44) / 0.26)
				elif d < 1.0:
					y = lerpf(tall * 0.45, 0.0, (d - 0.7) / 0.3)
				var up := (dir * (0.9 if d < 1.0 else 0.0) + Vector3.UP).normalized()
				points.append(foot + dir * r * d + Vector3.UP * (maxf(y, 0.0) + SINK) + up * 0.05)
				ups.append(up)
			_lava_strip(m, points, ups, r * 0.75, c)


## Glossy obsidian shards: dark glass with a pale glint along their tips, standing round a lava crack
## glowing white-hot; three, two crossed, or a cluster.
static func _obsidian_shard(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var glass := Surf.make(MaterialKit.Layer.OBSIDIAN, Color.from_ok_hsl(c.rock.ok_hsl_h, 0.55, 0.95), 1.5, Surf.GLOSSY)
	var glint := Surf.make(MaterialKit.Layer.FLAT, Color.from_ok_hsl(c.rock.ok_hsl_h, 0.35, 0.93), 1.0, Surf.GLOSSY)
	var turn := _f(rng, 0.0, 360.0)
	var count := [3, 2, 3][v] as int
	for k: int in count:
		var length := _f(rng, 0.85, 1.05) * (1.0 if k == 0 else 0.7)
		var r := length * 0.24
		var foot := _at(0.0 if k == 0 else 0.2, turn + 120.0 * k, -SINK)
		var rot := Vector3(_f(rng, 10.0, 30.0) * (1.0 if v != 1 else 1.3), turn + 140.0 * k, 0)
		m.lathe(PackedVector2Array([Vector2(r, 0), Vector2(r * 0.8, length * 0.6)]), 4, foot, glass, rot)
		m.lathe(PackedVector2Array([Vector2(r * 0.8, length * 0.6), Vector2(0, length)]), 4, foot, glint, rot)
	_crack(m, rng, _at(0.38, turn + 60.0, 0.0), _at(0.65, turn + 240.0, 0.0), 0.24, 3, c.lava, c.hot, 0.6)


## Lava ropes lying in coils on the ground: broad flat flows of lava glowing bright, a white-hot core
## along each, dark crust only at their edges; two flows, two by a lava pool, or one long coil.
static func _lava_rope(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var turn := _f(rng, 0.0, 360.0)
	var count := [2, 2, 1][v] as int
	for k: int in count:
		var points := PackedVector3Array()
		var ups := PackedVector3Array()
		var steps := 5 if count > 1 else 8
		var length := 1.4 if count > 1 else 2.6
		var yaw := deg_to_rad(turn + 40.0 * k)
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		var side := Vector3(sin(yaw), 0, cos(yaw))
		for j: int in steps + 1:
			var t := float(j) / steps
			var wiggle := sin(t * TAU * (1.0 if count > 1 else 1.6) + k) * 0.2
			var p := along * (t - 0.5) * length + side * ((k - (count - 1) * 0.5) * 0.62 + wiggle)
			if count == 1:
				p = along * cos(t * 4.5) * (0.4 + 0.9 * t) * 0.75 + side * sin(t * 4.5) * (0.4 + 0.9 * t) * 0.75
			points.append(p + Vector3.UP * 0.08)
			ups.append(Vector3.UP)
		_lava_strip(m, points, ups, 0.72, c, 0.3 * k)
	if v == 1:
		_pool(m, rng, _at(0.8, turn + 90.0, 0.0), 0.45, 6, Surf.make(MaterialKit.Layer.GLOW, c.lava, 1.0,
			Surf.UNLIT | Surf.PULSE, false, false, 0.3))


# --- Crystal ----------------------------------------------------------------------------

## Two great crystals leaning in to cross over the gap between them, smaller ones at their feet; an
## arch of rock studded with crystals; or one giant leaning crystal over a cluster.
static func _crystal_arch(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var lit := _crystal(c.glows[0], true)
	var second := _crystal(c.glows[1], false)
	var side := _rock(c.rock)
	var top := _rock(c.rock_lit)
	var turn := _f(rng, 0.0, 360.0)
	var yaw := deg_to_rad(turn)
	var across := Vector3(cos(yaw), 0, -sin(yaw))
	match v:
		0:
			for k: int in 2:
				var s := 1.0 if k == 0 else -1.0
				var length := _f(rng, 3.6, 4.0) * (1.0 if k == 0 else 0.92)
				_shard(m, across * s * 1.25, length, 0.36, 6, lit if k == 0 else second, 22.0, turn + (-90.0 if k == 0 else 90.0))
				_lump(m, rng, across * s * 1.35, 0.55, 0.45, 5, side, top)
		1:
			var points := PackedVector3Array()
			var radii := PackedFloat32Array()
			for k: int in 7:
				var t := PI * k / 6.0
				points.append(-across * 1.5 * cos(t) + Vector3.UP * (2.6 * sin(t) - (SINK if k == 0 or k == 6 else 0.0)))
				radii.append(lerpf(0.42, 0.3, sin(t)))
			_tube(m, points, radii, 5, [side, top] as Array[Surf], Vector3(sin(yaw), 0, cos(yaw)), 0.85)
			for k: int in 4:
				var t := PI * (k + 0.5) / 4.0
				var at := -across * 1.5 * cos(t) + Vector3.UP * (2.6 * sin(t) + 0.15)
				_shard(m, at, _f(rng, 0.7, 1.0), 0.15, 4, lit if k % 2 == 0 else second, 25.0, turn + 180.0 * (k % 2))
		_:
			_shard(m, Vector3.ZERO, _f(rng, 3.8, 4.2), 0.5, 6, lit, 18.0, turn)
			_lump(m, rng, Vector3.ZERO, 0.75, 0.5, 6, side, top)
	for k: int in 3:
		_shard(m, _at(_f(rng, 0.6, 0.9), turn + 90.0 + 120.0 * k, 0.0), _f(rng, 0.8, 1.2), 0.18, 5,
			second if k % 2 == 0 else lit, _f(rng, 15.0, 30.0), turn + 90.0 + 120.0 * k)


## A cluster of crystals leaning out of a rock, in the glows by turns.
static func _crystal_cluster(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var colours: Array[Surf] = [_crystal(c.glows[0], true), _crystal(c.glows[1], false), _crystal(c.glows[2], true)]
	var turn := _f(rng, 0.0, 360.0)
	var count := [5, 4, 6][v] as int
	_lump(m, rng, Vector3.ZERO, 0.6, 0.35, 5, _rock(c.rock), _rock(c.rock_lit))
	for k: int in count:
		var length := _f(rng, 1.7, 2.2) if k == 0 else _f(rng, 0.8, 1.5)
		var dist := 0.0 if k == 0 else _f(rng, 0.2, 0.45)
		_shard(m, _at(dist, turn + 360.0 * k / count, 0.05), length, length * 0.13, 6 if k == 0 else 5,
			colours[(k + v) % (2 if v == 0 else 3)], 0.0 if k == 0 else _f(rng, 15.0, 32.0), 90.0 - turn - 360.0 * k / count)


## Small crystal shards out of the ground at angles.
static func _shard_field(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var colour := _crystal(c.glows[v % c.glows.size()], v != 1)
	var turn := _f(rng, 0.0, 360.0)
	for k: int in 3:
		var length := _f(rng, 0.5, 0.8) * (1.0 if k == 0 else 0.7)
		_shard(m, _at(0.0 if k == 0 else _f(rng, 0.2, 0.32), turn + 140.0 * k, 0.0), length, length * 0.16, 5, colour,
			_f(rng, 10.0, 35.0), turn + 140.0 * k)
	_shard(m, _at(0.38, turn + 300.0, 0.0), 0.3, 0.06, 4, colour, 30.0, turn + 300.0)


## A geode broken open: a rough rock shell, higher at its back and jagged along its break, lined
## with glowing crystal, points standing up out of it; with its other half lying beside it, or a
## second small one.
static func _geode(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock)
	var top := _rock(c.rock_lit)
	var lining := _crystal(c.glows[v % c.glows.size()], true)
	var turn := _f(rng, 0.0, 360.0)
	var count := 2 if v == 2 else 1
	for k: int in count:
		var r := _f(rng, 0.75, 0.9) * (1.0 if k == 0 else 0.55)
		var foot := _at(0.0 if k == 0 else 1.0, turn + 70.0, 0.0)
		var tall := r * 0.6
		var back := _at(1.0, turn + 200.0, 0.0)
		var lower := _ring(foot - Vector3(0, SINK, 0), r, 7, rng, 0.22)
		var shoulder := _ring(foot + Vector3(0, tall * 0.6, 0), r * 0.9, 7, rng, 0.2)
		var lip := PackedVector3Array()
		var base_lip := _ring(foot + Vector3(0, tall, 0), r * 0.66, 7, rng, 0.18)
		for j: int in 7:
			var p := base_lip[j]
			var rise := (p - foot).normalized().dot(back) * tall * 0.55 + (0.18 if j % 2 == 0 else -0.06) * r
			lip.append(p + Vector3.UP * rise)
		var floor := foot + Vector3(0, tall * 0.35, 0)
		_band(m, lower, shoulder, side, foot + Vector3(0, tall * 0.3, 0))
		_band(m, shoulder, lip, top, foot)
		_band(m, lip, PackedVector3Array([floor]), lining, floor - Vector3(0, 1.0, 0))
		for j: int in 3:
			_shard(m, floor + _at(r * 0.2, turn + 120.0 * j, SINK - 0.05), r * 0.8, r * 0.11, 4, lining, 18.0,
				turn + 120.0 * j)
	if v == 1:
		var r := 0.65
		var at := _at(1.05, turn + 200.0, 0.0)
		m.dome(r, r * 0.5, 7, 2, at - Vector3(0, SINK, 0), side, Vector3(0, turn, 0), 0.0, 180.0)
		_shard(m, at + _at(0.15, -turn + 90.0, 0.05), 0.5, 0.09, 4, lining, 50.0, turn + 90.0)


# --- Shattered --------------------------------------------------------------------------

## A ledge of strata torn up out of the ground over a glowing fault: two slabs tilted together; two
## crossed in a broken V; or one overhanging with pebbles floating off it.
static func _broken_ledge(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var strata := _strata(c)
	var turn := _f(rng, 0.0, 360.0)
	var tilt := _f(rng, 34.0, 42.0)
	var length := _f(rng, 3.4, 3.8)
	var slabs := 2 if v != 1 else 1
	for k: int in slabs:
		m.box_chamfered(Vector3(1.8 - 0.25 * k, 0.4, length - 0.4 * k), 0.08,
			Vector3(0, length * 0.4 * sin(deg_to_rad(tilt)) - SINK + 0.38 * k, 0),
			strata[k * 2], Vector3(-tilt, turn, 0))
	if v == 1:
		m.box_chamfered(Vector3(1.5, 0.45, length * 0.8), 0.08, _at(1.0, -turn + 90.0, -SINK), strata[2],
			Vector3(-tilt, turn + 45.0, 0))
	var low := LowPolyMesh.turn(Vector3(0, 0, length * 0.55), Vector3(0, turn, 0))
	var across := LowPolyMesh.turn(Vector3(0.75, 0, 0), Vector3(0, turn, 0))
	_crack(m, rng, low - across * 1.6, low + across * 1.6, 0.3, 5, c.glows[0])
	_lump(m, rng, low + across * 1.5, 0.4, 0.35, 5, strata[0], strata[2])
	if v == 2:
		var high := LowPolyMesh.turn(Vector3(0, 0, length * 0.5), Vector3(-tilt, turn, 0)) \
			+ Vector3.UP * (length * 0.4 * sin(deg_to_rad(tilt)) + 0.3)
		for k: int in 2:
			m.orb(0.18 - 0.05 * k, 4, 2, high + Vector3(0.2 * k, 0.5 + 0.45 * k, 0.1), _bob(strata[0], 0.3 * k))


## A tall fragment of rock leaning out of the ground, a glowing fracture down its face; two crossed;
## or one with a chip floating over it.
static func _leaning_fragment(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock)
	var lit := _rock(c.rock_lit)
	var fault := _glow(c.glows[0])
	var turn := _f(rng, 0.0, 360.0)
	var count := 2 if v == 1 else 1
	var tip := Vector3.ZERO
	for k: int in count:
		var tall := _f(rng, 2.1, 2.5) * (1.0 if k == 0 else 0.75)
		var lean := _at(tall * _f(rng, 0.28, 0.38), turn + 150.0 * k, 0.0)
		var foot := _at(0.0 if k == 0 else 0.4, turn + 180.0, 0.0)
		var rings: Array[Vector4] = [Vector4(0.48, -SINK, 0, 0), Vector4(0.4, tall * 0.5, lean.x * 0.5, lean.z * 0.5),
			Vector4(0.24, tall * 0.85, lean.x * 0.85, lean.z * 0.85), Vector4(0, tall, lean.x, lean.z)]
		_stack(m, rng, foot, rings, 5, 0.15, [side, lit, lit] as Array[Surf], null, deg_to_rad(turn + 45.0 * k))
		_tri(m, foot + lean * 0.15 + Vector3.UP * 0.2, foot + lean * 0.62 + Vector3.UP * tall * 0.62,
			foot + lean * 0.3 + Vector3.UP * tall * 0.3 + _at(0.12, turn + 90.0, 0.0), foot, fault)
		tip = foot + lean + Vector3.UP * tall
	if v == 2:
		m.orb(0.22, 4, 2, tip + Vector3(0.1, 0.45, 0), _bob(lit, 0.0))


## Rubble chips of the planet's rock, sharp and angular, standing on end round a fresh pale break.
static func _debris(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock, 1.5)
	var lit := _rock(c.rock_lit, 1.5)
	var fresh := _rock(c.pale.lerp(c.rock_lit, 0.4), 1.5)
	var turn := _f(rng, 0.0, 360.0)
	for k: int in 3:
		var r := _f(rng, 0.13, 0.2) * (1.3 if k == 0 and v == 2 else 1.0)
		var foot := _at(_f(rng, 0.2, 0.38), turn + 120.0 * k + 30.0 * v, 0.0)
		var lean := _at(r * 0.6, turn + 120.0 * k + 30.0 * v, 0.0)
		var rings: Array[Vector4] = [Vector4(r, -SINK, 0, 0), Vector4(r * 0.6, r * 1.4, lean.x * 0.5, lean.z * 0.5),
			Vector4(0, r * 2.4, lean.x, lean.z)]
		_stack(m, rng, foot, rings, 4, 0.2, [side, fresh if k == 0 else lit] as Array[Surf], null, _f(rng, 0.0, TAU))


## A chunk of rock floating over a glowing crack, fragments floating round it: one chunk, a chunk and
## two chips, or a higher one over a ring of rubble.
static func _floating_chunk(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var side := _rock(c.rock)
	var lit := _rock(c.rock_lit)
	var turn := _f(rng, 0.0, 360.0)
	var high := _f(rng, 1.2, 1.5) * (1.25 if v == 2 else 1.0)
	var r := _f(rng, 0.5, 0.6)
	var rings: Array[Vector4] = [Vector4(0, -r * 0.9, 0.1, 0), Vector4(r, 0.0, 0, 0), Vector4(r * 0.7, r * 0.4, 0, 0),
		Vector4(0, r * 0.65, -0.1, 0.05)]
	_stack(m, rng, Vector3(0, high, 0), rings, 6, 0.18, [_bob(side, 0.0), _bob(side, 0.0), _bob(lit, 0.0)] as Array[Surf],
		null, _f(rng, 0.0, TAU))
	if v == 1:
		for k: int in 2:
			m.orb(0.16, 4, 2, _at(r + 0.35, turn + 160.0 * k, high + 0.2 * k), _bob(side, 0.35 + 0.3 * k))
	for k: int in 3:
		var a := turn + 120.0 * k
		_crack(m, rng, _at(0.05, a, 0.0), _at(0.85, a + 10.0, 0.0), 0.2, 3, c.glows[0])
	var stones := 3 if v == 2 else 2
	for k: int in stones:
		_lump(m, rng, _at(0.75, turn + 360.0 * k / stones + 60.0, 0.0), 0.2, 0.22, 5, side, lit, Vector2.ONE, true)


# --- Fungal -----------------------------------------------------------------------------

## A mushroom: a stalk under a cap with a dark gill band, spots on the cap, at `foot`, `tall`, the cap
## `width` wide, leaning `lean` degrees.
static func _mushroom(m: LowPolyMesh, foot: Vector3, tall: float, width: float, stalk: Surf, cap: Surf, gill: Surf,
		spot: Surf, spots: int, lean: Vector3, rng: SeededRng) -> void:
	var r := width * 0.22
	m.lathe(PackedVector2Array([Vector2(r * 1.3, 0), Vector2(r, tall * 0.3), Vector2(r * 0.85, tall * 0.75),
		Vector2(r * 1.05, tall)]), 8, foot - Vector3(0, SINK, 0), stalk, lean)
	var top := foot + LowPolyMesh.turn(Vector3(0, tall - SINK, 0), lean)
	m.lathe(PackedVector2Array([Vector2(r * 1.05, -width * 0.06), Vector2(width, 0.0)]), 10, top, gill, lean)
	m.dome(width, width * 0.6, 10, 3, top, cap, lean)
	var turn := _f(rng, 0.0, 360.0)
	for k: int in spots:
		var up := deg_to_rad(_f(rng, 30.0, 58.0))
		var a := deg_to_rad(turn + 360.0 * k / spots)
		var n := Vector3(cos(a) * cos(up), sin(up) * 1.0, sin(a) * cos(up))
		var on := Vector3(n.x * width, n.y * width * 0.6, n.z * width) * 0.99
		m.disc(width * _f(rng, 0.13, 0.18), 6, top + LowPolyMesh.turn(on, lean), spot,
			Parts.facing(LowPolyMesh.turn(Vector3(n.x * 0.6, n.y, n.z * 0.6), lean)))


## A giant cap mushroom; a big one beside a smaller leaning one; or a cluster of three, glowing caps.
static func _cap_mushroom(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var stalk := _flat(c.pale, true)
	var cap := _flat(c.glows[0], true)
	var gill := _flat(c.life_dark)
	var spot := _flat(c.pale)
	var turn := _f(rng, 0.0, 360.0)
	match v:
		0:
			_mushroom(m, Vector3.ZERO, _f(rng, 3.0, 3.6), _f(rng, 1.5, 1.75), stalk, cap, gill, spot, 5, Vector3.ZERO, rng)
		1:
			_mushroom(m, Vector3.ZERO, _f(rng, 2.8, 3.2), 1.35, stalk, cap, gill, spot, 4, Vector3.ZERO, rng)
			_mushroom(m, _at(1.05, turn, 0.0), 1.6, 0.75, stalk, _flat(c.accent, true), gill, spot, 3,
				Vector3(18.0, 90.0 - turn, 0), rng)
		_:
			var glow := Surf.make(MaterialKit.Layer.FLAT, c.glows[0], 1.0, Surf.UNLIT | Surf.PULSE, true)
			for k: int in 3:
				var tall := [2.6, 1.9, 1.4][k] as float
				_mushroom(m, _at(0.0 if k == 0 else 0.85, turn + 150.0 * k, 0.0), tall, tall * 0.4, stalk,
					glow.phased(0.3 * k) if k == 0 else cap, gill, spot, 2 if k == 0 else 0,
					Vector3(0.0 if k == 0 else 14.0, 90.0 - turn - 150.0 * k, 0), rng)


## Puffballs half out of the ground: squat and soft, pale under a blush of the caps' colour, a dark
## pore open at the top of the biggest: three, a big one and two small, or three, one burst and
## glowing with spores.
static func _puffballs(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var white := _flat(c.pale, true)
	var blush := _flat(c.pale.lerp(c.glows[0], 0.45), true)
	var pore := _flat(c.life_dark.darkened(0.2))
	var turn := _f(rng, 0.0, 360.0)
	var sizes: Array = [[0.62, 0.46, 0.36], [0.8, 0.36, 0.3], [0.6, 0.48, 0.4]][v]
	var first: float = sizes[0]
	for k: int in sizes.size():
		var r: float = sizes[k] * _f(rng, 0.9, 1.1)
		var at := _at(0.0 if k == 0 else first + r * 0.8, turn + 115.0 * k, -SINK)
		m.lathe(PackedVector2Array([Vector2(r * 0.9, 0), Vector2(r, r * 0.4)]), 7, at, white)
		m.lathe(PackedVector2Array([Vector2(r, r * 0.4), Vector2(r * 0.55, r * 0.82)]), 7, at, blush)
		m.disc(r * 0.55, 7, at + Vector3(0, r * 0.82, 0), blush)
		if k == 0 or (v == 2 and k == 1):
			var burst := v == 2 and k == 1
			m.disc(r * 0.24, 6, at + Vector3(0, r * 0.84, 0), _glow(c.glows[0]) if burst else pore)


## Thin spore stalks with glowing bulbs: three, two, or four short ones.
static func _spore_stalks(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var stalk := _flat(c.pale.lerp(c.life, 0.3))
	var turn := _f(rng, 0.0, 360.0)
	var count := [3, 2, 3][v] as int
	for k: int in count:
		var tall := _f(rng, 0.85, 1.15) * (1.0 if k == 0 else 0.75) * (0.75 if v == 2 else 1.0)
		var lean := _at(_f(rng, 0.1, 0.22), turn + 120.0 * k, 0.0)
		var foot := _at(0.0 if k == 0 else 0.22, turn + 120.0 * k, 0.0)
		m.lathe(PackedVector2Array([Vector2(0.1, 0), Vector2(0.065, tall)]), 4, foot - Vector3(0, SINK, 0), stalk,
			Parts.facing(lean + Vector3.UP * tall))
		var tip := foot + (lean + Vector3.UP * tall).normalized() * tall - Vector3(0, SINK, 0)
		m.orb(0.17 if v != 2 else 0.2, 5, 2, tip + Vector3(0, 0.1, 0), _glow(c.glows[(k + v) % c.glows.size()], 0.33 * k))


## A stump with shelf fungi in brackets up its side; a fallen log with shelves; or a tall stump.
static func _shelf_stump(m: LowPolyMesh, v: int, rng: SeededRng, c: Colours) -> void:
	var bark := _rock(c.deep, 1.5)
	var wood := _flat(c.pale.lerp(c.ground_light, 0.4))
	var shelf := _flat(c.accent, true)
	var shelf2 := _flat(c.life, true)
	var turn := _f(rng, 0.0, 360.0)
	var tall := _f(rng, 0.9, 1.1) * (1.25 if v == 2 else 1.0)
	var r := 0.48
	if v == 1:
		var yaw := deg_to_rad(turn)
		var along := Vector3(cos(yaw), 0, -sin(yaw))
		_tube(m, PackedVector3Array([-along * 1.25 + Vector3.UP * 0.24, along * 1.25 + Vector3.UP * 0.28]),
			PackedFloat32Array([0.36, 0.34]), 6, [bark] as Array[Surf], Vector3.UP, 1.0, true)
		for k: int in 3:
			var out := -turn + 90.0 + 180.0 * (k % 2)
			var at := along * (k - 1) * 0.75 + _at(0.28, out, 0.3 + 0.1 * (k % 2))
			m.dome(0.42, 0.13, 7, 2, at, shelf if k % 2 == 0 else shelf2, Vector3(0, -out, 0), -90.0, 90.0)
		return
	_stack(m, rng, Vector3.ZERO, [Vector4(r * 1.15, -SINK, 0, 0), Vector4(r, tall * 0.5, 0, 0), Vector4(r * 0.92, tall, 0, 0)]
		as Array[Vector4], 6, 0.1, [bark] as Array[Surf], wood)
	for k: int in 3:
		var a := turn + 125.0 * k
		var at := _at(r * 0.85, a, tall * (0.3 + 0.22 * k))
		m.dome(0.5 - 0.06 * k, 0.14, 7, 2, at, shelf if k % 2 == 0 else shelf2, Vector3(0, -a, 0), -90.0, 90.0)


## Scales surface arrays' vertices about the origin by `scale`, in place (copies: the arrays may share
## their buffers with the mesh that made them). Normals hold under an even scale.
static func _scale(arrays: Array, scale: float) -> void:
	if arrays.is_empty():
		return
	var vertices: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for i: int in vertices.size():
		vertices[i] *= scale
	arrays[Mesh.ARRAY_VERTEX] = vertices


## Raises every vertex of surface arrays lower than SINK under the origin to SINK, in place (copies):
## a tilted slab's buried corner, which no camera sees, so the prop reaches no lower on any ground.
static func _floor(arrays: Array) -> void:
	if arrays.is_empty():
		return
	var vertices: PackedVector3Array = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for i: int in vertices.size():
		vertices[i].y = maxf(vertices[i].y, -SINK)
	arrays[Mesh.ARRAY_VERTEX] = vertices
