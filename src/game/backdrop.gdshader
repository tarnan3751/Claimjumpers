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
//   stars thickest in the river, small smudge galaxies, and the far features: spiral galaxies and a
//   ringed world, lit, with its ring before and behind it.
// - DEEP and MID: up to six nebula clouds over the two planes and the wisps' (one or two large,
//   dark ones deep; large, small or long ones in the middle, stretched, bent and ragged), each
//   gas painted over the last in three flat tones, a halftone of the next tone up at each step,
//   Kirby krackle (ink dots in clusters) in their cores, the gas thinning from each cloud's own
//   density to nothing at its edge through a halftone; on the middle plane clusters of
//   bright krackle dots, a comet, and stars of a few sizes and two tints, some twinkling, some four-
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
// Up to two spiral galaxies on the far plane: middle (x, z), radius (0 for none), turn.
uniform vec4 galaxies[2];
// A ringed world on the far plane: middle (x, z), radius (0 for none), its ring's tilt (its height
// on the screen against its width); its lit and its shadow side's tones.
uniform vec4 world = vec4(0.0);
uniform vec4 world_lit : source_color = vec4(0.5, 0.45, 0.4, 1.0);
uniform vec4 world_shade : source_color = vec4(0.25, 0.2, 0.3, 1.0);
// A comet on the middle plane: head (x, z), angle of its tail, length (0 for none).
uniform vec4 comet = vec4(0.0);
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
// The comet's head's radius (middle-plane units) and how far its dust fan bends aside over its
// length.
const float COMET_HEAD = 0.26;
const float COMET_BEND = 0.12;
// The comet's tail's three flat steps: where each begins (a share of the way from its edge to its
// head and middle line) and how much of the sky it lifts to its tone.
const float COMET_STEPS[3] = float[3](0.1, 0.28, 0.52);
const float COMET_ALPHA[3] = float[3](0.35, 0.45, 0.6);
// The spiral galaxies: how far their discs are squeezed by the slant they are seen at, and how
// tightly their arms wind.
const float GALAXY_TILT = 0.6;
const float GALAXY_WIND = 2.8;
// The ringed world's ring, in the planet's radii: its inner and outer edge, the gap between its two
// bands (half width, middle), and how much of what is behind it it hides.
const float WORLD_RING_IN = 1.32;
const float WORLD_RING_OUT = 2.05;
const vec2 WORLD_GAP = vec2(0.035, 1.66);
const float WORLD_RING_ALPHA = 0.9;
// The near layer's drift: its circle's radius (units) and its period (seconds, dividing the hour).
const float DRIFT = 0.6;
const float DRIFT_SECONDS = 600.0;
// No big near star within this many units of the near plane's clear middle (clear.xy).
const float NEAR_CLEAR = 3.6;
// No bright krackle within this many units of the middle plane's clear middle (clear.zw).
const float MID_CLEAR_K = 7.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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

// A spiral galaxy `g` painted over `colour` at `p` (far plane), `aa` its radius's share a pixel
// covers: a disc seen at a slant, a halo in two flat steps, two arms winding out of a bright core,
// each a band of the arm tone in two flat steps (paler past 0.62 of the radius) with a brighter crest
// along its inner part and a thin dark lane inking its sides, the core a warm bulge stepping in to a
// pale heart. Every edge measured as a distance and antialiased over about a pixel, so the arms hold
// at the few dozen pixels it is drawn across.
vec3 galaxy(vec3 colour, vec2 p, vec4 g, float aa) {
	vec2 d = p - g.xy;
	if (g.z <= 0.0 || dot(d, d) > g.z * g.z * 1.3) {
		return colour;
	}
	float c = cos(g.w);
	float s = sin(g.w);
	d = mat2(vec2(c, s), vec2(-s, c)) * d / g.z;
	d.y /= GALAXY_TILT;
	float r = length(d);
	// The distance to the nearer arm's crest: the arms are the curves 2 angle - WIND ln r = 2 pi k.
	float turn = (2.0 * atan(d.y, d.x) - GALAXY_WIND * log(max(r, 0.04))) / 6.2832;
	float off = abs(fract(turn) - 0.5) * 2.0;
	off = (1.0 - off) * 0.5;
	float to_crest = off * 6.2832 / GALAXY_WIND * r;
	// An edge's softness in the disc's own units, about a pixel across where the tilt squeezes it.
	float soft = 0.6 * aa / GALAXY_TILT;
	vec3 halo_tone = mix(colour, space_lift.rgb, 0.4);
	vec3 inner_halo = mix(colour, space_lift.rgb, 0.65);
	vec3 arm_tone = mix(space_lift.rgb, star_cool.rgb, 0.45);
	vec3 outer_arm = mix(space_lift.rgb, star_cool.rgb, 0.25);
	vec3 crest_tone = mix(space_lift.rgb, star_cool.rgb, 0.75);
	vec3 bulge_tone = mix(space_lift.rgb, star_warm.rgb, 0.55);
	vec3 heart_tone = mix(star_warm.rgb, star_cool.rgb, 0.3);
	// The halo: two flat steps of the lifted tone.
	colour = mix(colour, halo_tone, 1.0 - smoothstep(0.92 - soft, 0.92 + soft, r));
	colour = mix(colour, inner_halo, 1.0 - smoothstep(0.55 - soft, 0.55 + soft, r));
	// The arms: wider outward, in two flat steps of the arm tone (the outer one paler), ending at
	// the halo's rim, a brighter crest along the inner part.
	float half_width = 0.07 + 0.11 * r;
	float arm = 1.0 - smoothstep(half_width - soft, half_width + soft, to_crest);
	arm *= smoothstep(0.1 - soft, 0.1 + soft, r) * (1.0 - smoothstep(0.95 - soft, 0.95 + soft, r));
	float inner_part = 1.0 - smoothstep(0.62 - soft, 0.62 + soft, r);
	// A thin dark lane along each side of an arm, inking it, where it is solid.
	float lane = (1.0 - smoothstep(soft * 0.6, soft * 1.6, abs(to_crest - half_width - soft))) * inner_part;
	colour = mix(colour, mix(space_deep.rgb, ink_color.rgb, 0.5), lane * 0.7 * step(0.26, r));
	colour = mix(colour, mix(outer_arm, arm_tone, inner_part), arm);
	float crest_width = half_width * 0.4;
	float crest = 1.0 - smoothstep(crest_width - soft, crest_width + soft, to_crest);
	colour = mix(colour, crest_tone, crest * (1.0 - smoothstep(0.55 - soft, 0.55 + soft, r)));
	// The core: the bulge, then the heart.
	colour = mix(colour, bulge_tone, 1.0 - smoothstep(0.24 - soft, 0.24 + soft, r));
	colour = mix(colour, mix(bulge_tone, heart_tone, 0.55), 1.0 - smoothstep(0.15 - soft, 0.15 + soft, r));
	return mix(colour, heart_tone, 1.0 - smoothstep(0.07 - soft, 0.07 + soft, r));
}

// A ringed world `w` painted over `colour` at `p` (far plane), `aa` its radius's share a pixel covers,
// its tones `lit` and `shade`; `cover` gets how much of what is behind it hides (the far stars do not
// show through it). A comic planet in the distance, muted towards the sky: lit from the upper left,
// its shadow side a darker tone behind a clean terminator with a halftone along it, a paler band at
// its lit limb, a thin ink line round it, the ring's shadow across it; a ring of two bands with a gap,
// its far half passing behind the planet and its near half in front, the planet's shadow across it
// on the side away from the light.
vec3 ringed_world(vec3 colour, vec2 p, vec4 w, vec3 lit, vec3 shade, vec2 grid, float aa, inout float cover) {
	vec2 d = (p - w.xy) / w.z;
	if (w.z <= 0.0 || abs(d.x) > WORLD_RING_OUT + 0.1 || abs(d.y) > 1.1) {
		return colour;
	}
	// From the upper left and well to the side, so the planet's shadow falls across the ring beside
	// it rather than all behind it.
	vec3 light = normalize(vec3(-0.8, -0.3, 0.45));
	float tilt = w.w;
	float lean = sqrt(1.0 - tilt * tilt);
	// The ring: in its own plane a point d is (d.x, d.y / tilt) from the middle, at depth
	// d.y / tilt * lean towards the camera (its lower half the near one).
	float rho = length(vec2(d.x, d.y / tilt));
	// Half a pixel's worth of rho here: its rate of change across the screen, steeper across the
	// ring's squeezed height than along its width.
	float ring_soft = 0.5 * aa * length(vec2(d.x, d.y / (tilt * tilt))) / max(rho, 0.01);
	float band = smoothstep(WORLD_RING_IN - ring_soft, WORLD_RING_IN + ring_soft, rho)
		* (1.0 - smoothstep(WORLD_RING_OUT - ring_soft, WORLD_RING_OUT + ring_soft, rho));
	band *= smoothstep(WORLD_GAP.x - ring_soft, WORLD_GAP.x + ring_soft, abs(rho - WORLD_GAP.y));
	vec3 q = vec3(d.x, d.y, d.y / tilt * lean);
	float t = -dot(q, light);
	vec3 nearest = q + t * light;
	// Only a point whose ray to the light passes the planet (the nearest approach ahead of it, t > 0)
	// can lie in its shadow.
	float shadowed = t < 0.0 ? 0.0 : 1.0 - smoothstep(0.96, 1.04, dot(nearest, nearest));
	// Its inner band paler than its outer, the planet's shadow across it.
	vec3 ring_tone = mix(lit, star_warm.rgb, 0.2);
	ring_tone = mix(ring_tone, lit, smoothstep(WORLD_GAP.y - 0.01, WORLD_GAP.y + 0.01, rho));
	ring_tone = mix(ring_tone, mix(shade, space_deep.rgb, 0.3), shadowed);
	float r = length(d);
	float disc = 1.0 - smoothstep(1.0 - aa, 1.0 + aa, r);
	// The far half of the ring, then the planet over it, then the near half over the planet.
	colour = mix(colour, ring_tone, band * WORLD_RING_ALPHA * step(d.y, 0.0));
	if (r < 1.0 + aa) {
		vec3 n = vec3(d, sqrt(max(1.0 - r * r, 0.0)));
		float facing = dot(n, light);
		// The ring's shadow on the planet: where the ray from it to the light crosses the ring.
		vec3 plane = vec3(0.0, -lean, tilt);
		float along = -dot(plane, n) / dot(plane, light);
		vec3 hit = n + along * light;
		float h = length(vec2(hit.x, hit.y / tilt));
		float in_ring = along > 0.0 && h > WORLD_RING_IN && h < WORLD_RING_OUT && abs(h - WORLD_GAP.y) > WORLD_GAP.x ? 1.0 : 0.0;
		float lit_side = smoothstep(-0.03, 0.03, facing) * (1.0 - in_ring * 0.8);
		vec3 body = mix(shade, lit, lit_side);
		// A halftone of the lit tone in the shadow along the terminator, and a paler limb band.
		body = mix(body, lit, dots(grid, smoothstep(-0.3, -0.02, facing) * 0.45) * step(facing, 0.0));
		body = mix(body, mix(lit, star_warm.rgb, 0.3), smoothstep(0.78, 0.8, facing) * (1.0 - in_ring));
		// The ink line round its edge.
		float line = smoothstep(1.0 - 2.6 * aa, 1.0 - 1.2 * aa, r);
		body = mix(body, mix(ink_color.rgb, space_deep.rgb, 0.25), line);
		colour = mix(colour, body, disc);
	}
	colour = mix(colour, ring_tone, band * WORLD_RING_ALPHA * step(0.0, d.y));
	cover = max(disc, band * WORLD_RING_ALPHA);
	return colour;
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

	// --- Far features: galaxies and a ringed world. No star of any plane, nor the bright krackle,
	// draws over the world (behind_world): stars lie behind every world; clouds may pass over it.
	float far_aa = 1.0 / length(far_px[0]);
	for (int k = 0; k < 2; k++) {
		colour = galaxy(colour, far_p, galaxies[k], far_aa / max(galaxies[k].z, 0.01));
	}
	float behind_world = 0.0;
	colour = ringed_world(colour, far_p, world, world_lit.rgb, world_shade.rgb, grid, far_aa / max(world.z, 0.01), behind_world);

	// --- Far stars: a fine dust, much denser in the river, and a sparser grid of brighter ones.
	float far_share = (0.07 + 0.75 * in_river) * (0.6 + 0.8 * far_noise.g);
	vec3 s1 = star(far_p, far_px, 0.42, far_share, vec2(0.55, 0.85), 0.0, vec2(0.0), 13.0 + offset.x * 97.0, scale);
	vec3 s2 = star(far_p, far_px, 1.3, 0.35, vec2(0.7, 1.3), 0.0, vec2(0.0), 29.0 + offset.y * 89.0, scale);
	float far_light = max(s1.x * 0.6, s2.x * 0.8) * (1.0 - behind_world);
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
			float open_sky = 1.0 - behind_world;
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

	// --- The comet, small and crisp: a bright blue-white head with a small sparkle; a narrow fan of
	// dust behind it, bending a little aside as it trails, tapering in three flat steps of a cool,
	// pale tone with antialiased edges; down its middle a sharp, straight ion streak. No halftone: the
	// sky's is too coarse for a feature this small.
	if (comet.w > 0.0) {
		vec2 d = mid_p - comet.xy;
		vec2 along = vec2(cos(comet.z), sin(comet.z));
		float u = dot(d, along);
		float v = dot(d, vec2(-along.y, along.x));
		float t = clamp(u / comet.w, 0.0, 1.0);
		// The fan: `left` falls from the head down its length and from its middle line to its
		// sides, so each step (where `left` passes COMET_STEPS) is a shape tapering to a point
		// inside the last.
		float bent = v - COMET_BEND * comet.w * t * t;
		float fan_width = COMET_HEAD * 0.75 + comet.w * 0.11 * sqrt(t);
		float left = pow(1.0 - t, 1.4) * (1.0 - abs(bent) / fan_width);
		// Half a pixel's worth of `left`, so every step's edge is a pixel soft down the fan's length
		// as across it: its rate of change worked out (a derivative here, used only inside the box
		// below, would be undefined on the quads the box's edge splits) times the plane's units a
		// pixel.
		vec2 left_rate = vec2(1.4 * pow(1.0 - t, 0.4) / comet.w * abs(1.0 - abs(bent) / fan_width),
			pow(1.0 - t, 1.4) / fan_width);
		float left_aa = 0.5 * mid_unit * length(left_rate);
		if (u > -COMET_HEAD * 4.0 && u < comet.w && abs(v) < comet.w * 0.3) {
			float behind = step(0.0, u);
			vec3 tail_tone = mix(space_lift.rgb, star_cool.rgb, 0.55);
			for (int k = 0; k < 3; k++) {
				float edge = COMET_STEPS[k];
				float inside = smoothstep(edge - left_aa, edge + left_aa, left) * behind;
				colour = mix(colour, tail_tone, inside * COMET_ALPHA[k]);
			}
			// The ion streak: straight, sharp, tapering to a point at two thirds of the length.
			float ion_width = COMET_HEAD * 0.3 * (1.0 - t / 0.66);
			float ion = clamp((ion_width - abs(v)) / mid_unit + 0.5, 0.0, 1.0) * behind * step(t, 0.66);
			colour = mix(colour, mix(star_cool.rgb, vec3(1.0), 0.15), ion * 0.9);
			// The head: a bright core, a small sparkle on it, one thin coma ring of light round it.
			float r = length(d);
			colour = mix(colour, mix(colour, star_cool.rgb, 0.35), clamp((COMET_HEAD * 1.35 - r) / mid_unit + 0.5, 0.0, 1.0));
			vec2 to = mid_px * d / scale;
			float head = sparkle(to, 6.0, false, COMET_HEAD / (mid_unit / scale) * 0.6);
			colour = mix(colour, mix(star_cool.rgb, vec3(1.0), 0.2), head);
		}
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
		colour = mix(colour, mix(space_lift.rgb, star_cool.rgb, 0.25 + 0.2 * kh.x), krackle * step(kh.x, 0.75) * (1.0 - behind_world));
	}

	// --- Mid stars: a few sizes, two tints, some sparkles.
	vec3 m = star(mid_p, mid_px, 1.1, 0.42, vec2(0.7, 1.6), 0.08, vec2(4.0, 7.0), 47.0 + offset.x * 61.0, scale);
	colour = mix(colour, mix(star_cool.rgb, star_warm.rgb, step(0.7, m.y)) * 0.9, m.x * (1.0 - behind_world));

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
		float open_sky = 1.0 - behind_world;
		colour = mix(colour, mix(colour, tint, 0.22), halo * open_sky);
		colour = mix(colour, tint * 0.95, sparkle(to, arm, ng.y > 0.5, 1.8) * open_sky);
	}

	ALBEDO = colour;
}
