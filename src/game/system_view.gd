class_name SystemView
extends Node3D
## The planetary system's scene (docs/reference/input-camera.md, **The system view**): swapped into
## the main viewport in the base's place while the system map is open, as a battle is
## (main._show_system). It holds the backdrop (SpaceBackdrop, its sky the targets' set's: sky_seed,
## its calm round the home planet and its reach set by the system's framing: frame_sky),
## one sun light along
## PlanetModels.SUN, the home planet (PlanetModels.home_data at the base's Command Center level) at
## the origin, a planet a raid target (PlanetModels.target_data, a player's player_data) at its place on the system's plane
## (y = 0; a target's place.x on world x, place.y on world z), its camera (SystemCamera, with an
## environment of its own: the base's, clearing to SpaceBackdrop.SPACE) and its own WorldInput, the
## gestures the screen (SystemMap) turns into pans, zooms and taps.
##
## The planets are built off the main thread: show_planets() hands the array work (PlanetModels.home_data,
## target_data, about 70 ms for seven) to one WorkerThreadPool task (BuildJob), and collect(), which
## the screen calls every frame it is open, makes their nodes on the main thread once the task has
## finished (PlanetModels.node, a fraction of a millisecond each). A planet is built once: the home
## planet again only when the Command Center's level changes, a target's only when what it is drawn
## from does (_same_planet). The players may change while the outposts stand: only theirs change over. Opening, the task has the star map's line, about a quarter second before it
## opens (SystemMap.OPENS_AT); a planet not in by then pops in as it arrives. A scan's new set changes over: the old planets
## shrink out (CHANGE_OUT seconds) while the new set builds, and pop in as they arrive (CHANGE_IN,
## overshooting a little), each one tween, no script per planet per frame. A show_planets() while a task runs
## waits for it to finish, then starts again from the latest; a task's result for an older call is
## dropped. Out of the tree the task runs on, its nodes made at the next collect(); freed, the view
## waits for it.
##
## Planets cast no shadow (their bodies' casting turned off as they come); the light casts one only
## so the planets draw with the shader variants the base has compiled.

## The scene's light: as strong as the base's key light; how far its (empty) shadow reaches.
const SUN_ENERGY := 1.0
const SHADOW_REACH := 80.0
## The backdrop's seed until targets are shown, and its reach each way from the origin until the
## system is framed (frame_sky).
const BACKDROP_SEED := 7
const BACKDROP_EXTENT := 45.0
## A scan's change-over: the old set's shrink and the new set's pop, seconds.
const CHANGE_OUT := 0.22
const CHANGE_IN := 0.3
## How long (seconds) the sky's far features take to fade in once placed, and out before they move.
const FEATURES_IN := 0.4
const FEATURES_OUT := 0.2

var camera: SystemCamera
var input: WorldInput
## The targets shown, and their planets, in the same order (null until built).
var targets: Array[RaidTarget] = []
var planets: Array[Node3D] = []
var home: Node3D
var backdrop: Node3D
## The sky's seed for the targets shown, and whether it has been laid out for their opening view yet.
var _sky_seed: int = BACKDROP_SEED
var _sky_framed: bool = false
## What frame_sky() did to the sky: nothing, laid a new one out, or hid its far features for a new
## screen size.
enum { SKY_KEPT, SKY_NEW, SKY_RESIZED }
## The sky's opening eye and the screen it was framed on, for fit_sky().
var _sky_eye := SpaceBackdrop.OPENING_EYE
var _sky_view := Vector2.ZERO
## Whether the far features fade at once (the map's `instant`, a harness hook), and their fade.
var fade_at_once: bool = false
var _features_fade: Tween
var _home_level: int = -1
var _sun: DirectionalLight3D
## The planets shrinking out, freed when their tween ends.
var _leaving: Array[Node3D] = []
## The change-over's tweens running, one a planet popping in or shrinking out, killed when it is
## finished at once or the planet is sent off.
var _tweens: Dictionary[Node3D, Tween] = {}
## The build task running (null for none), and the count of show_planets() calls, which a task's result
## must match to be used.
var _job: BuildJob
var _generation: int = 0
## Whether the planets arriving pop in (a scan's change-over, or any arriving while the system shows).
var _pop: bool = false


## The array work of the planets to build, on a WorkerThreadPool thread: its inputs, copied on the
## main thread; its results, written by the task only and read after wait_for_task_completion.
class BuildJob:
	var generation: int
	## The home planet's level, 0 for none to build.
	var cc: int = 0
	## Per target to build: its place in the view's list and its inputs.
	var slots: PackedInt32Array = PackedInt32Array()
	var seeds: PackedInt64Array = PackedInt64Array()
	var radii: PackedFloat32Array = PackedFloat32Array()
	var bands: PackedStringArray = PackedStringArray()
	var kinds: PackedStringArray = PackedStringArray()
	var cleared: PackedByteArray = PackedByteArray()
	var ccs: PackedInt32Array = PackedInt32Array()
	var hues: PackedFloat32Array = PackedFloat32Array()
	var task: int = -1
	var home: PlanetModels.PlanetData
	var results: Array[PlanetModels.PlanetData] = []

	func run() -> void:
		if cc > 0:
			home = PlanetModels.home_data(cc)
		for i: int in slots.size():
			if kinds[i] == RaidTarget.PLAYER:
				results.append(PlanetModels.player_data(seeds[i], radii[i], ccs[i], hues[i]))
			else:
				results.append(PlanetModels.target_data(seeds[i], radii[i], bands[i], kinds[i], cleared[i] == 1))


func setup() -> void:
	camera = SystemCamera.new()
	add_child(camera)
	_sun = DirectionalLight3D.new()
	_sun.basis = Basis.looking_at(PlanetModels.SUN.normalized(), Vector3.UP)
	_sun.light_color = MaterialKit.SUN
	_sun.light_energy = SUN_ENERGY
	# A shadowed light, as the base's is, so the planets draw with the shader variants the base has
	# already compiled (with a light casting none their first frame cost a compile of about 85 ms);
	# the planets cast none, so its shadow pass draws nothing.
	_sun.shadow_enabled = true
	_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun.directional_shadow_max_distance = SHADOW_REACH
	add_child(_sun)
	backdrop = SpaceBackdrop.make(BACKDROP_SEED, BACKDROP_EXTENT)
	add_child(backdrop)
	# No far feature shows until fit_sky() places one.
	SpaceBackdrop.material_of(backdrop).set_shader_parameter("features_alpha", 0.0)
	input = WorldInput.new()
	add_child(input)


## The first time in the world, the camera takes the world's environment (the base's: its ambient
## light and tonemap) clearing to SpaceBackdrop.SPACE in place of its sky, which is drawn for the
## base's fixed orthographic angle. A copy of it, not an environment built anew: the planets then
## draw with the shader variants the base has compiled, where a new one cost a frame of about 85 ms.
func _enter_tree() -> void:
	if camera.environment != null:
		return
	var environment := get_world_3d().environment.duplicate() as Environment
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = SpaceBackdrop.SPACE
	camera.environment = environment


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_finish_job()


## Shows the home planet at Command Center `cc_level` and `new_targets`: a planet a target, the ones
## drawn as they were (_same_planet) kept, the rest built off the main thread (collect). A set of
## other outposts (a scan, another base) changes over when `animate`: the old planets shrink out and
## the new pop in; otherwise the old go at once. It brings its own sky (sky_seed), at once. With the
## same outposts, only the players who left, came or changed change over so.
## True when the planets changed.
func show_planets(cc_level: int, new_targets: Array[RaidTarget], animate: bool) -> bool:
	var changed := cc_level != _home_level or new_targets.size() != targets.size()
	if outpost_ids(new_targets) == outpost_ids(targets):
		var was: Dictionary[String, int] = {}
		for i: int in targets.size():
			was[targets[i].id] = i
		var kept: Array[Node3D] = []
		for target: RaidTarget in new_targets:
			var i: int = was.get(target.id, -1)
			if i >= 0 and _same_planet(targets[i], target):
				kept.append(planets[i])
				planets[i] = null
				continue
			kept.append(null)
			changed = true
			if target.kind == RaidTarget.PLAYER:
				_pop = animate
		for i: int in planets.size():
			if planets[i] != null:
				_send_off(planets[i], animate and targets[i].kind == RaidTarget.PLAYER)
		planets = kept
		targets = new_targets
	else:
		changed = true
		_drop_leaving()
		for planet: Node3D in planets:
			if planet != null:
				_send_off(planet, animate)
		targets = new_targets
		if not targets.is_empty():
			_sky_seed = sky_seed(targets)
			_sky_framed = false
			# The new set's clouds and stars at once; the old far features fade out, the new ones in
			# once fit_sky() places them.
			SpaceBackdrop.set_seed(backdrop, _sky_seed, SpaceBackdrop.OPENING_EYE, PackedVector3Array(), [], Vector2.ZERO, false)
			_fade_features(0.0)
		planets.clear()
		planets.resize(targets.size())
		_pop = animate
	if changed:
		_home_level = cc_level
		_generation += 1
		_build()
	return changed


## A planet going: shrinking out when `animate`, else at once; one still popping in stops there, as its
## tween would die with it unfinished.
func _send_off(planet: Node3D, animate: bool) -> void:
	if _tweens.has(planet):
		_tweens[planet].kill()
		_tweens.erase(planet)
	if not animate:
		planet.queue_free()
		return
	_leaving.append(planet)
	var out := planet.create_tween()
	out.tween_property(planet, "scale", Vector3.ONE * 0.01, CHANGE_OUT).set_trans(Tween.TRANS_BACK) \
		.set_ease(Tween.EASE_IN)
	out.tween_callback(_left.bind(planet))
	_track(planet, out)


## Whether target `b`'s planet is target `a`'s, of the same id: what it is drawn from, and where it
## stands (an outpost's follows from its id).
static func _same_planet(a: RaidTarget, b: RaidTarget) -> bool:
	return a.cleared == b.cleared and (a.kind != RaidTarget.PLAYER
		or (a.cc == b.cc and a.place == b.place and a.radius == b.radius and a.hue == b.hue))


## The ids of the outposts of `set_of`, in order: what makes one set of targets another (a scan,
## another base), whoever the players are.
static func outpost_ids(set_of: Array[RaidTarget]) -> PackedStringArray:
	var ids := PackedStringArray()
	for target: RaidTarget in set_of:
		if target.kind == RaidTarget.OUTPOST:
			ids.append(target.id)
	return ids


## Starts the build of what is missing (the home planet at its level, the targets with no planet),
## unless a task runs: then _take starts it once that task is done.
func _build() -> void:
	if _job != null:
		return
	var job := BuildJob.new()
	job.generation = _generation
	if home == null or home.get_meta(&"level", 0) != _home_level:
		job.cc = _home_level
	for i: int in targets.size():
		if planets[i] != null:
			continue
		var target := targets[i]
		job.slots.append(i)
		job.seeds.append(target.seed)
		job.radii.append(target.radius)
		job.bands.append(target.band)
		job.kinds.append(target.kind)
		job.cleared.append(1 if target.cleared else 0)
		job.ccs.append(target.cc)
		job.hues.append(target.hue)
	if job.cc == 0 and job.slots.is_empty():
		return
	job.task = WorkerThreadPool.add_task(job.run, false, "Build the system's planets")
	_job = job


## Makes the nodes of the planets the build task has finished, on the main thread; the screen calls
## it every frame it is open. Nothing while the task runs, or with none. True when planets came.
func collect() -> bool:
	if _job == null or not WorkerThreadPool.is_task_completed(_job.task):
		return false
	return _take()


## Waits for the build under way, if any, and makes its nodes: for the harness and for leaving.
func finish_build() -> void:
	while _job != null:
		_take()


## Takes the finished task's result (waiting for it) and, unless a later show_planets() made it stale,
## makes its nodes; then starts the build of whatever is still missing.
func _take() -> bool:
	var job := _job
	_job = null
	WorkerThreadPool.wait_for_task_completion(job.task)
	var came := false
	if job.generation == _generation:
		if job.home != null:
			if home != null:
				home.queue_free()
			home = PlanetModels.node(job.home)
			home.set_meta(&"level", job.cc)
			_add(home, false)
			came = true
		for i: int in job.slots.size():
			var slot := job.slots[i]
			if slot < planets.size() and planets[slot] == null:
				var planet := PlanetModels.node(job.results[i])
				planet.position = place_of(targets[slot])
				planets[slot] = planet
				_add(planet, _pop)
				came = true
	_build()
	return came


## A planet's node into the scene, its body casting no shadow; popping in when `pop`.
func _add(planet: Node3D, pop: bool) -> void:
	for child: Node in planet.get_children():
		(child as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(planet)
	if pop:
		planet.scale = Vector3.ONE * 0.01
		var tween := planet.create_tween()
		tween.tween_interval(CHANGE_OUT)
		tween.tween_property(planet, "scale", Vector3.ONE, CHANGE_IN).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_track(planet, tween)


## Whether a scan's change-over, or a build, is under way.
func is_changing() -> bool:
	if not _leaving.is_empty() or _job != null:
		return true
	for planet: Node3D in planets:
		if planet == null or planet.scale.x < 0.999:
			return true
	return false


## Ends a change-over at once: the build waited for, the old planets gone, the new at their size.
func finish_change() -> void:
	finish_build()
	_drop_leaving()
	for planet: Node3D in planets:
		if planet != null:
			planet.scale = Vector3.ONE


## The system's framing, from the screen (SystemMap, whenever it frames the system): the whole
## system's view at `focus` from `distance`, the camera's pan bounds and widest zoom as set up, on a
## screen of `view` pixels. The first framing of a set of targets lays its sky out round the home
## planet as that opening view sees it (SpaceBackdrop.set_seed's eye), the uniforms alone, its far
## features hidden until fit_sky() places them (it returns SKY_NEW then, SKY_RESIZED when a resized
## or turned screen hides them for fit_sky() to place afresh, else SKY_KEPT); later ones
## (the hint, a turned screen) leave the sky where it is. Every one sizes the quad to what the camera
## can see (SpaceBackdrop.reach_for).
func frame_sky(focus: Vector3, distance: float, view: Vector2) -> int:
	var fresh := SKY_KEPT
	if _sky_framed and view != _sky_view and not targets.is_empty():
		# A resized or turned screen: the clouds and stars stay as they were laid out, the far features
		# hidden until fit_sky() places them afresh on the new screen.
		_sky_view = view
		_fade_features(0.0)
		fresh = SKY_RESIZED
	elif not _sky_framed and not targets.is_empty():
		_sky_eye = SpaceBackdrop.eye_of(focus, distance)
		_sky_view = view
		SpaceBackdrop.set_seed(backdrop, _sky_seed, _sky_eye, PackedVector3Array(), [], view, false)
		_fade_features(0.0)
		_sky_framed = true
		fresh = SKY_NEW
	SpaceBackdrop.cover(backdrop, SpaceBackdrop.reach_for(camera.bounds, camera.max_distance, view.x / maxf(view.y, 1.0)))
	return fresh


## Places the far features of the sky frame_sky() last laid out, clear of the planets and of the
## rectangles `blocked` (screen pixels as the camera at `eye` sees them: the labels where they settle
## and the HUD's plates), the far world kept under SpaceBackdrop.WORLD_SHARE of the smallest target, and fades
## them in (SpaceBackdrop.set_seed, _fade_features). The map calls it once its labels have settled.
func fit_sky(blocked: Array[Rect2], eye: Vector3) -> void:
	var smallest := INF
	var clear_of := PackedVector3Array([Vector3(0.0, 0.0, PlanetModels.HOME_REACH)])
	for target: RaidTarget in targets:
		smallest = minf(smallest, target.radius)
		clear_of.append(Vector3(target.place.x, target.place.y, target.reach()))
	var place := func() -> void:
		SpaceBackdrop.set_seed(backdrop, _sky_seed, _sky_eye, clear_of, blocked, _sky_view, true,
			smallest if smallest < INF else 0.0, eye)
		_fade_features(1.0)
	# Placed out of sight, then faded in: any shown now faded out first.
	var alpha: float = SpaceBackdrop.material_of(backdrop).get_shader_parameter("features_alpha")
	if alpha <= 0.01 or fade_at_once or not is_inside_tree():
		_fade_features(0.0, true)
		place.call()
		return
	_fade_features(0.0)
	_features_fade.tween_callback(place)


## Fades the sky's far features to `to` (0 out, 1 in): in over FEATURES_IN and out over FEATURES_OUT,
## eased, or at once with `now` or fade_at_once. One uniform (features_alpha); a fade under way gives
## way to the new one.
func _fade_features(to: float, now: bool = false) -> void:
	var material := SpaceBackdrop.material_of(backdrop)
	if _features_fade != null:
		_features_fade.kill()
		_features_fade = null
	if now or fade_at_once or not is_inside_tree():
		material.set_shader_parameter("features_alpha", to)
		return
	var from: float = material.get_shader_parameter("features_alpha")
	_features_fade = create_tween()
	_features_fade.tween_method(func(alpha: float) -> void: material.set_shader_parameter("features_alpha", alpha), from, to,
		FEATURES_IN if to > from else FEATURES_OUT).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## The sky of a set of targets: its outposts' seeds (which the sector's seed and epoch made) folded
## in order, so a scan's set always takes the same seed, whoever the players are, and another scan's
## another (laid out for its first framing: frame_sky).
static func sky_seed(set_of: Array[RaidTarget]) -> int:
	var seed := 0
	for target: RaidTarget in set_of:
		if target.kind == RaidTarget.PLAYER:
			continue
		seed = (seed * 31 + target.seed) & 0x7FFFFFFF
	return seed


## A target's planet centre in the world.
static func place_of(target: RaidTarget) -> Vector3:
	return Vector3(target.place.x, 0.0, target.place.y)


## How far anything of target `target`'s planet reaches from its centre, world units
## (RaidTarget.reach).
static func reach_of(target: RaidTarget) -> float:
	return target.reach()


## Keeps `tween`, `planet`'s in the change-over, until it finishes.
func _track(planet: Node3D, tween: Tween) -> void:
	_tweens[planet] = tween
	tween.finished.connect(func() -> void: _tweens.erase(planet))


## The change-over's tweens killed, and the planets still shrinking out, whose tweens would have freed
## them, freed now.
func _drop_leaving() -> void:
	for tween: Tween in _tweens.values():
		tween.kill()
	_tweens.clear()
	for planet: Node3D in _leaving:
		planet.queue_free()
	_leaving.clear()


func _left(planet: Node3D) -> void:
	_leaving.erase(planet)
	planet.queue_free()


## Waits for a build task running, so no task outlives the view.
func _finish_job() -> void:
	if _job != null:
		WorkerThreadPool.wait_for_task_completion(_job.task)
		_job = null
