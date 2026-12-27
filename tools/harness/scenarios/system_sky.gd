extends HarnessScenario
## The system screen's sky (docs/reference/art-style.md, **Planets**: the backdrop), on the debug
## build's Template base (Command Center 10), the system map opened through the Expedition button,
## the clock held (CLOCK), so the stars' twinkle and the near dust's drift hold still.
##
## Both modes: the backdrop is one draw; its sky is the target set's (SystemView.sky_seed), the same
## for the same scan and another for another, laid out for the opening view the map framed
## (SystemMap.whole_framing), every seed-made uniform the same from the same seed; over SEEDS seeds,
## every cloud's reach at least CLEAR_LEAST (middle-plane units) from its plane's clear middle and
## every far feature's at least FAR_LEAST from the far plane's, one or two far features a sky, some
## skies with a river and some without, every cloud tone out of the home planet's violet and no
## darker than the ink, under CLOUD_VALUE, every cloud's densest gas in OPACITY_RANGE and spread
## OPACITY_SPREAD over the skies, every far feature a picture of its kind from the sheet (its cell one
## of SpaceBackdrop.feature_cell's), comets on some skies each clear of the far features,
## the stars under STAR_VALUE; the planes' depths strictly
## increasing and the shader's; the quad reaching past every screen corner's ray, inside the camera's
## far plane, at the widest zoom with the focus at each corner of the pan's bounds, at 16:9 and 20:9.
## Rendered, measured from the frames:
## - the clouds' share of the screen at the opening framing (the frame against the same frame with
##   the clouds taken out, the HUD hidden, as its labels ease while the view settles) at most COVER_MOST over SCANS scans, and on every side of the home planet
##   (a quarter of the disc SIDE_RADII of its radius round it) at least SIDE_OPEN of open sky, and the
##   same with the opening view pushed OFF_CENTRE units to each side and the sky laid out for it;
## - the parallax: over a pan of PARALLAX_PAN units, a probe cloud on each cloud plane (pure green)
##   and a ringed world's picture on the far plane (the pixels it changes) move on the screen, against the home
##   planet, each plane at least RATE_STEP slower than the one before it, and within RATE_FIT of
##   h / (h + depth), h the camera's height;
## - the far features (_features_shown): on SCANS skies not shown before at the opening framing, each
##   placed feature's picture drawn (the frame against the same without the features), wholly on the
##   screen under the header and clear of every planet's reach and every label, and a far world's body
##   under WORLD_SHARE of the smallest target's; over COUNT_SKIES skies at each of COUNT_SCREENS, how
##   many show three, two, one and no far features (_feature_counts: at least TWO_OR_MORE two or more,
##   at most NONE_MOST none); no star drawn over one (_no_star_over: a ringed world under the screen's middle, its body's
##   pixels the same whatever the stars' shift);
## - the far features fade, never pop, and come in however the map opens and is handled (_fades);
## - the clouds are gas: a probe cloud of pure green under the screen's middle, its densest
##   the densest any cloud can be (SpaceBackdrop.CLOUD_OPACITY's most), hides at least GAS_HIDES of
##   the sky behind it at its middle, at most GAS_MOST anywhere, its middle band under GAS_BAND and
##   its outer fifth under GAS_THINS of what its middle hides;
## - no gap: the clear colour made magenta, the widest zoom at each corner of the pan's bounds, at 20:9
##   and 16:9, shows none;
## - another scan's sky differs from the first by DIFFER_LEAST of the screen at least; the first
##   scan's again is the first picture to the pixel (both without the HUD);
## - no shimmer: with the planets, the HUD and the clouds hidden, a slow pan of SHIMMER_FRAMES frames
##   (SHIMMER_STEP units a frame on the system's plane, under half a pixel) changes the stars' summed
##   light over the screen's middle (SHIMMER_AREA) smoothly: no frame's sum out of line with the
##   frames either side of it (its second difference) by over SHIMMER_MOST of the mean.
## Logged: each plane's rate on the screen against the planets', worked out at the opening framing
## and the closest zoom.
## Screenshots: "whole" (16:9), "scan-b" (another scan), "corner-1600x720" and "corner-1280x720" (the
## widest zoom at a corner of the pan's bounds), "pan-0" to "pan-6" (from one bound of the pan
## to the other) and "zoom-0" to "zoom-6" (the whole system to the closest): the planets slide over
## the wisps, the wisps over the middle clouds, those over the deep ones, the far stars hardly move;
## "pale-on-cloud" and "dark-on-cloud" (the palest and the darkest target at the closest zoom with a
## cloud put behind it), "vivid-on-magenta" and "vivid-on-teal" (the most colourful one on those), "gas-probe", "world-over-stars", "closest", "selected", "wide" (20:9) and "notched" (a notched safe area).

const SECTOR_SEED := 20261222
const OTHER_SEED := 20261999
const CLOCK := 11.0
const SEEDS := 300
const SCANS := 6
const PURPLE_HUES := Vector2(0.64, 0.80)
const PURPLE_SATURATION := 0.15
const CLOUD_VALUE := 0.45
## Every cloud's densest gas within this range (never the whole sky hidden), spread at least this
## much over the skies.
const OPACITY_RANGE := Vector2(0.5, 0.92)
const OPACITY_SPREAD := 0.25
## A probe cloud of pure green on the middle plane under the screen's middle, as dense as any cloud
## can be: at its middle (the most within GAS_MIDDLE pixels, the gas between the krackle's dots) its
## gas hides at least GAS_HIDES of the sky
## behind it, nowhere more than GAS_MOST; the band between 0.4 and 0.6 of its reach on average under
## GAS_BAND and its outer fifth under GAS_THINS of what its middle hides.
const GAS_MIDDLE := 12
const GAS_HIDES := 0.5
const GAS_MOST := 0.92
const GAS_BAND := 0.85
const GAS_THINS := 0.5
const STAR_VALUE := 0.86
const COVER_MOST := 0.36
const SIDE_RADII := 4.0
## (Measured 98 to 100 %.)
const SIDE_OPEN := 0.85
## The least distance from a cloud's reach to its plane's clear middle, in the middle plane's units,
## and from a far feature's to the far plane's: the scenario's own bounds, not SpaceBackdrop's.
const CLEAR_LEAST := 5.0
const FAR_LEAST := 8.0
const OFF_CENTRE := 3.0
const PARALLAX_PAN := 2.0
const RATE_STEP := 0.08
const RATE_FIT := 0.05
const DIFFER_LEAST := 0.2
const SHIMMER_FRAMES := 40
const SHIMMER_STEP := 0.01
## (The old single-plane sky measured 2.15 % on this pan; this one about 0.8 %.)
const SHIMMER_MOST := 0.015
## The screen's middle the shimmer is measured over, pixels.
const SHIMMER_AREA := Vector2i(480, 320)
## A pixel counts as changed past this much in any channel (of 255).
const CHANGED := 6
## How far (pixels) past its placed box a picture's drawn pixels are looked for, and how far on the
## sector seeds the skies the feature checks lay out lie from those shown before.
const FEATURE_SLACK := 4.0
const FRESH_SKIES := 50000
## The star shifts the no-star check draws the world under, and the share of its picture's half width
## round its middle that is its body.
const STAR_SHIFTS: Array[Vector2] = [Vector2(0.1, 0.2), Vector2(0.7, 0.45)]
const BODY_SHARE := 0.3
## A far world's body's radius on the screen, at most, as a share of the smallest target's on its sky.
const WORLD_SHARE := 0.6
## The skies the feature count runs over, the screens it runs at (16:9, a phone's 19.5:9 and 4:3), and
## how many of them must show two features or more, and how few none.
const COUNT_SKIES := 300
const COUNT_SCREENS: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1560, 720), Vector2i(960, 720)]
## How many of those skies are checked as drawn (_drawn_check) at each screen, and how far apart (pixels)
## two far features' drawn boxes keep.
const DRAWN_SKIES := 30
## Where the fringe check crosses a comet's tail (shares of its half width behind its middle), and how
## much darker than the darker of its middle and the sky an edge pixel may be (light, 0 to 1).
const FRINGE_ACROSS: Array[float] = [0.1, 0.3, 0.5]
const FRINGE_SLACK := 0.02
const FRINGE_SKY := Color(0.6, 0.6, 0.62)
## The longest (seconds) the far features may take to be wholly in after the map opens the player's
## way, and after a scan with the camera pulled away; the fewest frames their fade is seen part-way.
const FADE_IN_MOST := 3.0
const FIT_LATE_MOST := 2.5
const FADE_FRAMES := 3
const FEATURE_APART := 4.0
const TWO_OR_MORE := 0.6
const NONE_MOST := 0.1
const WIDE := Vector2i(1600, 720)
const PAN_FRAMES := 7
const NOTCH := Vector4(48, 44, 48, 34)
const BACK := 0.57735
const MID_DEPTH := 16.0

var _epoch: int = 0
## The opening view's eye, every sky the checks make laid out for it, as the system view lays its own.
var _opening := SpaceBackdrop.OPENING_EYE


func run(main: MainScript) -> void:
	leave_online(main)
	var hud: Hud = main.hud
	var map: SystemMap = main.system_map
	hud.template_button().pressed.emit()
	await frames(2)
	var state: BaseState = main.state
	state.sector.sector_seed = SECTOR_SEED
	_epoch = state.sector.epoch
	map.instant = true
	hud.expedition_button().pressed.emit()
	await frames(2)
	while map.is_moving():
		await frames(1)
	map.view().finish_change()
	fix_clock(CLOCK)
	var view := map.view()
	var backdrop := view.backdrop
	var draws := 0
	for child: Node in backdrop.get_children():
		draws += (child as MeshInstance3D).mesh.get_surface_count() if child is MeshInstance3D else 0
	check(draws == 1, "the backdrop is one draw (%d)" % draws)
	var first_seed := SpaceBackdrop.seed_of(backdrop)
	check(first_seed == SystemView.sky_seed(view.targets), "the sky is the target set's (%d)" % first_seed)
	var whole := map.whole_framing()
	var opening := SpaceBackdrop.eye_of(Vector3(whole.x, 0.0, whole.z), whole.w)
	_opening = opening
	check(SpaceBackdrop.eye_of_sky(backdrop).distance_to(opening) < 0.001,
		"the sky is laid out for the opening view (%s, the framing's %s)" % [SpaceBackdrop.eye_of_sky(backdrop), opening])
	_check_depths()
	_check_seeds()
	_check_skies()

	map.show_whole()
	await frames(4)
	await screenshot("whole")
	var first: Image = null if harness.headless else await _sky_frame(main)
	await _check_cover(main, map, "the first scan")
	await _scan(main, map, OTHER_SEED)
	var second_seed := SpaceBackdrop.seed_of(backdrop)
	check(second_seed != first_seed and second_seed == SystemView.sky_seed(view.targets),
		"another scan, another sky (%d, then %d)" % [first_seed, second_seed])
	await screenshot("scan-b")
	if not harness.headless:
		var share := _changed(first, await _sky_frame(main))
		check(share >= DIFFER_LEAST, "another scan's sky differs over %.0f%% of the screen" % (share * 100.0))
	await _scan(main, map, SECTOR_SEED)
	check(SpaceBackdrop.seed_of(backdrop) == first_seed, "the first scan again, the first sky again")
	if not harness.headless:
		var share := _changed(first, await _sky_frame(main))
		check(share == 0.0, "the first scan's sky again is the first picture (%.4f%% changed)" % (share * 100.0))
	for k: int in SCANS - 2:
		await _scan(main, map, SECTOR_SEED + 101 * (k + 1))
		await _check_cover(main, map, "scan %d" % (k + 3))
	await _scan(main, map, SECTOR_SEED)

	await _off_centre(main, map)
	await _parallax(main, map)
	await _gas(main, map)
	await _features_shown(main, map)
	await _feature_counts(main, map)
	await _no_star_over(main, map)
	await _no_fringe(main, map)
	await _comet_mirrored(main, map)
	await _fades(main, map)
	await _coverage(main, map)
	await _moves(main, map)
	await _shimmer(main, map)
	await _on_cloud(main, map)
	await _stills(main, map)
	release_clock()
	# Left open, the base's nodes stay out of the tree and leak at exit.
	map.close()
	while map.is_open():
		await frames(1)


## A scan's set of targets, made from `seed` (and an epoch of its own, as a scan moves it on), shown
## at once and framed whole.
func _scan(main: MainScript, map: SystemMap, seed: int) -> void:
	var state: BaseState = main.state
	state.sector.sector_seed = seed
	state.sector.epoch = _epoch + seed - SECTOR_SEED
	state.changed.emit()
	await frames(2)
	map.view().finish_change()
	map.show_whole()
	await frames(4)


## Every uniform that follows the seed the same from the same seed and another from another.
func _check_seeds() -> void:
	var names: Array[String] = ["clouds", "cloud_shapes", "cloud_outer", "cloud_mid", "cloud_core", "cloud_opacity", "river",
		"features", "feature_cells", "feature_tall", "feature_haze", "feature_plain", "offset"]
	var a := _material(41)
	var b := _material(41)
	var c := SpaceBackdrop.make(42, 10.0)
	var other := SpaceBackdrop.material_of(c)
	var same := true
	var differ := 0
	for name: String in names:
		same = same and a.get_shader_parameter(name) == b.get_shader_parameter(name)
		differ += 1 if a.get_shader_parameter(name) != other.get_shader_parameter(name) else 0
	check(same, "the same seed sets every uniform the same")
	check(differ >= 6, "another seed changes the sky's uniforms (%d of %d)" % [differ, names.size()])
	SpaceBackdrop.set_seed(c, 41, _opening)
	same = true
	for name: String in names:
		same = same and a.get_shader_parameter(name) == other.get_shader_parameter(name)
	check(same and SpaceBackdrop.seed_of(c) == 41, "set_seed() turns a backdrop to that seed's sky")
	c.free()


## Over SEEDS skies: the clear circles kept, one or two far features, rivers on some and not all.
func _check_skies() -> void:
	var near_cloud := INF
	var near_feature := INF
	var features_ok := true
	var rivers := 0
	var counts := {}
	var long := 0
	var planes := PackedInt32Array([0, 0, 0])
	var thinnest := 1.0
	var densest := 0.0
	var comets := 0
	var comet_clear := INF
	var cells_ok := true
	for seed: int in range(1, SEEDS + 1):
		var material := _material(seed)
		var clouds: PackedVector4Array = material.get_shader_parameter("clouds")
		var shapes: PackedVector4Array = material.get_shader_parameter("cloud_shapes")
		var opacity: PackedFloat32Array = material.get_shader_parameter("cloud_opacity")
		var count := 0
		for k: int in clouds.size():
			if clouds[k].z > 0.0:
				count += 1
				thinnest = minf(thinnest, opacity[k])
				densest = maxf(densest, opacity[k])
				long += 1 if shapes[k].y > 1.5 else 0
				planes[int(clouds[k].w)] += 1
				var plane_middle := SpaceBackdrop.clear_middle(_opening, SpaceBackdrop.CLOUD_DEPTHS[int(clouds[k].w)])
				near_cloud = minf(near_cloud, ((Vector2(clouds[k].x, clouds[k].y) - plane_middle).length()
					- SpaceBackdrop.CLOUD_REACH * clouds[k].z * shapes[k].y) / SpaceBackdrop.PLANE_SCALE[int(clouds[k].w)])
		counts[count] = counts.get(count, 0) + 1
		var features := 0
		var placed: PackedVector4Array = material.get_shader_parameter("features")
		var cells: PackedVector4Array = material.get_shader_parameter("feature_cells")
		for k: int in 3:
			if placed[k].z > 0.0:
				features += 1
				var far_middle := SpaceBackdrop.clear_middle(_opening, SpaceBackdrop.LAYER_DEPTHS[4]) * SpaceBackdrop.FAR_SCALE
				near_feature = minf(near_feature, (Vector2(placed[k].x, placed[k].y) - far_middle).length() - placed[k].z)
		features_ok = features_ok and features >= 1 and features <= 2
		comets += 1 if placed[3].z > 0.0 else 0
		var clear := _comet_clear(placed)
		comet_clear = minf(comet_clear, clear)
		for k: int in 4:
			cells_ok = cells_ok and _cell_known(cells[k], k)
		var river: Vector4 = material.get_shader_parameter("river")
		rivers += 1 if river.w > 0.0 else 0
	say("system_sky: over %d skies, clouds a sky %s, %d long clouds, %d deep, %d middle, %d wisps, %d rivers" % [SEEDS,
		counts, long, planes[0], planes[1], planes[2], rivers])
	check(planes[0] >= SEEDS and planes[1] >= SEEDS and planes[2] > 0, "every sky has deep and middle clouds, some wisps")
	check(near_cloud >= CLEAR_LEAST, "every cloud's reach at least %.1f from its plane's clear middle (nearest %.2f, in the middle plane's units)" % [
		CLEAR_LEAST, near_cloud])
	check(near_feature >= FAR_LEAST, "every far feature at least %.1f from the far plane's clear middle (nearest edge %.2f)" % [
		FAR_LEAST, near_feature])
	check(features_ok, "one or two far features on every sky")
	check(cells_ok, "every far feature shows a picture of its own kind from the sheet's layout")
	say("system_sky: over %d skies, %d comets; the nearest a comet's picture comes to a far feature's: %.2f far units" % [SEEDS,
		comets, comet_clear])
	check(comets > SEEDS / 4 and comet_clear > 0.0, "comets on some skies, every one clear of the far features (nearest %.2f)"
		% comet_clear)
	check(rivers > SEEDS / 3 and rivers < SEEDS, "a river on some skies, not all (%d of %d)" % [rivers, SEEDS])
	check(long > 0 and counts.size() > 1, "the clouds vary in count and kind")
	check(thinnest >= OPACITY_RANGE.x and densest <= OPACITY_RANGE.y and densest - thinnest >= OPACITY_SPREAD,
		"the clouds' densest gas varies from cloud to cloud and never hides the sky whole (%.2f to %.2f)" % [thinnest, densest])
	var ink := MaterialKit.INK
	for tones: Array in SpaceBackdrop.CLOUD_TONES:
		for tone: Color in tones:
			check(not (tone.s > PURPLE_SATURATION and tone.h >= PURPLE_HUES.x and tone.h <= PURPLE_HUES.y)
				and tone.v <= CLOUD_VALUE and tone.v > ink.v,
				"cloud tone %s: out of the violet, value %.2f (under %.2f, over the ink's %.2f)" % [tone.to_html(false),
				tone.v, CLOUD_VALUE, ink.v])
	for tint: Color in [SpaceBackdrop.STAR_COOL, SpaceBackdrop.STAR_WARM]:
		check(tint.v <= STAR_VALUE, "star tint %s: value %.2f (under %.2f)" % [tint.to_html(false), tint.v, STAR_VALUE])


## The clouds' share of the screen, and the open sky on every side of the home planet, from the frame
## against the same frame with the clouds taken out.
func _check_cover(main: MainScript, map: SystemMap, what: String) -> void:
	if harness.headless:
		return
	# The HUD hidden: the labels ease as the view settles, and their motion is no cloud.
	var hud_shown := main.hud.visible
	main.hud.visible = false
	await frames(2)
	var with_clouds := _frame(main)
	var material := SpaceBackdrop.material_of(map.view().backdrop)
	var clouds: PackedVector4Array = material.get_shader_parameter("clouds")
	material.set_shader_parameter("clouds", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
		Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	await frames(2)
	var without := _frame(main)
	material.set_shader_parameter("clouds", clouds)
	main.hud.visible = hud_shown
	await frames(2)
	var cover := _changed(with_clouds, without)
	var centre := map.planet_centre(0)
	var reach := map.planet_radius(0) * SIDE_RADII
	var sides := PackedFloat32Array([0, 0, 0, 0])
	var totals := PackedFloat32Array([0, 0, 0, 0])
	for y: int in range(int(centre.y - reach), int(centre.y + reach), 2):
		for x: int in range(int(centre.x - reach), int(centre.x + reach), 2):
			var d := Vector2(x, y) - centre
			if x < 0 or y < 0 or x >= with_clouds.get_width() or y >= with_clouds.get_height() or d.length() > reach \
					or d.length() < map.planet_radius(0) * 1.6:
				continue
			var side := 0 if absf(d.x) > absf(d.y) and d.x < 0 else 1 if absf(d.x) > absf(d.y) else 2 if d.y < 0 else 3
			totals[side] += 1
			if _differs(with_clouds.get_pixel(x, y), without.get_pixel(x, y)):
				sides[side] += 1
	var open := 1.0
	for side: int in 4:
		if totals[side] > 0:
			open = minf(open, 1.0 - sides[side] / totals[side])
	say("system_sky: %s: the clouds cover %.0f%% of the screen; the home planet's most clouded side is %.0f%% open" % [
		what, cover * 100.0, open * 100.0])
	check(cover <= COVER_MOST, "%s: the clouds cover at most %.0f%% of the screen (%.0f%%)" % [what, COVER_MOST * 100.0,
		cover * 100.0])
	check(open >= SIDE_OPEN, "%s: open sky on every side of the home planet (the least %.0f%%)" % [what, open * 100.0])


## Each plane's rate on the screen against the planets' at the opening framing and the closest zoom,
## worked out (h / (h + depth)); then a pan from one bound of the pan to the other and a zoom
## from the whole system to the closest, PAN_FRAMES frames each.
func _moves(main: MainScript, map: SystemMap) -> void:
	var camera := map.view().camera
	map.show_whole()
	await frames(3)
	var whole := camera.focus
	for at: float in [camera.distance, camera.min_distance]:
		var height := at * sin(deg_to_rad(-SystemCamera.PITCH_DEG))
		var rates := PackedStringArray()
		for k: int in SpaceBackdrop.LAYER_DEPTHS.size():
			rates.append("%s %.2f" % [SpaceBackdrop.LAYER_NAMES[k], height / (height + SpaceBackdrop.LAYER_DEPTHS[k])])
		say("system_sky: at distance %.1f each layer moves on the screen this share of the planets' move: %s" % [at,
			", ".join(rates)])
	var bounds := camera.bounds
	for i: int in PAN_FRAMES:
		var x := lerpf(bounds.position.x, bounds.end.x, i / float(PAN_FRAMES - 1))
		camera.place(Vector3(x, 0, whole.z), camera.distance)
		await frames(2)
		await screenshot("pan-%d" % i)
	map.show_whole()
	await frames(3)
	var far := camera.distance
	for i: int in PAN_FRAMES:
		var t := i / float(PAN_FRAMES - 1)
		camera.place(whole.lerp(Vector3.ZERO, t), lerpf(far, camera.min_distance, t))
		await frames(2)
		await screenshot("zoom-%d" % i, i == 0)
	map.show_whole()
	await frames(3)


## The stars' summed light over a slow pan, the planets, the HUD and the clouds hidden.
func _shimmer(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	var material := SpaceBackdrop.material_of(view.backdrop)
	var clouds: PackedVector4Array = material.get_shader_parameter("clouds")
	var placed: PackedVector4Array = material.get_shader_parameter("features")
	material.set_shader_parameter("clouds", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
		Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	material.set_shader_parameter("features", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	map.show_whole()
	await frames(3)
	var camera := view.camera
	var start := camera.focus
	var sums := PackedFloat64Array()
	for i: int in SHIMMER_FRAMES:
		camera.place(start + Vector3(SHIMMER_STEP * i, 0, SHIMMER_STEP * 0.37 * i), camera.distance)
		await frames(1)
		var image := _frame(main)
		var sum := 0.0
		var middle := Vector2i(image.get_width() / 2, image.get_height() / 2)
		for y: int in range(middle.y - SHIMMER_AREA.y / 2, middle.y + SHIMMER_AREA.y / 2):
			for x: int in range(middle.x - SHIMMER_AREA.x / 2, middle.x + SHIMMER_AREA.x / 2):
				var c := image.get_pixel(x, y)
				sum += maxf(c.get_luminance() - 0.3, 0.0)
		sums.append(sum)
	# A star slides in or out at the area's edge as the view pans, a steady change; a flicker is a
	# frame out of step with the frames either side of it: the second difference.
	var mean := 0.0
	for sum: float in sums:
		mean += sum / sums.size()
	var worst := 0.0
	for i: int in range(1, sums.size() - 1):
		worst = maxf(worst, absf(sums[i] - 0.5 * (sums[i - 1] + sums[i + 1])) / maxf(mean, 0.001))
	say("system_sky: a slow pan of %d frames (%.3f units a frame): the stars' summed light steps out of line by %.2f%% of its mean at most" % [
		SHIMMER_FRAMES, SHIMMER_STEP, worst * 100.0])
	check(worst <= SHIMMER_MOST, "no shimmer in a slow pan: no frame's star light out of line with its neighbours by over %.1f%% (%.2f%%)" % [
		SHIMMER_MOST * 100.0, worst * 100.0])
	material.set_shader_parameter("clouds", clouds)
	material.set_shader_parameter("features", placed)
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## The palest, the darkest and the most colourful target at the closest zoom, a round cloud put on
## the middle plane right behind it, so its ink line can be seen against a cloud's core: the most
## colourful one on a magenta cloud and on a teal one.
func _on_cloud(main: MainScript, map: SystemMap) -> void:
	var view := map.view()
	var camera := view.camera
	map.show_whole()
	await frames(3)
	var pale := 1
	var dark := 1
	var vivid := 1
	if not harness.headless:
		var image := _frame(main)
		var best := -1.0
		var least := 2.0
		var most := -1.0
		for k: int in range(1, map.planet_count()):
			var at := map.planet_centre(k)
			var r := map.planet_radius(k) * 0.5
			var sum := 0.0
			var saturation := 0.0
			var n := 0
			for y: int in range(int(at.y - r), int(at.y + r), 2):
				for x: int in range(int(at.x - r), int(at.x + r), 2):
					if x >= 0 and y >= 0 and x < image.get_width() and y < image.get_height():
						sum += image.get_pixel(x, y).get_luminance()
						saturation += image.get_pixel(x, y).s
						n += 1
			var light := sum / maxf(n, 1)
			if saturation / maxf(n, 1) > most:
				most = saturation / maxf(n, 1)
				vivid = k
			if light > best:
				best = light
				pale = k
			if light < least:
				least = light
				dark = k
	var material := SpaceBackdrop.material_of(view.backdrop)
	var clouds: PackedVector4Array = material.get_shader_parameter("clouds")
	var shapes: PackedVector4Array = material.get_shader_parameter("cloud_shapes")
	var tone_names: Array[String] = ["cloud_outer", "cloud_mid", "cloud_core"]
	var tones: Array[PackedColorArray] = []
	for name: String in tone_names:
		tones.append(material.get_shader_parameter(name))
	# The most colourful target twice more, on a magenta cloud and on a teal one (CLOUD_TONES' first
	# two families), the brightest clouds a bright planet may sit on.
	for pick: Array in [[pale, "pale-on-cloud", -1], [dark, "dark-on-cloud", -1], [vivid, "vivid-on-magenta", 0],
			[vivid, "vivid-on-teal", 1]]:
		var k: int = pick[0]
		var family: int = pick[2]
		for n: int in tone_names.size():
			var set_tones := tones[n].duplicate()
			if family >= 0:
				set_tones[0] = SpaceBackdrop.CLOUD_TONES[family][n]
			material.set_shader_parameter(tone_names[n], set_tones)
		var planet := view.planets[k - 1]
		camera.place(planet.position, camera.min_distance)
		await frames(2)
		var from := camera.global_position
		var dir := (planet.global_position - from).normalized()
		var t := (from.y + MID_DEPTH) / -dir.y
		var behind := Vector2(from.x + dir.x * t, from.z + dir.z * t + MID_DEPTH * BACK)
		var placed := clouds.duplicate()
		var shaped := shapes.duplicate()
		placed[0] = Vector4(behind.x, behind.y, 6.0, 1.0)
		shaped[0] = Vector4(0, 1, 0, 0)
		material.set_shader_parameter("clouds", placed)
		material.set_shader_parameter("cloud_shapes", shaped)
		await frames(2)
		await screenshot(pick[1])
	material.set_shader_parameter("clouds", clouds)
	material.set_shader_parameter("cloud_shapes", shapes)
	for n: int in tone_names.size():
		material.set_shader_parameter(tone_names[n], tones[n])
	await frames(2)


## The final stills: the closest zoom, a selection, 20:9 and a notched safe area.
func _stills(main: MainScript, map: SystemMap) -> void:
	var camera := map.view().camera
	map.show_whole()
	await frames(3)
	camera.place(Vector3.ZERO, camera.min_distance)
	await frames(3)
	# The zoom strip's last frame is this framing.
	await screenshot("closest", true)
	map.show_whole()
	map.select(0)
	while camera.is_easing():
		await frames(1)
	await frames(3)
	await screenshot("selected")
	map.deselect()
	while camera.is_easing():
		await frames(1)
	if not harness.headless:
		var window := main.get_window().size
		main.get_window().size = WIDE
		await frames(4)
		map.show_whole()
		await frames(4)
		await screenshot("wide")
		await _check_cover(main, map, "20:9")
		main.get_window().size = window
		await frames(4)
	var full := main.get_viewport().get_visible_rect()
	main.hud.apply_safe_area(full.grow_individual(-NOTCH.x, -NOTCH.y, -NOTCH.z, -NOTCH.w))
	await frames(3)
	map.show_whole()
	await frames(3)
	await screenshot("notched")
	main.hud.apply_safe_area(full)
	await frames(2)


## The frame with the HUD hidden, the sky and the planets alone: the labels ease as the view
## settles, so two frames of the same sky compare only without them.
func _sky_frame(main: MainScript) -> Image:
	var shown := main.hud.visible
	main.hud.visible = false
	await frames(2)
	var image := _frame(main)
	main.hud.visible = shown
	await frames(1)
	return image


func _frame(main: MainScript) -> Image:
	return main.get_viewport().get_texture().get_image()


## The share of the screen's pixels that differ between two frames.
func _changed(a: Image, b: Image) -> float:
	if a.get_size() != b.get_size():
		return 1.0
	var changed := 0
	var total := 0
	for y: int in range(0, a.get_height(), 2):
		for x: int in range(0, a.get_width(), 2):
			total += 1
			if _differs(a.get_pixel(x, y), b.get_pixel(x, y)):
				changed += 1
	return float(changed) / maxf(total, 1)


func _differs(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) * 255.0 > CHANGED or absf(a.g - b.g) * 255.0 > CHANGED or absf(a.b - b.b) * 255.0 > CHANGED


## A backdrop's material from `seed`, its nodes freed.
func _material(seed: int) -> ShaderMaterial:
	var root := SpaceBackdrop.make(seed, 10.0)
	SpaceBackdrop.set_seed(root, seed, _opening)
	var material := SpaceBackdrop.material_of(root)
	root.free()
	return material


## The planes' depths strictly increasing, and the shader's.
func _check_depths() -> void:
	var depths := SpaceBackdrop.LAYER_DEPTHS
	var rising := true
	for k: int in range(1, depths.size()):
		rising = rising and depths[k] > depths[k - 1]
	check(rising and depths[0] > 0.0, "the planes' depths strictly increase from the system's (%s)" % [depths])
	var shader := FileAccess.get_file_as_string("res://src/game/backdrop.gdshader")
	var names: Array[String] = ["NEAR_DEPTH", "WISP_DEPTH", "MID_DEPTH", "DEEP_DEPTH", "FAR_DEPTH"]
	var agree := true
	for k: int in names.size():
		var found := RegEx.create_from_string("const float %s = ([0-9.]+);" % names[k]).search(shader)
		agree = agree and found != null and is_equal_approx(found.get_string(1).to_float(), depths[k])
	check(agree, "SpaceBackdrop.LAYER_DEPTHS are the shader's")


## The opening view pushed OFF_CENTRE units each way and the sky laid out for it, as the system view
## lays it out for a lopsided system's framing: the home planet still on open sky.
func _off_centre(main: MainScript, map: SystemMap) -> void:
	var view := map.view()
	var camera := view.camera
	map.show_whole()
	await frames(2)
	var whole := camera.focus
	var distance := camera.distance
	for push: Vector3 in [Vector3(-OFF_CENTRE, 0, 0), Vector3(OFF_CENTRE, 0, 0), Vector3(0, 0, -OFF_CENTRE),
			Vector3(0, 0, OFF_CENTRE)]:
		camera.place(whole + push, distance)
		SpaceBackdrop.set_seed(view.backdrop, SpaceBackdrop.seed_of(view.backdrop), camera.global_position)
		await frames(3)
		var moved := camera.focus - whole
		say("system_sky: the opening view pushed %s (the bounds held it at %s)" % [push, moved])
		await _check_cover(main, map, "the opening view pushed %s" % push)
	camera.place(whole, distance)
	SpaceBackdrop.set_seed(view.backdrop, SpaceBackdrop.seed_of(view.backdrop), SpaceBackdrop.eye_of(whole, distance))
	await frames(3)


## The plane under the screen point `at` `depth` below the system's, in its coordinates (the shader's
## layer_point, far coordinates scaled as the shader scales them).
func _plane_point(camera: Camera3D, at: Vector2, depth: float) -> Vector2:
	var origin := camera.project_ray_origin(at)
	var ray := camera.project_ray_normal(at)
	var hit := origin + ray * ((origin.y + depth) / -ray.y)
	var point := Vector2(hit.x, hit.z + depth * SpaceBackdrop.BACK)
	return point * SpaceBackdrop.FAR_SCALE if depth == SpaceBackdrop.LAYER_DEPTHS[4] else point


## The parallax, measured: a probe on each cloud plane and the far plane, put under the screen's middle,
## followed across a pan against the home planet.
func _parallax(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["clouds", "cloud_shapes", "cloud_outer", "cloud_mid", "cloud_core", "cloud_count", "wisp_first",
			"features", "feature_cells", "feature_tall", "feature_haze", "feature_plain"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	var start := camera.focus
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	var height := camera.global_position.y
	var green := Color(0, 1, 0)
	var none := Vector4.ZERO
	material.set_shader_parameter("features", PackedVector4Array([none, none, none, none]))
	# Probes: wisps, middle, deep (cloud planes 2, 1, 0), then a ringed world's picture on the far plane.
	var probes: Array[Array] = [[2, SpaceBackdrop.LAYER_DEPTHS[1]], [1, SpaceBackdrop.LAYER_DEPTHS[2]],
		[0, SpaceBackdrop.LAYER_DEPTHS[3]], [-1, SpaceBackdrop.LAYER_DEPTHS[4]]]
	var rates := PackedFloat32Array()
	var lines := PackedStringArray()
	for probe: Array in probes:
		var plane: int = probe[0]
		var depth: float = probe[1]
		camera.place(start, camera.distance)
		await frames(1)
		var at := _plane_point(camera, middle, depth)
		var span := _plane_point(camera, middle + Vector2(60, 0), depth).distance_to(at)
		if plane >= 0:
			material.set_shader_parameter("clouds", PackedVector4Array([Vector4(at.x, at.y, span, plane), none, none, none, none,
				none]))
			material.set_shader_parameter("cloud_shapes", PackedVector4Array([Vector4(0, 1, 0, 0), none, none, none, none, none]))
			for name: String in ["cloud_outer", "cloud_mid", "cloud_core"]:
				material.set_shader_parameter(name, PackedColorArray([green, green, green, green, green, green]))
			material.set_shader_parameter("cloud_count", 1)
			material.set_shader_parameter("wisp_first", 0 if plane == 2 else 1)
			material.set_shader_parameter("features", PackedVector4Array([none, none, none, none]))
		else:
			material.set_shader_parameter("cloud_count", 0)
			material.set_shader_parameter("wisp_first", 0)
			_show_one(material, Vector4(at.x, at.y, span, 0.0), SpaceBackdrop.FEATURE_WORLD, 0)
		await frames(2)
		var home_a := map.planet_centre(0)
		var a := await _probe_at(main, material, plane < 0)
		camera.place(start + Vector3(PARALLAX_PAN, 0, 0), camera.distance)
		await frames(2)
		var home_b := map.planet_centre(0)
		var b := await _probe_at(main, material, plane < 0)
		var planets := absf(home_b.x - home_a.x)
		var rate := absf(b.x - a.x) / maxf(planets, 0.001) if a.x >= 0.0 and b.x >= 0.0 else -1.0
		var expected := height / (height + depth)
		rates.append(rate)
		lines.append("%s %.2f (h / (h + %.0f) %.2f)" % [SpaceBackdrop.LAYER_NAMES[[3, 2, 1][plane] if plane >= 0 else 4], rate,
			depth, expected])
		check(absf(rate - expected) <= RATE_FIT, "the %s plane moves %.2f of the planets' move on the screen (expected %.2f)" % [
			SpaceBackdrop.LAYER_NAMES[[3, 2, 1][plane] if plane >= 0 else 4], rate, expected])
	say("system_sky: measured over a %.1f-unit pan, each plane's move against the planets': %s" % [PARALLAX_PAN,
		", ".join(lines)])
	var apart := rates[0] < 1.0 - RATE_STEP
	for k: int in range(1, rates.size()):
		apart = apart and rates[k] <= rates[k - 1] - RATE_STEP
	check(apart, "each plane moves at least %.2f slower than the one before it, the planets first (%s)" % [RATE_STEP, rates])
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	camera.place(start, camera.distance)
	await frames(2)


## The far features as the opening framing shows them, on the first scan's sky and SCANS - 1 more: for
## each feature the seed placed, its picture drawn (pixels the frame without the features does not have,
## round its placed middle) and every one of them on the screen, under the header.
func _features_shown(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var shown := 0
	var faults := 0
	var biggest_share := 0.0
	for k: int in SCANS:
		# Skies not shown before, so each is laid out and fitted as a scan lays it out (the checks
		# before set some skies' uniforms by hand).
		await _scan(main, map, SECTOR_SEED + 101 * k + FRESH_SKIES)
		var seen: Array = await _drawn_check(main, map, "scan %d" % k)
		faults += seen[0]
		shown += seen[1]
		biggest_share = maxf(biggest_share, seen[2])
	say("system_sky: %d far features drawn on %d skies, %d faults" % [shown, SCANS, faults])
	say("system_sky: a far world's body at most %.2f of the smallest target's on its sky" % biggest_share)
	check(biggest_share < WORLD_SHARE, "a far world's body under %.2f of the smallest target's (at most %.2f)" % [WORLD_SHARE,
		biggest_share])
	await _scan(main, map, SECTOR_SEED)


## The far features of the sky shown now, as drawn (`what` names it in the log): each placed one's
## pixels (the frame with it alone against the same without any, round its placed middle) all on the
## screen under the header and clear of every planet's reach and every shown label (checked); the
## features' boxes clear of each other by FEATURE_APART (checked). Returns [faults, features drawn,
## the far world's body against the smallest target's].
func _drawn_check(main: MainScript, map: SystemMap, what: String) -> Array:
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var size := main.get_viewport().get_visible_rect().size
	var header := 0.0
	for control: Control in map.header_controls():
		header = maxf(header, control.get_global_rect().end.y)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	var placed: PackedVector4Array = material.get_shader_parameter("features")
	var none := Vector4.ZERO
	material.set_shader_parameter("features", PackedVector4Array([none, none, none, none]))
	await frames(2)
	var without := _frame(main)
	# Each feature drawn alone, so its pixels are its own.
	var alone: Array[Image] = []
	for f: int in 4:
		alone.append(null)
		if placed[f].z <= 0.0:
			continue
		var only := PackedVector4Array([none, none, none, none])
		only[f] = placed[f]
		material.set_shader_parameter("features", only)
		await frames(2)
		alone[f] = _frame(main)
	material.set_shader_parameter("features", placed)
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(1)
	var faults := 0
	var shown := 0
	var share := 0.0
	var boxes: Array[Rect2] = []
	# The frames are the window's pixels; the camera, the labels and the header are in the canvas's
	# units, which a screen narrower than 16:9 stretches (the project's expand aspect).
	var pixels := Vector2(without.get_size()) / size
	for f: int in 4:
		var feature := placed[f]
		if feature.z <= 0.0:
			continue
		var middle := _far_screen(camera, Vector2(feature.x, feature.y), SpaceBackdrop.LAYER_DEPTHS[4])
		var half := _far_screen(camera, Vector2(feature.x + feature.z, feature.y), SpaceBackdrop.LAYER_DEPTHS[4]).distance_to(middle)
		var box := Rect2(middle - Vector2(half, half), Vector2(half, half) * 2.0).grow(FEATURE_SLACK + half * 0.1)
		var drawn := 0
		var low := Vector2(INF, INF)
		var high := Vector2(-INF, -INF)
		var image_box := Rect2(box.position * pixels, box.size * pixels)
		var image_size := Vector2(without.get_size())
		var with_feature := alone[f]
		for y: int in range(maxi(int(image_box.position.y), 0), mini(int(image_box.end.y), int(image_size.y))):
			for x: int in range(maxi(int(image_box.position.x), 0), mini(int(image_box.end.x), int(image_size.x))):
				if _differs(with_feature.get_pixel(x, y), without.get_pixel(x, y)):
					drawn += 1
					low = low.min(Vector2(x, y))
					high = high.max(Vector2(x, y))
		var inside := drawn > 0 and low.x > 0.0 and low.y / pixels.y > header and high.x < image_size.x - 1.0 \
			and high.y < image_size.y - 1.0
		low /= pixels
		high /= pixels
		var drawn_box := Rect2(low, high - low).grow(1.0)
		var touches := ""
		if not inside:
			touches += " the screen's edge or the header (%d px drawn, %s to %s)" % [drawn, low.round(), high.round()]
		for p: int in map.planet_count():
			var centre := map.planet_centre(p)
			var nearest := Vector2(clampf(centre.x, drawn_box.position.x, drawn_box.end.x), clampf(centre.y, drawn_box.position.y,
				drawn_box.end.y))
			if nearest.distance_to(centre) < map.planet_reach(p):
				touches += " planet %d" % p
			if map.label_shown(p) and map.label_rect(p).intersects(drawn_box):
				touches += " label %d" % p
		for other: Rect2 in boxes:
			if other.grow(FEATURE_APART).intersects(drawn_box):
				touches += " another far feature"
		boxes.append(drawn_box)
		shown += 1 if drawn > 0 else 0
		faults += 0 if touches.is_empty() else 1
		check(touches.is_empty(), "%s: far feature %d drawn on the screen under the header, clear of every planet, label and far feature (%s)" % [
			what, f, "clear" if touches.is_empty() else "touches" + touches])
		if f == 2:
			# The far world's body against the smallest target's, as drawn.
			var world_px := _far_screen(camera, Vector2(feature.x + feature.z / SpaceBackdrop.Features.WORLD_FRAME,
				feature.y), SpaceBackdrop.LAYER_DEPTHS[4]).distance_to(middle)
			var smallest := INF
			for p: int in range(1, map.planet_count()):
				smallest = minf(smallest, map.planet_radius(p))
			share = maxf(share, world_px / smallest)
	return [faults, shown, share]


## How many far features (the galaxies, the world, the comet) COUNT_SKIES skies show at the opening
## framing once placed round the labels, at each of COUNT_SCREENS: logged, three, two, one and none; at
## least TWO_OR_MORE of them showing two or more, at most NONE_MOST none.
func _feature_counts(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var material := SpaceBackdrop.material_of(map.view().backdrop)
	var window := main.get_window().size
	for shape: Vector2i in COUNT_SCREENS:
		# The sky laid out on the screen before, re-fitted on this one.
		main.get_window().size = shape
		await frames(6)
		map.show_whole()
		await frames(6)
		await _drawn_check(main, map, "%dx%d, re-fitted after a resize" % [shape.x, shape.y])
		var counts := PackedInt32Array([0, 0, 0, 0])
		var faults := 0
		for k: int in COUNT_SKIES:
			await _scan(main, map, SECTOR_SEED + 7919 * (k + 1))
			await frames(2)
			var placed: PackedVector4Array = material.get_shader_parameter("features")
			var n := 0
			for f: Vector4 in placed:
				n += 1 if f.z > 0.0 else 0
			counts[mini(n, 3)] += 1
			if k < DRAWN_SKIES:
				var seen: Array = await _drawn_check(main, map, "%dx%d sky %d" % [shape.x, shape.y, k])
				faults += seen[0]
		say("system_sky: %dx%d, over %d skies, three features %d, two %d, one %d, none %d; %d faults over the first %d as drawn" % [
			shape.x, shape.y, COUNT_SKIES, counts[3], counts[2], counts[1], counts[0], faults, DRAWN_SKIES])
		check(counts[3] + counts[2] >= COUNT_SKIES * TWO_OR_MORE and counts[0] <= COUNT_SKIES * NONE_MOST,
			"%dx%d: most skies show two far features or more (%d of %d), few none (%d)" % [shape.x, shape.y,
			counts[3] + counts[2], COUNT_SKIES, counts[0]])
	main.get_window().size = window
	await frames(4)
	await _scan(main, map, SECTOR_SEED)


## The far features fade, never pop, and come in on every way the map opens and every way a player
## handles it, the map not `instant`:
## - opened the player's way on a set not shown before: wholly in within FADE_IN_MOST
##   of the press and seen part-way on FADE_FRAMES frames at least;
## - opened the quick way back from a battle on a set not shown before, and opened again on the same
##   set: wholly in within FADE_IN_MOST each; after each opening, every feature as drawn clear of every
##   planet, label and other feature (_drawn_check);
## - a scan: the old features, their places unchanged, seen part-way faded out on FADE_FRAMES frames
##   before the new ones come;
## - a scan, a two-finger pan ten frames in and then nothing: wholly in within FIT_LATE_MOST of the scan;
##   a planet selected and let go: still wholly in;
## - back on the whole framing after that fit (taken off it), the features fitted again for it (out and
##   in), and every feature as drawn clear of every planet, label, other feature, the header and the
##   screen's edge (_drawn_check);
## - a resize: faded out, and in again.
func _fades(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var material := SpaceBackdrop.material_of(map.view().backdrop)
	map.instant = false
	var state: BaseState = main.state
	for way: Array in [["the player's way", false, 313131], ["the quick way back from a battle", true, 323232],
			["again on the same set", false, 323232]]:
		map.close()
		while map.is_open():
			await frames(1)
		await frames(4)
		state.sector.sector_seed = SECTOR_SEED + int(way[2])
		state.sector.epoch = _epoch + int(way[2])
		await frames(2)
		var start := Time.get_ticks_msec()
		main.open_system_map(bool(way[1]))
		var part_way := 0
		var shown_at := -1.0
		while Time.get_ticks_msec() - start < 8000:
			await frames(1)
			var alpha := _alpha(material)
			if alpha > 0.02 and alpha < 0.98:
				part_way += 1
			if alpha >= 0.999 and _any_feature(material):
				shown_at = (Time.get_ticks_msec() - start) / 1000.0
				break
		say("system_sky: opened %s, the far features wholly in %.2f s after it, %d frames part-way" % [way[0], shown_at,
			part_way])
		check(shown_at > 0.0 and shown_at <= FADE_IN_MOST and (part_way >= FADE_FRAMES or way[0] != "the player's way"),
			"opened %s, the far features in within %.1f s (%.2f s; %d frames part-way)" % [way[0], FADE_IN_MOST, shown_at,
			part_way])
		# And placed for this sky: clear of every planet, label and each other as drawn.
		while map.view().camera.is_easing():
			await frames(1)
		await frames(4)
		await _drawn_check(main, map, "opened %s" % way[0])
	# A scan: the old far features, as they were, fade out before the new ones come.
	var old: PackedVector4Array = material.get_shader_parameter("features")
	state.sector.sector_seed = SECTOR_SEED + 414141
	state.sector.epoch = _epoch + 414141
	var fading_out := 0
	var scanned := Time.get_ticks_msec()
	state.changed.emit()
	while Time.get_ticks_msec() - scanned < 8000:
		await frames(1)
		var now: PackedVector4Array = material.get_shader_parameter("features")
		var alpha := _alpha(material)
		if now == old and alpha > 0.02 and alpha < 0.98:
			fading_out += 1
		if now != old and alpha >= 0.999:
			break
	say("system_sky: a scan: the old far features faded out on %d frames before the new ones came" % fading_out)
	check(fading_out >= FADE_FRAMES, "a scan fades the old far features out, as they were (%d frames part-way)" % fading_out)
	# A scan, a two-finger pan ten frames in, then nothing.
	var view := map.view()
	state.sector.sector_seed = SECTOR_SEED + 424242
	state.sector.epoch = _epoch + 424242
	var start := Time.get_ticks_msec()
	state.changed.emit()
	await frames(10)
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	for k: int in 6:
		view.input.panned.emit(middle, Vector2(-14.0, 6.0))
		await frames(1)
	var in_at := -1.0
	while Time.get_ticks_msec() - start < 8000:
		await frames(1)
		var alpha := _alpha(material)
		if alpha >= 0.999 and _any_feature(material):
			in_at = (Time.get_ticks_msec() - start) / 1000.0
			break
	say("system_sky: a scan, a two-finger pan ten frames in, then nothing: the far features wholly in %.2f s after it" % in_at)
	check(in_at > 0.0 and in_at <= FIT_LATE_MOST, "a pan during a scan's ease still gets the far features within %.1f s (%.2f s)" % [
		FIT_LATE_MOST, in_at])
	map.select(1)
	while view.camera.is_easing():
		await frames(1)
	await frames(10)
	map.deselect()
	while view.camera.is_easing():
		await frames(1)
	await frames(10)
	var kept := _alpha(material)
	check(kept >= 0.999 and _any_feature(material), "a planet selected and let go: the far features still in (%.2f)" % kept)
	# Back on the whole framing: fitted again for it, and clear there.
	map.show_whole()
	while view.camera.is_easing():
		await frames(1)
	start = Time.get_ticks_msec()
	var refitted := false
	var dipped := false
	while Time.get_ticks_msec() - start < 4000:
		await frames(1)
		var alpha := _alpha(material)
		dipped = dipped or alpha < 0.98
		if dipped and alpha >= 0.999:
			refitted = true
			break
	check(refitted, "back on the whole framing after a fit taken off it, the far features fitted again for it")
	await frames(4)
	await _drawn_check(main, map, "the whole framing after a fit taken off it")
	# A resize: out, then in again.
	var window := main.get_window().size
	main.get_window().size = Vector2i(1500, 720)
	dipped = false
	var back := false
	start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - start < 8000:
		await frames(1)
		var alpha := _alpha(material)
		dipped = dipped or alpha < 0.98
		if dipped and alpha >= 0.999:
			back = true
			break
	say("system_sky: a resize: the far features faded out %s, in again %s" % [dipped, back])
	check(dipped and back, "a resize fades the far features out and in again (out %s, in %s)" % [dipped, back])
	main.get_window().size = window
	await frames(30)
	map.instant = true
	await _scan(main, map, SECTOR_SEED)


## The far features' fade (1 where the shader has none).
func _alpha(material: ShaderMaterial) -> float:
	var alpha: Variant = material.get_shader_parameter("features_alpha")
	return 1.0 if alpha == null else float(alpha)


func _any_feature(material: ShaderMaterial) -> bool:
	var placed: PackedVector4Array = material.get_shader_parameter("features")
	for f: Vector4 in placed:
		if f.z > 0.0:
			return true
	return false


## No dark fringe round a far feature's picture: each comet, level, under the screen's middle on the
## sky without its clouds, its space made light (FRINGE_SKY), crossed at FRINGE_ACROSS of its half width behind its middle: the two pixels
## at each end of what it draws there no darker than both its darkest pixel inside them and the sky
## behind them, by FRINGE_SLACK.
func _no_fringe(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["cloud_count", "wisp_first", "features", "feature_cells", "feature_tall", "feature_haze", "feature_plain", "space"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	material.set_shader_parameter("cloud_count", 0)
	material.set_shader_parameter("wisp_first", 0)
	# A light sky, against which a dark fringe shows (on the dark one it hides).
	material.set_shader_parameter("space", FRINGE_SKY)
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	var at := _plane_point(camera, middle, SpaceBackdrop.LAYER_DEPTHS[4])
	var half := _plane_point(camera, middle + Vector2(150, 0), SpaceBackdrop.LAYER_DEPTHS[4]).distance_to(at)
	var worst := 1.0
	for index: int in SpaceBackdrop.Features.COMET_COUNT:
		_show_one(material, Vector4(at.x, at.y, half, 0.0), SpaceBackdrop.FEATURE_COMET, index)
		await frames(2)
		var with_comet := _frame(main)
		material.set_shader_parameter("features", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
		await frames(2)
		var without := _frame(main)
		for across: float in FRINGE_ACROSS:
			var x := int(middle.x - 150.0 * across)
			var drawn: Array[int] = []
			for y: int in range(int(middle.y - 60), int(middle.y + 60)):
				if _differs(with_comet.get_pixel(x, y), without.get_pixel(x, y)):
					drawn.append(y)
			if drawn.size() < 6:
				continue
			# Its inside: the drawn run less two pixels at each end, its darkest; its edges: those ends.
			var inside := INF
			for i: int in range(2, drawn.size() - 2):
				inside = minf(inside, with_comet.get_pixel(x, drawn[i]).get_luminance())
			for i: int in [0, 1, drawn.size() - 2, drawn.size() - 1]:
				var y := drawn[i]
				var here := with_comet.get_pixel(x, y).get_luminance()
				var floor_light := minf(inside, without.get_pixel(x, y).get_luminance())
				worst = minf(worst, here - floor_light)
	say("system_sky: across each comet's tail, its edge pixels at most %.3f darker than both its middle and the sky" % -minf(worst, 0.0))
	check(worst >= -FRINGE_SLACK, "no dark fringe round a far feature's picture (%.3f past the darker of its middle and the sky)" % worst)
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## A comet heading left is its picture mirrored, not turned over: each comet under the screen's middle
## on the sky without its clouds, drawn heading right and then heading left; where it draws solidly
## (its frame MIRROR_SOLID lighter than the sky's without it, so the sky behind hardly shows through),
## the second frame is the first flipped left to right, within MIRROR_SLACK, on MIRROR_SHARE of those
## pixels or more (the sky behind its faint parts is not mirrored).
const MIRROR_SOLID := 90.0
const MIRROR_SLACK := 12.0
const MIRROR_SHARE := 0.99
func _comet_mirrored(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["cloud_count", "wisp_first", "features", "feature_cells", "feature_tall", "feature_haze", "feature_plain"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	material.set_shader_parameter("cloud_count", 0)
	material.set_shader_parameter("wisp_first", 0)
	var size := main.get_viewport().get_visible_rect().size
	var middle := size * 0.5
	var at := _plane_point(camera, middle, SpaceBackdrop.LAYER_DEPTHS[4])
	var half := _plane_point(camera, middle + Vector2(150, 0), SpaceBackdrop.LAYER_DEPTHS[4]).distance_to(at)
	var worst := 1.0
	for index: int in SpaceBackdrop.Features.COMET_COUNT:
		material.set_shader_parameter("features", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
		await frames(2)
		var without := _frame(main)
		_show_one(material, Vector4(at.x, at.y, half, 0.0), SpaceBackdrop.FEATURE_COMET, index)
		await frames(2)
		var right := _frame(main)
		if index == 0:
			await screenshot("comet-heading-right")
		_show_one(material, Vector4(at.x, at.y, half, PI), SpaceBackdrop.FEATURE_COMET, index)
		await frames(2)
		var left := _frame(main)
		if index == 0:
			await screenshot("comet-heading-left")
		var solid := 0
		var same := 0
		for y: int in range(int(middle.y - 60), int(middle.y + 60)):
			for x: int in range(int(middle.x - 170), int(middle.x + 170)):
				var here := right.get_pixel(x, y)
				if absf(here.get_luminance() - without.get_pixel(x, y).get_luminance()) * 255.0 < MIRROR_SOLID:
					continue
				solid += 1
				var there := left.get_pixel(int(size.x) - 1 - x, y)
				if maxf(absf(here.r - there.r), maxf(absf(here.g - there.g), absf(here.b - there.b))) * 255.0 <= MIRROR_SLACK:
					same += 1
		check(solid > 300, "comet %d draws solidly under the screen's middle (%d pixels)" % [index, solid])
		worst = minf(worst, float(same) / maxi(solid, 1))
	say("system_sky: a comet heading left is its picture mirrored on at least %.3f of its solid pixels" % worst)
	check(worst >= MIRROR_SHARE, "a comet heading left is mirrored, not turned over (%.3f of its solid pixels the same flipped, at least %.2f)" % [worst, MIRROR_SHARE])
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## No star is drawn over a far feature: a ringed world's picture under the screen's middle, the clouds
## out, its body's pixels (BODY_SHARE of its half width round its middle) the same under every shift of
## the stars (STAR_SHIFTS), which moves every star of every plane.
func _no_star_over(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["cloud_count", "wisp_first", "features", "feature_cells", "feature_tall", "feature_haze", "feature_plain", "offset"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	material.set_shader_parameter("cloud_count", 0)
	material.set_shader_parameter("wisp_first", 0)
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	var at := _plane_point(camera, middle, SpaceBackdrop.LAYER_DEPTHS[4])
	var half := _plane_point(camera, middle + Vector2(70, 0), SpaceBackdrop.LAYER_DEPTHS[4]).distance_to(at)
	_show_one(material, Vector4(at.x, at.y, half, 0.0), SpaceBackdrop.FEATURE_WORLD, 0)
	var frames_seen: Array[Image] = []
	for shift: Vector2 in STAR_SHIFTS:
		material.set_shader_parameter("offset", shift)
		await frames(2)
		frames_seen.append(_frame(main))
	await screenshot("world-over-stars")
	var body := 70.0 * BODY_SHARE
	var changed := 0
	var total := 0
	for y: int in range(int(middle.y - body), int(middle.y + body)):
		for x: int in range(int(middle.x - body), int(middle.x + body)):
			if Vector2(x, y).distance_to(middle) > body:
				continue
			total += 1
			if _differs(frames_seen[0].get_pixel(x, y), frames_seen[1].get_pixel(x, y)):
				changed += 1
	say("system_sky: a ringed world under two shifts of the stars: %d of its body's %d pixels change" % [changed, total])
	check(total > 0 and changed == 0, "no star draws over a far feature (%d of %d body pixels change with the stars)" % [changed,
		total])
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## Shows one far feature, `feature` (middle x, z on the far plane, half width, turn), with picture
## `index` of `kind`, in the world's slot, the others none.
func _show_one(material: ShaderMaterial, feature: Vector4, kind: int, index: int) -> void:
	var none := Vector4.ZERO
	var cell := SpaceBackdrop.feature_cell(kind, index)
	var size := Vector2(SpaceBackdrop.FEATURE_SHEET_SIZE)
	material.set_shader_parameter("features", PackedVector4Array([none, none, feature, none]))
	material.set_shader_parameter("feature_cells", PackedVector4Array([none, none, Vector4(cell.position.x / size.x,
		cell.position.y / size.y, cell.size.x / size.x, cell.size.y / size.y), none]))
	material.set_shader_parameter("feature_tall", PackedFloat32Array([1.0, 1.0, float(cell.size.y) / cell.size.x, 1.0]))
	material.set_shader_parameter("feature_haze", PackedFloat32Array([0.0, 0.0,
		SpaceBackdrop.WORLD_HAZE if kind == SpaceBackdrop.FEATURE_WORLD else 0.0, 0.0]))
	material.set_shader_parameter("feature_plain", PackedFloat32Array([0.0, 0.0,
		1.0 if kind == SpaceBackdrop.FEATURE_COMET else 0.0, 0.0]))


## How far (far units) the comet's picture (the shader's features[3]) comes to the other far features'
## pictures: points along its length, from its head to its tail's end, against each feature's half
## width round its middle; INF with no comet.
func _comet_clear(placed: PackedVector4Array) -> float:
	var comet := placed[3]
	if comet.z <= 0.0:
		return INF
	var Features := SpaceBackdrop.Features
	# The picture's +x on the screen undone to the far plane: its head's way.
	var forward := Vector2(cos(comet.w), sin(comet.w) / SpaceBackdrop.PLANE_SQUASH).normalized()
	var length := comet.z / Features.COMET_FRAME
	var head := Vector2(comet.x, comet.y) + forward * (Features.COMET_HEAD_AT - 0.5) * comet.z * 2.0
	var nearest := INF
	for k: int in 3:
		var feature := placed[k]
		if feature.z <= 0.0:
			continue
		for i: int in 11:
			var point := head - forward * length * i / 10.0
			nearest = minf(nearest, point.distance_to(Vector2(feature.x, feature.y)) - feature.z)
	return nearest


## Whether `cell` (u, v, width, height, the shader's) is a cell of the sheet's layout of the kind slot
## `slot` holds (the galaxies, the galaxies, the world, the comet).
func _cell_known(cell: Vector4, slot: int) -> bool:
	var kind: int = [SpaceBackdrop.FEATURE_GALAXY, SpaceBackdrop.FEATURE_GALAXY, SpaceBackdrop.FEATURE_WORLD,
		SpaceBackdrop.FEATURE_COMET][slot]
	var count: int = [SpaceBackdrop.Features.WORLD_SEEDS.size(), SpaceBackdrop.Features.GALAXIES.size(),
		SpaceBackdrop.Features.COMET_COUNT][kind]
	var size := Vector2(SpaceBackdrop.FEATURE_SHEET_SIZE)
	for index: int in count:
		var known := SpaceBackdrop.feature_cell(kind, index)
		var uv := Vector4(known.position.x / size.x, known.position.y / size.y, known.size.x / size.x, known.size.y / size.y)
		if (uv - cell).length() < 0.0001:
			return true
	return false


func _far_screen(camera: Camera3D, at: Vector2, depth: float) -> Vector2:
	var point := at / SpaceBackdrop.FAR_SCALE
	return camera.unproject_position(Vector3(point.x, -depth, point.y - depth * BACK))


## The clouds are gas: a probe cloud of pure green## The clouds are gas: a probe cloud of pure green under the screen's middle, the frame with it against
## the frame without, the share of the sky it hides worked out per pixel from the green channel: some
## of it at its middle, none of it whole anywhere, and thinning towards its edge.
func _gas(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["clouds", "cloud_shapes", "cloud_outer", "cloud_mid", "cloud_core", "cloud_opacity", "cloud_count",
			"wisp_first", "features"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	var size := main.get_viewport().get_visible_rect().size
	var middle := size * 0.5
	var at := _plane_point(camera, middle, MID_DEPTH)
	var span := _plane_point(camera, middle + Vector2(size.y * 0.3, 0), MID_DEPTH).distance_to(at)
	var none := Vector4.ZERO
	var green := Color(0, 1, 0)
	material.set_shader_parameter("features", PackedVector4Array([none, none, none, none]))
	material.set_shader_parameter("cloud_shapes", PackedVector4Array([Vector4(0, 1, 0, 0), none, none, none, none, none]))
	for name: String in ["cloud_outer", "cloud_mid", "cloud_core"]:
		material.set_shader_parameter(name, PackedColorArray([green, green, green, green, green, green]))
	var densest := SpaceBackdrop.CLOUD_OPACITY.y
	material.set_shader_parameter("cloud_opacity", PackedFloat32Array([densest, 0, 0, 0, 0, 0]))
	material.set_shader_parameter("cloud_count", 1)
	material.set_shader_parameter("wisp_first", 1)
	material.set_shader_parameter("clouds", PackedVector4Array([none, none, none, none, none, none]))
	await frames(2)
	var without := _frame(main)
	material.set_shader_parameter("clouds", PackedVector4Array([Vector4(at.x, at.y, span, 1.0), none, none, none, none, none]))
	await frames(2)
	var with_cloud := _frame(main)
	await screenshot("gas-probe")
	# The share hidden per pixel, over every other pixel; the cloud's reach the farthest pixel it
	# hides a tenth of the sky at; its middle and its outer fifth averaged over every pixel in them,
	# the gaps between a halftone's dots too.
	var shares := {}
	var reach := 0.0
	var most := 0.0
	for y: int in range(0, with_cloud.get_height(), 2):
		for x: int in range(0, with_cloud.get_width(), 2):
			var behind := without.get_pixel(x, y).g
			var share := maxf((with_cloud.get_pixel(x, y).g - behind) / maxf(1.0 - behind, 0.01), 0.0)
			shares[Vector2i(x, y)] = share
			most = maxf(most, share)
			if share > 0.1:
				reach = maxf(reach, Vector2(x, y).distance_to(middle))
	var centre := 0.0
	var band := 0.0
	var band_n := 0
	var rim := 0.0
	var rim_n := 0
	for key: Vector2i in shares:
		var distance := Vector2(key).distance_to(middle)
		var share: float = shares[key]
		if distance <= GAS_MIDDLE:
			centre = maxf(centre, share)
		elif distance >= reach * 0.4 and distance <= reach * 0.6:
			band += share
			band_n += 1
		elif distance >= reach * 0.8 and distance <= reach:
			rim += share
			rim_n += 1
	band /= maxf(band_n, 1)
	rim /= maxf(rim_n, 1)
	say("system_sky: a probe cloud (densest %.2f, %.0f px across): its middle hides %.2f of the sky, its middle band %.2f, its outer fifth %.2f, the most anywhere %.2f" % [
		densest, reach * 2.0, centre, band, rim, most])
	check(centre >= GAS_HIDES, "a cloud's middle hides %.2f of the sky behind it (at least %.2f)" % [centre, GAS_HIDES])
	check(most <= GAS_MOST, "a cloud hides at most %.2f of the sky anywhere (%.2f)" % [GAS_MOST, most])
	check(band <= centre * GAS_BAND, "a cloud thins from its middle out: its middle band hides %.2f, under %.0f%% of its middle's" % [
		band, GAS_BAND * 100.0])
	check(rim <= centre * GAS_THINS, "a cloud thins to its edge: its outer fifth hides %.2f, under %.0f%% of its middle's" % [rim,
		GAS_THINS * 100.0])
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## The middle of the probe's pixels: a cloud's pure green; for the far plane, the world's picture, the
## pixels the frame has and the same frame without it does not; (-1, -1) for none.
func _probe_at(main: MainScript, material: ShaderMaterial, far: bool) -> Vector2:
	var image := _frame(main)
	var without: Image = null
	if far:
		var placed: PackedVector4Array = material.get_shader_parameter("features")
		material.set_shader_parameter("features", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
		await frames(2)
		without = _frame(main)
		material.set_shader_parameter("features", placed)
		await frames(2)
	var sum := Vector2.ZERO
	var count := 0
	for y: int in range(0, image.get_height(), 2):
		for x: int in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			var hit := _differs(c, without.get_pixel(x, y)) if far else c.g > 0.9 and c.r < 0.1 and c.b < 0.1
			if hit:
				sum += Vector2(x, y)
				count += 1
	return sum / count if count > 0 else Vector2(-1, -1)


## The quad covers every view the camera can take: at the widest zoom with the focus at each corner of
## the pan's bounds, every screen corner's ray meets the quad's plane inside the quad and inside the
## camera's far plane; rendered, at 20:9 and 16:9, the clear colour made magenta shows nowhere.
func _coverage(main: MainScript, map: SystemMap) -> void:
	var view := map.view()
	var camera := view.camera
	var window := main.get_window().size
	var environment := camera.environment
	var clear := environment.background_color
	environment.background_color = Color(1, 0, 1)
	var shapes: Array[Vector2i] = [window]
	if not harness.headless:
		shapes = [WIDE, Vector2i(1280, 720)]
	for shape: Vector2i in shapes:
		if not harness.headless:
			main.get_window().size = shape
			await frames(4)
		map.show_whole()
		await frames(2)
		var bounds := camera.bounds
		var size := main.get_viewport().get_visible_rect().size
		var extent := SpaceBackdrop.extent_of(view.backdrop)
		for corner: Vector2 in [bounds.position, bounds.end, Vector2(bounds.position.x, bounds.end.y),
				Vector2(bounds.end.x, bounds.position.y)]:
			camera.place(Vector3(corner.x, 0, corner.y), camera.max_distance)
			await frames(2)
			var inside := true
			var deepest := 0.0
			for at: Vector2 in [Vector2.ZERO, Vector2(size.x, 0), Vector2(0, size.y), size]:
				var origin := camera.project_ray_origin(at)
				var ray := camera.project_ray_normal(at)
				var hit := origin + ray * ((origin.y + SpaceBackdrop.DEPTH) / -ray.y)
				inside = inside and absf(hit.x) <= extent and absf(hit.z) <= extent
				deepest = maxf(deepest, -(hit - origin).dot(camera.global_transform.basis.z))
			check(inside and deepest < camera.far, "%dx%d, the widest zoom at %s: the quad (%.1f each way) under every screen corner, %.1f deep (far plane %.1f)" % [
				shape.x, shape.y, corner, extent, deepest, camera.far])
			if not harness.headless:
				var image := _frame(main)
				var gaps := 0
				for y: int in range(0, image.get_height(), 4):
					for x: int in range(0, image.get_width(), 4):
						var c := image.get_pixel(x, y)
						if c.r > 0.9 and c.b > 0.9 and c.g < 0.1:
							gaps += 1
				check(gaps == 0, "%dx%d, the widest zoom at %s: no gap in the sky (%d magenta samples)" % [shape.x, shape.y,
					corner, gaps])
				if corner == bounds.position:
					await screenshot("corner-%dx%d" % [shape.x, shape.y])
	environment.background_color = clear
	if not harness.headless:
		main.get_window().size = window
		await frames(4)
	map.show_whole()
	await frames(3)
