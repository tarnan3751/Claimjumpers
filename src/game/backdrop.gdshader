shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The space behind the planetary system (SpaceBackdrop; docs/reference/art-style.md, **Planets**):
// one quad under the system, drawn in one pass, painting a comic splash page's sky in five planes
// at five depths below the system's (SpaceBackdrop.LAYER_DEPTHS mirrors them). Each pixel follows
// the camera's ray past the quad to each plane and draws that plane in its own coordinates, so as
// the camera pans and zooms the planes slide at their own rates, the nearer the faster: at the
// opening framing the near sparkles move about 0.87 as far as the planets, the wisps 0.72, the
// middle clouds and stars 0.56, the deep clouds 0.39 and the far layer 0.18. Back to front:
// - FAR: the base tone (SPACE, with broad patches of the deeper tone, a halftone at their edges), a
//   star river on some skies (a band of lifted tone with brighter knots), a dense dust of fine
//   stars thickest in the river, small smudge galaxies, and the far features: pictures of models
//   (SpaceBackdrop.FEATURE_SHEET) of spiral galaxies, a ringed world and a comet.
// - DEEP and MID: up to six nebula clouds over the two planes and the wisps' (one or two large,
//   dark ones deep; large, small or long ones in the middle, stretched, bent and ragged), each
//   gas painted over the last in three flat tones, a halftone of the next tone up at each step,
//   Kirby krackle (ink dots in clusters) in their cores, the gas thinning from each cloud's own
//   density to nothing at its edge through a halftone; on the middle plane clusters of
//   bright krackle dots, and stars of a few sizes and two tints, some twinkling, some four-
//   or eight-pointed.
// - WISPS: thin, long, ragged clouds over the middle stars.
// - NEAR: a few big sparkle stars (four or eight points over a flat halo), drifting very slowly
//   round a small circle.
// Every size of a star, an ink line or a dot is in pixels (from the plane's rate of change across
// the screen), so it holds at every zoom; the edges of the stars and their spikes are a pixel and a
// half soft, so their light barely changes as they move between pixels and
// nothing crawls when the view pans. Nothing here is as bright as a planet's lit band. The motion
// (twinkle, drift) runs on the game's animation clock, anim_time.

global uniform float anim_time;

uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec4 space : source_color = vec4(0.153, 0.137, 0.31, 1.0);
uniform vec4 space_deep : source_color = vec4(0.11, 0.1, 0.24, 1.0);
uniform vec4 space_lift : source_color = vec4(0.2, 0.19, 0.38, 1.0);
uniform vec4 ink_color : source_color = vec4(0.106, 0.102, 0.18, 1.0);
uniform vec4 star_cool : source_color = vec4(0.72, 0.85, 0.91, 1.0);
uniform vec4 star_warm : source_color = vec4(0.95, 0.85, 0.7, 1.0);
// The clouds, in back-to-front order: per cloud its middle (x, z, on its plane), its radius (0 for
// none) and its plane (0 deep, 1 middle, 2 wisps, nearer than the middle stars); its shape (the turn of its long axis, how many times longer than wide it is, how
// far it bends, how ragged its edge is, 0 to 1); its three tones, outer to core.
uniform vec4 clouds[6];
uniform vec4 cloud_shapes[6];
uniform vec4 cloud_outer[6] : source_color;
uniform vec4 cloud_mid[6] : source_color;
uniform vec4 cloud_core[6] : source_color;
// How dense each cloud is at its densest, 0 to 1: what it lets through of the sky behind it there.
uniform float cloud_opacity[6];
// How many clouds there are, and the first of the wisps among them (the deep and the middle clouds
// come before it).
uniform int cloud_count = 0;
uniform int wisp_first = 0;
// The star river on the far plane: a point on its middle line (x, z), its angle and its half
// width (0 for none).
uniform vec4 river = vec4(0.0);
// The far features' pictures (SpaceBackdrop.FEATURE_SHEET: photographs of models, baked by the
// bake_sky_features scenario), and up to four on the far plane, the galaxies, the ringed world and the
// comet in that order: per feature its middle (x, z), half its picture's width (far units, 0 for
// none) and its turn on the screen (radians); and its cell in the sheet (u, v, width, height, in the
// sheet's shares).
uniform sampler2D features_sheet : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 features[4];
uniform vec4 feature_cells[4];
// How far the far features are faded in, 0 to 1 (SystemView fades them in once placed and out before
// they move).
uniform float features_alpha = 1.0;
// Each picture's height against its width, and how much more than the rest it is hazed (a far world).
uniform float feature_tall[4];
uniform float feature_haze[4];
// How far each far feature is spared the muting, 0 to 1: the galaxies and the world not at all, the
// comet wholly, so its picture is drawn in its own colours; and, by the same share, drawn once more
// over the clouds, which pass over the others. A plain feature whose picture would be turned past
// upright (a comet heading left) is mirrored, its rows flipped, so its ice stays on top.
uniform float feature_plain[4];
// Shifts every layer's stars and noise, from the seed.
uniform vec2 offset = vec2(0.0);
// The middles of the clear circles the big near stars (x, y) and the bright krackle (z, w) keep
// out of, in the near and the middle plane's coordinates: where the ray from the opening view's
// camera through the home planet meets those planes (SpaceBackdrop).
uniform vec4 clear = vec4(0.0);

// The planes' depths below the system's plane, world units: the near sparkles', the wisps', the
// middle clouds' and stars', the deep clouds' and the far layer's. The far layer's coordinates are
// scaled by FAR_SCALE, so its stars and features keep their sizes on the screen that deep.
const float NEAR_DEPTH = 3.0;
const float WISP_DEPTH = 8.0;
const float MID_DEPTH = 16.0;
const float DEEP_DEPTH = 32.0;
const float FAR_DEPTH = 90.0;
const float FAR_SCALE = 0.6667;
// The cotangent of the camera's 60-degree pitch: each layer's coordinates are shifted by its depth
// times this along z, so the point straight behind the system's origin, seen down the camera's
// axis, is each layer's origin.
const float BACK = 0.57735;
// Halftone dots: the period in pixels at a 720-pixel-high viewport.
const float DOT_PERIOD = 6.0;
// How strongly the river's tone lifts the base; the share of far cells holding a smudge galaxy;
// how readily the noise gathers bright krackle.
const float RIVER_LIFT = 0.6;
const float SMUDGES = 0.05;
const float CLUSTERS = 0.3;
// Cloud thresholds: outer edge, mid tone, core.
const float EDGE = 0.42;
const float MID = 0.6;
const float CORE = 0.78;
// A cloud's gas: where its density is full (the cloud's field, past its core's); the share of its
// density from its edge in that is a halftone; the share each flat
// step inward takes; the steps' shares of the cloud's densest (cloud_opacity), core outward; how much
// lighter its tones show where the gas is thin.
const float GAS_FULL = 0.96;
const float GAS_STIPPLE = 0.25;
const float GAS_STEP = 0.25;
const vec3 GAS_STEPS = vec3(1.0, 0.75, 0.5);
const float GAS_LIFT = 0.6;
// How far below a cloud's edge (in its field) its pixels still work out its gas, drawing nothing.
const float GAS_MARGIN = 0.06;
// How dark the krackle's dots are in a cloud's core: ink over the gas, not holes through it.
const float KRACKLE_INK = 0.6;
// How far a far feature's picture is pulled towards the space colour (half that at its brightest), and
// how far its colours fall towards their grey: muted by distance, under the targets' and the labels'
// contrast.
const float FEATURE_MUTE = 0.38;
const float FEATURE_GREY = 0.2;
// The cool cast a hazed feature takes.
const vec3 HAZE_COOL = vec3(0.86, 0.94, 1.12);
// The near layer's drift: its circle's radius (units) and its period (seconds, dividing the hour).
const float DRIFT = 0.6;
const float DRIFT_SECONDS = 600.0;
// No big near star within this many units of the near plane's clear middle (clear.xy).
const float NEAR_CLEAR = 3.6;
// No bright krackle within this many units of the middle plane's clear middle (clear.zw).
const float MID_CLEAR_K = 7.0;

varying vec3 world_pos;
// Each far feature's picture on the screen, worked out once a vertex (the same at every vertex, so
// flat): its middle (x, y, pixels, y down), half its width (pixels, the far plane's scale at its
// middle; 0 for none) and its turn (radians). Four slots, a small phone's varyings to spare.
varying flat vec4 feature_px[4];

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	mat4 to_clip = PROJECTION_MATRIX * VIEW_MATRIX;
	for (int k = 0; k < 4; k++) {
		vec4 f = features[k];
		feature_px[k] = vec4(0.0);
		if (f.z > 0.0) {
			vec4 clip = to_clip * vec4(f.x / FAR_SCALE, -FAR_DEPTH, f.y / FAR_SCALE - FAR_DEPTH * BACK, 1.0);
			vec4 step = to_clip * vec4((f.x + 1.0) / FAR_SCALE, -FAR_DEPTH, f.y / FAR_SCALE - FAR_DEPTH * BACK, 1.0);
			vec2 middle = (clip.xy / clip.w * 0.5 + 0.5) * VIEWPORT_SIZE;
			vec2 onward = (step.xy / step.w * 0.5 + 0.5) * VIEWPORT_SIZE;
			feature_px[k] = vec4(middle, f.z * length(onward - middle), f.w);
		}
	}
}

vec3 hash32(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yxz + 33.33);
	return fract((p3.xxy + p3.yzz) * p3.zyx);
}

// Where the ray from `origin` along `dir` crosses the plane `depth` below the system's, in that
// layer's coordinates.
vec2 layer_point(vec3 origin, vec3 dir, float depth) {
	float t = (origin.y + depth) / -dir.y;
	return origin.xz + dir.xz * t + vec2(0.0, depth * BACK);
}

// The matrix taking a step on a layer's plane to a step on the screen, in pixels, from the plane's
// rate of change across the screen.
mat2 to_pixels(vec2 dx, vec2 dy) {
	float det = dx.x * dy.y - dy.x * dx.y;
	det = abs(det) < 1e-12 ? 1e-12 : det;
	return mat2(vec2(dy.y, -dx.y), vec2(-dy.x, dx.x)) / det;
}

// The halftone screen at this pixel: x its distance from the nearest dot's middle, y half a pixel,
// both in cells (a 45-degree grid of DOT_PERIOD pixels at 720).
vec2 screen(vec2 frag, float viewport_height) {
	float cells_per_px = 720.0 / (viewport_height * DOT_PERIOD);
	vec2 q = frag * cells_per_px;
	q = vec2(q.x + q.y, q.x - q.y) * 0.70710678;
	return vec2(length(fract(q) - 0.5), 0.5 * cells_per_px);
}

// 1 inside a halftone dot of the given coverage at this pixel of `grid` (screen()), antialiased
// over a pixel.
float dots(vec2 grid, float coverage) {
	float radius = sqrt(clamp(coverage, 0.0, 1.0) / PI);
	return 1.0 - smoothstep(radius - grid.y, radius + grid.y, grid.x);
}

// One spike of a sparkle along x at pixel offset `a` (both axes positive): `arm` pixels long, its
// half width `taper` of that at its root, narrowing to its tip.
float spoke(vec2 a, float arm, float taper) {
	float half_width = arm * taper * (1.0 - a.x / arm) + 0.1;
	return (1.0 - smoothstep(half_width - 0.5, half_width + 1.0, a.y)) * (1.0 - smoothstep(arm - 1.0, arm + 0.5, a.x));
}

// A comic sparkle at pixel offset `to`: four spikes `arm` pixels long along the screen's axes,
// four shorter on the diagonals when `eight`, a bright round core.
float sparkle(vec2 to, float arm, bool eight, float core) {
	vec2 a = abs(to);
	// Each spike tapers to its tip; its sides and its tip fade over a pixel and a half, so a spike
	// a pixel wide never flickers between one pixel and two as the star moves.
	float spike = max(spoke(a, arm, 0.09), spoke(a.yx, arm, 0.09));
	if (eight) {
		vec2 b = abs(vec2(to.x + to.y, to.x - to.y) * 0.70710678);
		spike = max(spike, max(spoke(b, arm * 0.5, 0.1), spoke(b.yx, arm * 0.5, 0.1)));
	}
	return max(spike, 1.0 - smoothstep(core - 0.5, core + 1.0, length(to)));
}

// The light at this pixel of the star of `q`'s cell on a grid of `cell` units (one at most a cell,
// `share` of the cells holding one): x its light, y its tint pick, z 1 for a sparkle. `radius` the
// dots' radii in pixels, `sparkles` the share of stars that are sparkles of `arm` pixels.
vec3 star(vec2 q, mat2 px, float cell, float share, vec2 radius, float sparkles, vec2 arm, float salt, float scale) {
	vec2 c = floor(q / cell);
	vec3 h = hash32(c + salt);
	if (h.x >= share) {
		return vec3(0.0);
	}
	vec3 g = hash32(c + salt + 71.0);
	vec2 centre = (c + 0.25 + 0.5 * h.yz) * cell;
	vec2 to = px * (q - centre) / scale;
	float pick = h.x / share;
	// Some twinkle: a slow swell and fade of their light.
	float twinkle = g.z < 0.35 ? 0.72 + 0.28 * sin(anim_time * (0.6 + 1.4 * g.x) + 6.2832 * g.y) : 1.0;
	float tone = (0.45 + 0.55 * g.x) * twinkle;
	if (pick < sparkles) {
		float length_px = mix(arm.x, arm.y, g.y) * (0.85 + 0.15 * twinkle);
		return vec3(sparkle(to, length_px, g.x > 0.6, 1.2) * tone, g.y, 1.0);
	}
	float r = mix(radius.x, radius.y, g.x * g.x);
	// An edge a pixel and a half soft, so a star's light over the pixels round it barely changes as
	// it moves between them: no crawl, no flicker.
	float light = (1.0 - smoothstep(r - 0.5, r + 1.0, length(to))) * min(1.0, r + 0.35);
	return vec3(light * tone, g.y, 0.0);
}

// Paints cloud `k` over `colour` at `p` on its plane, with that plane's `n`oise and the world
// units a pixel covers there. A cloud is gas: its tones (outer, middle, core) step inward, but how
// much of the sky behind it they hide rises from nothing at its edge to its cloud_opacity towards its
// middle, unevenly (the noise's broad patches thin it here and thicken it there): a halftone of it
// round its edge, its dots growing inward, then flat steps, so the stars and the layers behind show
// through its thin parts and no line rings it.
vec3 cloud(int k, vec3 colour, vec2 p, vec4 n, float unit, vec2 grid, float scale) {
	vec4 shape_of = cloud_shapes[k];
	vec2 off = p - clouds[k].xy;
	float radius = clouds[k].z;
	float bound = radius * shape_of.y * 1.25;
	if (dot(off, off) > bound * bound) {
		return colour;
	}
	// Into the cloud's own frame: along its long axis, squeezed by its length, bent.
	vec2 d = off / radius;
	d = vec2(d.x * cos(shape_of.x) + d.y * sin(shape_of.x), d.y * cos(shape_of.x) - d.x * sin(shape_of.x));
	d.x /= shape_of.y;
	d.y += shape_of.z * d.x * d.x;
	// Past where any noise could lift it to its edge: nothing of this cloud here.
	if (dot(d, d) > 1.4) {
		return colour;
	}
	float fall = 1.0 - dot(d, d);
	// The broad billows, and the finer ones more strongly on a ragged cloud.
	float shape = n.r * (0.85 - 0.35 * shape_of.w) + n.g * (0.3 + 0.45 * shape_of.w) - 0.05 * shape_of.w;
	float f = fall * 0.75 + shape * 0.75 - 0.35;
	// Its rate of change, for the steps' edges. A derivative is only defined where every pixel of a
	// pixel quad takes the code it is in, and the compiler may move it into a branch after it, so the
	// tests above and below leave a margin: every pixel that draws lies GAS_MARGIN of the field inside
	// the last of them, two pixels or more from any quad they split, and a pixel in the margin draws
	// nothing whatever the derivative.
	float width = fwidth(f);
	if (f < EDGE - GAS_MARGIN) {
		return colour;
	}
	vec3 outer = cloud_outer[k].rgb;
	vec3 mid_tone = cloud_mid[k].rgb;
	vec3 core = cloud_core[k].rgb;
	// Flat tones, a halftone of the next tone up in the last part of each.
	vec3 fill = outer;
	fill = mix(fill, mid_tone, dots(grid, smoothstep(EDGE + 0.04, MID, f) * 0.5));
	fill = mix(fill, mid_tone, step(MID, f));
	fill = mix(fill, core, dots(grid, smoothstep(MID + 0.04, CORE, f) * 0.5) * step(MID, f));
	fill = mix(fill, core, step(CORE, f));
	// Krackle in the core: clusters of ink dots.
	if (f > CORE - 0.02) {
		float cell = 0.45;
		vec2 kc = floor(p / cell);
		vec3 kh = hash32(kc + 211.0 + float(k) * 17.0);
		vec2 kd = p - (kc + 0.3 + 0.4 * kh.xy) * cell;
		float cluster = smoothstep(0.4, 0.75, n.a);
		float kr = cell * (0.12 + 0.3 * kh.z) * cluster;
		float krackle = 1.0 - smoothstep(kr - unit, kr + unit, length(kd));
		fill = mix(fill, ink_color.rgb, krackle * step(CORE, f) * KRACKLE_INK);
	}
	// How dense the gas is here: nothing at the edge, rising all the way in to the core, thinned and
	// thickened by the noise's broad patches.
	float span = GAS_FULL - EDGE;
	float density = clamp((f - EDGE) / span * (0.8 + 0.4 * n.b), 0.0, 1.0);
	// A pixel's worth of density, for the steps' edges.
	float step_aa = width / span;
	// Flat steps of the cloud's densest from the core out (GAS_STEPS), then a halftone of the
	// thinnest step thinning to nothing at the edge.
	float alpha = GAS_STEPS.z * dots(grid, density / GAS_STIPPLE * 0.9) * step(density, GAS_STIPPLE);
	alpha = mix(alpha, GAS_STEPS.z, smoothstep(GAS_STIPPLE - step_aa, GAS_STIPPLE + step_aa, density));
	alpha = mix(alpha, GAS_STEPS.y, smoothstep(GAS_STIPPLE + GAS_STEP - step_aa, GAS_STIPPLE + GAS_STEP + step_aa, density));
	alpha = mix(alpha, GAS_STEPS.x, smoothstep(GAS_STIPPLE + 2.0 * GAS_STEP - step_aa, GAS_STIPPLE + 2.0 * GAS_STEP + step_aa,
		density));
	alpha *= cloud_opacity[k] * step(EDGE, f);
	// Thin gas a little lighter, so a dark cloud's veil still shows its colour.
	fill = min(fill * (1.0 + GAS_LIFT * (1.0 - alpha)), vec3(1.0));
	return mix(colour, fill, alpha);
}

// The world units a pixel covers on a plane, from its point's rate of change across the screen.
float plane_unit(vec2 p) {
	return sqrt(abs(dFdx(p).x * dFdy(p).y - dFdy(p).x * dFdx(p).y));
}

void fragment() {
	float scale = VIEWPORT_SIZE.y / 720.0;
	vec2 grid = screen(FRAGCOORD.xy, VIEWPORT_SIZE.y);
	bool ortho = PROJECTION_MATRIX[3][3] > 0.5;
	vec3 dir = ortho ? -INV_VIEW_MATRIX[2].xyz : normalize(world_pos - CAMERA_POSITION_WORLD);
	dir.y = min(dir.y, -0.05);
	vec2 far_p = layer_point(world_pos, dir, FAR_DEPTH) * FAR_SCALE;
	vec2 deep_p = layer_point(world_pos, dir, DEEP_DEPTH);
	vec2 mid_p = layer_point(world_pos, dir, MID_DEPTH);
	vec2 wisp_p = layer_point(world_pos, dir, WISP_DEPTH);
	float drift_angle = 6.2832 * anim_time / DRIFT_SECONDS;
	vec2 near_p = layer_point(world_pos, dir, NEAR_DEPTH) + DRIFT * vec2(cos(drift_angle), sin(drift_angle));
	mat2 far_px = to_pixels(dFdx(far_p), dFdy(far_p));
	mat2 mid_px = to_pixels(dFdx(mid_p), dFdy(mid_p));
	mat2 near_px = to_pixels(dFdx(near_p), dFdy(near_p));
	// World units a pixel covers on the middle plane, for the ink lines and the krackle.
	float mid_unit = plane_unit(mid_p);
	float deep_unit = plane_unit(deep_p);
	float wisp_unit = plane_unit(wisp_p);

	// The far layer's noise: the river's wander and the base tone's broad shading.
	// Turned by the seed, so the far patches' shapes differ from sky to sky.
	float far_turn = 6.2832 * offset.x;
	vec2 far_q = mat2(vec2(cos(far_turn), sin(far_turn)), vec2(-sin(far_turn), cos(far_turn))) * far_p;
	vec4 far_noise = texture(noise, far_q * 0.012 + offset);
	// Each cloud plane's noise, one read: the billows (r), finer billows (g), the krackle's
	// gathering and the bright krackle's (a).
	vec4 deep_noise = texture(noise, deep_p * 0.022 + offset * 1.3 + vec2(0.53, 0.19));
	vec4 mid_noise = texture(noise, mid_p * 0.03 + offset * 1.7);
	vec4 wisp_noise = wisp_first < cloud_count ? texture(noise, wisp_p * 0.045 + offset * 2.3 + vec2(0.37, 0.61)) : vec4(0.0);

	// --- The base: SPACE, with broad patches of the deep tone on the far plane, a halftone at their
	// edges.
	vec3 colour = space.rgb;
	float deep = far_noise.b;
	colour = mix(colour, space_deep.rgb, dots(grid, smoothstep(0.5, 0.64, deep) * 0.5));
	colour = mix(colour, space_deep.rgb, step(0.64, deep));

	// --- The star river: lifted tone across the far plane, brighter knots along it.
	float in_river = 0.0;
	if (river.w > 0.0) {
		vec2 across = vec2(-sin(river.z), cos(river.z));
		float off_line = dot(far_p - river.xy, across) + (far_noise.r - 0.5) * river.w * 1.2;
		float r = 1.0 - abs(off_line) / river.w;
		in_river = clamp(r, 0.0, 1.0);
		float lift = RIVER_LIFT;
		colour = mix(colour, space_lift.rgb, step(0.35, r) * lift);
		colour = mix(colour, space_lift.rgb, dots(grid, smoothstep(0.0, 0.35, r) * 0.45) * step(r, 0.35) * lift);
		vec3 bright = mix(space_lift.rgb, star_cool.rgb, 0.18);
		float knots = r + (far_noise.g - 0.5) * 0.5 + (far_noise.a - 0.5) * 0.3;
		colour = mix(colour, bright, dots(grid, smoothstep(0.5, 0.72, knots) * 0.6) * step(knots, 0.72) * lift);
		colour = mix(colour, bright, step(0.72, knots) * lift);
	}

	// --- Far features: the pictures of the galaxies, the ringed world and the comet, each drawn
	// upright on the screen round its middle's point on the far plane projected, at the far plane's
	// scale there, sampled with gradients worked out (a pixel's step, no derivative under the branch),
	// muted by distance. No star of any plane, nor the bright krackle, draws over one
	// (behind_feature); clouds may pass over them, but for a plain one (feature_plain: the comet),
	// which is laid over the clouds again below (plain_colour, plain_cover).
	float behind_feature = 0.0;
	vec3 plain_colour = vec3(0.0);
	float plain_cover = 0.0;
	{
		for (int k = 0; k < 4; k++) {
			vec4 on_screen = feature_px[k];
			if (on_screen.z <= 0.0 || features_alpha <= 0.0) {
				continue;
			}
			vec4 cell = feature_cells[k];
			float tall = feature_tall[k];
			// Past the circle round its picture: nothing of it here (its turn is worked out only inside).
			vec2 from_middle = FRAGCOORD.xy - on_screen.xy;
			if (dot(from_middle, from_middle) > on_screen.z * on_screen.z * (1.0 + tall * tall)) {
				continue;
			}
			mat2 unturn = mat2(vec2(cos(on_screen.w), -sin(on_screen.w)), vec2(sin(on_screen.w), cos(on_screen.w)));
			// Pixels to the picture's shares (FRAGCOORD's y runs down the screen, as the picture's rows do).
			vec2 per_px = vec2(0.5, 0.5 / tall) / on_screen.z;
			vec2 at = (unturn * from_middle) * per_px + 0.5;
			// A comet heading left: mirrored, not turned over.
			if (feature_plain[k] > 0.0 && cos(on_screen.w) < 0.0) {
				at.y = 1.0 - at.y;
			}
			vec2 grad_x = (unturn * vec2(1.0, 0.0)) * per_px * cell.zw;
			vec2 grad_y = (unturn * vec2(0.0, 1.0)) * per_px * cell.zw;
			if (at.x > 0.0 && at.x < 1.0 && at.y > 0.0 && at.y < 1.0) {
				vec4 picture = textureGrad(features_sheet, cell.xy + at * cell.zw, grad_x, grad_y);
				// The brightest parts (a core, a comet's head) muted less, so they still glow; a feature's
				// haze (a far world's) greys it further, cools it and pulls it further towards the sky.
				float haze = feature_haze[k];
				float light = dot(picture.rgb, vec3(0.299, 0.587, 0.114));
				float mute = 1.0 - feature_plain[k];
				vec3 muted = mix(picture.rgb, vec3(light), (FEATURE_GREY + haze) * mute);
				muted = mix(muted, muted * HAZE_COOL, haze * 2.0);
				muted = mix(muted, space.rgb, (FEATURE_MUTE + haze) * mute * (1.0 - 0.5 * smoothstep(0.6, 0.95, light)));
				colour = mix(colour, muted, picture.a * features_alpha);
				if (feature_plain[k] > 0.0) {
					plain_colour = muted;
					plain_cover = picture.a * features_alpha * feature_plain[k];
				}
				behind_feature = max(behind_feature, picture.a * features_alpha);
			}
		}
	}

	// --- Far stars: a fine dust, much denser in the river, and a sparser grid of brighter ones.
	float far_share = (0.07 + 0.75 * in_river) * (0.6 + 0.8 * far_noise.g);
	vec3 s1 = star(far_p, far_px, 0.42, far_share, vec2(0.55, 0.85), 0.0, vec2(0.0), 13.0 + offset.x * 97.0, scale);
	vec3 s2 = star(far_p, far_px, 1.3, 0.35, vec2(0.7, 1.3), 0.0, vec2(0.0), 29.0 + offset.y * 89.0, scale);
	float far_light = max(s1.x * 0.6, s2.x * 0.8) * (1.0 - behind_feature);
	colour = mix(colour, mix(star_cool.rgb, star_warm.rgb, step(0.75, s2.y)), far_light);
	// Smudge galaxies: little tilted ellipses, a brighter core in each.
	{
		vec2 gc = floor(far_p / 3.0);
		vec3 gh = hash32(gc + 401.0 + offset * 37.0);
		if (gh.x < SMUDGES) {
			vec3 gg = hash32(gc + 433.0);
			vec2 gd = far_px * (far_p - (gc + 0.25 + 0.5 * gh.yz) * 3.0) / scale;
			float ga = 6.2832 * gg.x;
			gd = mat2(vec2(cos(ga), sin(ga)), vec2(-sin(ga), cos(ga))) * gd;
			float size = mix(2.5, 5.5, gg.y);
			float e = length(gd / vec2(size, size * mix(0.3, 0.6, gg.z)));
			vec3 tone = mix(mix(space_lift.rgb, star_warm.rgb, 0.2), mix(space_lift.rgb, star_cool.rgb, 0.2), step(0.5, gg.z));
			float open_sky = 1.0 - behind_feature;
			colour = mix(colour, tone, clamp((1.0 - e) * size * 0.5 + 0.5, 0.0, 1.0) * open_sky);
			colour = mix(colour, star_warm.rgb * 0.7, clamp(1.1 - length(gd), 0.0, 1.0) * open_sky);
		}
	}

	// --- The deep and the middle clouds, each painted over the last.
	// A constant bound, as the arrays hold six; the uniforms end the loops early.
	for (int k = 0; k < 6; k++) {
		if (k >= wisp_first) {
			break;
		}
		bool deep = clouds[k].w < 0.5;
		colour = cloud(k, colour, deep ? deep_p : mid_p, deep ? deep_noise : mid_noise, deep ? deep_unit : mid_unit,
			grid, scale);
	}

	// --- Bright krackle: clusters of flat round dots of the lifted tone, some large, on the middle
	// plane where the noise gathers them.
	float cluster = smoothstep(0.72 - 0.12 * CLUSTERS, 0.9, mid_noise.a) * step(MID_CLEAR_K, length(mid_p - clear.zw));
	if (cluster > 0.0) {
		float cell = 0.55;
		vec2 kc = floor(mid_p / cell);
		vec3 kh = hash32(kc + 307.0 + offset * 53.0);
		float kr = cell * (0.08 + 0.32 * kh.z * kh.z) * cluster;
		float krackle = clamp((kr - length(mid_p - (kc + 0.3 + 0.4 * kh.xy) * cell)) / mid_unit + 0.5, 0.0, 1.0);
		colour = mix(colour, mix(space_lift.rgb, star_cool.rgb, 0.25 + 0.2 * kh.x), krackle * step(kh.x, 0.75) * (1.0 - behind_feature));
	}

	// --- Mid stars: a few sizes, two tints, some sparkles.
	vec3 m = star(mid_p, mid_px, 1.1, 0.42, vec2(0.7, 1.6), 0.08, vec2(4.0, 7.0), 47.0 + offset.x * 61.0, scale);
	colour = mix(colour, mix(star_cool.rgb, star_warm.rgb, step(0.7, m.y)) * 0.9, m.x * (1.0 - behind_feature));

	// --- The wisps, nearer than the middle stars.
	for (int k = 0; k < 6; k++) {
		if (k >= cloud_count) {
			break;
		}
		if (k < wisp_first) {
			continue;
		}
		colour = cloud(k, colour, wisp_p, wisp_noise, wisp_unit, grid, scale);
	}

	// --- The comet once more, over the clouds.
	colour = mix(colour, plain_colour, plain_cover);

	// --- Near: a few big sparkles with a flat halo.
	vec2 nc = floor(near_p / 4.5);
	vec3 nh = hash32(nc + 5.0 + offset * 41.0);
	if (nh.x < 0.4 && length((nc + 0.5) * 4.5 - clear.xy) > NEAR_CLEAR) {
		vec3 ng = hash32(nc + 83.0);
		vec2 centre = (nc + 0.3 + 0.4 * nh.yz) * 4.5;
		vec2 to = near_px * (near_p - centre) / scale;
		float twinkle = 0.8 + 0.2 * sin(anim_time * (0.5 + ng.x) + 6.2832 * ng.y);
		float arm = mix(9.0, 17.0, ng.z) * twinkle;
		float halo_r = arm * 0.55;
		vec3 tint = mix(star_cool.rgb, star_warm.rgb, step(0.65, ng.x));
		float halo = clamp(halo_r + 0.5 - length(to), 0.0, 1.0);
		float open_sky = 1.0 - behind_feature;
		colour = mix(colour, mix(colour, tint, 0.22), halo * open_sky);
		colour = mix(colour, tint * 0.95, sparkle(to, arm, ng.y > 0.5, 1.8) * open_sky);
	}

	ALBEDO = colour;
}
