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
## OPACITY_SPREAD over the skies, the ringed world's tones out of the violet and under WORLD_VALUE,
## the stars under STAR_VALUE; the planes' depths strictly
## increasing and the shader's; the quad reaching past every screen corner's ray, inside the camera's
## far plane, at the widest zoom with the focus at each corner of the pan's bounds, at 16:9 and 20:9.
## Rendered, measured from the frames:
## - the clouds' share of the screen at the opening framing (the frame against the same frame with
##   the clouds taken out, the HUD hidden, as its labels ease while the view settles) at most COVER_MOST over SCANS scans, and on every side of the home planet
##   (a quarter of the disc SIDE_RADII of its radius round it) at least SIDE_OPEN of open sky, and the
##   same with the opening view pushed OFF_CENTRE units to each side and the sky laid out for it;
## - the parallax: over a pan of PARALLAX_PAN units, a probe cloud on each cloud plane (pure green)
##   and the ringed world on the far plane (its ink made green) move on the screen, against the home
##   planet, each plane at least RATE_STEP slower than the one before it, and within RATE_FIT of
##   h / (h + depth), h the camera's height;
## - the comet draws nothing past its own shape (_comet_clean), the planet's shadow lies across its
##   ring away from the light (_ring_shadow); and, in both modes, every comet keeps off the far features
##   at the opening framing (_comet_placement);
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
## cloud put behind it), "vivid-on-magenta" and "vivid-on-teal" (the most colourful one on those), "gas-probe", "comet-probe", "ring-0.25" and "ring-0.40", "closest", "selected", "wide" (20:9) and "notched" (a notched safe area).

const SECTOR_SEED := 20261222
const OTHER_SEED := 20261999
const CLOCK := 11.0
const SEEDS := 300
const SCANS := 6
const PURPLE_HUES := Vector2(0.64, 0.80)
const PURPLE_SATURATION := 0.15
const CLOUD_VALUE := 0.45
## The ringed world's tones at most this light, muted by distance under the targets' lit sides.
const WORLD_VALUE := 0.65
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
## The comet's turns the clean-edge check draws it at, its length there, and the pixels round its head
## left out of the band (its sparkle's arms).
const COMET_TURNS: Array[float] = [0.4, 2.0, 3.6, 5.2]
const COMET_PROBE_LENGTH := 5.5
## And where the first scan's sky put its comet before it was kept off the far features (head, turn,
## length on the middle plane), where the box's dotted edge was first seen.
const COMET_SEEN := Vector4(8.2082, 7.081995, 0.894867, 4.286519)
const COMET_HEAD_PX := 12.0
## The ringed world's tilts the shadow check draws it at; the planet's radius there (60) and the
## pixels round its middle left out (its disc and ink line); how much darker than its mirror a ring
## pixel must be to count, and how many of them the shadow makes at least.
const RING_TILTS: Array[float] = [0.25, 0.4]
const RING_DISC_PX := 64.0
const RING_DARKER := 0.04
const RING_SHADOW_LEAST := 20
## The comet's head's radius (the shader's COMET_HEAD), and how many skies the placement check makes.
const COMET_HEAD := 0.26
const PLACEMENT_SEEDS := 300
const WIDE := Vector2i(1600, 720)
const PAN_FRAMES := 7
const NOTCH := Vector4(48, 44, 48, 34)
const BACK := 0.57735
const MID_DEPTH := 16.0

var _epoch: int = 0


func run(main: MainScript) -> void:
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
	await _comet_clean(main, map)
	await _ring_shadow(main, map)
	await _comet_placement(map)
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
		"galaxies", "world", "world_lit", "world_shade", "comet", "offset"]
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
	SpaceBackdrop.set_seed(c, 41)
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
				near_cloud = minf(near_cloud, (Vector2(clouds[k].x, clouds[k].y).length()
					- SpaceBackdrop.CLOUD_REACH * clouds[k].z * shapes[k].y) / SpaceBackdrop.PLANE_SCALE[int(clouds[k].w)])
		counts[count] = counts.get(count, 0) + 1
		var features := 0
		var galaxies: PackedVector4Array = material.get_shader_parameter("galaxies")
		var world: Vector4 = material.get_shader_parameter("world")
		for feature: Vector4 in [galaxies[0], galaxies[1], world]:
			if feature.z > 0.0:
				features += 1
				near_feature = minf(near_feature, Vector2(feature.x, feature.y).length() - 2.0 * feature.z)
		features_ok = features_ok and features >= 1 and features <= 2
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
	check(rivers > SEEDS / 3 and rivers < SEEDS, "a river on some skies, not all (%d of %d)" % [rivers, SEEDS])
	check(long > 0 and counts.size() > 1, "the clouds vary in count and kind")
	check(thinnest >= OPACITY_RANGE.x and densest <= OPACITY_RANGE.y and densest - thinnest >= OPACITY_SPREAD,
		"the clouds' densest gas varies from cloud to cloud and never hides the sky whole (%.2f to %.2f)" % [thinnest, densest])
	for tones: Array in SpaceBackdrop.WORLD_TONES:
		for tone: Color in tones:
			check(not (tone.s > PURPLE_SATURATION and tone.h >= PURPLE_HUES.x and tone.h <= PURPLE_HUES.y)
				and tone.v <= WORLD_VALUE, "ringed world tone %s: out of the violet, value %.2f (under %.2f)" % [
				tone.to_html(false), tone.v, WORLD_VALUE])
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
	var comet: Vector4 = material.get_shader_parameter("comet")
	material.set_shader_parameter("clouds", PackedVector4Array([Vector4.ZERO, Vector4.ZERO, Vector4.ZERO,
		Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]))
	material.set_shader_parameter("comet", Vector4.ZERO)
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
	material.set_shader_parameter("comet", comet)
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
			"world", "galaxies", "comet", "ink_color"]:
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
	material.set_shader_parameter("galaxies", PackedVector4Array([none, none]))
	material.set_shader_parameter("comet", none)
	# Probes: wisps, middle, deep (cloud planes 2, 1, 0), then the far plane's ringed world.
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
			material.set_shader_parameter("world", none)
			material.set_shader_parameter("ink_color", saved["ink_color"])
		else:
			material.set_shader_parameter("cloud_count", 0)
			material.set_shader_parameter("wisp_first", 0)
			material.set_shader_parameter("world", Vector4(at.x, at.y, span * 0.5, 0.32))
			material.set_shader_parameter("ink_color", green)
		await frames(2)
		var home_a := map.planet_centre(0)
		var a := _centroid(_frame(main), plane < 0)
		camera.place(start + Vector3(PARALLAX_PAN, 0, 0), camera.distance)
		await frames(2)
		var home_b := map.planet_centre(0)
		var b := _centroid(_frame(main), plane < 0)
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


## The comet draws nothing past its own shape: on the first scan's sky (its clouds kept, under which
## the fault showed; its far features taken out), at
## COMET_TURNS under the screen's middle and as COMET_SEEN, every pixel in the border band of the box the shader tests it in (more than 0.24 of its
## length off its middle line, past 0.9 of its length, or before its head, its sparkle's pixels
## aside) the same with the comet as without it. A derivative taken under that box's branch marked
## the box's edge with a dotted line of tail tone.
func _comet_clean(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["cloud_count", "wisp_first", "galaxies", "world", "comet"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	var none := Vector4.ZERO
	material.set_shader_parameter("galaxies", PackedVector4Array([none, none]))
	material.set_shader_parameter("world", none)
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	var centre := _plane_point(camera, middle, MID_DEPTH)
	var cases: Array[Vector4] = []
	for turn: float in COMET_TURNS:
		cases.append(Vector4(centre.x, centre.y, turn, COMET_PROBE_LENGTH))
	cases.append(COMET_SEEN)
	var worst := 0
	var lines := PackedStringArray()
	for case: Vector4 in cases:
		var head := Vector2(case.x, case.y)
		var turn := case.z
		var length := case.w
		var head_px := camera.unproject_position(Vector3(head.x, -MID_DEPTH, head.y - MID_DEPTH * BACK))
		material.set_shader_parameter("comet", none)
		await frames(2)
		var without := _frame(main)
		material.set_shader_parameter("comet", case)
		await frames(2)
		var with_comet := _frame(main)
		if case == COMET_SEEN:
			await screenshot("comet-probe")
		var along := Vector2(cos(turn), sin(turn))
		var across := Vector2(-along.y, along.x)
		# The box's corners on the screen, and the pixels round them.
		var box := Rect2(head_px, Vector2.ZERO)
		for corner: Vector2 in [along * -COMET_HEAD * 4.0 + across * length * 0.3, along * -COMET_HEAD * 4.0 - across * length * 0.3,
				along * length + across * length * 0.3, along * length - across * length * 0.3]:
			var at := head + corner
			box = box.expand(camera.unproject_position(Vector3(at.x, -MID_DEPTH, at.y - MID_DEPTH * BACK)))
		box = box.grow(4.0).intersection(Rect2(Vector2.ZERO, with_comet.get_size()))
		var stray := 0
		for y: int in range(int(box.position.y), int(box.end.y)):
			for x: int in range(int(box.position.x), int(box.end.x)):
				if Vector2(x, y).distance_to(head_px) < COMET_HEAD_PX:
					continue
				var d := _plane_point(camera, Vector2(x, y) + Vector2(0.5, 0.5), MID_DEPTH) - head
				var u := d.dot(along)
				var v := absf(d.dot(across))
				var band := v > length * 0.24 or u > length * 0.9 or u < -COMET_HEAD * 2.5
				if band and _differs(with_comet.get_pixel(x, y), without.get_pixel(x, y)):
					stray += 1
		worst = maxi(worst, stray)
		lines.append("%.2f: %d" % [turn, stray])
	say("system_sky: the comet on the first sky, pixels it changes in its box's border band, by its turn: %s" % ", ".join(lines))
	check(worst == 0, "the comet draws nothing past its own shape at any turn (at most %d stray pixels)" % worst)
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## The planet's shadow lies across its ring on the side away from the light (the upper left): the
## ringed world under the screen's middle at RING_TILTS (its ring always lies level, its near half
## below, the light fixed at the upper left, so these are all the ways the ring can lie to the light),
## each ring pixel outside the disc against its mirror across the planet's middle, the darker of each
## pair counted on its side: many on the right, few on the left.
func _ring_shadow(main: MainScript, map: SystemMap) -> void:
	if harness.headless:
		return
	var view := map.view()
	var camera := view.camera
	var material := SpaceBackdrop.material_of(view.backdrop)
	var saved := {}
	for name: String in ["cloud_count", "wisp_first", "galaxies", "world", "comet"]:
		saved[name] = material.get_shader_parameter(name)
	var hidden: Array[Node3D] = [view.home]
	hidden.append_array(view.planets)
	for planet: Node3D in hidden:
		planet.visible = false
	main.hud.visible = false
	map.show_whole()
	await frames(3)
	var none := Vector4.ZERO
	material.set_shader_parameter("cloud_count", 0)
	material.set_shader_parameter("wisp_first", 0)
	material.set_shader_parameter("galaxies", PackedVector4Array([none, none]))
	material.set_shader_parameter("comet", none)
	var middle := main.get_viewport().get_visible_rect().size * 0.5
	var far_depth: float = SpaceBackdrop.LAYER_DEPTHS[4]
	var at := _plane_point(camera, middle, far_depth)
	# A world 60 pixels in radius.
	var radius := _plane_point(camera, middle + Vector2(60, 0), far_depth).distance_to(at)
	for tilt: float in RING_TILTS:
		material.set_shader_parameter("world", none)
		await frames(2)
		var without := _frame(main)
		material.set_shader_parameter("world", Vector4(at.x, at.y, radius, tilt))
		await frames(2)
		var with_world := _frame(main)
		await screenshot("ring-%.2f" % tilt)
		# The ring is the same on both sides of the planet but for the planet's shadow: each ring
		# pixel against its mirror across the planet's middle, the darker of the two counted on its side.
		var right := 0
		var left := 0
		for y: int in range(int(middle.y - 150), int(middle.y + 150)):
			for x: int in range(int(middle.x + 1), int(middle.x + 160)):
				var mirror := int(2.0 * middle.x) - x
				var off := Vector2(x, y) - middle
				if off.length() <= RING_DISC_PX or not _differs(with_world.get_pixel(x, y), without.get_pixel(x, y)):
					continue
				var here := with_world.get_pixel(x, y).get_luminance()
				var there := with_world.get_pixel(mirror, y).get_luminance()
				if here < there - RING_DARKER:
					right += 1
				elif there < here - RING_DARKER:
					left += 1
		say("system_sky: the ringed world at tilt %.2f: ring pixels darker than their mirror, right of the planet (away from the light) %d, left %d" % [
			tilt, right, left])
		check(right >= RING_SHADOW_LEAST and right > left * 3, "tilt %.2f: the planet's shadow lies across its ring away from the light (%d darker pixels right, %d left)" % [
			tilt, right, left])
	for name: String in saved:
		material.set_shader_parameter(name, saved[name])
	for planet: Node3D in hidden:
		planet.visible = true
	main.hud.visible = true
	await frames(2)


## Over PLACEMENT_SEEDS skies laid out for the opening view, every comet's footprint (points along it
## from its coma to its tail's end, on the screen) clear of every far feature's disc (a galaxy's
## radius, the ringed world's ring), the planes projected through the camera at the opening framing.
func _comet_placement(map: SystemMap) -> void:
	var camera := map.view().camera
	map.show_whole()
	await frames(3)
	var whole := map.whole_framing()
	var eye := SpaceBackdrop.eye_of(Vector3(whole.x, 0.0, whole.z), whole.w)
	var far_depth: float = SpaceBackdrop.LAYER_DEPTHS[4]
	var comets := 0
	var nearest := INF
	for seed: int in range(1, PLACEMENT_SEEDS + 1):
		var root := SpaceBackdrop.make(seed, 10.0)
		SpaceBackdrop.set_seed(root, seed, eye)
		var material := SpaceBackdrop.material_of(root)
		var comet: Vector4 = material.get_shader_parameter("comet")
		var galaxies: PackedVector4Array = material.get_shader_parameter("galaxies")
		var world: Vector4 = material.get_shader_parameter("world")
		root.free()
		if comet.w <= 0.0:
			continue
		comets += 1
		var discs: Array[Vector3] = []
		var features: Array[Vector4] = [galaxies[0], galaxies[1], world]
		for k: int in features.size():
			var feature := features[k]
			if feature.z <= 0.0:
				continue
			var reach := feature.z * (2.05 if k == 2 else 1.0)
			var centre := _far_screen(camera, Vector2(feature.x, feature.y), far_depth)
			var rim := _far_screen(camera, Vector2(feature.x + reach, feature.y), far_depth)
			discs.append(Vector3(centre.x, centre.y, centre.distance_to(rim)))
		var along := Vector2(cos(comet.z), sin(comet.z))
		for k: int in 11:
			var point := Vector2(comet.x, comet.y) + along * lerpf(-COMET_HEAD * 1.35, comet.w, k / 10.0)
			var screen := camera.unproject_position(Vector3(point.x, -MID_DEPTH, point.y - MID_DEPTH * BACK))
			for disc: Vector3 in discs:
				nearest = minf(nearest, screen.distance_to(Vector2(disc.x, disc.y)) - disc.z)
	say("system_sky: over %d skies, %d comets; the nearest a comet's footprint comes to a far feature's disc on the screen: %.0f px" % [
		PLACEMENT_SEEDS, comets, nearest])
	check(comets > PLACEMENT_SEEDS / 3 and nearest > 0.0, "every comet clear of the far features at the opening framing (nearest %.0f px)" % nearest)


func _far_screen(camera: Camera3D, at: Vector2, depth: float) -> Vector2:
	var point := at / SpaceBackdrop.FAR_SCALE
	return camera.unproject_position(Vector3(point.x, -depth, point.y - depth * BACK))


## The clouds are gas: a probe cloud of pure green under the screen's middle, the frame with it against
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
			"wisp_first", "comet"]:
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
	material.set_shader_parameter("comet", none)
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


## The middle of the probe's pixels: pure green for a cloud, the ringed world's green-inked disc for
## the far plane; (-1, -1) for none.
func _centroid(image: Image, far: bool) -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for y: int in range(0, image.get_height(), 2):
		for x: int in range(0, image.get_width(), 2):
			var c := image.get_pixel(x, y)
			var hit := c.g > 0.45 and c.r < 0.2 and c.b < 0.25 if far else c.g > 0.9 and c.r < 0.1 and c.b < 0.1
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
