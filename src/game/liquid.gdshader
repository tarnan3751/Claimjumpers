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
//   against each other;
// - 1, lava: lit from within, a dark crust line at the shore and dark crust streaks;
// - 2, a cloud sea's deep (BaseView._build_deep), under its clouds (CloudSea): the giant's own
//   colours in long soft bands streaming with the wind and wound round two eddies. The clouds
//   cover it but for the frames in which their pictures are made.
// The water's marks (assets/textures/liquid_marks.png, tools/gen_textures.gd): R unused, G the
// caustic net's distance to its cells' edges, B the foam's scallops, A a smooth noise. Fragment
// cost: water 4 texture taps and no value noise; a cloud sea's deep 1 tap; lava one value noise, as
// before.

#include "res://src/game/toon_common.gdshaderinc"
#include "res://src/game/field_marks.gdshaderinc"

uniform int mode = 0;
uniform sampler2D marks : filter_linear_mipmap, repeat_enable;
// Water's tones: the shallows, the mid, the open sea (the deep) and the foam; a cloud sea's deep's
// two bands (deep and deep_band).
uniform vec4 shallow : source_color = vec4(0.3, 0.5, 0.7, 1.0);
uniform vec4 mid : source_color = vec4(0.2, 0.4, 0.6, 1.0);
uniform vec4 deep : source_color = vec4(0.15, 0.3, 0.5, 1.0);
uniform vec4 deep_band : source_color = vec4(0.12, 0.25, 0.45, 1.0);
uniform vec4 edge : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 ink_color : source_color = vec4(0.106, 0.102, 0.18, 1.0);
// Along the drift, across the ground.
uniform vec2 drift = vec2(0.7, 0.7);
// The eddies a cloud sea's deep's bands wind round, (x, z) each, in world units.
uniform vec4 eddies = vec4(30.0, -40.0, -50.0, 20.0);
// The depth the vertex colour's alpha spans, in units (lava's 2, as it was; BaseView sets it).
uniform float depth_range = 3.0;

// Lava's, as it was.
const float SPEED = 0.35;
const float SHALLOW = 0.7;
const float EDGE = 0.06;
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
// A cloud sea's deep: the eddies' reach and spin, the bands' width, waver, turn round the eddies,
// speed and the soft edge between them (of a band).
const float EDDY_REACH = 18.0;
const float EDDY_SPIN = 0.05;
const float BAND = 6.0;
const float BAND_WAVER = 3.0;
const float BAND_TURN = 2.6;
const float BAND_SPEED = 0.5;
const float BAND_SOFT = 0.12;

varying vec3 world_pos;
varying float depth;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.a * depth_range;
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
	} else if (mode < 0) {
		// Never taken, and not dead code: keep it. A spatial shader that holds a discard anywhere is
		// left out of the renderer's depth prepass, as this one always was while the cloud deck
		// (removed) discarded its gaps. Without this line the water and the lava join the prepass,
		// and where they meet the land their depth ties resolve the other way: measured, 200 to
		// 2,100 pixels of a frame change along every shore and lava edge (raid_liquids' water shots
		// and the lava lands, against the build before), so water and lava would no longer render as
		// they did. It relies on the engine's rule that a shader holding a discard stays out of the
		// depth prepass, not on anything here, so an engine update could change it: after one, rerun
		// that check (raid_liquids' water shots and the lava lands, against the build before).
		discard;
	} else {
		// The bands: long, along the drift, wound round the eddies, wavering, the waver streaming
		// with the wind.
		float unused;
		vec2 q = swirl(p, BAND_TURN, unused);
		float waver = texture(marks, (q - along * anim_time * BAND_SPEED) / 80.0).a;
		float v = fract((dot(q, across) / BAND + BAND_WAVER * waver) * 0.5);
		float second = smoothstep(0.5 - BAND_SOFT, 0.5, v) * (1.0 - smoothstep(1.0 - BAND_SOFT, 1.0, v));
		colour = mix(deep.rgb, deep_band.rgb, second);
	}
	ALBEDO = colour;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}
