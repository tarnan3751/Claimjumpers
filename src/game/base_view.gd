class_name BaseView
extends Node3D
## Draws the base: the buildable ground with its cell grid, the curb round it, the terrain and
## rocks around that, and one BuildingView per building, the finished walls drawn together by one
## WallMesh. Also
## owns the cell <-> world mapping: 1 cell = 1 world unit, grid centred on the origin, cell
## (x, y) maps to world (x, z).
##
## The terrain, the rocks and the crystal outcrops are generated from SCENERY_SEED, so every
## player's base sits in the same landscape (a battle's field is given its own seed in setup(), and
## on a target planet that planet's colours, a GroundPalette; the base's are MaterialKit's roles): a
## ring of dunes, craters, mesas and a dry channel rising from low, rough ground beside the curb
## along an edge that wanders, smooth shaded, tinted by slope and drawn over by the terrain shader
## (the field's marks, wind ripples, rock strata), with chamfered rocks, small ones strewn beside
## the curb as rubble, and glowing crystal clusters on it. Each is one mesh with its ink outline.

## Building `id` finished its construction: sync() found its new level and sent its drone off.
signal building_finished(id: int)

const GROUND_SHADER := preload("res://src/game/ground.gdshader")
const LIQUID_SHADER := preload("res://src/game/liquid.gdshader")
const SCENERY_SEED := 7
## Strength of the ground's cell lines, normally (hidden) and while building.
const GRID_LINES := 0.0
const GRID_LINES_PLACING := 0.45
## The terrain reaches TERRAIN_EXTENT from the centre in x and z, on a lattice of 1 unit within
## TERRAIN_FINE_REACH of the centre and of TERRAIN_COARSE beyond: 80 and 30 beyond the 48x48
## field's edge, which a larger field moves both by (the fine reach less half the field even, so
## the lattices meet).
const TERRAIN_EXTENT := 104.0
const TERRAIN_FINE_REACH := 54.0
const TERRAIN_COARSE := 2
## Outside the field the ground stays flat out to TERRAIN_FLAT, about a unit past the kerb's outer
## face (CURB_GAP + CURB_WIDTH), so the kerb and the corner footings stand on flat ground, and
## reaches its full relief between TERRAIN_BLEND_NEAR and TERRAIN_BLEND_FAR out, wandering along
## the edge (blend_end), so no ramp runs straight along a side. Rubble, RUBBLE high either way,
## roughens the ground from TERRAIN_FLAT out whatever the relief.
const TERRAIN_FLAT := 2.4
const TERRAIN_BLEND_NEAR := 4.0
const TERRAIN_BLEND_FAR := 11.0
const RUBBLE := 0.12
## Spacing of the value-noise lattice behind the dunes.
const NOISE_CELL := 7.0
const NOISE_SIZE := 24
## The dunes' height next to the field and from 20 units out (they grow from where the relief is
## full), the scale of their ridges' noise (NOISE_CELL / DUNE_SCALE units across), and how much the
## land rises per unit out.
const DUNES_NEAR := 0.3
const DUNES_FAR := 5.0
const DUNE_SCALE := 0.64
const RISE := 0.04
## A crater's depth and rim height, in radii.
const CRATER_DEPTH := 0.18
const CRATER_RIM := 0.15
## A mesa's wall (mesa_profile): how far in from its outline its rim lies on average, and how far
## out the wall's line meets the ground; how far apart round the outline it is sampled, in
## degrees; how far the fillet's outer edge sinks below the ground, so no gap shows; and how far
## inside that edge a lattice cell must lie to be left out.
const MESA_WALL := 1.4
const MESA_FOOT := 0.4
const MESA_STEP := 3.0
const MESA_SINK := 0.05
const MESA_FOOT_MARGIN := 0.25
## How far beyond a mesa's fillet's outer edge other features keep (_clear).
const MESA_CLEAR := 0.5
## The foot: the lowest MESA_FILLET of the skirt's height is a fillet, a quarter-ellipse in profile
## from the wall's slope to the ground, MESA_FILLET_STEPS segments, running out MESA_APRON past
## where the wall's line meets the ground.
const MESA_FILLET := 0.35
const MESA_FILLET_STEPS := 4
const MESA_APRON := 1.5
## The rim: its radius wanders by MESA_JAG of the mesa's radius either way on a noise round the
## outline whose lattice is MESA_JAG_LATTICE degrees apart, with MESA_NOTCHES sharper notches cut
## in, each MESA_NOTCH_DEPTH deep and MESA_NOTCH_WIDTH degrees either side of its middle; its
## height wanders MESA_RIM_RISE either way on the same noise. The top is flat out to a ring
## MESA_TOP_EDGE inside the rim, so only its edge rolls.
const MESA_JAG := 0.12
const MESA_JAG_LATTICE := 20.0
const MESA_NOTCHES := Vector2i(3, 5)
const MESA_NOTCH_DEPTH := Vector2(0.5, 0.9)
const MESA_NOTCH_WIDTH := Vector2i(4, 8)
const MESA_RIM_RISE := 0.3
const MESA_TOP_EDGE := 1.0
## The wall: rings between the rim and the fillet at these shares of the skirt's height (the
## fillet starts at 1 - MESA_FILLET), each sample's radius moved MESA_ROUGH either way on a noise
## round the outline whose lattice is MESA_ROUGH_LATTICE degrees apart, one per ring. One ledge per
## mesa steps the wall out by MESA_LEDGE_STEP between the first ring and the second, along
## MESA_LEDGE_LENGTH degrees of the outline, tapering in and out over MESA_LEDGE_TAPER degrees.
const MESA_RINGS: Array[float] = [0.2, 0.28, 0.48]
const MESA_ROUGH := 0.15
const MESA_ROUGH_LATTICE := 15.0
const MESA_LEDGE_STEP := Vector2(0.5, 0.7)
const MESA_LEDGE_LENGTH := Vector2i(75, 105)
const MESA_LEDGE_TAPER := 8.0
## The points of a mesa's profile (mesa_profile): the top's inner ring, the rim, the wall's rings,
## then the fillet's, the last at its outer edge.
const MESA_RIM := 1
const MESA_FILLET_TOP := 5
## How far a channel wanders either side of its course (radians); its half width and depth are the
## biome's (Biome.channel_width, channel_depth: the home's 2.2 and 1.2).
const CHANNEL_MEANDER := 0.22
## A planet's relief (_relief): the share of a dune ridge's spacing its windward side takes, the
## rest its slip face; the steps of a geode's terraces; where a cone's flank meets its crater's
## rim, in radii; and over how many units the land falls away past a shore.
const RIDGE_WINDWARD := 0.7
## A jungle terrace's tread, as a share of its step; the rest its riser, steep enough to show a face.
const TERRACE_TREAD := 0.86
const GEODE_STEPS := 5.0
## A geode terrace's tread, as a share of its step: the rest its riser, steep enough to show a face.
const GEODE_TREAD := 0.8
const CONE_CRATER := 0.28
const SHORE_SLOPE := 4.0
## How far under a liquid's surface a carved channel's bed lies; a faceted pit's depth and the share
## of its radius its flat floor spans.
const CHANNEL_BED := 0.6
const PIT_DEPTH := 0.3
const PIT_FLOOR := 0.35
## On a planet's land, how much the ground may rise under a crystal cluster: it stands on a tread.
const OUTCROP_TREAD := 0.5
## How far a molten world's plates are sunk where its relief is full, so the lowest lie in lava.
const BASALT_SINK := 1.7
## A liquid's shore strip (_build_liquid): the cells within this depth of its surface, a hair over
## its deep ring.
const LIQUID_SHALLOW := 1.7
const LIQUID_LIFT := 0.01
## How deep a liquid's vertex colour's alpha reaches at 1 (liquid.gdshader's depth_range): a water's
## or a cloud sea's, and lava's, as it always was; the water's and the cloud deck's marks
## (tools/gen_textures.gd), each loaded only for the liquids that draw from it. A cloud sea's deck
## below lies at IsoCamera.SCENE_BOTTOM: the camera's far plane is fitted to keep everything from
## there up, so the deck below is always drawn behind the deck's gaps, at any zoom and pan.
const LIQUID_DEPTH_RANGE := 3.0
const LAVA_DEPTH_RANGE := 2.0
const LIQUID_MARKS := "res://assets/textures/liquid_marks.png"
const CLOUD_MARKS := "res://assets/textures/cloud_marks.png"
## A planet's veins (_pattern): a light vein's tone, the field's light this far towards white; how
## brightly a glowing one lights itself.
const VEIN_LIGHT := 0.35
const VEIN_GLOW := 0.9
## The share of a planet's veins the field shows (the land shows them in full), so the field stays
## quiet under the battle.
const FIELD_VEINS := 0.5
## A planet's props (_build_props): mixed with the landscape's seed for their stream; by role
## (landmark, mid, small, low), how far past the field's edge they may stand and the range of their
## scale; how much the ground may rise under a prop that may not stand on a slope, as a share of its
## footprint; how near the field's corner nearest the camera no landmark or mid prop stands; how near
## a liquid's surface a shore lies, and how far over the lava its edge runs.
const PROP_SALT := 0x0B10E9
## The steps of a part's phase, as surf_phase reads the colour's alpha (0 to 254 of 255, 254 a whole
## cycle).
const PHASE_STEPS := 254
const PROP_OUT: Array[Vector2] = [Vector2(16.0, 44.0), Vector2(7.0, 40.0), Vector2(3.0, 36.0), Vector2(4.0, 36.0)]
const PROP_SCALE: Array[Vector2] = [Vector2(1.3, 1.8), Vector2(1.1, 1.5), Vector2(1.3, 1.5), Vector2(1.0, 1.4)]
## How far either way an arch's turn wanders from square to the camera's view, in degrees.
const ARCH_TURN := 15
const PROP_TILT := 0.3
## How many spots a prop tries for each of its count before giving up.
const PROP_TRIES := 60
const NEAR_CORNER := 16.0
## A cloud sea's banks (_build_cloud_banks): mixed with the landscape's seed for their stream; how
## many at the shelf's foot and out on the sea; their scale's range there and there; how many spots
## each tries; how far out they stand at most (in x or z); how far under the deck the ground lies at
## the shelf's foot (between these two) and out on the sea (past the second); and how far apart two
## banks stand, a share of their radii together; how far towards white their tops are over the
## deck's billows, so they stand out of it.
const CLOUD_BANK_SALT := 0xC10D5EA
const CLOUD_BANKS: Array[int] = [8, 12]
const BANK_SCALE: Array[Vector2] = [Vector2(2.2, 3.2), Vector2(2.8, 4.4)]
const BANK_TRIES := 40
const BANK_REACH := 66.0
const BANK_FOOT := Vector2(0.3, 2.5)
const BANK_GAP := 0.8
const BANK_LIGHT := 0.4
const SHORE_BAND := 0.5
const LAVA_EDGE := 0.9
## The terrain's tint: the rock tint where its normal's y is below ROCK_SLOPE_Y (slopes over 35
## degrees); the shadow side of slopes over 18 degrees (SHADOW_SLOPE_Y) dark and the lit side of
## slopes over 25 degrees (LIT_SLOPE_Y) light; crater floors (within CRATER_FLOOR radii of the
## centre) dark. Each blends in smoothly across its threshold, so the patches between points are
## rounded. The terrain shader draws the surface over it (MaterialKit.terrain).
const ROCK_SLOPE_Y := 0.819
const SHADOW_SLOPE_Y := 0.95
const LIT_SLOPE_Y := 0.906
const CRATER_FLOOR := 0.75
## Towards the key light across the ground (main.gd's sun), in world x and z: the terrain's
## tint, and the ground and terrain shaders' light on their marks.
const SUN_ACROSS := Vector2(-0.5, 0.866)
## The rocks: their radii (world units, most of them small), and how many in a hundred of those
## over 0.8 in radius carry a smaller rock on top; how many is the biome's (Biome.rocks, the home's 88).
const ROCK_SMALLEST := 0.4
const ROCK_LARGEST := 2.5
const ROCK_STACKED := 25
## The rubble beside the curb: its small rocks' radii, and how far outside the field they lie, spread
## evenly round its four sides; how many is the biome's (Biome.rubble, the home's 44).
const RUBBLE_ROCK_RADIUS := Vector2(0.15, 0.4)
const RUBBLE_ROCK_OUT := Vector2(2.4, 7.4)
## The crystal outcrops: shards in each cluster, the shards' lengths, and how close any part of one
## may come to the field; how many clusters is the biome's (Biome.outcrops, the home's 6 to 10).
const OUTCROP_SHARDS := Vector2i(3, 7)
const SHARD_LENGTH := Vector2(0.6, 2.0)
const OUTCROP_GAP := 4.0
## The perimeter round the field. The kerb: its height and width, its gap from the field's edge,
## how far each corner is cut back along each side, and the chamfer on its top edges. A pylon
## stands on its middle line every PLATE_CELLS cells (the field texture's tiles are as wide) and on
## each corner cut: PYLON_WIDTH square, PYLON_HEIGHT tall, CORNER_PYLON_HEIGHT on the corners. The
## fence between them: a rail RAIL_RADIUS thick RAIL_HEIGHT up, over an energy panel from the
## kerb's top to the rail, folded half way up: its lower half leaning in by FENCE_LEAN degrees and
## its upper half out by as much.
const CURB_HEIGHT := 0.25
const CURB_WIDTH := 0.35
## The kerb stands far enough out that no pylon covers a field cell from the camera, which looks
## down 35 degrees (IsoCamera.PITCH_DEG) along the view's diagonal: a point h up hides the ground
## h / tan 35 = 1.43 h beyond it along the diagonal, which is 1.01 h across a side. A side pylon's
## cap is 0.98 up and 0.23 wide from its middle, so it reaches 0.23 + 1.01 x 0.98 = 1.22 inwards,
## plus 0.03 for its ink line at the closest zoom: 1.25, which the pylon's middle line,
## CURB_GAP + CURB_WIDTH / 2 out, must reach. At the corner nearest the camera the reach is along
## the diagonal, the whole 1.43 h: the beacon, 1.44 up and 0.12 wide, reaches 0.12 + 1.43 x 1.44 +
## 0.03 = 2.21 (the cap 2.09), but the middle of the kerb's corner cut lies only
## sqrt 2 x (CURB_GAP + CURB_WIDTH / 2 - the cut's half run, 0.35) = 1.31 from the field's corner,
## so each corner pylon stands CORNER_PYLON_OUT further out along the diagonal, on a concrete
## footing that runs out to it from the cut.
const CURB_GAP := 1.1
const CORNER_PYLON_OUT := 0.9
const CURB_CORNER := 0.6
const CURB_BEVEL := 0.05
const PLATE_CELLS := 4
const PYLON_WIDTH := 0.4
const PYLON_HEIGHT := 0.9
const CORNER_PYLON_HEIGHT := 1.2
const RAIL_HEIGHT := 0.75
const RAIL_RADIUS := 0.03
const FENCE_LEAN := 20.0
## The pylons' plated posts; their lamps, energy cyan, pulsing (each phased by its place round the
## loop, so the pulse travels round it); and the corner pylons' beacons, hazard yellow, blinking.
static var PYLON := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.HULL_MID)
static var PYLON_CAP := Surf.make(MaterialKit.Layer.PLATE, MaterialKit.GUNMETAL)
static var PYLON_LAMP := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.UNLIT | Surf.PULSE, true)
static var PYLON_BEACON := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.HAZARD, 1.0, Surf.UNLIT | Surf.BLINK, true)
## The fence's panels: a low hologram in energy cyan, phased per side.
static var FENCE_FIELD := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.HOLO)

var grid_size: Vector2i = Vector2i.ZERO
## The seed the landscape was generated from (setup).
var scenery_seed: int = SCENERY_SEED
## The colours the landscape is drawn in (setup): the home's roles unless a planet's were given.
var palette := GroundPalette.new()
## What the land is made of (setup): the home's unless a planet's was given.
var biome := Biome.new()
var views: Dictionary[int, BuildingView] = {}
## Plays a sound of the base by its key and a pitch jitter, handed to every view it makes for its
## construction drone's laser (main's _base_sound; none on a battle's field).
var sound: Callable
## Building drawn with a selection tile.
var selected_id: int = 0
## Building currently being dragged; sync() leaves its position alone.
var dragging_id: int = 0
## Every finished wall but the dragged one, in one mesh.
var walls: WallMesh
## The scenery, each a body and its ink outline, which casts no shadow.
var boundary: MeshInstance3D
var boundary_outline: MeshInstance3D
var terrain: MeshInstance3D
var terrain_outline: MeshInstance3D
var rocks: MeshInstance3D
var rocks_outline: MeshInstance3D
var outcrops: MeshInstance3D
var outcrops_outline: MeshInstance3D
## A planet's liquid round its land (_build_liquid); null on land without one.
var liquid: MeshInstance3D
## A cloud sea's banks (_build_cloud_banks), their body; their outline is the props'. Null but on a
## cloud sea.
var cloud_banks: MeshInstance3D
## Each cloud bank's place and reach: (x, z, radius).
var cloud_bank_spots: Array[Vector3] = []
## A planet's props (SceneryModels, _build_props), all of them in one mesh and its outline; null on
## land without them. Each prop's spot as (x, z, footprint radius, its index in the kind's props).
var props: MeshInstance3D
var props_outline: MeshInstance3D
var prop_spots: Array[Vector4] = []
## Each prop's phase shift (in prop_spots' order), in steps of PHASE_STEPS round its cycle.
var prop_phases := PackedInt32Array()
## The centre of each crystal outcrop, on the ground.
var outcrop_spots: PackedVector3Array = PackedVector3Array()
## The terrain's craters, each as (x, z, radius), and its mesas, each as (x, z, radius, the
## height of its top).
var craters: Array[Vector3] = []
var mesas: Array[Vector4] = []
## Each mesa's ledge as (start, length, step out), in radians round its outline and world units.
var mesa_ledges: Array[Vector3] = []
## Each mesa's triangles in the terrain body's index array, as (first index, end).
var mesa_indices: Array[Vector2i] = []

var _ground_material: ShaderMaterial
## The rocks' sides and their chamfers and tops, flat shaded and outlined; the outcrops' shards,
## glowing faceted crystal in the palette's three shard colours (the home's: the resource colours),
## outlined. Made from the palette in setup.
var _rock_side: Surf
var _rock_top: Surf
var _shards: Array[Surf] = []
## The field texture, which the ground and the terrain draw their marks from.
var _field_texture: ImageTexture
## The walls `walls` draws, as (x << 32 | y << 16 | level) in id order: unchanged, no rebuild.
## Compared and rewritten in place by _sync_walls, so a sync builds no array.
var _wall_signature: PackedInt64Array = PackedInt64Array()
## sync's scratch, kept so a sync allocates nothing: the views gone stale, and a freed view's
## construction drone by building id, which leaves over the new view's site.
var _stale: Array[int] = []
var _leaving: Dictionary[int, ConstructionDrone] = {}
## What the last full sync matched: the state, its buildings_revision, the selection and the
## drag; and the buildings busy then, whose labels count down. While all four stand, a sync
## only counts those labels down.
var _synced: BaseState = null
var _synced_revision: int = -1
var _synced_selected: int = 0
var _synced_dragging: int = 0
var _busy: Array[int] = []
## The state the pending wall rebuild reads; null when none is pending.
var _walls_state: BaseState = null
## NOISE_SIZE x NOISE_SIZE heights in [0, 1], wrapping.
var _noise: PackedFloat32Array = PackedFloat32Array()
## Each mesa's outline: the phases of the two waves that make it irregular.
var _mesa_phases: Array[Vector2] = []
## Each mesa's rim noise (MESA_JAG_LATTICE apart round it), its wall rings' noises, one after the
## other (MESA_ROUGH_LATTICE apart), all in [-1, 1], and its notches as (middle, depth, half width)
## in radians and world units.
var _mesa_rim_noise: Array[PackedFloat32Array] = []
var _mesa_wall_noise: Array[PackedFloat32Array] = []
var _mesa_notches: Array[PackedVector3Array] = []
## The dry channel: the angle of its course from the centre, the phase of its meander, and the
## distance from the centre it starts at; and its course as a direction.
var _channels: Array[Vector3] = []
var _channel_courses: Array[Vector2] = []
## The volcanic cones, each as (x, z, radius, height).
var cones: Array[Vector4] = []


## Builds the field for a `size` grid in the landscape of `landscape_seed`: SCENERY_SEED for the
## base, a battle's own seed for the field it is fought on (BattleView), drawn in `ground`'s colours,
## a target planet's for a battle on one, the home's (MaterialKit's roles) when null.
func setup(size: Vector2i, landscape_seed: int = SCENERY_SEED, ground: GroundPalette = null,
		land: Biome = null) -> void:
	grid_size = size
	scenery_seed = landscape_seed
	if ground != null:
		palette = ground
	if land != null:
		biome = land
	_rock_side = Surf.make(MaterialKit.Layer.ROCK, palette.rock)
	_rock_top = Surf.make(MaterialKit.Layer.ROCK, palette.rock_lit)
	for colour: Color in palette.shards:
		_shards.append(Surf.make(MaterialKit.Layer.CRYSTAL, colour, 0.7, Surf.UNLIT))
	# The invalid spot's tile, made once now rather than at the first invalid drag.
	MaterialKit.footprint_over()
	_build_ground()
	_build_boundary()
	var rng := SeededRng.new(scenery_seed)
	_build_terrain(rng)
	var stones := LowPolyMesh.new()
	var stone_spots := _build_rocks(stones, rng)
	_build_outcrops(rng)
	# The rubble draws from the seed last, so the rocks and the outcrops keep their places.
	_scatter_rubble(stones, stone_spots, rng)
	rocks = _add_mesh(stones.to_mesh(), true)
	rocks_outline = _add_mesh(stones.to_outline_mesh(), false)
	# A planet's props draw from a stream of their own, after everything else is placed.
	if not biome.props.is_empty():
		_build_props(stone_spots)
	walls = WallMesh.new()
	walls.setup(self)
	add_child(walls)


## World-space centre of a footprint whose top-left cell is `cell`.
func cell_to_world(cell: Vector2i, size: int) -> Vector3:
	return Vector3(
		cell.x + size * 0.5 - grid_size.x * 0.5,
		0.0,
		cell.y + size * 0.5 - grid_size.y * 0.5
	)


func world_to_cell(point: Vector3) -> Vector2i:
	return Vector2i(floori(point.x + grid_size.x * 0.5), floori(point.z + grid_size.y * 0.5))


## Top-left cell of a `size` footprint centred as closely as possible on `point`.
func footprint_cell_at(point: Vector3, size: int) -> Vector2i:
	return Vector2i(
		roundi(point.x + grid_size.x * 0.5 - size * 0.5),
		roundi(point.z + grid_size.y * 0.5 - size * 0.5)
	)


## The buildable area in world x/z.
func area() -> Rect2:
	return Rect2(-grid_size.x * 0.5, -grid_size.y * 0.5, grid_size.x, grid_size.y)


## Shows the cell grid while building (placing, painting walls or moving a building), and hides it.
func set_grid_highlight(on: bool) -> void:
	_ground_material.set_shader_parameter("line_strength", GRID_LINES_PLACING if on else GRID_LINES)


## A battle's deploy mask over the ground (BattleView): `mask` one texel a cell, red over 0 where a
## unit cannot be deployed, tinted at `strength` (times the palette's mask_boost, at most 1); 0 hides
## it.
func set_deploy_mask(mask: Texture2D, strength: float) -> void:
	_ground_material.set_shader_parameter("deploy_mask", mask)
	_ground_material.set_shader_parameter("deploy_strength", minf(strength * palette.mask_boost, 1.0))


## The deploy mask's strength now (set_deploy_mask); 0 when it is hidden.
func deploy_strength() -> float:
	var strength: Variant = _ground_material.get_shader_parameter("deploy_strength")
	return float(strength) if strength != null else 0.0


## Whether the cell grid is shown (set_grid_highlight).
func is_grid_shown() -> bool:
	var strength: float = _ground_material.get_shader_parameter("line_strength")
	return strength > 0.0


## Creates, updates and removes building views to match the state. With no building changed
## since the last (its buildings_revision), the same selection and the same drag, only the busy
## buildings' labels are counted down: what else a view shows comes from the buildings.
func sync(state: BaseState) -> void:
	if state == _synced and state.buildings_revision == _synced_revision and selected_id == _synced_selected \
			and dragging_id == _synced_dragging:
		for id: int in _busy:
			_show(views[id], state, state.buildings[id])
		return
	_synced = state
	_synced_revision = state.buildings_revision
	_synced_selected = selected_id
	_synced_dragging = dragging_id
	_busy.clear()
	for id: int in views:
		var stale: bool = not state.buildings.has(id)
		if not stale:
			var building: BuildingState = state.buildings[id]
			# A new finished level gets its model; a dragged view keeps its own until dropped.
			stale = views[id].building_type != building.type \
				or (views[id].building_level != building.level and id != dragging_id)
		if stale:
			_stale.append(id)
	for id: int in _stale:
		var drone := views[id].release_drone(self)
		if drone != null:
			_leaving[id] = drone
			building_finished.emit(id)
		views[id].queue_free()
		views.erase(id)
	_stale.clear()

	for id: int in state.buildings:
		var building: BuildingState = state.buildings[id]
		var view: BuildingView = views.get(id)
		if view == null:
			view = BuildingView.new()
			view.sound = sound
			view.setup(id, building.type, building.level, state.catalog.size_of(building.type),
				BuildingModels.tier_of(state.catalog, building.type, maxi(building.level, 1)))
			add_child(view)
			views[id] = view
		_show(view, state, building)
		if building.is_busy():
			_busy.append(id)
		if id == dragging_id:
			continue
		view.position = cell_to_world(building.cell, view.footprint_size)
		view.set_lifted(false)
		var mode := BuildingView.Footprint.SELECTED if id == selected_id else BuildingView.Footprint.NONE
		view.set_footprint(mode)
	if not _leaving.is_empty():
		for id: int in _leaving:
			# A drone already leaving left a view kept while dragged, which played the finish itself.
			var fresh := not _leaving[id].is_leaving()
			_leaving[id].leave(views[id].site_height() if views.has(id) else 0.0)
			if views.has(id) and fresh:
				views[id].play_finish()
		_leaving.clear()
	_sync_walls(state)


## The merged mesh draws every finished wall but the dragged one, whose view shows its own post
## so it can follow the finger. The mesh is rebuilt only when the walls it draws, by cell and
## level, changed, and at the end of the frame, once however many changed in it (a fast paint
## stroke places several walls in one drag event).
func _sync_walls(state: BaseState) -> void:
	var count := 0
	var changed := false
	for id: int in state.buildings:
		var building: BuildingState = state.buildings[id]
		var merged := id != dragging_id and WallMesh.draws(building)
		views[id].set_merged(merged)
		if merged:
			var entry := building.cell.x << 32 | building.cell.y << 16 | building.level
			if count == _wall_signature.size():
				_wall_signature.append(entry)
				changed = true
			elif _wall_signature[count] != entry:
				_wall_signature[count] = entry
				changed = true
			count += 1
	if count != _wall_signature.size():
		_wall_signature.resize(count)
		changed = true
	if changed:
		if _walls_state == null:
			_rebuild_walls.call_deferred()
		_walls_state = state


## Shows `building`'s status on its view: its level, whether it is busy and, while it is, the level
## it is built to, the seconds left of the build's total and the tier the next level is made for.
func _show(view: BuildingView, state: BaseState, building: BuildingState) -> void:
	var total := 0
	var tier := 0
	if building.is_busy():
		total = int(state.catalog.level_stats(building.type, building.target_level).get("build_seconds", 0))
		tier = BuildingModels.tier_of(state.catalog, building.type, building.target_level)
	view.show_status(building.level, building.is_busy(), building.target_level, state.seconds_left(building.id),
		total, tier)


func _rebuild_walls() -> void:
	walls.rebuild(_walls_state, dragging_id)
	_walls_state = null


func clear() -> void:
	for view: BuildingView in views.values():
		view.queue_free()
	views.clear()
	selected_id = 0
	dragging_id = 0
	# The last full sync's state goes with the views, so it is freed and the next sync is full.
	_synced = null
	_busy.clear()


func _build_ground() -> void:
	var field: Image = load(biome.atlas)
	# Mipmapped here: the image importer keeps the PNG as it is.
	field.generate_mipmaps()
	_ground_material = ShaderMaterial.new()
	_ground_material.shader = GROUND_SHADER
	_ground_material.set_shader_parameter("grid_size", Vector2(grid_size))
	_field_texture = ImageTexture.create_from_image(field)
	_ground_material.set_shader_parameter("field", _field_texture)
	_ground_material.set_shader_parameter("field_color", palette.field)
	_ground_material.set_shader_parameter("field_light", palette.field_light)
	_ground_material.set_shader_parameter("field_dark", palette.field_dark)
	_ground_material.set_shader_parameter("plate_color", palette.field_plate)
	_ground_material.set_shader_parameter("ink_color", MaterialKit.INK)
	_ground_material.set_shader_parameter("sun_across", SUN_ACROSS)
	_ground_material.set_shader_parameter("line_strength", GRID_LINES)
	if biome.kind != "home":
		_pattern(_ground_material, FIELD_VEINS)
		_ground_material.set_shader_parameter("marks_strength", biome.marks)
	var plane := PlaneMesh.new()
	plane.size = Vector2(grid_size)
	var ground := MeshInstance3D.new()
	ground.mesh = plane
	ground.material_override = _ground_material
	add_child(ground)


## A planet's ground pattern (ground_pattern.gdshaderinc) on `material`, from the biome: its
## ripples along the wind, and its veins, at `vein_share` of their strength, in the ink, a light
## tone or the glow, lit from within when they glow.
func _pattern(material: ShaderMaterial, vein_share: float) -> void:
	material.set_shader_parameter("ripple", biome.ripples)
	material.set_shader_parameter("ripple_dir", biome.wind)
	var glow := 0.0
	var colour := MaterialKit.INK
	match biome.vein:
		Biome.Vein.LIGHT:
			colour = palette.field_light.lerp(Color.WHITE, VEIN_LIGHT)
		Biome.Vein.GLOW:
			colour = palette.liquid_deep if palette.liquid_deep != Color.BLACK else palette.shards[0]
			glow = VEIN_GLOW
	material.set_shader_parameter("veins", Vector4(biome.veins.x * vein_share, biome.veins.y, biome.veins.z,
		glow * vein_share))
	material.set_shader_parameter("vein_color", colour)


## The perimeter round the field (CURB_*, PYLON_*, RAIL_*), in one mesh with its outline: the
## kerb, an octagonal band of concrete with chamfered top edges; a pylon on its middle line every
## PLATE_CELLS cells along each side and a taller one on each corner cut, each a plated post with a
## hazard band, a gunmetal cap and a lamp (a beacon on the corners); and between the pylons a fence,
## a gunmetal rail, with a ball joint where it bends, over a hologram panel folded half way up. The body casts a shadow (the pylons are real masses); the
## outline none.
func _build_boundary() -> void:
	var mesh := LowPolyMesh.new()
	var top := CURB_HEIGHT - CURB_BEVEL
	var inner := _curb_loop(0.0, 0.0)
	var inner_shoulder := _curb_loop(0.0, top)
	var inner_top := _curb_loop(CURB_BEVEL, CURB_HEIGHT)
	var outer_top := _curb_loop(CURB_WIDTH - CURB_BEVEL, CURB_HEIGHT)
	var outer_shoulder := _curb_loop(CURB_WIDTH, top)
	var outer := _curb_loop(CURB_WIDTH, 0.0)
	_curb_band(mesh, inner, inner_shoulder, -1.0)
	_curb_band(mesh, inner_shoulder, inner_top, -1.0)
	_curb_band(mesh, inner_top, outer_top, 1.0)
	_curb_band(mesh, outer_top, outer_shoulder, 1.0)
	_curb_band(mesh, outer_shoulder, outer, 1.0)

	# The fence's course round the kerb's middle line: for each corner k, its pylon (on the middle
	# of the cut, between corners 2k and 2k + 1 of the loop), the bend into side k, that side's
	# pylons in order, and the bend out of it. Each point's kind: 0 a bend, 1 a pylon, 2 a corner.
	var middle := _curb_loop(CURB_WIDTH * 0.5, 0.0)
	var course := PackedVector3Array()
	var kinds := PackedInt32Array()
	var sides := PackedInt32Array()
	var pylons := 0
	for k: int in 4:
		var from := middle[2 * k + 1]
		var to := middle[(2 * k + 2) % middle.size()]
		var cut := (middle[2 * k] + from) * 0.5
		var diagonal := Vector3(cut.x, 0.0, cut.z).normalized()
		course.append(cut + diagonal * CORNER_PYLON_OUT)
		kinds.append(2)
		# The corner pylon's footing, from inside the kerb to just past the pylon, along the
		# diagonal: turned 45 degrees, the box's z runs along the (1, 1) diagonal and its x along
		# (1, -1).
		var run := CORNER_PYLON_OUT + 2.0 * PYLON_WIDTH
		var size := Vector3(PYLON_WIDTH + 0.2, CURB_HEIGHT, run) if cut.x * cut.z > 0.0 \
			else Vector3(run, CURB_HEIGHT, PYLON_WIDTH + 0.2)
		mesh.box_chamfered(size, CURB_BEVEL, cut + diagonal * CORNER_PYLON_OUT * 0.5, Parts.CONCRETE_PAD,
			Vector3(0, 45.0, 0))
		course.append(from)
		kinds.append(0)
		for t: float in _pylon_spots(from, to):
			course.append(from.lerp(to, t))
			kinds.append(1)
		course.append(to)
		kinds.append(0)
		while sides.size() < course.size():
			sides.append(k)
	for kind: int in kinds:
		pylons += 1 if kind != 0 else 0
	# The panel's fold, half way up: FENCE_LEAN in from the course, along each point's mitre (the
	# sum of the inward normals of the stretches either side, scaled so each stretch's fold lies
	# parallel to it).
	var fold := (RAIL_HEIGHT - CURB_HEIGHT) * 0.5 * tan(deg_to_rad(FENCE_LEAN))
	var folds := PackedVector3Array()
	for i: int in course.size():
		var before := _inward(course[i - 1], course[i])
		var after := _inward(course[i], course[(i + 1) % course.size()])
		folds.append(course[i] + (before + after) / (1.0 + before.dot(after)) * fold
			+ Vector3(0, (RAIL_HEIGHT + CURB_HEIGHT) * 0.5, 0))

	var index := 0
	for i: int in course.size():
		if kinds[i] != 0:
			_pylon(mesh, course[i], kinds[i] == 2, float(index) / pylons)
			index += 1
		var next := course[(i + 1) % course.size()]
		var rail := Vector3(0, RAIL_HEIGHT, 0)
		Parts.pipe(mesh, course[i] + rail, next + rail, RAIL_RADIUS, Parts.ROD, 8, false)
		if kinds[i] == 0:
			# A ball joint where the rail bends round a corner cut, as Parts.pipe_run makes.
			mesh.orb(RAIL_RADIUS, 8, 4, course[i] + rail, Parts.ROD)
		# The panel, folded: its lower half leaning in to the fold and its upper half out from it,
		# so one half faces the camera on every side. It is see-through and drawn with back faces
		# culled: one face each way.
		var j := (i + 1) % course.size()
		var field := FENCE_FIELD.phased(sides[i] * 0.25)
		for panel: PackedVector3Array in [
				PackedVector3Array([course[i] + Vector3(0, CURB_HEIGHT, 0), next + Vector3(0, CURB_HEIGHT, 0), folds[j], folds[i]]),
				PackedVector3Array([folds[i], folds[j], next + rail, course[i] + rail])]:
			mesh.polygon(panel, field)
			panel.reverse()
			mesh.polygon(panel, field)

	boundary = _add_mesh(mesh.to_mesh(), true)
	boundary_outline = _add_mesh(mesh.to_outline_mesh(), false)


## The horizontal unit normal of the perimeter's stretch from `from` to `to` that points in, towards
## the field.
static func _inward(from: Vector3, to: Vector3) -> Vector3:
	var normal := Vector3(to.z - from.z, 0.0, from.x - to.x).normalized()
	return normal if normal.dot(-(from + to)) > 0.0 else -normal


## Where the pylons stand along one side of the perimeter, from `from` to `to`: at every
## PLATE_CELLS-th line of the grid across it, as fractions of the way along, in order.
func _pylon_spots(from: Vector3, to: Vector3) -> PackedFloat32Array:
	var along_x := absf(to.x - from.x) > absf(to.z - from.z)
	var cells := grid_size.x if along_x else grid_size.y
	var start := from.x if along_x else from.z
	var end := to.x if along_x else to.z
	var spots := PackedFloat32Array()
	for line: int in range(PLATE_CELLS, cells, PLATE_CELLS):
		var t := (line - cells * 0.5 - start) / (end - start)
		if t > 0.0 and t < 1.0:
			spots.append(t)
	spots.sort()
	return spots


## A pylon standing on `foot`: a plated post with a hazard band near its top, a gunmetal cap, and
## on it a lamp pulsing at `phase`, or on a corner, turned to face across the cut and taller, a
## beacon blinking in its place.
static func _pylon(mesh: LowPolyMesh, foot: Vector3, corner: bool, phase: float) -> void:
	var height := CORNER_PYLON_HEIGHT if corner else PYLON_HEIGHT
	var turn := Vector3(0, 45.0 if corner else 0.0, 0)
	mesh.box_chamfered(Vector3(PYLON_WIDTH, height, PYLON_WIDTH), 0.06, foot, PYLON, turn)
	mesh.box_chamfered(Vector3(PYLON_WIDTH + 0.03, 0.12, PYLON_WIDTH + 0.03), 0.03,
		foot + Vector3(0, height - 0.28, 0), Parts.HAZARD, turn)
	var cap := foot + Vector3(0, height, 0)
	mesh.box_chamfered(Vector3(PYLON_WIDTH + 0.06, 0.08, PYLON_WIDTH + 0.06), 0.03, cap, PYLON_CAP, turn)
	if corner:
		mesh.dome(0.12, 0.16, 10, 3, cap + Vector3(0, 0.08, 0), PYLON_BEACON.phased(phase))
	else:
		mesh.dome(0.1, 0.09, 8, 3, cap + Vector3(0, 0.08, 0), PYLON_LAMP.phased(phase))


## The curb's plan at `offset` out from its inner edge and at height `y`: the field's edge
## CURB_GAP + offset out, with each corner cut, as eight corners going round.
func _curb_loop(offset: float, y: float) -> PackedVector3Array:
	var reach := Vector2(grid_size) * 0.5 + Vector2.ONE * (CURB_GAP + offset)
	# Offsetting a 45 degree cut by `offset` lengthens it along each side by (2 - sqrt 2) offset.
	var cut := CURB_CORNER + offset * (2.0 - sqrt(2.0))
	return PackedVector3Array([
		Vector3(reach.x - cut, y, reach.y), Vector3(reach.x, y, reach.y - cut),
		Vector3(reach.x, y, -reach.y + cut), Vector3(reach.x - cut, y, -reach.y),
		Vector3(-reach.x + cut, y, -reach.y), Vector3(-reach.x, y, -reach.y + cut),
		Vector3(-reach.x, y, reach.y - cut), Vector3(-reach.x + cut, y, reach.y),
	])


## The faces between two curb loops, facing out from the field when `outwards` is 1, in when -1,
## and up when they are level.
static func _curb_band(mesh: LowPolyMesh, from: PackedVector3Array, to: PackedVector3Array, outwards: float) -> void:
	for i: int in from.size():
		var j := (i + 1) % from.size()
		var quad := PackedVector3Array([from[i], from[j], to[j], to[i]])
		var middle := (from[i] + from[j] + to[i] + to[j]) * 0.25
		var facing := Vector3(middle.x * outwards, 1.0, middle.z * outwards)
		if (quad[1] - quad[0]).cross(quad[2] - quad[0]).dot(facing) < 0.0:
			quad.reverse()
		mesh.polygon(quad, Parts.CONCRETE_PAD)


## Adds an instance of `mesh`, casting a shadow or not.
func _add_mesh(mesh: Mesh, casts_shadow: bool) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	if not casts_shadow:
		instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return instance


## The land around the field: a smooth-shaded ring out to TERRAIN_EXTENT whose inner edge lies on
## the field's at y = 0, built as one indexed mesh from a lattice of points (TERRAIN_FINE_REACH,
## TERRAIN_COARSE). Where larger cells meet smaller ones, a larger cell fans
## out from the point in the middle of its edge, so no point lies on another cell's edge. Each
## point's normal comes from its lattice neighbours' heights, once, and the ink outline (one more
## mesh, on the same points and normals) inks the ridges and crater rims the camera sees over. The
## lattice lies on the ground without the mesas and leaves out the cells under them; each mesa is
## a top, a wall and a fillet of its own that follow its outline (_mesa_rings), with a hard crease
## at its jagged rim, which the outline inks with a fin (_fin), and a foot smooth into the ground.
## Each point is tinted by slope and place (ROCK_SLOPE_Y, SHADOW_SLOPE_Y, CRATER_FLOOR), a tint the
## faces between points blend and the terrain shader draws over (MaterialKit.terrain). The
## terrain receives shadows and casts none.
func _build_terrain(rng: SeededRng) -> void:
	_noise.resize(NOISE_SIZE * NOISE_SIZE)
	for i: int in _noise.size():
		_noise[i] = rng.range_int(0, 1000) / 1000.0
	_place_features(rng)

	# The lattice is in half units: point (i, j) is world (i / 2 - half.x, j / 2 - half.y), so the
	# field spans [0, 2 grid_size]. Fine cells, 1 unit square, fill [fine_low, fine_high] but the
	# field's inside, and coarse ones, TERRAIN_COARSE square, fill the rest out to [low, high]; both
	# ranges are multiples of the coarse cell, so the lattices meet.
	var half := Vector2(grid_size) * 0.5
	var coarse := 2 * TERRAIN_COARSE
	var fine_low := -2 * Vector2i(ceili(TERRAIN_FINE_REACH - half.x), ceili(TERRAIN_FINE_REACH - half.y))
	var fine_high := 2 * (grid_size + Vector2i(grid_size.x % 2, grid_size.y % 2)) - fine_low
	var reach := coarse * ceili((TERRAIN_EXTENT - TERRAIN_FINE_REACH) / TERRAIN_COARSE)
	var low := fine_low - Vector2i(reach, reach)
	var high := fine_high + Vector2i(reach, reach)
	var columns := high.x - low.x + 1
	var rows := high.y - low.y + 1

	# The cells, each as its first corner and its size in half units; the points,
	# each one's size, the smallest of the cells it is a corner of (0 off the lattice); and their
	# places on the lattice, in order.
	var cells: Array[Vector3i] = []
	var spans := PackedInt32Array()
	spans.resize(columns * rows)
	var places := PackedInt32Array()
	for j: int in range(low.y, high.y, coarse):
		for i: int in range(low.x, high.x, coarse):
			if i < fine_low.x or i >= fine_high.x or j < fine_low.y or j >= fine_high.y:
				cells.append(Vector3i(i, j, coarse))
	for j: int in range(fine_low.y, fine_high.y, 2):
		for i: int in range(fine_low.x, fine_high.x, 2):
			if (i < 0 or i >= 2 * grid_size.x or j < 0 or j >= 2 * grid_size.y) \
					and not _under_mesa(i * 0.5 - half.x, j * 0.5 - half.y, 1.0):
				cells.append(Vector3i(i, j, 2))
	for cell: Vector3i in cells:
		var first := (cell.y - low.y) * columns + cell.x - low.x
		var span := cell.z
		var corners := PackedInt32Array([first, first + span, first + span * columns, first + span * columns + span])
		for place: int in corners:
			if spans[place] == 0:
				places.append(place)
				spans[place] = cell.z
			elif cell.z < spans[place]:
				spans[place] = cell.z
	places.sort()

	# The points, each with its vertex in `ids` (-1 off the lattice) and its height in `heights`.
	var ids := PackedInt32Array()
	ids.resize(columns * rows)
	ids.fill(-1)
	var heights := PackedFloat32Array()
	heights.resize(columns * rows)
	var vertices := PackedVector3Array()
	for place: int in places:
		var x := (place % columns + low.x) * 0.5 - half.x
		var z := (place / columns + low.y) * 0.5 - half.y
		var y := _height(x, z, false)
		ids[place] = vertices.size()
		heights[place] = y
		vertices.append(Vector3(x, y, z))

	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for v: int in vertices.size():
		var place := places[v]
		var column := place % columns
		var row := place / columns
		var step := spans[place]
		# The rise across the point along x and z: between its neighbours `step` either side, or
		# 2 `step` where the lattice coarsens, or the point itself at an edge.
		var east := place
		var west := place
		var north := place
		var south := place
		if column + step < columns and ids[place + step] >= 0:
			east = place + step
		elif column + 2 * step < columns and ids[place + 2 * step] >= 0:
			east = place + 2 * step
		if column >= step and ids[place - step] >= 0:
			west = place - step
		elif column >= 2 * step and ids[place - 2 * step] >= 0:
			west = place - 2 * step
		if row + step < rows and ids[place + step * columns] >= 0:
			south = place + step * columns
		elif row + 2 * step < rows and ids[place + 2 * step * columns] >= 0:
			south = place + 2 * step * columns
		if row >= step and ids[place - step * columns] >= 0:
			north = place - step * columns
		elif row >= 2 * step and ids[place - 2 * step * columns] >= 0:
			north = place - 2 * step * columns
		var along_x := 0.0
		var along_z := 0.0
		if east != west:
			along_x = (heights[east] - heights[west]) / ((east - west) * 0.5)
		if south != north:
			along_z = (heights[south] - heights[north]) / ((south - north) / columns * 0.5)
		var normal := Vector3(-along_x, 1.0, -along_z).normalized()
		normals.append(normal)
		var at := vertices[v]
		# The craters all lie inside the fine lattice.
		colors.append(_tint(normal, _crater_floor(at.x, at.z) if step < coarse else 0.0))

	# Each cell's triangles, going round as (i, j), (i + span, j), (i + span, j + span),
	# (i, j + span), which faces up. A cell with no
	# point in the middle of an edge is two triangles whose diagonals alternate, so the faces do not
	# all lean one way; one beside smaller cells fans out from the first such point, so no point
	# lies on another cell's edge.
	var indices := PackedInt32Array()
	for cell: Vector3i in cells:
		var span := cell.z
		var place := (cell.y - low.y) * columns + cell.x - low.x
		var middle := span / 2
		# Going round: each corner, then the point in the middle of the edge after it, or -1.
		var loop := PackedInt32Array([ids[place], ids[place + middle], ids[place + span],
			ids[place + middle * columns + span], ids[place + span * columns + span],
			ids[place + span * columns + middle], ids[place + span * columns], ids[place + middle * columns]])
		var fan := -1
		for k: int in [1, 3, 5, 7]:
			if loop[k] >= 0:
				fan = k
				break
		if fan < 0:
			indices.append_array(_cell_quad(loop[0], loop[2], loop[4], loop[6],
				((cell.x - low.x) / span + (cell.y - low.y) / span) % 2 == 0))
			continue
		var around := PackedInt32Array()
		for k: int in range(1, 8):
			if loop[(fan + k) % 8] >= 0:
				around.append(loop[(fan + k) % 8])
		for k: int in around.size() - 1:
			indices.append_array(PackedInt32Array([loop[fan], around[k], around[k + 1]]))

	# Each mesa (_mesa_rings): its top, a fan from its middle out to a ring inside its rim and a
	# band from there out to the rim; its wall, a band between each two of its rings down to the
	# fillet, each with points of its own whose normals lean as the band does, so the wall is
	# angular down its height and smooth round it; and the fillet, smooth shaded out into the
	# ground, its outer edge sunk under it. The rim is a hard crease, which the ink outline inks
	# with a fin (_fin).
	var ink_indices := PackedInt32Array()
	for k: int in mesas.size():
		var first := indices.size()
		var rings := _mesa_rings(k)
		var count := rings[0].size()
		var centre := Vector3(mesas[k].x, mesas[k].w, mesas[k].y)
		var middle := vertices.size()
		vertices.append(centre)
		normals.append(Vector3.UP)
		colors.append(_tint(Vector3.UP, 0.0))
		# Each band as the first points of its upper ring and of its lower one.
		var bands: Array[Vector2i] = []
		# The top: its inner ring straight up, the rim leaning as the band out to it does.
		var inner := vertices.size()
		var top_rim := inner + count
		vertices.append_array(rings[0] + rings[MESA_RIM])
		var leans := _band_normals(rings[0], rings[MESA_RIM], centre)
		for i: int in count:
			normals.append(Vector3.UP)
		normals.append_array(leans)
		bands.append(Vector2i(inner, top_rim))
		# The wall's bands, from the rim to the fillet's top.
		for ring: int in range(MESA_RIM, MESA_FILLET_TOP):
			var upper := vertices.size()
			vertices.append_array(rings[ring] + rings[ring + 1])
			leans = _band_normals(rings[ring], rings[ring + 1], centre)
			normals.append_array(leans + leans)
			bands.append(Vector2i(upper, upper + count))
		# The fillet, its normals across each ring's neighbours down the profile, the outer edge's
		# the ground's.
		for ring: int in range(MESA_FILLET_TOP, rings.size() - 1):
			if ring > MESA_FILLET_TOP:
				bands.append(Vector2i(vertices.size() - count, vertices.size()))
			vertices.append_array(rings[ring])
			normals.append_array(_band_normals(rings[ring - 1], rings[ring + 1], centre))
		bands.append(Vector2i(vertices.size() - count, vertices.size()))
		for at: Vector3 in rings[rings.size() - 1]:
			vertices.append(at - Vector3(0.0, MESA_SINK, 0.0))
			normals.append(_ground_normal(at.x, at.z))
		for v: int in range(middle + 1, vertices.size()):
			colors.append(_tint(normals[v], 0.0))
		for i: int in count:
			var j := (i + 1) % count
			indices.append_array(_facing(vertices, middle, inner + i, inner + j, Vector3.UP))
			for band: Vector2i in bands:
				var front := normals[band.x + i] + normals[band.y + i]
				indices.append_array(_facing(vertices, band.x + i, band.x + j, band.y + j, front))
				indices.append_array(_facing(vertices, band.x + i, band.y + j, band.y + i, front))
			var wall := bands[1].x
			ink_indices.append_array(_fin(vertices[top_rim + i], vertices[top_rim + j],
				(normals[top_rim + i] + normals[top_rim + j]).normalized(), normals[wall + i], normals[wall + j],
				top_rim + i, top_rim + j, wall + j, wall + i))
		mesa_indices.append(Vector2i(first, indices.size()))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices + ink_indices
	var hull := ArrayMesh.new()
	hull.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	hull.surface_set_material(0, MaterialKit.ink())
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_COLOR] = colors
	var body := ArrayMesh.new()
	body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# The home's roles are the kit's shared material's; a planet's take a copy of their own, so the
	# base's landscape, kept while a battle runs, keeps its colours.
	var material := MaterialKit.terrain()
	if not palette.home:
		material = material.duplicate() as ShaderMaterial
		material.set_shader_parameter("terrain_light", palette.terrain_light)
		material.set_shader_parameter("terrain_dark", palette.terrain_dark)
		material.set_shader_parameter("rock_lit", palette.rock_lit)
	if biome.kind != "home":
		_pattern(material, 1.0)
		material.set_shader_parameter("marks_strength", biome.marks)
		material.set_shader_parameter("mark_tile", biome.mark_tile)
		material.set_shader_parameter("strata_strength", biome.strata)
	material.set_shader_parameter("field", _field_texture)
	material.set_shader_parameter("grid_size", Vector2(grid_size))
	material.set_shader_parameter("sun_across", SUN_ACROSS)
	body.surface_set_material(0, material)
	terrain = _add_mesh(body, false)
	terrain_outline = _add_mesh(hull, false)
	if biome.liquid != Biome.Liquid.NONE:
		_build_liquid(cells, ids, heights, columns, low, half)


## The liquid round a planet's land (Biome.liquid), at its level, in one mesh on liquid.gdshader: a
## flat square ring from the field's flat border out to TERRAIN_EXTENT, all of it deep, under the
## land wherever the land stands above it, and never under the field; and over it, on the terrain's
## own lattice cells, a strip along the shore, each of its points carrying how deep the ground lies
## below the surface there (its colour's alpha, the depth range at 1), so the shallows and the shore
## line follow the land exactly. A cell is in the strip when part of it is under the surface and part
## of it within LIQUID_SHALLOW of it. Casts no shadow.
func _build_liquid(cells: Array[Vector3i], ids: PackedInt32Array, heights: PackedFloat32Array, columns: int,
		low: Vector2i, half: Vector2) -> void:
	var level := biome.liquid_level
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	# A sea's deep ring: the outer square and the inner one round the field's flat border. A land
	# with a liquid only in its hollows (lava) has none: its strip takes every wet cell.
	var sea := biome.relief == Biome.Relief.SHORE or biome.relief == Biome.Relief.BILLOWS
	var shallow := LIQUID_SHALLOW if sea else INF
	var depth_range := LAVA_DEPTH_RANGE if biome.liquid == Biome.Liquid.LAVA else LIQUID_DEPTH_RANGE
	if sea:
		var inner := half + Vector2(TERRAIN_FLAT, TERRAIN_FLAT)
		var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for corner: Vector2 in corners:
			vertices.append(Vector3(corner.x * TERRAIN_EXTENT, level, corner.y * TERRAIN_EXTENT))
			colors.append(Color(1, 1, 1, 1))
		for corner: Vector2 in corners:
			vertices.append(Vector3(corner.x * inner.x, level, corner.y * inner.y))
			colors.append(Color(1, 1, 1, 1))
		for k: int in 4:
			var j := (k + 1) % 4
			indices.append_array(PackedInt32Array([k, j, 4 + k, j, 4 + j, 4 + k]))
	# The shore strip, a hair over the ring.
	var points := {}
	for cell: Vector3i in cells:
		var span := cell.z
		var place := (cell.y - low.y) * columns + cell.x - low.x
		var quad := PackedInt32Array([place, place + span, place + span * columns + span, place + span * columns])
		var lowest := INF
		var highest := -INF
		for at: int in quad:
			lowest = minf(lowest, heights[at])
			highest = maxf(highest, heights[at])
		if lowest >= level or highest < level - shallow:
			continue
		var made := PackedInt32Array()
		for at: int in quad:
			if not points.has(at):
				points[at] = vertices.size()
				var x := (at % columns + low.x) * 0.5 - half.x
				var z := (at / columns + low.y) * 0.5 - half.y
				vertices.append(Vector3(x, level + LIQUID_LIFT, z))
				colors.append(Color(1, 1, 1, clampf((level - heights[at]) / depth_range, 0.0, 1.0)))
			var id: int = points[at]
			made.append(id)
		indices.append_array(PackedInt32Array([made[0], made[1], made[2], made[0], made[2], made[3]]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var normals := PackedVector3Array()
	normals.resize(vertices.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Lava draws from no marks; a water from the water's; a cloud sea from both (its deck below's
	# bands waver on the water's noise).
	var marks := _marks(LIQUID_MARKS) if biome.liquid != Biome.Liquid.LAVA else null
	var clouds := _marks(CLOUD_MARKS) if biome.liquid == Biome.Liquid.CLOUD else null
	var mode: int = [0, 0, 1, 2][biome.liquid]
	mesh.surface_set_material(0, _liquid_material(mode, marks, clouds))
	# Under a cloud deck, the deck below: one flat square ring at the scene's bottom, its own surface,
	# seen through the deck's gaps, under which the shelf's cliffs fall away.
	if biome.liquid == Biome.Liquid.CLOUD:
		var below := []
		below.resize(Mesh.ARRAY_MAX)
		var ring := PackedVector3Array()
		var ring_indices := PackedInt32Array()
		var inner := half + Vector2(TERRAIN_FLAT, TERRAIN_FLAT)
		var corners: Array[Vector2] = [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
		for corner: Vector2 in corners:
			ring.append(Vector3(corner.x * TERRAIN_EXTENT, IsoCamera.SCENE_BOTTOM, corner.y * TERRAIN_EXTENT))
		for corner: Vector2 in corners:
			ring.append(Vector3(corner.x * inner.x, IsoCamera.SCENE_BOTTOM, corner.y * inner.y))
		for k: int in 4:
			var j := (k + 1) % 4
			ring_indices.append_array(PackedInt32Array([k, j, 4 + k, j, 4 + j, 4 + k]))
		var ring_normals := PackedVector3Array()
		ring_normals.resize(ring.size())
		ring_normals.fill(Vector3.UP)
		below[Mesh.ARRAY_VERTEX] = ring
		below[Mesh.ARRAY_NORMAL] = ring_normals
		below[Mesh.ARRAY_INDEX] = ring_indices
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, below)
		mesh.surface_set_material(1, _liquid_material(3, marks, clouds))
	liquid = _add_mesh(mesh, false)


## A liquids' marks texture at `path`, mipmapped here: the image importer keeps the PNG as it is.
static func _marks(path: String) -> ImageTexture:
	var image: Image = load(path)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


## A liquid surface's material in `mode` (liquid.gdshader's), from the palette and the biome, on the
## water's marks `marks` (null on lava) and the cloud deck's `clouds` (null but on a cloud sea).
func _liquid_material(mode: int, marks: Texture2D, clouds: Texture2D) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = LIQUID_SHADER
	material.set_shader_parameter("mode", mode)
	material.set_shader_parameter("depth_range", LAVA_DEPTH_RANGE if mode == 1 else LIQUID_DEPTH_RANGE)
	if marks != null:
		material.set_shader_parameter("marks", marks)
	if clouds != null:
		material.set_shader_parameter("clouds", clouds)
		material.set_shader_parameter("cloud_drop", biome.liquid_level - IsoCamera.SCENE_BOTTOM)
	material.set_shader_parameter("shallow", palette.liquid_shallow)
	material.set_shader_parameter("mid", palette.liquid_mid)
	material.set_shader_parameter("deep", palette.liquid_deep)
	material.set_shader_parameter("deep_band", palette.liquid_band)
	material.set_shader_parameter("edge", palette.liquid_edge)
	material.set_shader_parameter("ink_color", MaterialKit.INK)
	material.set_shader_parameter("drift", biome.wind)
	material.set_shader_parameter("sun_across", SUN_ACROSS)
	# The eddies, two spots out on the cloud sea, from the wind (so from the seed).
	var side := Vector2(-biome.wind.y, biome.wind.x)
	material.set_shader_parameter("eddies", Vector4(biome.wind.x * 40.0 + side.x * 25.0, biome.wind.y * 40.0 + side.y * 25.0,
		-biome.wind.x * 35.0 + side.x * 45.0, -biome.wind.y * 35.0 + side.y * 45.0))
	return material


## The two triangles of a terrain cell going round `a`, `b`, `c`, `d` (which faces up), split along
## a-c when `even`, else along b-d.
static func _cell_quad(a: int, b: int, c: int, d: int, even: bool) -> PackedInt32Array:
	if even:
		return PackedInt32Array([a, b, c, a, c, d])
	return PackedInt32Array([a, b, d, b, c, d])


## The terrain's tint at a point whose normal is `normal`, `floor_weight` on a crater's floor: by
## slope and place (ROCK_SLOPE_Y, SHADOW_SLOPE_Y, LIT_SLOPE_Y). Each weight steps smoothly from 0
## to 1 across its threshold; a slope is steeper than a threshold where its normal's y is below it.
## In the palette's terrain and rock roles.
func _tint(normal: Vector3, floor_weight: float) -> Color:
	var steep := smoothstep(ROCK_SLOPE_Y + 0.1, ROCK_SLOPE_Y - 0.1, normal.y)
	if steep >= 1.0:
		return palette.rock
	var facing := normal.x * SUN_ACROSS.x + normal.z * SUN_ACROSS.y
	var shadow_side := smoothstep(SHADOW_SLOPE_Y + 0.03, SHADOW_SLOPE_Y - 0.03, normal.y) \
		* smoothstep(-0.05, -0.15, facing)
	var lit_side := smoothstep(LIT_SLOPE_Y + 0.03, LIT_SLOPE_Y - 0.03, normal.y) * smoothstep(0.1, 0.2, facing)
	return palette.terrain.lerp(palette.terrain_light, lit_side) \
		.lerp(palette.terrain_dark, maxf(shadow_side, floor_weight)) \
		.lerp(palette.rock, steep)


## The triangle `a`, `b`, `c` of `points`, in the order that faces `front` (the terrain's meshes
## are raw arrays: a triangle faces away from the cross product of its first two edges).
static func _facing(points: PackedVector3Array, a: int, b: int, c: int, front: Vector3) -> PackedInt32Array:
	if (points[b] - points[a]).cross(points[c] - points[a]).dot(front) > 0.0:
		return PackedInt32Array([a, c, b])
	return PackedInt32Array([a, b, c])


## An ink fin along a crease of a mesa, from `from` to `to`: two triangles between the points
## `a`, `b` (on one face, both of normal `face`) and `c`, `d` (on the other, at `to` and `from`, of
## normals `to_normal` and `from_normal`). They lie on one line until the ink shader pushes each
## point out along its normal, which opens the fin into a strip about the outline's width across
## the crease. It faces into the crease, so the ink shader, which draws back faces, draws it.
static func _fin(from: Vector3, to: Vector3, face: Vector3, from_normal: Vector3, to_normal: Vector3,
		a: int, b: int, c: int, d: int) -> PackedInt32Array:
	var pushed := PackedVector3Array([from + face * 0.1, to + face * 0.1, to + to_normal * 0.1, from + from_normal * 0.1])
	var into := -(face + from_normal)
	var fin := _facing(pushed, 0, 1, 2, into) + _facing(pushed, 0, 2, 3, into)
	var corners := PackedInt32Array([a, b, c, d])
	for k: int in fin.size():
		fin[k] = corners[fin[k]]
	return fin


## Mesa `k`'s rings, sampled every MESA_STEP degrees round its outline: one per point of its profile
## (mesa_profile), in its order, from the top's inner ring to the fillet's outer edge on the ground.
func _mesa_rings(k: int) -> Array[PackedVector3Array]:
	var mesa := mesas[k]
	var count := roundi(360.0 / MESA_STEP)
	var rings: Array[PackedVector3Array] = []
	for i: int in count:
		var turn := TAU * i / count
		var out := Vector2(cos(turn), sin(turn))
		var profile := mesa_profile(k, turn)
		if rings.is_empty():
			rings.resize(profile.size())
		for p: int in profile.size():
			var at := Vector2(mesa.x, mesa.y) + out * profile[p].x
			rings[p].append(Vector3(at.x, profile[p].y, at.y))
	return rings


## The normals of the band between the rings `upper` and `lower` of the same samples, smooth round
## it and leaning as it does down it, facing away from `centre` and up.
static func _band_normals(upper: PackedVector3Array, lower: PackedVector3Array, centre: Vector3) -> PackedVector3Array:
	var count := upper.size()
	var normals := PackedVector3Array()
	for i: int in count:
		var before := (i + count - 1) % count
		var after := (i + 1) % count
		var along := upper[after] - upper[before] + lower[after] - lower[before]
		var normal := along.cross(lower[i] - upper[i]).normalized()
		var away := Vector3(upper[i].x - centre.x, 0.0, upper[i].z - centre.z).normalized() + Vector3.UP
		normals.append(normal if normal.dot(away) > 0.0 else -normal)
	return normals


## The ground's normal at a point, without the mesas.
func _ground_normal(x: float, z: float) -> Vector3:
	var e := 0.25
	return Vector3((_height(x - e, z, false) - _height(x + e, z, false)) / (2.0 * e), 1.0,
		(_height(x, z - e, false) - _height(x, z + e, false)) / (2.0 * e)).normalized()


## Mesa `k`'s profile `turn` radians round its outline, as (distance from its middle, height):
## the top's inner ring, MESA_TOP_EDGE inside the rim at the top's height; the rim, jagged
## (MESA_JAG, MESA_NOTCHES) and rising and dipping MESA_RIM_RISE on the same noise; the wall's
## rings down a straight line from the rim to MESA_FOOT outside the outline on the ground, each
## moved MESA_ROUGH either way on its own noise and, below the ledge, stepped out; then the fillet
## (MESA_FILLET), a quarter-ellipse sheared to leave the wall at its slope, whose height follows
## the ground as it flattens, out to MESA_APRON past the wall's line, on the ground. Each point lies
## at least a little further out than the one before.
func mesa_profile(k: int, turn: float) -> PackedVector2Array:
	var mesa := mesas[k]
	var out := Vector2(cos(turn), sin(turn))
	var centre := Vector2(mesa.x, mesa.y)
	var edge := _mesa_edge(k, out.x, out.y)
	var jag := _ring_noise(_mesa_rim_noise[k], 0, _mesa_rim_noise[k].size(), turn)
	var notch := 0.0
	for cut: Vector3 in _mesa_notches[k]:
		notch = maxf(notch, cut.y * (1.0 - absf(angle_difference(turn, cut.x)) / cut.z))
	var rim := Vector2(edge - MESA_WALL + MESA_JAG * mesa.z * jag - notch, mesa.w + MESA_RIM_RISE * jag)
	var foot := edge + MESA_FOOT
	var at := centre + out * foot
	var ground := _height(at.x, at.y, false)
	var end := foot + MESA_APRON
	at = centre + out * end
	var end_ground := _height(at.x, at.y, false)
	var drop := rim.y - ground
	var run := foot - rim.x
	var ledge := mesa_ledges[k]
	var into := fposmod(turn - ledge.x, TAU)
	var step := 0.0
	if into < ledge.y:
		step = ledge.z * minf(1.0, minf(into, ledge.y - into) / deg_to_rad(MESA_LEDGE_TAPER))
	var profile := PackedVector2Array([Vector2(rim.x - MESA_TOP_EDGE, mesa.w), rim])
	var rough := _mesa_wall_noise[k]
	var lattice := rough.size() / MESA_RINGS.size()
	for ring: int in MESA_RINGS.size():
		var share := MESA_RINGS[ring]
		var noise := _ring_noise(rough, ring * lattice, lattice, turn)
		profile.append(Vector2(rim.x + share * run + MESA_ROUGH * noise + (step if ring > 0 else 0.0),
			rim.y - share * drop))
	# The fillet: from (start, high) leaving at the wall's slope, `run` / `drop` out per unit down, to
	# (end, end_ground) level, a quarter-ellipse a wide and b high sheared along the slope.
	var start := rim.x + (1.0 - MESA_FILLET) * run + step
	var high := rim.y - (1.0 - MESA_FILLET) * drop
	var b := high - end_ground
	var a := end - start - run / drop * b
	for s: int in MESA_FILLET_STEPS + 1:
		var angle := PI * 0.5 * s / MESA_FILLET_STEPS
		var rise := b * (1.0 - sin(angle))
		var x := end - a * cos(angle) - run / drop * rise
		at = centre + out * x
		profile.append(Vector2(x, end_ground + rise + (_height(at.x, at.y, false) - end_ground) * sin(angle)))
	for p: int in range(1, profile.size()):
		profile[p].x = maxf(profile[p].x, profile[p - 1].x + 0.02)
	return profile


## A smooth noise in [-1, 1] round an outline, `turn` radians round it, on the lattice of the
## `count` values of `values` from `first`, evenly spaced round it.
static func _ring_noise(values: PackedFloat32Array, first: int, count: int, turn: float) -> float:
	var at := fposmod(turn, TAU) / TAU * count
	var i := floori(at)
	var f := at - i
	return lerpf(values[first + i % count], values[first + (i + 1) % count], f * f * (3.0 - 2.0 * f))


## Mesa `k`'s jagged rim, rough wall and ledge, drawn from a generator of its own, so the rest of
## the scenery keeps its places.
func _shape_mesa(k: int) -> void:
	var rng := SeededRng.new((scenery_seed * 7919 + k * 104729 + 12345) & SeededRng.MASK_32)
	var rim := PackedFloat32Array()
	for i: int in roundi(360.0 / MESA_JAG_LATTICE):
		rim.append(rng.range_int(-1000, 1000) / 1000.0)
	var wall := PackedFloat32Array()
	for i: int in roundi(360.0 / MESA_ROUGH_LATTICE) * MESA_RINGS.size():
		wall.append(rng.range_int(-1000, 1000) / 1000.0)
	var notches := PackedVector3Array()
	for n: int in rng.range_int(MESA_NOTCHES.x, MESA_NOTCHES.y):
		notches.append(Vector3(deg_to_rad(rng.range_int(0, 359)),
			lerpf(MESA_NOTCH_DEPTH.x, MESA_NOTCH_DEPTH.y, rng.range_int(0, 100) / 100.0),
			deg_to_rad(rng.range_int(MESA_NOTCH_WIDTH.x, MESA_NOTCH_WIDTH.y))))
	# The ledge's middle on the half of the outline facing the camera (+x, +z), where it shows.
	var length := deg_to_rad(rng.range_int(MESA_LEDGE_LENGTH.x, MESA_LEDGE_LENGTH.y))
	var ledge := Vector3(deg_to_rad(45 + rng.range_int(-30, 30)) - length * 0.5, length,
		lerpf(MESA_LEDGE_STEP.x, MESA_LEDGE_STEP.y, rng.range_int(0, 100) / 100.0))
	_mesa_rim_noise.append(rim)
	_mesa_wall_noise.append(wall)
	_mesa_notches.append(notches)
	mesa_ledges.append(ledge)


## Mesa `k`'s height at (`dx`, `dz`) from its middle, as its mesh draws it: between the two
## samples round its outline either side of the point (MESA_STEP apart), in the fan from its middle
## or in the triangle of a band between two of their profiles' points (mesa_profile) that holds it,
## each band split as _build_terrain splits it. The fillet's outer edge is on the ground, not sunk.
## A point on a triangle's edge may miss both sides by a rounding error, so the triangle it lies
## deepest in is taken, up to a hundredth of a triangle outside. NAN outside the fillet's outer edge.
func _mesa_height(k: int, dx: float, dz: float) -> float:
	var count := roundi(360.0 / MESA_STEP)
	var i := mini(floori(fposmod(atan2(dz, dx), TAU) / TAU * count), count - 1)
	var j := (i + 1) % count
	var near := mesa_profile(k, TAU * i / count)
	var far := mesa_profile(k, TAU * j / count)
	var near_out := Vector2(cos(TAU * i / count), sin(TAU * i / count))
	var far_out := Vector2(cos(TAU * j / count), sin(TAU * j / count))
	var at := Vector2(dx, dz)
	var weights := _barycentric(at, Vector2.ZERO, near_out * near[0].x, far_out * far[0].x)
	var deepest := minf(weights.x, minf(weights.y, weights.z))
	var height := mesas[k].w
	for p: int in near.size() - 1:
		var a := near_out * near[p].x
		var c := far_out * far[p + 1].x
		var heights: Array[Vector3] = [Vector3(near[p].y, far[p].y, far[p + 1].y),
			Vector3(near[p].y, far[p + 1].y, near[p + 1].y)]
		var corners: Array[Vector2] = [far_out * far[p].x, near_out * near[p + 1].x]
		for half: int in 2:
			weights = _barycentric(at, a, corners[half], c) if half == 0 else _barycentric(at, a, c, corners[half])
			var depth := minf(weights.x, minf(weights.y, weights.z))
			if depth > deepest:
				deepest = depth
				height = weights.dot(heights[half])
	return height if deepest > -0.01 else NAN


## The weights of `a`, `b` and `c` that make `at`; all of them at least 0 inside their triangle.
static func _barycentric(at: Vector2, a: Vector2, b: Vector2, c: Vector2) -> Vector3:
	var area := (b - a).cross(c - a)
	var u := (c - b).cross(at - b) / area
	var v := (a - c).cross(at - c) / area
	return Vector3(u, v, 1.0 - u - v)


## Whether the lattice cell `size` square whose first corner is (`x`, `z`) lies under a mesa: each
## corner MESA_FOOT_MARGIN or more inside its fillet's outer edge, so the mesa covers the cell.
func _under_mesa(x: float, z: float, size: float) -> bool:
	for k: int in mesas.size():
		var under := true
		var reach := _mesa_reach(k)
		for corner: Vector2 in [Vector2(x, z), Vector2(x + size, z), Vector2(x, z + size), Vector2(x + size, z + size)]:
			var dx := corner.x - mesas[k].x
			var dz := corner.y - mesas[k].y
			if dx * dx + dz * dz > reach * reach \
					or sqrt(dx * dx + dz * dz) > _mesa_edge(k, dx, dz) + MESA_FOOT + MESA_APRON - MESA_FOOT_MARGIN:
				under = false
				break
		if under:
			return true
	return false


## The farthest mesa `k` reaches from its middle, its fillet's outer edge where its outline reaches
## farthest, at most 1.18 radii out.
func _mesa_reach(k: int) -> float:
	return mesas[k].z * 1.18 + MESA_FOOT + MESA_APRON


## Places the terrain's features from `rng`, inside the fine lattice: two mesas towards the far
## edge of the view (up the screen, -x and -z), 34 to 46 from the centre (about 10 to 22 beyond
## the 48x48 field's edge), off its diagonal so that they show at the widest zoom, their flat tops 4 to 6 above the dunes' crests; three to five craters well clear of the
## field and of each other; and the channel's course, away from the mesas.
func _place_features(rng: SeededRng) -> void:
	var half := Vector2(grid_size) * 0.5
	var wanted := _count(rng, biome.mesas)
	for attempt: int in 80:
		if mesas.size() == wanted:
			break
		var angle := 0.0
		if biome.mesa_far:
			angle = deg_to_rad(225.0 + rng.range_int(15, 45) * (1 if rng.range_int(0, 1) == 0 else -1))
		else:
			angle = TAU * rng.range_int(0, 359) / 360.0
		var radius := rng.range_int(biome.mesa_radius.x, biome.mesa_radius.y) / 10.0
		var at := Vector2(cos(angle), sin(angle)) * rng.range_int(340, 460) / 10.0
		var height := rng.range_int(biome.mesa_rise.x, biome.mesa_rise.y) / 10.0
		var phases := Vector2(rng.range_int(0, 359), rng.range_int(0, 359)) * TAU / 360.0
		var out := _out_of_field(at.x, at.y)
		if maxf(absf(at.x), absf(at.y)) + radius + 2.0 <= TERRAIN_FINE_REACH and out >= radius + 6.0 \
				and _clear(at, radius + 3.0) and (biome.mesa_far or out > biome.shore.y + radius + 3.0):
			# The home's tops stand over its dunes' crests; a planet's over the ground at its middle, or
			# over its liquid (a sea stack).
			var top := 0.8 * _dune_height(out, blend_end(at.x, at.y)) + out * RISE + height
			if biome.kind != "home":
				var under := _height(at.x, at.y, false)
				if biome.liquid != Biome.Liquid.NONE:
					under = maxf(under, biome.liquid_level)
				top = under + height
			mesas.append(Vector4(at.x, at.y, radius, top))
			_mesa_phases.append(phases)
			_shape_mesa(mesas.size() - 1)
	var count := _count(rng, biome.craters)
	for attempt: int in 80:
		if craters.size() == count:
			break
		var angle := TAU * rng.range_int(0, 3599) / 3600.0
		var radius := rng.range_int(60, 120) / 10.0
		var distance := maxf(half.x, half.y) + radius * 1.4 + rng.range_int(40, 180) / 10.0
		var at := Vector2(cos(angle), sin(angle)) * distance
		if _out_of_field(at.x, at.y) >= radius * 1.4 + 4.0 and _clear(at, radius * 1.5) \
				and maxf(absf(at.x), absf(at.y)) + radius * 1.5 <= TERRAIN_FINE_REACH:
			craters.append(Vector3(at.x, at.y, radius))
	for c: int in biome.channels:
		var course := 0.0
		for attempt: int in 40:
			course = TAU * rng.range_int(0, 3599) / 3600.0
			var apart := true
			for mesa: Vector4 in mesas:
				apart = apart and absf(angle_difference(course, atan2(mesa.y, mesa.x))) > 0.9
			for other: Vector3 in _channels:
				apart = apart and absf(angle_difference(course, other.x)) > 0.9
			if apart:
				break
		var edge := minf(half.x / maxf(absf(cos(course)), 0.001), half.y / maxf(absf(sin(course)), 0.001))
		_channels.append(Vector3(course, TAU * rng.range_int(0, 359) / 360.0, edge + 6.0))
		_channel_courses.append(Vector2(cos(course), sin(course)))
	# The cones (none at home), well out from the field, clear of the rest.
	var wanted_cones := _count(rng, biome.cones)
	for attempt: int in 80:
		if cones.size() >= wanted_cones:
			break
		var angle := TAU * rng.range_int(0, 3599) / 3600.0
		var radius := lerpf(biome.cone_radius.x, biome.cone_radius.y, rng.range_int(0, 100) / 100.0)
		var at := Vector2(cos(angle), sin(angle)) * (maxf(half.x, half.y) + radius + rng.range_int(80, 220) / 10.0)
		var height := lerpf(biome.cone_height.x, biome.cone_height.y, rng.range_int(0, 100) / 100.0)
		var clear := _out_of_field(at.x, at.y) >= radius + 6.0 and _clear(at, radius * 1.2) \
			and maxf(absf(at.x), absf(at.y)) + radius <= TERRAIN_FINE_REACH
		for cone: Vector4 in cones:
			clear = clear and at.distance_to(Vector2(cone.x, cone.y)) > radius + cone.z + 2.0
		if clear:
			cones.append(Vector4(at.x, at.y, radius, height))


## A count from `bounds` (min, max): drawn from `rng` only when they differ, so the home's fixed
## counts draw nothing and its landscape's draws stay as they were.
static func _count(rng: SeededRng, bounds: Vector2i) -> int:
	return bounds.x if bounds.x == bounds.y else rng.range_int(bounds.x, bounds.y)


## Whether a feature reaching `extent` from `at` stays clear of every crater so far, and of every
## mesa so far by MESA_CLEAR beyond its fillet's outer edge towards it.
func _clear(at: Vector2, extent: float) -> bool:
	for cone: Vector4 in cones:
		if at.distance_to(Vector2(cone.x, cone.y)) < extent + cone.z:
			return false
	for crater: Vector3 in craters:
		if at.distance_to(Vector2(crater.x, crater.y)) < extent + crater.z * 1.5:
			return false
	for k: int in mesas.size():
		var away := at - Vector2(mesas[k].x, mesas[k].y)
		if away.length() < extent + _mesa_edge(k, away.x, away.y) + MESA_FOOT + MESA_APRON + MESA_CLEAR:
			return false
	return true


## Whether something reaching `extent` from `at` meets a mesa: comes within its fillet's outer edge
## in the direction of it.
func _meets_mesa(at: Vector2, extent: float) -> bool:
	for k: int in mesas.size():
		var away := at - Vector2(mesas[k].x, mesas[k].y)
		if away.length() < extent + _mesa_edge(k, away.x, away.y) + MESA_FOOT + MESA_APRON:
			return true
	return false


## Chamfered rocks scattered on the terrain clear of the curb, about a quarter of those over 0.8
## in radius with a smaller rock on top, into `mesh`. Each sits on the lowest ground under it, so
## it does not float on a slope. A rock whose footprint meets a mesa (_meets_mesa) is built into a
## mesh that is thrown away, so it draws from `rng` as it would and every other rock keeps its
## place. Returns each kept rock's (x, z, reach).
func _build_rocks(mesh: LowPolyMesh, rng: SeededRng) -> Array[Vector3]:
	var half := Vector2(grid_size) * 0.5
	var spots: Array[Vector3] = []
	var placed := 0
	while placed < biome.rocks:
		var angle := TAU * rng.range_int(0, 3599) / 3600.0
		var distance := maxf(half.x, half.y) + 2.0 + rng.range_int(0, 4000) / 100.0
		var size := rng.range_int(0, 1000) / 1000.0
		var radius := lerpf(ROCK_SMALLEST, ROCK_LARGEST, size * size)
		var x := cos(angle) * distance
		var z := sin(angle) * distance
		if _out_of_field(x, z) < radius + 1.5 or not _dry(x, z):
			continue
		placed += 1
		var into := mesh
		if _meets_mesa(Vector2(x, z), radius * 1.05):
			into = LowPolyMesh.new()
		else:
			spots.append(Vector3(x, z, radius * 1.05))
		var top := _rock(into, Vector3(x, _lowest_ground(x, z, radius) - 0.1 * radius, z), radius, rng)
		if radius > 0.8 and rng.range_int(0, 99) < ROCK_STACKED:
			var lean := Vector2(rng.range_int(-25, 25), rng.range_int(-25, 25)) * radius / 100.0
			var smaller := radius * rng.range_int(40, 55) / 100.0
			_rock(into, Vector3(x + lean.x, top - 0.1 * radius, z + lean.y), smaller, rng)
	return spots


## Rubble beside the curb: the biome's count of small rocks (Biome.rubble) into `mesh`, a quarter along each side of the
## field, each in a stretch of the side of its own and a random RUBBLE_ROCK_OUT out, so they spread
## evenly and form no line. A rock that would come near a crater or a mesa (_clear), the channel, a
## rock in `taken` (each (x, z, reach); it adds its own) or an outcrop tries again in its stretch,
## up to 20 times. Each rests on the lowest ground under it.
func _scatter_rubble(mesh: LowPolyMesh, taken: Array[Vector3], rng: SeededRng) -> void:
	var half := Vector2(grid_size) * 0.5
	var stretches := biome.rubble / 4
	for k: int in biome.rubble:
		# The side's outward direction, +x, +z, -x and -z in turn, and the direction along it.
		var normal: Vector2 = [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP][k % 4]
		var along := Vector2(-normal.y, normal.x)
		for attempt: int in 20:
			var radius := lerpf(RUBBLE_ROCK_RADIUS.x, RUBBLE_ROCK_RADIUS.y, rng.range_int(0, 100) / 100.0)
			var out := lerpf(RUBBLE_ROCK_OUT.x, RUBBLE_ROCK_OUT.y, rng.range_int(0, 1000) / 1000.0)
			var t := (k / 4 + rng.range_int(0, 1000) / 1000.0) / stretches * 2.0 - 1.0
			var at := normal * (absf(normal.dot(half)) + out) + along * t * absf(along.dot(half))
			var fits := _clear(at, radius) and _off_channel(at, radius) and _dry(at.x, at.y)
			for spot: Vector3 in taken:
				fits = fits and at.distance_to(Vector2(spot.x, spot.y)) > spot.z + radius + 0.2
			# No part of an outcrop reaches 3 from its centre.
			for spot: Vector3 in outcrop_spots:
				fits = fits and at.distance_to(Vector2(spot.x, spot.z)) > radius + 3.0
			if fits:
				taken.append(Vector3(at.x, at.y, radius * 1.05))
				_rock(mesh, Vector3(at.x, _lowest_ground(at.x, at.y, radius) - 0.2 * radius, at.y), radius, rng)
				break


## The lowest ground under a rock of `radius` at (`x`, `z`): at its middle and at four points most
## of the way to its edge.
func _lowest_ground(x: float, z: float, radius: float) -> float:
	var ground := terrain_height(x, z)
	for k: int in 4:
		var side := Vector2(cos(k * PI * 0.5), sin(k * PI * 0.5)) * radius * 0.8
		ground = minf(ground, terrain_height(x + side.x, z + side.y))
	return ground


## One rock, a chamfered chunk: a jittered ring of corners on the ground, a shoulder ring a
## little in and most of the way up, a top ring cut in from it (the chamfer) and a low peak,
## flat shaded, in the palette's rock roles. Returns the height of its top.
func _rock(mesh: LowPolyMesh, pos: Vector3, radius: float, rng: SeededRng) -> float:
	var sides := rng.range_int(5, 7)
	var turn := TAU * rng.range_int(0, 359) / 360.0
	var height := radius * rng.range_int(60, 95) / 100.0
	var lower := PackedVector3Array()
	var shoulder := PackedVector3Array()
	var upper := PackedVector3Array()
	for j: int in sides:
		var angle := turn + TAU * (j + rng.range_int(-15, 15) / 100.0) / sides
		var out := Vector3(cos(angle), 0.0, sin(angle)) * radius * rng.range_int(80, 105) / 100.0
		lower.append(pos + out)
		shoulder.append(pos + out * 0.9 + Vector3(0.0, height * rng.range_int(62, 78) / 100.0, 0.0))
		upper.append(pos + out * 0.62 + Vector3(0.0, height * rng.range_int(90, 100) / 100.0, 0.0))
	var lean := Vector2(rng.range_int(-15, 15), rng.range_int(-15, 15)) * radius / 100.0
	var peak := pos + Vector3(lean.x, height * 1.06, lean.y)
	for j: int in sides:
		var k := (j + 1) % sides
		mesh.triangle(lower[j], shoulder[j], shoulder[k], _rock_side)
		mesh.triangle(lower[j], shoulder[k], lower[k], _rock_side)
		mesh.triangle(shoulder[j], upper[j], upper[k], _rock_top)
		mesh.triangle(shoulder[j], upper[k], shoulder[k], _rock_top)
		mesh.triangle(upper[j], peak, upper[k], _rock_top)
	return pos.y + height


## Crystal outcrops on the ring: the biome's count of clusters (Biome.outcrops, scaled by its
## outcrop_scale) of OUTCROP_SHARDS glowing shards, each a
## six-sided crystal leaning out from its cluster's middle, in the palette's shard colours (the
## home's are the resource colours) in turn from a seeded start. Every part of a cluster stays
## OUTCROP_GAP clear of the field, and clusters keep off the mesas, out of the craters' bowls and
## apart. One mesh with its outline.
func _build_outcrops(rng: SeededRng) -> void:
	var half := Vector2(grid_size) * 0.5
	var count := rng.range_int(biome.outcrops.x, biome.outcrops.y)
	var scale := biome.outcrop_scale
	var first := rng.range_int(0, _shards.size() - 1)
	var mesh := LowPolyMesh.new()
	for attempt: int in 200:
		if outcrop_spots.size() == count:
			break
		var angle := TAU * rng.range_int(0, 3599) / 3600.0
		var centre := Vector2(cos(angle), sin(angle)) * (maxf(half.x, half.y) + rng.range_int(60, 260) / 10.0)
		var shards := rng.range_int(OUTCROP_SHARDS.x, OUTCROP_SHARDS.y)
		var spread := (0.3 + 0.15 * shards) * scale
		# A shard's tip leans at most SHARD_LENGTH.y * sin(30 degrees) out, plus its radius.
		if _out_of_field(centre.x, centre.y) < OUTCROP_GAP + spread + SHARD_LENGTH.y * 0.75 * scale \
				or not _outcrop_clear(centre, spread + 2.0) or not _dry(centre.x, centre.y) \
				or (biome.kind != "home" and _rise_under(centre, spread + 0.5) > OUTCROP_TREAD):
			continue
		var surf := _shards[(first + outcrop_spots.size()) % _shards.size()]
		var ground := terrain_height(centre.x, centre.y)
		for s: int in shards:
			var offset := Vector2.ZERO
			var length := lerpf(SHARD_LENGTH.x, SHARD_LENGTH.y, rng.range_int(50, 100) / 100.0) * scale
			var tilt := rng.range_int(0, 10)
			var yaw := rng.range_int(0, 359)
			if s > 0:
				var turn := TAU * rng.range_int(0, 359) / 360.0
				offset = Vector2(cos(turn), sin(turn)) * spread * rng.range_int(45, 100) / 100.0
				length = lerpf(SHARD_LENGTH.x, SHARD_LENGTH.y, rng.range_int(0, 55) / 100.0) * scale
				tilt = rng.range_int(12, 30)
				yaw = roundi(rad_to_deg(atan2(offset.x, offset.y)))
			var foot := centre + offset
			var radius := length * rng.range_int(20, 27) / 100.0
			var profile := PackedVector2Array([Vector2(radius, 0.0), Vector2(radius, length * 0.68),
				Vector2(0.0, length)])
			var base := Vector3(foot.x, terrain_height(foot.x, foot.y) - 0.12 * length, foot.y)
			mesh.lathe(profile, 6, base, surf, Vector3(tilt, yaw, 0.0))
		outcrop_spots.append(Vector3(centre.x, ground, centre.y))
	outcrops = _add_mesh(mesh.to_mesh(), true)
	outcrops_outline = _add_mesh(mesh.to_outline_mesh(), false)


## Whether an outcrop reaching `extent` from `at` keeps off the mesas, out of the craters' bowls
## and clear of the outcrops so far.
func _outcrop_clear(at: Vector2, extent: float) -> bool:
	for mesa: Vector4 in mesas:
		if at.distance_to(Vector2(mesa.x, mesa.y)) < extent + mesa.z + 2.0:
			return false
	for crater: Vector3 in craters:
		if at.distance_to(Vector2(crater.x, crater.y)) < extent + crater.z * 0.8:
			return false
	for spot: Vector3 in outcrop_spots:
		if at.distance_to(Vector2(spot.x, spot.z)) < extent + 3.0:
			return false
	return true


## The terrain's height at a point: flat out to TERRAIN_FLAT outside the field, then ridged dunes
## that grow away from it (flattened round the craters) and a gentle rise, the craters' bowls and
## rims and the channel, all blended in by a wandering distance out (blend_end), with rubble over
## it all; and the mesas, exactly as their own geometry draws them (_mesa_height). The harness marches the view's rays over it.
func terrain_height(x: float, z: float) -> float:
	return _height(x, z, true)


## The terrain's height at a point, with the mesas or, for the ground under them, without.
func _height(x: float, z: float, with_mesas: bool) -> float:
	var out_x := maxf(absf(x) - grid_size.x * 0.5, 0.0)
	var out_z := maxf(absf(z) - grid_size.y * 0.5, 0.0)
	var out := sqrt(out_x * out_x + out_z * out_z)
	if out <= TERRAIN_FLAT:
		return 0.0
	# From 20 out the relief is full and the dunes grown wherever the blend ends: skipped there.
	var full_out := TERRAIN_BLEND_FAR
	if out < 20.0:
		full_out = blend_end(x, z)
	var rubble := RUBBLE * (2.0 * _noise_at(x * 3.0 + 7.0, z * 3.0 + 13.0) - 1.0) \
		* smoothstep(TERRAIN_FLAT, TERRAIN_FLAT + 2.0, out)
	var dunes := 0.0
	if biome.relief == Biome.Relief.DUNES:
		var ridge := 1.0 - absf(2.0 * _noise_at(x * DUNE_SCALE, z * DUNE_SCALE) - 1.0)
		# _dune_height(out, full_out), written out: this runs for every point of the lattice.
		dunes = lerpf(DUNES_NEAR, biome.relief_height, smoothstep(full_out, 20.0, out)) \
			* (0.8 * ridge + 0.2 * _noise_at(x * 2.3 + 37.0, z * 2.3 + 11.0))
	else:
		dunes = _relief(x, z, out, full_out)
	var height := out * RISE
	var distance := sqrt(x * x + z * z)
	# On land with a liquid, a channel is carved down to a bed under its surface (a stream, a lava
	# channel), after the relief; elsewhere it is cut into the ground here, as at home.
	var carve := 0.0
	for c: int in _channels.size():
		var channel := _channels[c]
		# A channel wanders at most CHANNEL_MEANDER from its course: a point well off it is skipped.
		if distance > channel.z and x * _channel_courses[c].x + z * _channel_courses[c].y \
				> distance * cos(CHANNEL_MEANDER + 0.3):
			var across := _channel_across(c, x, z, distance)
			if absf(across) < biome.channel_width:
				var u := 1.0 - (across / biome.channel_width) * (across / biome.channel_width)
				if biome.liquid == Biome.Liquid.NONE:
					height -= biome.channel_depth * u * u * smoothstep(channel.z, channel.z + 5.0, distance)
				else:
					carve = maxf(carve, u * u * smoothstep(channel.z, channel.z + 5.0, distance))
	# The craters and mesas all lie inside the fine lattice.
	if absf(x) > TERRAIN_FINE_REACH or absf(z) > TERRAIN_FINE_REACH:
		return _carved(_beyond_shore(x, z, out, height + dunes + rubble), carve)
	for crater: Vector3 in craters:
		var dx := x - crater.x
		var dz := z - crater.y
		if dx * dx + dz * dz < 4.0 * crater.z * crater.z:
			var t := sqrt(dx * dx + dz * dz) / crater.z
			if biome.faceted:
				t = _facet_distance(dx, dz, crater.z)
				dunes *= smoothstep(0.9, 1.3, t)
				height += crater.z * _pit_profile(t)
				continue
			dunes *= smoothstep(0.8, 1.9, t)
			height += crater.z * _crater_profile(t)
	for cone: Vector4 in cones:
		var dx := x - cone.x
		var dz := z - cone.y
		if dx * dx + dz * dz < cone.z * cone.z:
			var t := sqrt(dx * dx + dz * dz) / cone.z
			dunes = maxf(dunes, cone.w * _cone_profile(t))
	height += dunes
	height = height * smoothstep(TERRAIN_FLAT, full_out, out) + rubble
	height = _carved(_beyond_shore(x, z, out, height), carve)
	if not with_mesas:
		return height
	for k: int in mesas.size():
		var dx := x - mesas[k].x
		var dz := z - mesas[k].y
		var reach := _mesa_reach(k)
		if dx * dx + dz * dz < reach * reach:
			var on_mesa := _mesa_height(k, dx, dz)
			if not is_nan(on_mesa):
				return on_mesa
	return height


## How far across the dry channel's meandering course a point `distance` from the centre lies, in
## world units, either way.
func _channel_across(c: int, x: float, z: float, distance: float) -> float:
	var course := _channels[c].x + CHANNEL_MEANDER * sin(distance / 9.0 + _channels[c].y)
	return angle_difference(course, atan2(z, x)) * distance


## Whether a point reaching `extent` from `at` keeps out of every channel's bed.
func _off_channel(at: Vector2, extent: float) -> bool:
	var distance := at.length()
	for c: int in _channels.size():
		if distance + extent >= _channels[c].z \
				and absf(_channel_across(c, at.x, at.y, distance)) <= biome.channel_width + extent:
			return false
	return true


## How far out from the field the terrain's relief is full at a point: between TERRAIN_BLEND_NEAR
## and TERRAIN_BLEND_FAR, on a noise whose lattice is 4 units across, so it wanders along the edge.
## The harness checks that it does.
func blend_end(x: float, z: float) -> float:
	return lerpf(TERRAIN_BLEND_NEAR, TERRAIN_BLEND_FAR, _noise_at(x * 1.75 + 101.0, z * 1.75 + 59.0))


## The dunes' height `out` units out from the field, where the relief is full `full_out` out: low
## beside it, growing from there to DUNES_FAR 20 out.
static func _dune_height(out: float, full_out: float) -> float:
	return lerpf(DUNES_NEAR, DUNES_FAR, smoothstep(full_out, 20.0, out))


## Mesa `k`'s outline: its distance from the mesa's centre towards (`dx`, `dz`), irregular.
func _mesa_edge(k: int, dx: float, dz: float) -> float:
	var turn := atan2(dz, dx)
	var phases := _mesa_phases[k]
	return mesas[k].z * (1.0 + 0.12 * sin(3.0 * turn + phases.x) + 0.06 * sin(5.0 * turn + phases.y))


## A crater's height `t` radii from its centre, in radii: a flat floor CRATER_DEPTH deep out to
## 0.45, a wall steepening up to a rim CRATER_RIM high at 1, and a gentler slope outside it.
static func _crater_profile(t: float) -> float:
	var height := CRATER_RIM * exp(-pow((t - 1.0) / (0.15 if t < 1.0 else 0.4), 2.0))
	if t < 1.0:
		height -= CRATER_DEPTH * (1.0 - smoothstep(0.45, 1.0, t))
	return height


## How much a point is on a crater's floor: 1 within CRATER_FLOOR radii of a crater's centre,
## fading out over a tenth of its radius beyond.
func _crater_floor(x: float, z: float) -> float:
	for crater: Vector3 in craters:
		var reach := (CRATER_FLOOR + 0.1) * crater.z
		var squared := (x - crater.x) * (x - crater.x) + (z - crater.y) * (z - crater.y)
		if squared < reach * reach:
			return 1.0 - smoothstep(CRATER_FLOOR, CRATER_FLOOR + 0.1, sqrt(squared) / crater.z)
	return 0.0


## A planet's relief at a point `out` from the field, where it is full `full_out` out (the home's
## dunes are written out in _height): by the biome's rule (Biome.Relief), before the blend from the
## flat ground by the field scales it.
func _relief(x: float, z: float, out: float, full_out: float) -> float:
	var grow := smoothstep(full_out, 20.0, out)
	var s := biome.relief_scale
	match biome.relief:
		Biome.Relief.RIDGES:
			# Ridges across the wind, meandering: a long windward side and a steep slip face.
			var d := (x * biome.wind.x + z * biome.wind.y) / biome.spacing \
				+ 1.4 * (_noise_at(x * 0.35 + 17.0, z * 0.35 + 3.0) - 0.5)
			var t := d - floorf(d)
			var p := t / RIDGE_WINDWARD if t < RIDGE_WINDWARD else (1.0 - t) / (1.0 - RIDGE_WINDWARD)
			p = p * p * (3.0 - 2.0 * p)
			var crest := 0.55 + 0.45 * _noise_at(x * 0.6 + 5.0, z * 0.6 + 41.0)
			return lerpf(DUNES_NEAR, biome.relief_height, grow) * p * crest
		Biome.Relief.SHORE:
			var ripple := 1.0 - absf(2.0 * _noise_at(x * 0.9, z * 0.9) - 1.0)
			return biome.relief_height * (0.4 + 0.6 * grow) * (0.7 * ripple + 0.3 * _noise_at(x * 2.3 + 37.0, z * 2.3 + 11.0))
		Biome.Relief.TERRACES:
			var hill := biome.relief_height * _noise_at(x * s + 9.0, z * s + 27.0) * (0.25 + 0.75 * grow)
			return _stepped(hill, biome.spacing, TERRACE_TREAD)
		Biome.Relief.BILLOWS:
			var b := smoothstep(0.3, 0.8, _noise_at(x * s + 3.0, z * s + 19.0))
			var puff := 1.0 - (1.0 - b) * (1.0 - b)
			var small := smoothstep(0.5, 0.85, _noise_at(x * s * 2.2 + 61.0, z * s * 2.2 + 5.0))
			return biome.relief_height * (0.35 + 0.65 * grow) * (0.75 * puff + 0.35 * small * small)
		Biome.Relief.GLACIER:
			var sheet := biome.relief_height * _noise_at(x * s + 11.0, z * s + 31.0) * (0.3 + 0.7 * grow)
			var height := _stepped(sheet, biome.spacing, 0.85)
			var crack := absf(2.0 * _noise_at(x * biome.cuts.z + 51.0, z * biome.cuts.z + 7.0) - 1.0)
			height -= biome.cuts.x * (1.0 - smoothstep(0.04, 0.14, crack)) * smoothstep(5.0, 9.0, out)
			var ridge := absf(2.0 * _noise_at(x * biome.cuts.z * 0.6 + 71.0, z * biome.cuts.z * 0.6 + 13.0) - 1.0)
			return height + biome.cuts.y * (1.0 - smoothstep(0.0, 0.12, ridge)) * grow
		Biome.Relief.BASALT:
			var plates := biome.relief_height * _noise_at(x * s + 23.0, z * s + 2.0) * (0.3 + 0.7 * grow)
			# The lowest plates sink under the lava's surface, so the plates stand in a lava sea.
			var height := _stepped(plates, biome.spacing, 0.9) - BASALT_SINK * grow
			# Pools, sunk below the lava's surface.
			var pool := smoothstep(0.62, 0.65, _noise_at(x * 0.5 + 91.0, z * 0.5 + 3.0)) * smoothstep(6.0, 10.0, out)
			return lerpf(height, biome.liquid_level - 0.6, pool)
		Biome.Relief.GEODE:
			# Terraces rising outwards from the field in rings, wobbling round it.
			var ring := (out - full_out + 4.0 * (_noise_at(x * 0.4 + 13.0, z * 0.4 + 57.0) - 0.5)) / biome.spacing
			var steps := clampf(ring, 0.0, GEODE_STEPS)
			return biome.relief_height / GEODE_STEPS * _stepped(steps, 1.0, GEODE_TREAD) \
				+ 0.4 * _noise_at(x * 1.7 + 3.0, z * 1.7 + 9.0) * grow
		Biome.Relief.FAULTS:
			var blocks := biome.relief_height * _noise_at(x * s + 41.0, z * s + 17.0) * (0.3 + 0.7 * grow)
			var height := _stepped(blocks, biome.spacing, 0.93)
			var chasm := absf(2.0 * _noise_at(x * biome.cuts.z + 29.0, z * biome.cuts.z + 83.0) - 1.0)
			return height - biome.cuts.x * (1.0 - smoothstep(0.05, 0.13, chasm)) * smoothstep(5.0, 9.0, out)
		Biome.Relief.MOUNDS:
			# Fat swollen mounds, bulging ridges like something growing under the ground, and sunken
			# hollows with a soft rim round them, their floors under the spore pools' surface.
			var mound := smoothstep(0.42, 0.76, _noise_at(x * s + 3.0, z * s + 77.0))
			mound = mound * mound * (3.0 - 2.0 * mound)
			var swell := 0.85 + 0.3 * _noise_at(x * 1.9 + 5.0, z * 1.9 + 23.0)
			var ridge := smoothstep(0.78, 0.97, 1.0 - absf(2.0 * _noise_at(x * s * 0.9 + 61.0, z * s * 0.9 + 17.0) - 1.0))
			var deep := _noise_at(x * s * 0.8 + 33.0, z * s * 0.8 + 9.0)
			var hollow := smoothstep(0.64, 0.78, deep)
			var rim := exp(-pow((deep - 0.6) / 0.06, 2.0))
			return biome.relief_height * (0.3 + 0.7 * grow) * (mound * swell + 0.6 * ridge * ridge + 0.35 * rim) \
				- (biome.relief_height + 1.4) * hollow * grow
	return 0.0


## `height` in steps of `step`: flat treads, each rising to the next over the last (1 - `tread`)
## of the step, smoothly, so the risers are steep but not vertical.
static func _stepped(height: float, step: float, tread: float) -> float:
	var q := height / step
	var floor_q := floorf(q)
	return step * (floor_q + smoothstep(tread, 1.0, q - floor_q))


## `height` carved down by `carve` (0 to 1) towards a channel's bed under the land's liquid.
func _carved(height: float, carve: float) -> float:
	return height if carve <= 0.0 else lerpf(height, biome.liquid_level - CHANNEL_BED, carve)


## How far out a point (`dx`, `dz`) from a faceted pit's middle lies, in its radii, measured to a
## hexagon (the pit's outline), turned by a phase of the pit's own: 1 on the outline.
static func _facet_distance(dx: float, dz: float, radius: float) -> float:
	var sector := TAU / 6.0
	var a := fposmod(atan2(dz, dx) + radius * 1.7, sector) - sector * 0.5
	return sqrt(dx * dx + dz * dz) * cos(a) / (radius * cos(sector * 0.5))


## A faceted pit's height `t` (_facet_distance) from its middle, in radii: a flat floor PIT_DEPTH
## deep out to PIT_FLOOR, then walls rising in three steps of flat ledges to the ground at the
## outline, with no rim.
static func _pit_profile(t: float) -> float:
	if t >= 1.0:
		return 0.0
	var up := clampf((t - PIT_FLOOR) / (1.0 - PIT_FLOOR), 0.0, 1.0)
	return -PIT_DEPTH * (1.0 - _stepped(up * 3.0, 1.0, 0.6) / 3.0)


## A cone's height `t` radii from its middle, as a share of its height: a concave flank up to a
## crater rim at CONE_CRATER radii, and the crater's floor sunk below it.
static func _cone_profile(t: float) -> float:
	if t >= CONE_CRATER:
		var u := (1.0 - t) / (1.0 - CONE_CRATER)
		return u * u * (3.0 - 2.0 * u) * (0.6 + 0.4 * u)
	return 1.0 - 0.35 * (1.0 - smoothstep(0.0, CONE_CRATER, t))


## Past the shore of a land with a liquid round it (a sea, a cloud sea), the ground `height` falls
## away below the liquid's surface; islets rise from it here and there. Without one, `height` as it is.
func _beyond_shore(x: float, z: float, out: float, height: float) -> float:
	if biome.relief != Biome.Relief.SHORE and biome.relief != Biome.Relief.BILLOWS:
		return height
	var shore := lerpf(biome.shore.x, biome.shore.y, _noise_at(x * 0.45 + 47.0, z * 0.45 + 19.0))
	var away := smoothstep(shore, shore + SHORE_SLOPE, out)
	if away <= 0.0:
		return height
	var islet := smoothstep(0.68, 0.8, _noise_at(x * 0.45 + 63.0, z * 0.45 + 37.0)) * smoothstep(shore + 6.0, shore + 10.0, out)
	var bed := biome.liquid_level - biome.shore_drop * (0.6 + 0.4 * _noise_at(x * 0.7 + 3.0, z * 0.7 + 71.0))
	return lerpf(height, bed, away * (1.0 - islet))


## A planet's props (Biome.props, SceneryModels.props_of its kind: landmark, mid, small, low), placed
## by its landform from a stream of their own (PROP_SALT and the landscape's seed): each prop of the
## kind its count of times, at a random spot its role's distance out (PROP_OUT) that suits its site
## (Biome.prop_sites, _suits: on flat ground, on high ground, in a hollow, on a shore, at a lava's
## edge, in the sea, anywhere), on dry ground unless it may stand wet, on a slope only if it may,
## clear of the mesas, the craters, the cones, the channels (but for a shore's or a lava edge's), the
## rocks, the outcrops and each other; a landmark or a mid prop never in the field's corner nearest the
## camera within NEAR_CORNER of it, so nothing tall stands between the camera and the field. Each is
## one of its VARIANTS, built once a battle at scale 1 in the palette's colours, then turned about +Y,
## scaled (PROP_SCALE by role) and set on the lowest ground under it, its arrays merged into one body
## and one outline: two draws for all of them. The body casts shadows; the outline does not.
func _build_props(taken: Array[Vector3]) -> void:
	var names := SceneryModels.props_of(biome.kind)
	var rng := SeededRng.new(Sector.mix(PROP_SALT, scenery_seed))
	var colours := SceneryModels.colours_from(palette)
	var half := Vector2(grid_size) * 0.5
	var built := {}
	var body := _MergedArrays.new()
	var outline := _MergedArrays.new()
	for i: int in mini(names.size(), biome.props.size()):
		var name := names[i]
		var info: Array = SceneryModels.INFO[name]
		var role: int = info[0]
		var slope_ok: bool = info[1]
		var wet_ok: bool = info[2]
		var site := biome.prop_sites[i] if i < biome.prop_sites.size() else "any"
		var reach: Vector2 = PROP_OUT[role]
		var scales: Vector2 = PROP_SCALE[role]
		var placed := 0
		for attempt: int in biome.props[i] * PROP_TRIES:
			if placed == biome.props[i]:
				break
			var variant := rng.range_int(0, SceneryModels.VARIANTS - 1)
			var scale := lerpf(scales.x, scales.y, rng.range_int(0, 100) / 100.0)
			var turn := TAU * rng.range_int(0, 359) / 360.0
			var angle := TAU * rng.range_int(0, 3599) / 3600.0
			var at := Vector2(cos(angle), sin(angle)) * (maxf(half.x, half.y) + lerpf(reach.x, reach.y, rng.range_int(0, 1000) / 1000.0))
			var key := "%s:%d" % [name, variant]
			if not built.has(key):
				built[key] = SceneryModels.build(name, variant, colours, scenery_seed)
			var prop: SceneryModels.Prop = built[key]
			# An arch turns its span across the camera's view, so it reads as an arch, not a pillar.
			if name.ends_with("_arch"):
				turn = _across_view(prop) + deg_to_rad(rng.range_int(-ARCH_TURN, ARCH_TURN))
			var radius := prop.radius * scale
			var out := _out_of_field(at.x, at.y)
			if out < radius + reach.x or maxf(absf(at.x), absf(at.y)) + radius > TERRAIN_FINE_REACH:
				continue
			if role <= SceneryModels.Role.MID and at.x > 0.0 and at.y > 0.0 and out < NEAR_CORNER:
				continue
			if _meets_mesa(at, radius) or not _clear(at, radius):
				continue
			if site != "shore" and site != "lava_edge" and not _off_channel(at, radius):
				continue
			if not _suits(site, at, radius) or (not wet_ok and not _dry_under(at, radius)):
				continue
			if not slope_ok and _rise_under(at, radius) > radius * PROP_TILT:
				continue
			var fits := true
			for spot: Vector3 in taken:
				fits = fits and at.distance_to(Vector2(spot.x, spot.y)) > spot.z + radius + 0.3
			for spot: Vector3 in outcrop_spots:
				fits = fits and at.distance_to(Vector2(spot.x, spot.z)) > radius + 3.0
			for spot: Vector4 in prop_spots:
				fits = fits and at.distance_to(Vector2(spot.x, spot.y)) > spot.z + radius + 0.3
			if not fits:
				continue
			var ground := _lowest_ground(at.x, at.y, radius * 0.6)
			var place := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * scale), Vector3(at.x, ground, at.y))
			# Each copy's animated parts run a phase of their own, so copies of one variant do not
			# bob, pulse or flicker in step (merged at one origin, they share one SPREAD bucket).
			var shift := rng.range_int(0, PHASE_STEPS - 1)
			body.add(prop.body, place, shift)
			outline.add(prop.outline, place, shift)
			prop_spots.append(Vector4(at.x, at.y, radius, i))
			prop_phases.append(shift)
			placed += 1
	if biome.liquid == Biome.Liquid.CLOUD:
		_build_cloud_banks(taken, outline)
	if body.is_empty():
		return
	props = _add_mesh(LowPolyMesh.body_mesh(body.arrays(), []), true)
	if not outline.is_empty():
		props_outline = _add_mesh(LowPolyMesh.outline_mesh(outline.arrays()), false)


## A cloud sea's banks (SceneryModels.cloud_bank), from a stream of their own (CLOUD_BANK_SALT and
## the landscape's seed), merged into one body on liquid.gdshader (its cloud banks' mode, toned as the
## deck's billows are; casting shadows) and into the props' `outline`: CLOUD_BANKS[0] at the shelf's
## foot, where the ground falls through the deck (BANK_FOOT under it), rising part-way up its cliffs,
## and CLOUD_BANKS[1] out on the sea, standing proud of the deck; each scaled (BANK_SCALE by place),
## turned, clear of the field, of the `taken` rocks, of the props and of each other, and, like a
## landmark, never in the field's corner nearest the camera within NEAR_CORNER of it. Each bank's
## lobes bob on a phase shift of its own.
func _build_cloud_banks(taken: Array[Vector3], outline: _MergedArrays) -> void:
	var body := _MergedArrays.new()
	var rng := SeededRng.new(Sector.mix(CLOUD_BANK_SALT, scenery_seed))
	var level := biome.liquid_level
	var built: Array[SceneryModels.Prop] = []
	for variant: int in 3:
		built.append(SceneryModels.cloud_bank(variant, palette.liquid_shallow.lerp(Color.WHITE, BANK_LIGHT), palette.liquid_mid,
			scenery_seed))
	var banks := cloud_bank_spots
	for place: int in 2:
		var placed := 0
		for attempt: int in CLOUD_BANKS[place] * BANK_TRIES:
			if placed == CLOUD_BANKS[place]:
				break
			var at := Vector2(rng.range_int(-1000, 1000), rng.range_int(-1000, 1000)) / 1000.0 * BANK_REACH
			var variant := rng.range_int(0, 1) if place == 0 else rng.range_int(0, 2)
			var scales: Vector2 = BANK_SCALE[place]
			var scale := lerpf(scales.x, scales.y, rng.range_int(0, 100) / 100.0)
			var turn := TAU * rng.range_int(0, 359) / 360.0
			var prop := built[variant]
			var radius := prop.radius * scale
			var ground := terrain_height(at.x, at.y)
			var suits := ground < level - BANK_FOOT.x and ground > level - BANK_FOOT.y if place == 0 \
				else ground < level - BANK_FOOT.y
			var out := _out_of_field(at.x, at.y)
			if not suits or out < radius + TERRAIN_FLAT or maxf(absf(at.x), absf(at.y)) + radius > BANK_REACH:
				continue
			if at.x > 0.0 and at.y > 0.0 and out < NEAR_CORNER + radius:
				continue
			var fits := true
			for spot: Vector3 in taken:
				fits = fits and at.distance_to(Vector2(spot.x, spot.y)) > spot.z + radius
			for spot: Vector4 in prop_spots:
				fits = fits and at.distance_to(Vector2(spot.x, spot.y)) > spot.z + radius
			for spot: Vector3 in banks:
				fits = fits and at.distance_to(Vector2(spot.x, spot.y)) > (spot.z + radius) * BANK_GAP
			if not fits:
				continue
			var shift := rng.range_int(0, PHASE_STEPS - 1)
			var place_at := Transform3D(Basis(Vector3.UP, turn).scaled(Vector3.ONE * scale), Vector3(at.x, level, at.y))
			body.add(prop.body, place_at, shift)
			outline.add(prop.outline, place_at, shift)
			banks.append(Vector3(at.x, at.y, radius))
			placed += 1
	if body.is_empty():
		return
	var mesh := ArrayMesh.new()
	var arrays := body.arrays()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, LowPolyMesh.format_of(arrays))
	mesh.surface_set_material(0, _liquid_material(4, null, null))
	cloud_banks = _add_mesh(mesh, true)


## The turn about +Y that lays `prop`'s longest reach across the ground (its vertices' principal
## axis in x and z) square to the camera's view, which looks down along IsoCamera.YAW_DEG.
static func _across_view(prop: SceneryModels.Prop) -> float:
	var xx := 0.0
	var zz := 0.0
	var xz := 0.0
	for v: Vector3 in prop.body[Mesh.ARRAY_VERTEX] as PackedVector3Array:
		xx += v.x * v.x
		zz += v.z * v.z
		xz += v.x * v.z
	var span := 0.5 * atan2(2.0 * xz, xx - zz)
	# The camera looks along -Z turned by its yaw, (x, z) = (-sin, -cos); square to that is (-z, x)
	# of it. A turn of φ about +Y takes the angle atan2(z, x) of a direction to that less φ.
	var view := deg_to_rad(IsoCamera.YAW_DEG)
	var forward := Vector2(-sin(view), -cos(view))
	var square := atan2(forward.x, -forward.y)
	return span - square


## Whether a prop reaching `radius` from `at` stands where its `site` asks (_build_props): "flat"
## ground; "high" ground, over the ground round it; "low" ground, in a hollow under it; a "shore",
## near a liquid's surface; a "lava_edge", just over the lava; the "sea", well under its surface; or
## "any".
func _suits(site: String, at: Vector2, radius: float) -> bool:
	var here := terrain_height(at.x, at.y)
	match site:
		"flat":
			return _rise_under(at, radius) < radius * PROP_TILT
		"high", "low":
			var round_about := 0.0
			for k: int in 6:
				var side := Vector2(cos(k * TAU / 6.0), sin(k * TAU / 6.0)) * (radius + 3.0)
				round_about += terrain_height(at.x + side.x, at.y + side.y) / 6.0
			return here > round_about + 0.3 if site == "high" else here < round_about - 0.3
		"shore":
			return absf(here - biome.liquid_level) < SHORE_BAND
		"lava_edge":
			return here > biome.liquid_level + 0.1 and here < biome.liquid_level + LAVA_EDGE
		"sea":
			return here < biome.liquid_level - 0.5
	return true


## How far the ground rises and falls under a footprint `radius` round `at`: its highest less its
## lowest, at the middle and at six points near the edge.
func _rise_under(at: Vector2, radius: float) -> float:
	var low := terrain_height(at.x, at.y)
	var high := low
	for k: int in 6:
		var side := Vector2(cos(k * TAU / 6.0), sin(k * TAU / 6.0)) * radius * 0.85
		var height := terrain_height(at.x + side.x, at.y + side.y)
		low = minf(low, height)
		high = maxf(high, height)
	return high - low


## Whether all of a footprint `radius` round `at` stands clear of the liquid (_dry at its middle and
## at four points near its edge).
func _dry_under(at: Vector2, radius: float) -> bool:
	if not _dry(at.x, at.y):
		return false
	for k: int in 4:
		var side := Vector2(cos(k * PI * 0.5), sin(k * PI * 0.5)) * radius * 0.8
		if not _dry(at.x + side.x, at.y + side.y):
			return false
	return true


## Surface arrays (vertex, normal, UV, UV2, colour, as LowPolyMesh makes them, unindexed) gathered
## from many copies of meshes, each copy moved by a transform of a turn about +Y, an even scale and a
## move: its vertices transformed, its normals turned, and its parts' phases (the colour's alpha, a
## byte of PHASE_STEPS steps: effects.gdshaderinc's surf_phase) shifted by a number of steps of its
## own.
class _MergedArrays:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var colors := PackedColorArray()

	func add(arrays: Array, place: Transform3D, shift: int) -> void:
		if arrays.is_empty():
			return
		vertices.append_array(place * (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		normals.append_array(Transform3D(place.basis.orthonormalized(), Vector3.ZERO) * (arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		uvs.append_array(arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array)
		uv2s.append_array(arrays[Mesh.ARRAY_TEX_UV2] as PackedVector2Array)
		var first := colors.size()
		colors.append_array(arrays[Mesh.ARRAY_COLOR] as PackedColorArray)
		for k: int in range(first, colors.size()):
			var c := colors[k]
			c.a = float((roundi(c.a * 255.0) + shift) % PHASE_STEPS) / 255.0
			colors[k] = c

	func is_empty() -> bool:
		return vertices.is_empty()

	func arrays() -> Array:
		var made := []
		made.resize(Mesh.ARRAY_MAX)
		made[Mesh.ARRAY_VERTEX] = vertices
		made[Mesh.ARRAY_NORMAL] = normals
		made[Mesh.ARRAY_TEX_UV] = uvs
		made[Mesh.ARRAY_TEX_UV2] = uv2s
		made[Mesh.ARRAY_COLOR] = colors
		return made


## Whether the ground at a point stands clear of the land's liquid (always, with none).
func _dry(x: float, z: float) -> bool:
	return biome.liquid == Biome.Liquid.NONE or terrain_height(x, z) > biome.liquid_level + 0.25


## How far a point lies outside the field, in world units (0 inside).
func _out_of_field(x: float, z: float) -> float:
	return Vector2(maxf(absf(x) - grid_size.x * 0.5, 0.0), maxf(absf(z) - grid_size.y * 0.5, 0.0)).length()


## Smoothly interpolated lattice noise in [0, 1]. Written out, as the terrain asks for some
## 30,000 values.
func _noise_at(x: float, z: float) -> float:
	var gx := x / NOISE_CELL
	var gz := z / NOISE_CELL
	var ix := floori(gx)
	var iz := floori(gz)
	var fx := gx - ix
	var fz := gz - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var left := posmod(ix, NOISE_SIZE)
	var right := (left + 1) % NOISE_SIZE
	var near := posmod(iz, NOISE_SIZE) * NOISE_SIZE
	var far := (near + NOISE_SIZE) % (NOISE_SIZE * NOISE_SIZE)
	var top := _noise[near + left] + (_noise[near + right] - _noise[near + left]) * fx
	var bottom := _noise[far + left] + (_noise[far + right] - _noise[far + left]) * fx
	return top + (bottom - top) * fz
