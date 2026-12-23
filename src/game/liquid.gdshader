shader_type spatial;
render_mode ambient_light_disabled;

// A planet's liquid round its land (BaseView._build_liquid; docs/reference/art-style.md, **A
// planet's land**): a flat sheet at the liquid's level, only where the ground lies under it, never
// under the field. Its vertex colour's alpha is how deep the ground lies below the surface there
// (in units, up to 2), so its shore is known without reading the depth buffer. In flat comic
// bands: the shallows lighter, the deep darker, a foam or crust line where the shore meets it, and
// slow streaks drifting on the animation clock. `mode` 0 is water (lit, a white foam line), 1 lava
// (lit from within: glowing, a dark crust line at the shore and dark crust streaks), 2 a cloud sea
// (pale, soft bands, no line).

#include "res://src/game/toon_common.gdshaderinc"
#include "res://src/game/field_marks.gdshaderinc"

uniform int mode = 0;
uniform vec4 shallow : source_color = vec4(0.3, 0.5, 0.7, 1.0);
uniform vec4 deep : source_color = vec4(0.15, 0.3, 0.5, 1.0);
uniform vec4 edge : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 ink_color : source_color = vec4(0.106, 0.102, 0.18, 1.0);
// Along the streaks' drift, across the ground, and their speed in units a second.
uniform vec2 drift = vec2(0.7, 0.7);
const float SPEED = 0.35;
// Depths, in units, at which the shallows give way to the deep, and the shore line's width.
const float SHALLOW = 0.7;
const float EDGE = 0.06;

varying vec3 world_pos;
varying float depth;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	depth = COLOR.a * 2.0;
}

void fragment() {
	vec2 p = world_pos.xz;
	vec2 flow = p - drift * anim_time * SPEED;
	// Streaks: long, thin bands of value noise stretched along the drift.
	vec2 along = normalize(drift);
	vec2 q = vec2(dot(flow, along) * 0.3, dot(flow, vec2(-along.y, along.x)) * 2.2);
	float streak = step(0.84, value_noise(q)) * (mode == 2 ? 0.0 : 1.0);
	float band = step(0.5, value_noise(p / 9.0 + vec2(anim_time * 0.01, 0.0)));
	vec3 colour = mix(shallow.rgb, deep.rgb, step(SHALLOW, depth));
	if (mode == 2) {
		colour = mix(shallow.rgb, deep.rgb, band * 0.6 + step(SHALLOW * 2.0, depth) * 0.4);
	}
	vec3 line = mode == 1 ? mix(ink_color.rgb, deep.rgb, 0.25) : edge.rgb;
	colour = mix(colour, mode == 1 ? ink_color.rgb : edge.rgb, streak * (mode == 1 ? 0.35 : 0.5));
	float shore = 1.0 - smoothstep(EDGE * 0.6, EDGE, depth);
	if (mode != 2) {
		colour = mix(colour, line, shore);
	}
	ALBEDO = colour;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
	if (mode == 1) {
		EMISSION = colour * (1.0 - shore) * 0.8;
	}
}
