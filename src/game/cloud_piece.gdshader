shader_type canvas_item;
render_mode blend_disabled;

// The catalog of a cloud sea's top clouds, drawn once (the bake_clouds scenario; CloudSea;
// docs/reference/art-style.md, **Liquids**): twenty-six pieces of Cumulus Sea's top layer, the mock-up
// the maintainer chose from, each the mock-up's own sea inside a soft window. A piece is a place in that
// sea (its masses, its big round bulges, the lumps on them, its bumps, its towers, by the mock-up's
// lines, far from any land) with the mass let fall away round it, so it stands alone as one bank,
// one puff or one large cloud. What is kept of a piece is its shape, seen from straight above: at
// each point of the ground the height of its top and of its underside (the mock-up's cloud is all
// the space between the two; where the top is under the underside there is no cloud), 16 bits each,
// the top in red (high byte) and green, the underside in blue and alpha.
// The sheet's upper two thirds: the left half is SHEET cells a side, cells 0..13 a bank each, cells
// 14 and 15 puffs (pieces 14..19), four to a cell; the right half holds four large clouds (pieces
// 20..23), each in a cell twice a bank's each way. Its lower third is a row of four such cells, the
// first two holding the other large clouds (pieces 24 and 25).

#include "cloud_maths.gdshaderinc"

const int PIECES = 26;
const float SHEET = 4.0;
// The units a bank's cell spans (a puff's spans half).
const float CELL = 32.0;
// A piece: its place in the mock-up's sea (xy) and its window's half lengths (zw); the window's
// turn (x) and the two phases of its edge's wander (yz).
uniform vec4 piece_at[26];
uniform vec4 piece_window[26];
// How far the mass falls by the window's edge, and where in the window the fall begins.
uniform float window_cut = 0.75;
uniform float window_from = 0.55;
// How far a tower's head stands under the mock-up's, so that no top stands over the land's level.
uniform float tower_drop = 5.5;

const float DECK = -5.0;
const float TOP = 5.0;
// The heights kept: FROM to FROM + RANGE.
const float FROM = -14.0;
const float RANGE = 20.0;

// The mass of piece k at pm (the mock-up's sea): the mock-up's own, less the window's fall.
float mass_of(int k, vec2 pm) {
	vec2 p = pm - piece_at[k].xy;
	float turn = piece_window[k].x;
	vec2 w = vec2(cos(turn) * p.x + sin(turn) * p.y, cos(turn) * p.y - sin(turn) * p.x) / piece_at[k].zw;
	float angle = atan(w.y, w.x);
	float e = length(w) / (1.0 + 0.16 * sin(3.0 * angle + piece_window[k].y) + 0.09 * sin(5.0 * angle + piece_window[k].z));
	return vnoise(pm / 20.0 + vec2(5.3, 2.1)) - window_cut * smoothstep(window_from, 1.0, e);
}

// The mock-up's tower (as it stood, at the clock's start and far from any land), standing out of
// piece k's mass.
float tower(int k, vec3 q, vec2 pm) {
	const float CS = 26.0;
	vec2 cid = floor(pm / CS);
	if (hash21(cid + 0.37) > 0.6) return -9.0;
	vec2 cl = (cid + 0.5) * CS + (hash22(cid + 2.0) - 0.5) * 4.0;
	vec2 o = pm - cl;
	float R = 3.2 + 1.3 * hash21(cid + 5.0);
	if (dot(o, o) > (R * 2.4) * (R * 2.4)) return -9.0;
	// towers stand out of thick masses only, never alone in a canyon
	if (mass_of(k, cl) < 0.42) return -9.0;
	float head = 3.0 - 2.0 * hash21(cid + 7.0) - tower_drop;
	vec3 qq = vec3(o, q.z);
	float v = sph(qq, vec3(0.0, 0.0, head - R * 0.7), R);
	float ang = hash21(cid + 3.3) * 6.283;
	for (int j = 0; j < 5; j++) {
		float fj = float(j);
		float aj = ang + fj * 1.31;
		float rj = R * (0.5 + 0.3 * hash11(fj * 7.0 + cid.x * 13.0 + cid.y)) * (0.92 + 0.08 * sin(fj * 2.1));
		vec3 cj = vec3(vec2(cos(aj), sin(aj)) * R * (0.75 + 0.2 * hash11(fj * 3.0 + cid.y * 7.0)), head - R * (0.6 + 0.6 * hash11(fj * 5.0 + cid.x)));
		v = smax(v, sph(qq, cj, rj), 0.3);
		// a crown lobe higher up, so the head is piled, not a ball
		if (fj < 2.5) v = smax(v, sph(qq, vec3(cj.xy * 0.45, head - R * 0.15 + rj * 0.2), rj * 0.7), 0.25);
	}
	// the column under the head, widening into the sea
	for (int j = 0; j < 2; j++) {
		float fj = float(j);
		v = smax(v, sph(qq, vec3(vec2(sin(fj * 2.1 + ang), cos(fj * 1.7 + ang)) * R * 0.3, head - R * (2.0 + 1.6 * fj)), R * (1.0 + 0.15 * fj)), 0.6);
	}
	return v;
}

vec2 packed(float v) {
	float n = floor(clamp((v - FROM) / RANGE, 0.0, 1.0) * 65535.0 + 0.5);
	float hi = floor(n / 256.0);
	return vec2(hi, n - hi * 256.0) / 255.0;
}

void fragment() {
	// The sheet's upper two thirds: in the left half the banks and puffs, in the right four large
	// clouds; its lower third: a row of large clouds' cells, the first two filled.
	vec2 upper = vec2(UV.x, UV.y * 1.5);
	vec2 half_uv = vec2(fract(upper.x * 2.0), upper.y);
	vec2 cell = floor(half_uv * SHEET);
	int slot = int(cell.x + cell.y * SHEET);
	vec2 in_cell = fract(half_uv * SHEET);
	int k = slot;
	float span = CELL;
	if (upper.y >= 1.0) {
		k = 24 + int(floor(UV.x * 4.0));
		k = k < PIECES ? k : PIECES;
		in_cell = vec2(fract(UV.x * 4.0), (upper.y - 1.0) * 2.0);
		span = CELL * 2.0;
	} else if (UV.x >= 0.5) {
		vec2 large = floor(half_uv * 2.0);
		k = 20 + int(large.x + large.y * 2.0);
		in_cell = fract(half_uv * 2.0);
		span = CELL * 2.0;
	} else if (slot >= 14) {
		vec2 quarter = floor(in_cell * 2.0);
		k = 14 + (slot - 14) * 4 + int(quarter.x + quarter.y * 2.0);
		k = k < 20 ? k : PIECES;
		in_cell = fract(in_cell * 2.0);
		span = CELL * 0.5;
	}
	float top = FROM;
	float under = FROM + RANGE;
	if (k < PIECES) {
		vec2 pm = piece_at[k].xy + (in_cell - 0.5) * span;
		// Cumulus Sea's top layer, as it was, far from the land (no shelf; the cap at its highest).
		float mass = mass_of(k, pm);
		float on = smoothstep(0.35, 0.43, mass);
		float body = -1.5 + on * (mass - 0.35) * 6.0;
		float lon = sqrt(on);
		float cap = TOP - 1.0;
		float b0 = DECK - 3.2;
		float rim = 2.5 * (1.0 - smoothstep(0.0, 0.25, on));
		vec2 id;
		float wide = mass > 0.45 ? domes(pm / 7.5 + 3.0, 0.75, id) * 7.5 * smoothstep(0.45, 0.6, mass) : 0.0;
		float big = smax(wide, domes(pm / 4.4, 0.9, id) * 4.4 * 0.9, 0.8);
		float med = (on > 0.0 && big > 0.5) ? domes(pm / 2.3 + 9.0, 0.7, id) * 2.3 : 0.0;
		float bump = 0.38 * (vnoise(pm * 0.6) - 0.5);
		float rel = body + lon * (big * 0.85 + med * 0.35 * smoothstep(0.5, 2.0, big)) + bump * on;
		float h = DECK - 3.0 + rel;
		h = cap - log(1.0 + exp(0.9 * (cap - h))) / 0.9;
		// a rounded lens: the underside mirrors the top; a mass's rim rounds off
		top = h - rim;
		under = b0 - 0.6 * max(h - b0, 0.0) + rim;
		// A tower's top, found down its column.
		if (tower(k, vec3(pm, 0.0), pm) > -8.0) {
			float z = TOP + 1.0;
			float above = z;
			bool met = false;
			for (int i = 0; i < 480; i++) {
				if (z < top) { break; }
				if (tower(k, vec3(pm, z), pm) + bump * 0.7 > 0.0) { met = true; break; }
				above = z;
				z -= 0.04;
			}
			if (met) {
				float lo = z;
				float hi = above;
				for (int j = 0; j < 8; j++) {
					float mid = 0.5 * (lo + hi);
					if (tower(k, vec3(pm, mid), pm) + bump * 0.7 > 0.0) { lo = mid; } else { hi = mid; }
				}
				top = max(top, lo);
			}
		}
	}
	COLOR = vec4(packed(top), packed(under));
}
