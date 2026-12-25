shader_type canvas_item;
render_mode blend_disabled;

// A gas giant's lower cloud layer, drawn once (CloudSea; docs/reference/art-style.md, **Liquids**):
// Drawn Wind's lower layer, of the mock-up the maintainer chose from, by the mock-up's own lines: the
// broad patches its lumps stand in, the lumps and the small lumps on them, and the swell the whole
// layer rises and falls by. It is one sheet with no holes, and it only slides with the wind, so its
// shape and its shading are worked out here, when the planet is built, over a square of ground SPAN
// a side that repeats, and the game then only looks them up.
// What differs from the mock-up is what a repeat needs: the lumps' and the noises' grids are counted
// in whole cells across SPAN (38 and 85 cells of lumps where the mock-up's 3.4 and 1.5 units make
// 37.6 and 85.3; 8 cells of patches and 5 of swell where its noises make 7.7 and 4.5), they wrap at
// its edge, they lie by the screen and not by the wind, and the planet's seed tells one planet's
// sheet from another's. What the maintainer asked for over the mock-up's layer is told at sheet().
// The ground here is the camera's: x across the screen, y into the picture. Out: each point's top
// (a coarse part, eighths, in red and the rest in green, so a half-float picture holds it finely and
// a smooth lookup of it still adds up), how squarely the surface there faces the sun (blue) and its
// crease (alpha), both found as the mock-up found them: the facing from six looks round the place,
// the crease from a look ahead.

#include "cloud_maths.gdshaderinc"

uniform int seed = 0;
// Towards the sun (x across the screen, y into it, z up).
uniform vec3 SUN = vec3(-0.3833, 0.6633, 0.643);
// The larger forms: the broad billows' and the middling ones' heights (a share of their cells).
uniform float billow_height = 0.36;
uniform float middle_height = 0.6;
// The two larger sizes of lump: their heights as a share of their cells.
uniform float great_height = 0.42;
uniform float big_height = 0.6;
// The mock-up's two sizes of lump, toned down after the layer read as too granular: the chance a
// cell holds a middling lump (where they are thin and where thick; the mock-up's 0.8 everywhere), its
// height (the mock-up's 0.8) and the small lumps' on it (the mock-up's 0.5).
uniform float lump_thin = 0.33;
uniform float lump_thick = 0.78;
uniform float lump_height = 0.7;
uniform float small_height = 0.3;
// The least the lumps stand, from place to place (a share of their full height); the troughs' width
// (in their noise's terms) and depth; the dips' depth; and how deep a cut is painted as dark from.
uniform float rough_least = 0.45;
uniform float trough_width = 0.15;
uniform float trough_depth = 3.2;
uniform float dip_depth = 2.0;
uniform float deep_from = 2.4;

// The repeat, and each grid's cells across it: the patches', the swell's, the mock-up's two sizes
// of lump, the two larger sizes, the broad billows and the middling ones.
const float SPAN = 128.0;
const int MASS_CELLS = 8;
const int LIFT_CELLS = 5;
const int LUMP_CELLS = 38;
const int SMALL_CELLS = 85;
const int GREAT_CELLS = 12;
const int BIG_CELLS = 20;
const int BILLOW_CELLS = 9;
const int MIDDLE_CELLS = 21;
// The top stays under CEILING (the top clouds hang above it) and over DEEPEST.
const float CEILING = -10.6;
const float DEEPEST = -26.0;
const float LOW = -17.5;     // the lower layer's level (the mock-up's -16, lowered to make room for the larger lumps)
const float SWELL = 3.5;     // how far the lower layer rises and falls either way

int wrapped(int i, int n) { return ((i % n) + n) % n; }

// hash21 of a grid's cell, wrapped at `cells` and told apart by `salt`.
float cell_hash(ivec2 c, int cells, uint salt) {
	return float(pcg(uint(wrapped(c.x, cells)) + pcg(uint(wrapped(c.y, cells)) + salt))) * (1.0 / 4294967296.0);
}

// vnoise, repeating every `cells` cells.
float pnoise(vec2 p, int cells, uint salt) {
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	ivec2 c = ivec2(i);
	return mix(mix(cell_hash(c, cells, salt), cell_hash(c + ivec2(1, 0), cells, salt), u.x),
		mix(cell_hash(c + ivec2(0, 1), cells, salt), cell_hash(c + ivec2(1, 1), cells, salt), u.x), u.y);
}

// domes, repeating every `cells` cells.
float pdomes(vec2 p, float fill, int cells, uint salt) {
	vec2 i = floor(p), f = fract(p);
	ivec2 ci = ivec2(i);
	float h = 0.0;
	for (int y = -1; y <= 1; y++) {
		float gy = float(y);
		float dy = max(max(gy + 0.15 - f.y, f.y - gy - 0.85), 0.0);
		if (dy >= 0.851) continue;
		int row = wrapped(ci.y + y, cells);
		uint r71 = pcg(uint(row + 71) + salt), r13 = pcg(uint(row + 13) + salt), r0 = pcg(uint(row) + salt);
		for (int x = -1; x <= 1; x++) {
			float gx = float(x);
			float dx = max(max(gx + 0.15 - f.x, f.x - gx - 0.85), 0.0);
			if (dx * dx + dy * dy >= 0.7242) continue;
			int col = wrapped(ci.x + x, cells);
			if (hrow(col + 71, r71) > fill) continue;
			float r = mix(0.4, 0.85, hrow(col + 13, r13));
			uint a = pcg(uint(col) + r0);
			vec2 o = vec2(gx, gy) + 0.15 + 0.7 * vec2(float(a), float(pcg(a))) * (1.0 / 4294967296.0) - f;
			float hh = r * r - dot(o, o);
			if (hh > 0.0) { h = max(h, sqrt(hh)); }
		}
	}
	return h;
}

// domes, repeating every `cells` cells, with the chance a cell holds a lump running from `thin` to
// `thick` from place to place (a smooth noise of `places` cells across the repeat), so the lumps
// crowd in some places and stand apart or fail in others; a lump's radius runs from `least` of a
// cell to the mock-up's 0.85.
float pdomes_uneven(vec2 p, float thin, float thick, float least, int cells, int places, uint salt) {
	vec2 i = floor(p), f = fract(p);
	ivec2 ci = ivec2(i);
	float h = 0.0;
	for (int y = -1; y <= 1; y++) {
		float gy = float(y);
		float dy = max(max(gy + 0.15 - f.y, f.y - gy - 0.85), 0.0);
		if (dy >= 0.851) continue;
		int row = wrapped(ci.y + y, cells);
		uint r71 = pcg(uint(row + 71) + salt), r13 = pcg(uint(row + 13) + salt), r0 = pcg(uint(row) + salt);
		for (int x = -1; x <= 1; x++) {
			float gx = float(x);
			float dx = max(max(gx + 0.15 - f.x, f.x - gx - 0.85), 0.0);
			if (dx * dx + dy * dy >= 0.7242) continue;
			int col = wrapped(ci.x + x, cells);
			vec2 middle = (vec2(float(col), float(row)) + 0.5) / float(cells) * float(places);
			float fill = mix(thin, thick, smoothstep(0.3, 0.7, pnoise(middle, places, salt + 77u)));
			if (hrow(col + 71, r71) > fill) continue;
			float r = mix(least, 0.85, hrow(col + 13, r13));
			uint a = pcg(uint(col) + r0);
			vec2 o = vec2(gx, gy) + 0.15 + 0.7 * vec2(float(a), float(pcg(a))) * (1.0 / 4294967296.0) - f;
			float hh = r * r - dot(o, o);
			if (hh > 0.0) { h = max(h, sqrt(hh)); }
		}
	}
	return h;
}

// The lower layer at g: its top and how deep it is cut there (x, y).
// Drawn Wind's lower layer (its patches of lumps, its lumps and the small lumps on them, its swell)
// is all here as the mock-up had it, and with it what the maintainer asked for after seeing it alone,
// which read as popcorn, every part alike: larger forms (broad billows and middling ones the lumps
// ride on, thick in some places and missing in others), an uneven hand (lumps of four sizes, each
// thick in its own places, each lump's own size varying; they stand tall in some places and barely
// show in others), and valleys and dips (winding troughs along a noise's middle line, and broad
// hollows), in which the lumps die down.
vec2 sheet(vec2 g) {
	uint salt = pcg(uint(seed) * 2654435761u + 17u);
	float m = pnoise(g * float(MASS_CELLS) / SPAN, MASS_CELLS, salt);
	float on = smoothstep(0.42, 0.56, m);
	float lift = SWELL * 2.0 * (pnoise(g * float(LIFT_CELLS) / SPAN, LIFT_CELLS, salt + 1u) - 0.5);
	// The larger forms.
	float broad = SPAN / float(BILLOW_CELLS);
	float middling = SPAN / float(MIDDLE_CELLS);
	// (A lump's height squared: a mound with easy shoulders, where the lump itself would stand as a
	// slab with sheer sides at this size.)
	float billow = pdomes_uneven(g / broad, 0.1, 0.9, 0.4, BILLOW_CELLS, 3, salt + 4u);
	billow = billow * billow * broad * billow_height;
	float middle = pdomes_uneven(g / middling, 0.15, 0.85, 0.4, MIDDLE_CELLS, 4, salt + 5u);
	middle = middle * middle * middling * middle_height;
	float mass = smax(billow, middle, 0.8);
	// The lumps. The mock-up's two sizes are here, each lump's own size now running further down
	// (so neighbours differ more), and over them two larger sizes, the great ones few: every size
	// has its own places where it is thick and where it fails, so the sizes mix differently from
	// place to place. The larger a lump, the more it is a form the smaller ride on.
	float great = SPAN / float(GREAT_CELLS);
	float big = SPAN / float(BIG_CELLS);
	float lump = SPAN / float(LUMP_CELLS);
	float little = SPAN / float(SMALL_CELLS);
	float greats = pdomes_uneven(g / great, 0.15, 0.8, 0.45, GREAT_CELLS, 3, salt + 10u) * great * great_height;
	float bigs = pdomes_uneven(g / big, 0.3, 0.9, 0.3, BIG_CELLS, 5, salt + 11u) * big * big_height;
	float forms = smax(greats, bigs, 0.7);
	float bumpy = max(max(on, 0.48), 0.9 * smoothstep(0.4, 1.6, mass + forms));
	float lumps = bumpy > 0.0 ? pdomes_uneven(g / lump, lump_thin, lump_thick, 0.28, LUMP_CELLS, 6, salt + 2u) * lump : 0.0;
	float small = lumps > 0.2 ? pdomes(g / little, 0.75, SMALL_CELLS, salt + 3u) * little : 0.0;
	float rough = mix(rough_least, 1.0, smoothstep(0.3, 0.7, pnoise(g * 6.0 / SPAN, 6, salt + 6u)));
	// The valleys and the dips.
	float trough = 1.0 - smoothstep(0.0, trough_width, abs(pnoise(g * 5.0 / SPAN, 5, salt + 7u) - 0.5));
	trough *= trough;
	float dip = smoothstep(0.6, 0.9, pnoise(g * 4.0 / SPAN, 4, salt + 8u));
	float cut_by = trough * trough_depth + dip * dip_depth;
	float calm = 1.0 - 0.85 * max(trough, dip);
	float top = LOW + lift - 2.4 + mass * (1.0 - 0.7 * trough) + forms * (1.0 - 0.6 * max(trough, dip))
		+ sqrt(bumpy) * rough * calm * (lumps * lump_height + small * small_height * smoothstep(0.2, 1.0, lumps)) + on * 0.6 - cut_by;
	// Never up among the top clouds, never down to the deep.
	top = CEILING - log(1.0 + exp(0.9 * (CEILING - top))) / 0.9;
	top = DEEPEST + log(1.0 + exp(0.9 * (top - DEEPEST))) / 0.9;
	return vec2(top, cut_by);
}

// The layer at q, above 0 inside.
float cloud(vec3 q) {
	float top = sheet(q.xy).x;
	return top - q.z;
}

void fragment() {
	vec2 g = UV * SPAN;
	vec2 made = sheet(g);
	float top = made.x;
	vec3 q = vec3(g, top);
	const float LOOK = 0.14;
	vec3 slope = vec3(0.0);
	for (int i = 0; i < 6; i++) {
		vec3 axis = i < 2 ? vec3(1.0, 0.0, 0.0) : (i < 4 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
		float side = (i & 1) == 0 ? -1.0 : 1.0;
		slope -= axis * side * cloud(q + axis * side * LOOK);
	}
	vec3 n = normalize(slope + 1e-6);
	// The crease, and with it the floor of a deep valley or dip, which is painted as dark.
	float crease = max(clamp(1.0 + cloud(q + n * 0.9) / 0.9, 0.0, 1.0), smoothstep(deep_from, deep_from + 1.5, made.y));
	float coarse = floor(top * 8.0) / 8.0;
	COLOR = vec4(coarse, top - coarse, dot(n, SUN), crease);
}
