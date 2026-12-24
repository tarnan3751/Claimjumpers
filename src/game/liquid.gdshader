shader_type spatial;
render_mode ambient_light_disabled;

// A planet's liquid round its land (BaseView._build_liquid; docs/reference/art-style.md, **A
// planet's land**): a flat sheet at the liquid's level, only where the ground lies under it, never
// under the field. Its vertex colour's alpha is how deep the ground lies below the surface there
// (depth_range units at 1), so its shore is known without reading the depth buffer. Lit by the
// toon's light() (toon_common), its bands and halftone, like the ground. By `mode`:
// - 0, water: the sea's own colour, depth told in flat bands that follow the shore as contours (a
//   scalloped foam line lapping in and out with an ink edge at the shore, pale shallows, a lighter
//   mid, the open sea); two or three foam rings running in towards every shore and stack; over it
//   all the caustic net, thin pale lines joining into cells, in two layers that drift and bend
//   against each other; and over the open water comic scalloped crests in loose rows, travelling;
// - 1, lava: lit from within, a dark crust line at the shore and dark crust streaks;
// - 2, a cloud deck: billows piled on each other, nearer over further, in two layers, each toned
//   as a dome by the light (cloud_tone: a lit top, a body, an underside away from the light; its
//   normal from the marks), its rim and its curls inked on its side away from the light and drawn in
//   the deck's body tone on its lit side; turning slowly round an eddy or two and drifting; through
//   its gaps the deck below shows, and at the shelf's foot it closes up round the land;
// - 3, the deck below a cloud deck: the giant's own colours in long soft bands streaming with the
//   wind and wound hard round the same eddies, the deck above's shadow on it, cast away from the
//   light;
// - 4, a cloud sea's banks (BaseView._build_cloud_banks): their lobes toned by the light as the
//   deck's billows are, from their tints, bobbing as a prop's parts do.
// Modes 2 and 4 are lit by the toon as flat ground, so they take its cast shadows but not its bands.
// The water's marks (assets/textures/liquid_marks.png, tools/gen_textures.gd): R crests, G the
// caustic net's distance to its cells' edges, B the foam's scallops, A a smooth noise. The cloud
// deck's (cloud_marks.png): R and G a billow's lean, B how far inside the billows, A its curls.
// Fragment cost: water 6 texture taps and no value noise; a cloud deck 2 taps; the deck below 3; a
// bank none; lava one value noise, as before.

#include "res://src/game/toon_common.gdshaderinc"
#include "res://src/game/field_marks.gdshaderinc"

uniform int mode = 0;
uniform sampler2D marks : filter_linear_mipmap, repeat_enable;
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable;
// Water's tones: the shallows, the mid, the open sea (the deep) and the foam. A cloud deck's: its
// billows' (shallow), its far layer's and its lit rims' (mid); the deck below's two bands (deep and
// deep_band).
uniform vec4 shallow : source_color = vec4(0.3, 0.5, 0.7, 1.0);
uniform vec4 mid : source_color = vec4(0.2, 0.4, 0.6, 1.0);
uniform vec4 deep : source_color = vec4(0.15, 0.3, 0.5, 1.0);
uniform vec4 deep_band : source_color = vec4(0.12, 0.25, 0.45, 1.0);
uniform vec4 edge : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 ink_color : source_color = vec4(0.106, 0.102, 0.18, 1.0);
// Along the drift, across the ground, and towards the key light across it (BaseView's SUN_ACROSS).
uniform vec2 drift = vec2(0.7, 0.7);
uniform vec2 sun_across = vec2(-0.5, 0.866);
// The eddies the clouds turn round, (x, z) each, in world units.
uniform vec4 eddies = vec4(30.0, -40.0, -50.0, 20.0);
// The depth the vertex colour's alpha spans, in units (lava's 2, as it was; BaseView sets it).
uniform float depth_range = 3.0;
// How far the deck below lies under a cloud deck (BaseView: down to the scene's bottom), for the
// deck's shadow's reach on it.
uniform float cloud_drop = 1.2;

// Lava's, as it was.
const float SPEED = 0.35;
const float SHALLOW = 0.7;
const float EDGE = 0.06;
// The key light's rise over the ground, as a slope (main.gd's sun, 55 degrees up).
const float SUN_RISE = 1.43;
// Water: where its bands end (depths); the foam line's depth, how far it laps out and back, its
// speed, its scallops' tile (units) and how far they push it; the foam rings' spacing, speed in,
// width (of a spacing) and how far out they run.
const float SHALLOWS = 0.55;
const float MID = 1.5;
const float FOAM = 0.09;
const float FOAM_LAP = 0.05;
const float LAP_SPEED = 1.1;
const float SCALLOP_TILE = 20.0;
const float SCALLOP_PUSH = 0.07;
const float RING_SPACING = 0.22;
const float RING_SPEED = 0.4;
const float RING_WIDTH = 0.22;
const float RING_REACH = 0.75;
// The caustic net: its tile (units), its distance's reach (the marks' CAUSTIC_FALL pixels, in
// units at the tile), its lines' half width (units), its drift, its second layer's tile over the
// first's, how far the noise bends both (in a tile), the noise's tile and drift, and its share.
const float CAUSTIC_TILE = 28.0;
const float CAUSTIC_REACH = 16.0 / 512.0 * CAUSTIC_TILE;
const float CAUSTIC_WIDTH = 0.07;
const float CAUSTIC_SPEED = 0.18;
const float CAUSTIC_SECOND = 1.37;
const float BEND = 0.09;
const float BEND_TILE = 70.0;
const float BEND_SPEED = 0.006;
const float CAUSTIC_SHOW = 0.6;
// The net's least half width in pixels; its share in its calm patches, over the mid water and over
// the deep (of the shallows'); how much fainter it is with the camera far out, between these world
// units a pixel.
const float CAUSTIC_PX = 0.45;
const float CALM = 0.12;
const float NET_MID = 0.8;
const float NET_DEEP = 0.65;
const float FAR_FADE = 0.3;
const vec2 FAR_ZOOM = vec2(0.06, 0.12);
// The crests: their tile (units), travel speed, the dark lip's offset behind (units) and how dark.
const float CREST_TILE = 24.0;
const float CREST_SPEED = 0.7;
const float LIP = 0.35;
const float LIP_DARK = 0.2;
// Clouds: the billows' tile, the far layer's scale, how far towards the body tone the near layer
// and the far one are, how far inside its billows the far layer shows (its marks' B; the near
// layer's at their edge, 0.5), so the deck has gaps, a
// billow's roundness (its normal's rise over a sphere's), the lit side's rims' and curls' share of
// the body tone, the depth within which the deck closes up round the shelf, the eddies' reach, turn
// and spin, the drift's speed; the deck below's band width, waver, turn round the eddies, speed,
// the soft edge between its bands (of a band), and the tone its shadow multiplies it by.
const float CLOUD_TILE = 44.0;
const float FAR_SCALE = 0.8;
const float NEAR_SHADE = 0.1;
const float FAR_SHADE = 0.4;
const float FAR_COVER = 0.62;
const float ROUND = 0.8;
const float RIM_LIT = 0.6;
const float RIM_INK = 0.75;
const float RIM_WIDTH = 0.07;
// A cloud's tones (cloud_tone): the light (NdotL) over which it is its lit top and over which its
// body, and how far towards `mid` its body and its underside go.
const float TOP_LIT = 0.8;
const float BODY_LIT = 0.45;
const float BODY = 0.35;
const float UNDERSIDE = 0.85;
const float SHELF_CLOSE = 0.5;
const float EDDY_REACH = 18.0;
const float EDDY_TURN = 0.7;
const float EDDY_SPIN = 0.05;
const float CLOUD_SPEED = 0.12;
const float BAND = 6.0;
const float BAND_WAVER = 3.0;
const float BAND_TURN = 2.6;
const float BAND_SPEED = 0.5;
const float BAND_SOFT = 0.12;
const vec3 CLOUD_SHADOW = vec3(0.8, 0.82, 0.94);

varying vec3 world_pos;
varying float depth;
varying vec3 world_normal;

void vertex() {
	if (mode == 4) {
		// A bank's lobes bob as a prop's do, on the clock its outline runs on.
		int flags = surf_flags(UV2);
		VERTEX = effect_vertex(VERTEX, NORMAL, UV.y, flags, surf_phase(COLOR), MODEL_MATRIX,
			effect_clock(flags, MODEL_MATRIX));
		world_normal = normalize(mat3(MODEL_MATRIX) * NORMAL);
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.a * depth_range;
}

// A cloud's tone where its surface's normal is `n`: its `base` on its lit top, the body tone part
// of the way to `mid` on its sides, `mid` on its underside away from the light.
vec3 cloud_tone(vec3 base, vec3 n, vec2 sun) {
	float light = dot(n, normalize(vec3(sun.x, SUN_RISE, sun.y)));
	return light > TOP_LIT ? base : (light > BODY_LIT ? mix(base, mid.rgb, BODY) : mix(base, mid.rgb, UNDERSIDE));
}

// `p` turned round each eddy by `turn` radians at its middle, falling off over EDDY_REACH, and
// slowly on the animation clock; `angle` takes the turn at `p`, both eddies' together.
vec2 swirl(vec2 p, float turn, out float angle) {
	angle = 0.0;
	for (int k = 0; k < 2; k++) {
		vec2 centre = k == 0 ? eddies.xy : eddies.zw;
		vec2 d = p - centre;
		float a = (turn + anim_time * EDDY_SPIN * (k == 0 ? 1.0 : -1.0)) * exp(-dot(d, d) / (EDDY_REACH * EDDY_REACH));
		float c = cos(a);
		float s = sin(a);
		p = centre + vec2(c * d.x - s * d.y, s * d.x + c * d.y);
		angle += a;
	}
	return p;
}

// The cloud deck's two layers' places in its marks at world `p`, and the turn there.
void cloud_uvs(vec2 p, vec2 along, out vec2 near_uv, out vec2 far_uv, out float angle) {
	float unused;
	near_uv = swirl(p, EDDY_TURN, angle) / CLOUD_TILE + along * anim_time * CLOUD_SPEED / CLOUD_TILE;
	far_uv = swirl(p, EDDY_TURN, unused) / (CLOUD_TILE * FAR_SCALE) + along * anim_time * CLOUD_SPEED * 0.7 / CLOUD_TILE
		+ 0.37;
}

// 1 where `t` is under `width`, antialiased over a pixel.
float band_line(float t, float width) {
	float fw = max(fwidth(t), 0.0001);
	return 1.0 - smoothstep(width - fw, width + fw, t);
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 along = normalize(drift);
	vec2 across = vec2(-along.y, along.x);
	vec3 colour;
	if (mode == 1) {
		vec2 flow = p - drift * anim_time * SPEED;
		vec2 q = vec2(dot(flow, along) * 0.3, dot(flow, across) * 2.2);
		float streak = step(0.84, value_noise(q));
		colour = mix(shallow.rgb, deep.rgb, step(SHALLOW, depth));
		vec3 line = mix(ink_color.rgb, deep.rgb, 0.25);
		colour = mix(colour, ink_color.rgb, streak * 0.35);
		float shore = 1.0 - smoothstep(EDGE * 0.6, EDGE, depth);
		colour = mix(colour, line, shore);
		EMISSION = colour * (1.0 - shore) * 0.8;
	} else if (mode == 0) {
		// The bands, by depth.
		colour = depth < SHALLOWS ? shallow.rgb : (depth < MID ? mid.rgb : deep.rgb);
		// The caustic net: two layers of cells, drifting apart and bent by one slow noise in
		// different ways, so the net deforms as it goes.
		float bend = texture(marks, p / BEND_TILE + vec2(anim_time, -0.7 * anim_time) * BEND_SPEED).a - 0.5;
		vec2 first = p / CAUSTIC_TILE + along * anim_time * CAUSTIC_SPEED / CAUSTIC_TILE + bend * BEND * vec2(1.0, 0.6);
		vec2 second = vec2(dot(p, across), dot(p, along)) / (CAUSTIC_TILE * CAUSTIC_SECOND)
			- vec2(0.0, anim_time * CAUSTIC_SPEED * 0.8 / CAUSTIC_TILE) + bend * BEND * vec2(-0.6, 1.0) + 0.41;
		float d1 = texture(marks, first).g * CAUSTIC_REACH;
		float d2 = texture(marks, second).g * CAUSTIC_REACH * CAUSTIC_SECOND;
		float net = max(band_line(d1, max(CAUSTIC_WIDTH, fwidth(d1) * CAUSTIC_PX)),
			0.75 * band_line(d2, max(CAUSTIC_WIDTH, fwidth(d2) * CAUSTIC_PX)));
		// Its strength: in broad patches on the bending noise (calm stretches where it nearly fades,
		// lively ones), strongest over the shallows and fainter out in the deep, and a little fainter
		// when the camera is far out, so a wide sea is not one even web.
		float lively = mix(CALM, 1.0, smoothstep(-0.12, 0.12, bend));
		float by_depth = depth < SHALLOWS ? 1.0 : (depth < MID ? NET_MID : NET_DEEP);
		float far_out = 1.0 - FAR_FADE * smoothstep(FAR_ZOOM.x, FAR_ZOOM.y, fwidth(p.x));
		colour = mix(colour, mix(colour, edge.rgb, CAUSTIC_SHOW),
			net * smoothstep(0.15, 0.4, depth) * lively * by_depth * far_out);
		// Crests in loose rows across the drift, travelling with it, over the open water: a white
		// scallop with a darker lip just behind it.
		vec2 crest_uv = vec2(dot(p, across), -dot(p, along)) / CREST_TILE + vec2(0.0, anim_time * CREST_SPEED / CREST_TILE);
		float crest = texture(marks, crest_uv).r;
		float lip = texture(marks, crest_uv - vec2(0.0, LIP / CREST_TILE)).r;
		float crests_show = smoothstep(0.5, 0.9, depth) * (1.0 - smoothstep(3.0, 5.0, fwidth(crest_uv.x) * 512.0));
		float crest_on = 1.0 - band_line(crest, 0.5);
		float lip_on = 1.0 - band_line(lip, 0.5);
		colour = mix(colour, mix(colour, ink_color.rgb, LIP_DARK), lip_on * (1.0 - crest_on) * crests_show);
		colour = mix(colour, mix(edge.rgb, colour, 0.1), crest_on * crests_show);
		// Two or three foam rings running in towards the shore, past the foam line.
		float lap = 0.5 + 0.5 * sin(anim_time * LAP_SPEED + bend * 12.0);
		float foam = FOAM + FOAM_LAP * lap + SCALLOP_PUSH * texture(marks, p / SCALLOP_TILE).b;
		float ring_phase = fract(depth / RING_SPACING + anim_time * RING_SPEED);
		float ring = band_line(ring_phase, RING_WIDTH) * step(foam + 0.05, depth)
			* (1.0 - smoothstep(RING_REACH * 0.6, RING_REACH, depth));
		colour = mix(colour, edge.rgb, ring * 0.8);
		// The foam line at the shore, its outer edge scalloped and lapping, and an ink edge where the
		// water meets the land.
		colour = mix(colour, edge.rgb, band_line(depth, foam));
		colour = mix(colour, ink_color.rgb, 1.0 - smoothstep(0.015, 0.03, depth));
	} else if (mode == 2) {
		vec2 near_uv;
		vec2 far_uv;
		float angle;
		cloud_uvs(p, along, near_uv, far_uv, angle);
		vec4 near = texture(clouds, near_uv);
		vec4 far = texture(clouds, far_uv);
		// At the shelf's foot the deck closes up round the land.
		bool shelf = depth < SHELF_CLOSE;
		bool on_near = near.b > 0.5;
		bool on_far = far.b > FAR_COVER;
		if (!on_near && !on_far && !shelf) {
			discard;
		}
		vec4 billow = on_near ? near : (on_far ? far : vec4(0.5, 0.5, 1.0, 0.0));
		// The billow's lean, from the marks' space to the world's (the swirl turned it), as a dome's
		// normal; its tones by the light (cloud_tone), not the toon's bands, which light the deck as
		// flat ground, its cast shadows on it.
		vec2 lean = billow.rg * 2.0 - 1.0;
		float c = cos(-angle);
		float s = sin(-angle);
		vec2 out_world = vec2(c * lean.x - s * lean.y, s * lean.x + c * lean.y);
		vec3 n = normalize(vec3(out_world.x, ROUND * sqrt(max(1.0 - dot(lean, lean), 0.0)), out_world.y));
		vec3 base = mix(shallow.rgb, mid.rgb, on_near ? NEAR_SHADE : FAR_SHADE);
		colour = cloud_tone(base, n, sun_across);
		// Rims, where a billow's lean reaches within RIM_WIDTH of its edge (or jumps to the billow behind),
		// and the curls: ink on the side away from the light, the body tone on the lit side.
		float reach = length(lean);
		float fw = min(fwidth(reach), 0.05);
		float rim_line = smoothstep(1.0 - RIM_WIDTH - fw, 1.0 - RIM_WIDTH + fw, reach);
		float facing = dot(n, normalize(vec3(sun_across.x, SUN_RISE, sun_across.y)));
		vec3 rim = mix(mix(colour, ink_color.rgb, RIM_INK), mix(colour, mid.rgb, RIM_LIT), smoothstep(0.35, 0.55, facing));
		colour = mix(colour, rim, max(rim_line, billow.a));
	} else if (mode == 4) {
		// A cloud bank's lobe: its tint toned by the light as the deck's billows are; lit as flat
		// ground by the toon, so it takes cast shadows.
		colour = cloud_tone(COLOR.rgb, normalize(world_normal), sun_across);
		NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	} else {
		// The bands: long, along the drift, wound round the eddies harder than the deck above,
		// wavering, the waver streaming with the wind.
		float unused;
		vec2 q = swirl(p, BAND_TURN, unused);
		float waver = texture(marks, (q - along * anim_time * BAND_SPEED) / 80.0).a;
		float v = fract((dot(q, across) / BAND + BAND_WAVER * waver) * 0.5);
		float second = smoothstep(0.5 - BAND_SOFT, 0.5, v) * (1.0 - smoothstep(1.0 - BAND_SOFT, 1.0, v));
		colour = mix(deep.rgb, deep_band.rgb, second);
		// The deck above's shadow, cast away from the light.
		vec2 near_uv;
		vec2 far_uv;
		float angle;
		cloud_uvs(p + normalize(sun_across) * cloud_drop / SUN_RISE, along, near_uv, far_uv, angle);
		float covered = max(step(0.5, texture(clouds, near_uv).b), step(FAR_COVER, texture(clouds, far_uv).b));
		colour = mix(colour, colour * CLOUD_SHADOW, covered);
	}
	ALBEDO = colour;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}
