// A planet's ground pattern over its marks (BaseView, from its Biome; docs/reference/art-style.md,
// **A planet's land**), shared by the ground and the terrain, in world space on the field's cells
// carried outwards, so it runs on unbroken under the kerb. The home sets none of it: its strengths
// are 0 and nothing here is drawn.
// - Ripples: crests across `ripple_dir`, `ripple.y` units apart, wandering by `ripple.w` periods on a
//   value noise, each a dark band `ripple.z` of the period wide with a light band after it, broken
//   into strokes on a value noise of each ripple's own: wind ripples, tide lines, cloud streaks.
// - Veins: the zero lines of two value noises, `veins.y` units across and 0.43 of that, thickened to
//   `veins.z` of the noise's range, in `vein_color`, lit from within by `veins.w` (lava seams): cracks,
//   roots, mycelium.
// Both fade out where their lines would fall under a pixel or two, so they never shimmer.
// Needs field_marks.gdshaderinc's value_noise.

uniform vec4 ripple = vec4(0.0);
uniform vec2 ripple_dir = vec2(1.0, 0.0);
uniform vec4 veins = vec4(0.0);
uniform vec4 vein_color : source_color = vec4(0.106, 0.102, 0.18, 1.0);

vec3 ground_pattern(vec3 albedo, vec2 p, vec3 light, vec3 dark, inout vec3 emission) {
	if (ripple.x > 0.0) {
		float phase = dot(p, ripple_dir) / ripple.y + ripple.w * (2.0 * value_noise(p / 4.0) - 1.0);
		float fw = max(fwidth(phase), 0.0001);
		float t = fract(phase);
		float crest = 1.0 - smoothstep(ripple.z - fw, ripple.z + fw, t);
		float lit = smoothstep(ripple.z - fw, ripple.z + fw, t) * (1.0 - smoothstep(2.0 * ripple.z - fw, 2.0 * ripple.z + fw, t));
		float strokes = smoothstep(0.3, 0.45, value_noise(p / 1.7 + floor(phase) * 13.0));
		float shows = ripple.x * strokes * (1.0 - smoothstep(0.2, 0.4, fw));
		albedo = mix(albedo, dark, crest * shows);
		albedo = mix(albedo, light, lit * shows * 0.6);
	}
	if (veins.x > 0.0) {
		float a = abs(2.0 * value_noise(p / veins.y) - 1.0);
		float b = abs(2.0 * value_noise(p / (veins.y * 0.43) + 17.0) - 1.0);
		float fa = max(fwidth(a), 0.0001);
		float fb = max(fwidth(b), 0.0001);
		float line = max(1.0 - smoothstep(veins.z - fa, veins.z + fa, a),
			0.6 * (1.0 - smoothstep(veins.z * 0.7 - fb, veins.z * 0.7 + fb, b)));
		line *= veins.x * (1.0 - smoothstep(veins.z * 0.5, veins.z, fa));
		albedo = mix(albedo, vein_color.rgb, line);
		emission += vein_color.rgb * line * veins.w;
	}
	return albedo;
}
