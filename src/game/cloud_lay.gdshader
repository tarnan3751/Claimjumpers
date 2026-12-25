shader_type canvas_item;
render_mode blend_disabled;

// A gas giant's top clouds, laid out (CloudSea; docs/reference/art-style.md, **Liquids**): the
// catalog's pieces (cloud_piece.gdshader's sheet) set down over a square of ground SPAN a side that
// repeats, each at a place, a turn and a pick of its own from the planet's seed, drawn once when
// the planet is built. Banks lie bank_layers to a cell of a grid BANK_CELL a side, puffs one to a
// cell of half that, large clouds large_layers to a cell of twice that. Which cells hold a piece is
// dealt (ranked) against the sea's broad masses (mass, dealt the same way), so the pieces gather and
// every planet has about the same amount of cloud. Where pieces overlap they are joined as the mock-up joined its
// bulges (the tops by its smooth join, the undersides by the lower); where there is none, the piece
// nearest to having cloud is kept.
// The ground here is the camera's: x across the screen, y into the picture. Out: each point's top
// and underside (no cloud where the top is under the underside), each in two 8-bit channels (the top
// in red and green, the underside in blue and alpha), so a smooth lookup of the picture still adds
// up. Drawn once more with `part` 1, a picture of its own for the light: how far the top rises
// across the mock-up's two looks either way, LOOK each side, along x (red and green) and along y
// (blue and alpha), each split8 over SLOPE either way. The light's looks could take these from the
// layout's heights, but a smooth lookup of 8-bit channels is only so fine, and the difference of two
// heights near each other is then ragged on a gentle slope; the rise kept as itself is not.

#include "cloud_maths.gdshaderinc"

uniform sampler2D pieces : filter_nearest, repeat_disable;
uniform int seed = 0;
// 0: the layout; 1: the top's rise across the looks.
uniform int part = 0;
// For each grid: the share of its cells that hold a piece where the sea is thickest (fill), and the
// mass under which none does (thin).
uniform int large_layers = 2;
uniform float large_fill = 0.68;
uniform float large_thin = 0.33;
uniform int bank_layers = 3;
uniform float bank_fill = 0.76;
uniform float bank_thin = 0.27;
uniform float puff_fill = 0.45;
uniform float puff_thin = 0.15;

// SPAN over each grid's cell is a power of two (ranked deals over such a count).
const float SPAN = 128.0;
const float BANK_CELL = 32.0;
const float MASS_CELL = 32.0;
// The sheet's bank cells a side of its left half, and the heights it keeps (cloud_piece.gdshader's),
// which the layout keeps too.
const float SHEET = 4.0;
const float FROM = -14.0;
const float RANGE = 20.0;
// The mock-up's smooth join's reach; its looks' reach, and the most rise across them that is kept.
const float JOIN = 0.8;
const float LOOK = 0.14;
const float SLOPE = 4.0;

// A texel of the sheet: its top and underside.
vec2 kept(ivec2 at) {
	vec4 c = texelFetch(pieces, at, 0);
	return FROM + RANGE * (vec2(c.r, c.b) * 255.0 * 256.0 + vec2(c.g, c.a) * 255.0) / 65535.0;
}

// Piece k at `local` (units from its middle; its cell spans `span`): its top and underside. No cloud
// outside its cell.
vec2 piece(int k, vec2 local, float span) {
	vec2 size = vec2(textureSize(pieces, 0));
	float cell = size.x / (2.0 * SHEET);
	vec2 origin;
	float side = cell;
	if (k >= 24) {
		// A large cloud of the sheet's lower row.
		side = cell * 2.0;
		origin = vec2(float(k - 24) * side, SHEET * cell);
	} else if (k >= 20) {
		// A large cloud of the sheet's right half, two cells a side.
		side = cell * 2.0;
		origin = vec2(SHEET * cell + float((k - 20) % 2) * side, float((k - 20) / 2) * side);
	} else if (k < 14) {
		origin = vec2(float(k % 4), float(k / 4)) * cell;
	} else {
		int slot = 14 + (k - 14) / 4;
		int quarter = (k - 14) % 4;
		side = cell * 0.5;
		origin = vec2(float(slot % 4), float(slot / 4)) * cell + vec2(float(quarter % 2), float(quarter / 2)) * side;
	}
	vec2 at = (local / span + 0.5) * side - 0.5;
	if (at.x < 0.0 || at.y < 0.0 || at.x > side - 1.0 || at.y > side - 1.0) {
		return vec2(FROM, FROM + RANGE);
	}
	// Smoothly between the sheet's texels: a cubic B-spline over the sixteen round the place (it
	// smooths them, it does not pass through them), so the surface's slope has no breaks for the
	// light to catch.
	vec2 f = fract(at);
	ivec2 i = ivec2(origin) + ivec2(floor(at));
	ivec2 first = ivec2(origin);
	ivec2 last = ivec2(origin) + ivec2(int(side) - 1);
	vec4 wx = vec4((1.0 - f.x) * (1.0 - f.x) * (1.0 - f.x), 3.0 * f.x * f.x * f.x - 6.0 * f.x * f.x + 4.0, -3.0 * f.x * f.x * f.x + 3.0 * f.x * f.x + 3.0 * f.x + 1.0, f.x * f.x * f.x) / 6.0;
	vec4 wy = vec4((1.0 - f.y) * (1.0 - f.y) * (1.0 - f.y), 3.0 * f.y * f.y * f.y - 6.0 * f.y * f.y + 4.0, -3.0 * f.y * f.y * f.y + 3.0 * f.y * f.y + 3.0 * f.y + 1.0, f.y * f.y * f.y) / 6.0;
	vec2 sum = vec2(0.0);
	for (int n = 0; n < 4; n++) {
		for (int m = 0; m < 4; m++) {
			sum += wx[m] * wy[n] * kept(clamp(i + ivec2(m - 1, n - 1), first, last));
		}
	}
	return sum;
}

// A number 0..1 from a cell, a layer and a turn of the crank.
float chance(ivec2 cell, int layer, uint turn) {
	return float(pcg(uint(cell.x) + pcg(uint(cell.y) + pcg(uint(layer) * 7919u + uint(seed) * 104729u + turn)))) * (1.0 / 4294967296.0);
}

// A cell's rank among the `cells` by `cells` of its grid, shuffled by the planet's seed, as a share
// 0..1: every share is dealt once, so every planet has the same spread of them, only set out
// differently. A roll for each cell would give one planet far more cloud than another; with the
// ranks dealt, and the masses dealt too, what is left to differ is where the masses fall against
// the cells and how the pieces overlap.
float ranked(ivec2 id, int cells, int layer, uint turn) {
	uint n = uint(cells * cells);
	uint mask = n - 1u;
	uint key = pcg(uint(layer) * 7919u + uint(seed) * 104729u + turn);
	uint x = uint(id.x + id.y * cells);
	x = (x * ((key & mask) | 1u) + (key >> 8u)) & mask;
	x ^= x >> 2u;
	x = (x * (((key >> 16u) & mask) | 1u) + (key >> 24u)) & mask;
	x ^= x >> 1u;
	return (float(x) + 0.5) / float(n);
}

// How thick the sea is about a place, 0..1: smooth noise that repeats with the layout, MASS_CELL to
// a cell, so that the pieces gather into broad masses with canyons between them, as the mock-up's
// sea did.
float mass(vec2 g) {
	vec2 p = g / MASS_CELL;
	vec2 i = floor(p), f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	int cells = int(SPAN / MASS_CELL);
	ivec2 a = ivec2(i);
	ivec2 a0 = ivec2(wrapped(a.x, cells), wrapped(a.y, cells));
	ivec2 a1 = ivec2((a0.x + 1) % cells, (a0.y + 1) % cells);
	return mix(mix(ranked(a0, cells, 9, 0u), ranked(ivec2(a1.x, a0.y), cells, 9, 0u), u.x), mix(ranked(ivec2(a0.x, a1.y), cells, 9, 0u), ranked(a1, cells, 9, 0u), u.x), u.y);
}

// The pieces of one grid (its cell `size`; `layer` tells its numbers from another grid's; pieces
// `first` to `first + count - 1`; a piece is there with a chance that rises with the mass about its
// place, none under `thin` and `fill` at the thickest) joined into (top, under) at g.
void lay(vec2 g, float size, int layer, int first, int count, float fill, float thin, inout float top, inout float under) {
	ivec2 here = ivec2(floor(g / size));
	int cells = int(SPAN / size);
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 cell = here + ivec2(x, y);
			ivec2 id = ivec2(wrapped(cell.x, cells), wrapped(cell.y, cells));
			vec2 middle = (vec2(cell) + vec2(chance(id, layer, 1u), chance(id, layer, 2u))) * size;
			vec2 p = g - middle;
			if (dot(p, p) >= size * size * 0.5) { continue; }
			if (ranked(id, cells, layer, 0u) > fill * smoothstep(thin, thin + 0.2, mass(middle))) { continue; }
			float turn = chance(id, layer, 3u) * 6.2832;
			int k = first + min(int(chance(id, layer, 4u) * float(count)), count - 1);
			vec2 local = vec2(cos(turn) * p.x + sin(turn) * p.y, cos(turn) * p.y - sin(turn) * p.x);
			if (max(abs(local.x), abs(local.y)) >= size * 0.5) { continue; }
			vec2 tb = piece(k, local, size);
			bool had = top > under;
			if (tb.x > tb.y) {
				// Cloud here: joined to what is here already, or the first.
				top = had ? smax(top, tb.x, JOIN) : tb.x;
				under = had ? min(under, tb.y) : tb.y;
			} else if (!had && tb.x - tb.y > top - under) {
				// No cloud yet: the piece nearest to having some is kept, so the edge it comes in at
				// is its own.
				top = tb.x;
				under = tb.y;
			}
		}
	}
}

// The layout at g: its top and underside.
vec2 laid(vec2 g) {
	float top = FROM;
	float under = FROM + RANGE;
	for (int layer = 0; layer < bank_layers; layer++) {
		lay(g, BANK_CELL, layer, 0, 14, bank_fill, bank_thin, top, under);
	}
	lay(g, BANK_CELL * 0.5, 8, 14, 6, puff_fill, puff_thin, top, under);
	for (int layer = 0; layer < large_layers; layer++) {
		lay(g, BANK_CELL * 2.0, 20 + layer, 20, 6, large_fill, large_thin, top, under);
	}
	return vec2(top, under);
}

void fragment() {
	vec2 g = UV * SPAN;
	if (part == 0) {
		vec2 here = laid(g);
		COLOR = vec4(split8(here.x, FROM, RANGE), split8(here.y, FROM, RANGE));
	} else {
		float along = laid(g + vec2(LOOK, 0.0)).x - laid(g - vec2(LOOK, 0.0)).x;
		float away = laid(g + vec2(0.0, LOOK)).x - laid(g - vec2(0.0, LOOK)).x;
		COLOR = vec4(split8(along, -SLOPE, 2.0 * SLOPE), split8(away, -SLOPE, 2.0 * SLOPE));
	}
}
