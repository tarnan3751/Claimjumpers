shader_type canvas_item;
render_mode blend_disabled;

// A gas giant's cloud sea, a pixel at a time (CloudSea; docs/reference/art-style.md, **Liquids**):
// the mock-up the maintainer chose from, Cumulus Sea's top clouds over Drawn Wind's lower layer.
// Nothing of the cloud's shape is worked out here. Each layer was drawn once when the planet was
// built: its shape from above (the top clouds' layout of the catalog's pieces, cloud_lay.gdshader;
// the lower layer's sheet with its shading, cloud_low.gdshader) and what each ray of this view meets
// of it (cloud_view.gdshader). Both slide with the wind, each at its own pace. A pixel takes from the
// view's picture the heights between which its ray meets a layer, walks that short way down the
// layer's shape to find the place, and paints it by the mock-up's lines: the top clouds' facing and
// crease by its six looks and its look ahead, the lower layer's as they were kept. The shadows are
// looked up too: each layer's own on itself, the top clouds' on the lower layer, the land's on both.
// The land: everything of the cloud lies under the land's level, so a ray that meets the land's top
// is the land's and nothing is worked out for it (the land a flat-topped block with sheer sides, as
// the mock-up's was).
// The pictures looked up are all 8 bits a channel, their heights kept in two channels each
// (cloud_maths.gdshaderinc: split8 where a lookup is smoothed, packed16 where a texel is read).
// Drawn into a half-float picture the size of the view: rgb the colour (as the mock-up mixed it,
// in display values), with twice a code added to red (1 the lower layer, 2 the top clouds, 3 land,
// which the game's own land covers), and alpha the height the ray met its surface at, over BOTTOM.
// cloud_draw.gdshader inks it and puts it on the screen.

#include "cloud_maths.gdshaderinc"

global uniform float anim_time;

// The screen (pixels), the units the camera shows top to bottom, the ground point at the screen's
// middle, the two screen axes on the ground (ACROSS screen-right, AWAY into the picture), and the
// camera's pitch as its sine and cotangent.
uniform vec2 u_res = vec2(1280.0, 720.0);
uniform float u_zoom = 24.0;
uniform vec2 u_focus = vec2(0.0);
uniform vec2 ACROSS = vec2(0.7071, 0.7071);
uniform vec2 AWAY = vec2(-0.7071, 0.7071);
uniform float u_sin = 0.5;
uniform float u_cot = 1.732;
// Towards the sun (x and y on the ground, z up).
uniform vec3 SUN = vec3(-0.740, 0.198, 0.643);
// The gas giant's colours: LO and HI its two band colours (HI the lighter), PALE the lightest tone,
// DEEP the darkest.
uniform vec3 LO = vec3(0.227, 0.663, 0.541);
uniform vec3 HI = vec3(0.624, 0.847, 0.706);
uniform vec3 PALE = vec3(0.902, 0.957, 0.863);
uniform vec3 DEEP = vec3(0.071, 0.369, 0.4);
// The wind.
uniform vec2 WIND = vec2(0.8, 0.6);
// The land: how far each point lies past the shelf's edge (negative under the land), over the square
// `shore_reach` each way round the origin; and how far towards the sun the land's edge lies from
// each point (cloud_land.gdshader), over the same square.
uniform sampler2D shore_map : filter_linear, repeat_disable;
uniform float shore_reach = 128.0;
uniform sampler2D land_cast : filter_linear, repeat_disable;
// The top clouds: their layout and their tops' rise across the looks (cloud_lay.gdshader's two
// parts), and their shadows from above (cloud_view.gdshader: on themselves in red, on what lies
// below in green); and how far the whole sea lies under the mock-up's, so that its tallest top is
// under the land's level.
uniform sampler2D top_layout : filter_linear, repeat_enable;
uniform sampler2D top_rise : filter_linear, repeat_enable;
uniform sampler2D top_shades : filter_linear, repeat_enable;
// The lower layer: its sheet (its top, its facing the sun, its crease; cloud_low.gdshader) and its
// shadow on itself (cloud_view.gdshader).
uniform sampler2D low_layout : filter_linear, repeat_enable;
uniform sampler2D low_shade : filter_linear, repeat_enable;
// What this view sees of the two layers (cloud_view.gdshader), in one picture: the top clouds' in
// its upper half, the lower layer's in its lower. (One picture and not two because the renderer,
// on the development Mac at least, hands a canvas shader eight textures and no more: a ninth is not
// bound, and nothing says so.)
uniform sampler2D views : filter_nearest, repeat_disable;
uniform float sink = 0.7;
// Towards the sun by the top clouds' pictures' axes (x across the screen, y into it, z up).
uniform vec3 SUN_VIEW = vec3(-0.3833, 0.6633, 0.643);

// The mock-up's world: x and y lie on the ground, z is up, the gas lies below z = 0. The land's top
// is at z = sink.
const float BOTTOM = -26.0;
const float SPAN = 128.0;    // the top clouds' pictures' repeat
const float LOW_SPAN = 128.0;   // the lower layer's
// The lower layer is this much of its sheet, top down; nothing of it lies below LOW_FLOOR.
const float LOW_SLAB = 40.0;
const float LOW_FLOOR = -27.5;
const float CAST_LEVEL = -16.0;
// How far over the highest and under the lowest height the view's picture holds a ray is walked.
const float REACH = 0.35;
// Nothing of the top clouds hangs below this.
const float TOP_FLOOR = -16.0;
// The heights the pictures keep, each over its range from its least: the top clouds' layout
// (cloud_lay.gdshader's), the lower layer's sheet (cloud_low.gdshader's), a view's picture
// (cloud_view.gdshader's); and the furthest the land's shadow is kept (cloud_land.gdshader's).
const float TOP_FROM = -14.0;
const float TOP_RANGE = 20.0;
const float LOW_FROM = -26.0;
const float LOW_RANGE = 16.0;
const float VIEW_FROM = -32.0;
const float VIEW_RANGE = 40.0;
const float LAND_FAR = 64.0;
// The most rise across the looks that the top clouds' picture of it keeps (cloud_lay.gdshader's SLOPE).
const float RISE_MOST = 4.0;
// How far the looks' rise may stand from that picture's and still be taken as the same slope.
const float RISE_AGREES = 0.005;

// A crisp comic step: 0 below `edge`, 1 above, one pixel of antialiasing. Use it instead of step().
float cut(float v, float edge) { float w = clamp(fwidth(v), 1e-5, 0.2) * 0.75; return smoothstep(edge - w, edge + w, v); }

float shore(vec2 p) {
	return textureLod(shore_map, p / (2.0 * shore_reach) + 0.5, 0.0).r;
}

// What the walk tells paint() about the place the ray met the cloud.
struct Hit {
	float light;  // n . SUN, -1..1: how squarely it faces the sun
	float lit;    // 1 in the sun, 0 in a cast shadow (another cloud's, or the land's)
	float crease; // 0 on an open surface, towards 1 down in a crease between lumps
};

// Drawn Wind's lower layer: dim, few tones, no ink.
vec3 paint_lower(Hit h) {
	vec3 c = mix(LO, DEEP, 0.4);
	c = mix(c, mix(LO, HI, 0.3), cut(h.light, 0.35) * h.lit);
	c = mix(c, mix(LO, DEEP, 0.7), max(1.0 - h.lit, cut(h.crease, 0.6)));
	return c;
}

// Cumulus Sea's top clouds.
vec3 paint_top(Hit h) {
	vec3 lit_c = PALE, body = HI, shade = mix(HI, LO, 0.6), crease_c = mix(LO, DEEP, 0.2);
	vec3 c = body;
	c = mix(c, lit_c, cut(h.light, 0.15) * h.lit);
	c = mix(c, shade, 1.0 - cut(h.light, -0.15));
	c = mix(c, mix(c, shade, 0.55), 1.0 - h.lit);   // a cast shadow: a step darker, the forms still turning
	c = mix(c, crease_c, cut(h.crease, 0.62));
	return c;
}

// The top clouds' frame: a ground point, in the units and axes of their pictures, at the clock's t.
vec2 top_frame(vec2 p, float t) {
	vec2 d = p - WIND * t * 0.45;
	return vec2(dot(d, ACROSS), dot(d, AWAY));
}

// The lower layer's frame, likewise.
vec2 low_frame(vec2 p, float t) {
	vec2 d = p - WIND * t * 0.15;
	return vec2(dot(d, ACROSS), dot(d, AWAY));
}

// The top clouds at q (in their frame: x across the screen, y into it, z up), above 0 inside: the
// mock-up's top layer in its own form, the lesser of how far under the top and how far over the
// underside, from the planet's layout.
float top_cloud(vec3 q) {
	vec4 c = textureLod(top_layout, q.xy / SPAN, 0.0);
	return min(joined8(c.rg, TOP_FROM, TOP_RANGE) - q.z, q.z - joined8(c.ba, TOP_FROM, TOP_RANGE));
}

// A texel of a layer's half of the views' picture (0 the top clouds', 1 the lower layer's; a half is
// n across): the height its ray met the layer at (-100 for none).
float met_at(int layer, ivec2 at, ivec2 n) {
	return unpacked16(texelFetch(views, ivec2(at.x, at.y + layer * n.y), 0).rg, VIEW_FROM, VIEW_RANGE);
}

// The top clouds on the ray that meets the ground's level (z = 0) at `from` (in their frame): the
// height it meets them at (-100 for none). The view's picture says between which heights to look: the four rays round
// this one that it holds met the cloud between two heights, so this ray is walked from just over
// the higher to just under the lower, by the mock-up's steps, and the surface found by halving. The
// edge of every form is then the layout's own, however near the camera stands.
float top_met(vec2 from) {
	vec2 size = vec2(textureSize(views, 0)) * vec2(1.0, 0.5);
	vec2 at = fract(from / SPAN) * size - 0.5;
	vec2 f = fract(at);
	ivec2 n = ivec2(size);
	ivec2 i = (ivec2(floor(at)) + n) % n;
	ivec2 j = (i + 1) % n;
	vec4 z = vec4(met_at(0, i, n), met_at(0, ivec2(j.x, i.y), n), met_at(0, ivec2(i.x, j.y), n), met_at(0, j, n));
	float high = max(max(z.x, z.y), max(z.z, z.w));
	if (high < -50.0) {
		return -100.0;
	}
	// Where one of the four met nothing, this ray may meet a form they all missed: down to the floor.
	float low = min(min(z.x, z.y), min(z.z, z.w));
	low = low < -50.0 ? TOP_FLOOR : low - REACH;
	float h = high + REACH;
	float c = top_cloud(vec3(from.x, from.y - u_cot * h, h));
	// Already inside (a steep face, higher here than at any of the four): back up and out first.
	for (int k = 0; k < 16; k++) {
		if (c <= 0.0) { break; }
		h += 0.3;
		c = top_cloud(vec3(from.x, from.y - u_cot * h, h));
	}
	float prev = h;
	float found = -100.0;
	for (int k = 0; k < 48; k++) {
		if (k > 0) { c = top_cloud(vec3(from.x, from.y - u_cot * h, h)); }
		if (c > 0.0) {
			float lo = h;
			float hi = prev;
			for (int m = 0; m < 5; m++) {
				float mid = 0.5 * (lo + hi);
				if (top_cloud(vec3(from.x, from.y - u_cot * mid, mid)) > 0.0) { lo = mid; } else { hi = mid; }
			}
			found = lo;
			break;
		}
		prev = h;
		h -= clamp(-c * 0.3, 0.04, 0.45);
		if (h < low) { break; }
	}
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	if (found < -50.0 && min(min(z.x, z.y), min(z.z, z.w)) > -50.0) {
		// All four met the cloud and this ray slipped through it (a sheet thinner than a step): it
		// is taken to meet it where they did.
		found = dot(w, z);
	}
	return found;
}

// The lower layer at q (in its frame), above 0 inside.
float low_cloud(vec3 q) {
	float top = joined8(textureLod(low_layout, q.xy / LOW_SPAN, 0.0).rg, LOW_FROM, LOW_RANGE);
	return min(top - q.z, q.z - top + LOW_SLAB);
}

// The lower layer on the ray that meets the ground's level at `from` (in its frame): as top_met, of
// its own pictures.
float low_met(vec2 from) {
	vec2 size = vec2(textureSize(views, 0)) * vec2(1.0, 0.5);
	vec2 at = fract(from / LOW_SPAN) * size - 0.5;
	vec2 f = fract(at);
	ivec2 n = ivec2(size);
	ivec2 i = (ivec2(floor(at)) + n) % n;
	ivec2 j = (i + 1) % n;
	vec4 z = vec4(met_at(1, i, n), met_at(1, ivec2(j.x, i.y), n), met_at(1, ivec2(i.x, j.y), n), met_at(1, j, n));
	vec4 w = vec4((1.0 - f.x) * (1.0 - f.y), f.x * (1.0 - f.y), (1.0 - f.x) * f.y, f.x * f.y);
	float high = max(max(z.x, z.y), max(z.z, z.w));
	float low = min(min(z.x, z.y), min(z.z, z.w));
	low = low < -50.0 ? LOW_FLOOR : low - REACH;
	float h = high + REACH;
	float c = low_cloud(vec3(from.x, from.y - u_cot * h, h));
	for (int k = 0; k < 16; k++) {
		if (c <= 0.0) { break; }
		h += 0.3;
		c = low_cloud(vec3(from.x, from.y - u_cot * h, h));
	}
	float prev = h;
	float found = -100.0;
	for (int k = 0; k < 48; k++) {
		if (k > 0) { c = low_cloud(vec3(from.x, from.y - u_cot * h, h)); }
		if (c > 0.0) {
			float lo = h;
			float hi = prev;
			for (int m = 0; m < 5; m++) {
				float mid = 0.5 * (lo + hi);
				if (low_cloud(vec3(from.x, from.y - u_cot * mid, mid)) > 0.0) { lo = mid; } else { hi = mid; }
			}
			found = lo;
			break;
		}
		prev = h;
		h -= clamp(-c * 0.3, 0.04, 0.45);
		if (h < low) { break; }
	}
	if (found < -50.0) {
		// The sheet has no holes: a ray that slipped past its walk meets it where the four did.
		found = dot(w, z);
	}
	return found;
}

// 1 where the sun reaches q clear of the land, 0 in the land's shadow: the ray to the sun is still
// under the land's level where it comes to the land's edge.
float land_sun(vec3 q) {
	float to_edge = joined8(textureLod(land_cast, q.xy / (2.0 * shore_reach) + 0.5, 0.0).rg, 0.0, LAND_FAR);
	return cut(q.z + to_edge * SUN.z / max(length(SUN.xy), 1e-4) - sink, 0.0);
}

void fragment() {
	vec2 s = vec2((UV.x - 0.5) * u_res.x / u_res.y, 0.5 - UV.y);
	// The ray: it meets the land's level (z = sink) at p_land, and the height z at g0 - AWAY * u_cot * z.
	vec2 p_land = u_focus + (s.x * ACROSS + (s.y / u_sin) * AWAY) * u_zoom;
	vec2 g0 = p_land + AWAY * u_cot * sink;
	float t = anim_time;
	if (shore(p_land) < 0.0) {
		COLOR = vec4(6.0, 0.0, 0.0, sink - BOTTOM);
	} else {
		vec2 from = top_frame(g0, t);
		float met = top_met(from);
		if (met > -50.0) {
			// The place, in the world and in the top clouds' frame; its facing by the mock-up's six
			// looks, its crease by its look ahead.
			vec3 q = vec3(g0 - AWAY * u_cot * met, met);
			vec3 qv = vec3(from.x, from.y - u_cot * met, met);
			if (shore(q.xy) < 0.0) {
				COLOR = vec4(6.0, 0.0, 0.0, met - BOTTOM);
			} else {
				// (Where all six looks meet the cloud's top, and none its underside or its edge, the rise
				// across the two pairs along the ground is taken from its own picture: the layout's
				// heights are too coarse to take a gentle slope from.)
				const float LOOK = 0.14;
				vec3 slope = vec3(0.0);
				bool plain = true;
				for (int i = 0; i < 6; i++) {
					vec3 axis = i < 2 ? vec3(1.0, 0.0, 0.0) : (i < 4 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
					float side = (i & 1) == 0 ? -1.0 : 1.0;
					vec3 at = qv + axis * side * LOOK;
					vec4 c = textureLod(top_layout, at.xy / SPAN, 0.0);
					float over = joined8(c.rg, TOP_FROM, TOP_RANGE) - at.z;
					float under = at.z - joined8(c.ba, TOP_FROM, TOP_RANGE);
					plain = plain && over <= under;
					slope -= axis * side * min(over, under);
				}
				if (plain) {
					// Only where the two agree to within what the layout's coarseness can account for:
					// across a crease or a sharp turn the picture, at half the layout's texels, is the
					// blunter of the two, and there the looks' own answer is kept.
					vec4 rise = textureLod(top_rise, qv.xy / SPAN, 0.0);
					vec2 kept = -vec2(joined8(rise.rg, -RISE_MOST, 2.0 * RISE_MOST), joined8(rise.ba, -RISE_MOST, 2.0 * RISE_MOST));
					slope.xy = mix(kept, slope.xy, smoothstep(RISE_AGREES, 2.0 * RISE_AGREES, length(kept - slope.xy)));
				}
				vec3 n = normalize(slope + 1e-6);
				Hit h;
				h.light = dot(n, SUN_VIEW);
				h.lit = cut(textureLod(top_shades, qv.xy / SPAN, 0.0).r, 0.5) * land_sun(q);
				h.crease = clamp(1.0 + top_cloud(qv + n * 0.9) / 0.9, 0.0, 1.0);
				vec3 colour = paint_top(h);
				COLOR = vec4(colour.r + 4.0, colour.g, colour.b, met - BOTTOM);
			}
		} else {
			// The lower layer: the place, then its facing and crease as its sheet kept them.
			vec2 lfrom = low_frame(g0, t);
			float lz = low_met(lfrom);
			vec3 q = vec3(g0 - AWAY * u_cot * lz, lz);
			if (shore(q.xy) < 0.0) {
				COLOR = vec4(6.0, 0.0, 0.0, lz - BOTTOM);
			} else {
				vec2 at = vec2(lfrom.x, lfrom.y - u_cot * lz) / LOW_SPAN;
				vec4 kept = textureLod(low_layout, at, 0.0);
				// The top clouds' shadow, where the ray to the sun passes their level.
				vec2 under = q.xy + SUN.xy * ((CAST_LEVEL - q.z) / SUN.z);
				float top_shadow = cut(textureLod(top_shades, top_frame(under, t) / SPAN, 0.0).g, 0.5);
				Hit h;
				h.light = kept.b * 2.0 - 1.0;
				h.lit = cut(textureLod(low_shade, at, 0.0).r, 0.5) * top_shadow * land_sun(q);
				h.crease = kept.a;
				vec3 colour = paint_lower(h);
				COLOR = vec4(colour.r + 2.0, colour.g, colour.b, lz - BOTTOM);
			}
		}
	}
}
