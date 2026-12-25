shader_type canvas_item;
render_mode blend_disabled;

// A gas giant's clouds, a layer of them drawn once from the game's view (CloudSea;
// docs/reference/art-style.md, **Liquids**): a layer's layout (the top clouds': cloud_lay.gdshader's
// picture of every point's top and underside; the lower layer's: cloud_low.gdshader's, of its top)
// seen from the camera's fixed angle and lit, by the lines of the mock-up the maintainer chose from: its
// walk down each ray, its six looks for the surface's facing, its fourteen steps towards the sun for
// a cast shadow. The camera never turns and the sun never moves, so this is done once when the
// planet is built, and the game then only looks the answers up.
// mode 0, from the view: for each ray, the height it meets the cloud at, kept exactly in red and
// green (packed16 over VIEW_RANGE from VIEW_FROM; none where it meets nothing). The picture
// repeats: across it is the ground across the screen (span units), down it the ground into the
// picture (span units, squeezed by the camera's pitch so that it lies as the screen shows it). A
// texel is the ray that meets the ground's level (height 0) at its point.
// modes 1 and 2, straight down. In red: for the place on the layer's top over each point of the
// ground, how clear of the layer its way to the sun is, over 0.5 in the sun and under in the
// layer's own shadow (by the mock-up's fourteen steps; the nearest it comes, so the shadow's edge is
// found smoothly). In green, mode 1 only (the top clouds'): how clear of every cloud a ray to the
// sun from the height `cast_level` goes, over 0.5 where it is clear and under where one is in the
// way: the top clouds' shadow on what lies below.

#include "cloud_maths.gdshaderinc"

uniform sampler2D layout : filter_linear, repeat_enable;
uniform int mode = 0;
// The camera's pitch as its cotangent; towards the sun (x across the screen, y into it, z up).
uniform float u_cot = 1.428;
uniform vec3 SUN = vec3(-0.554, -0.148, 0.819);
uniform float cast_level = -16.0;

// The ground the layout spans before it repeats; nothing of the cloud stands above `high` or hangs
// below `low`. `slab` above 0: the layout holds a sheet's top only (the lower layer's), and the cloud
// is that much of it, top down. The heights the layout keeps run `kept_range` from `kept_from`.
uniform float span = 128.0;
uniform float high = 1.5;
uniform float low = -16.0;
uniform float slab = 0.0;
uniform float kept_from = -14.0;
uniform float kept_range = 20.0;

// The heights a view's picture keeps (cloud_walk.gdshader's).
const float VIEW_FROM = -32.0;
const float VIEW_RANGE = 40.0;

// The cloud at q, above 0 inside: the mock-up's top layer in its own form, the lesser of how far
// under the top and how far over the underside.
float cloud(vec3 q) {
	vec4 c = textureLod(layout, q.xy / span, 0.0);
	float top = joined8(c.rg, kept_from, kept_range);
	return min(top - q.z, q.z - (slab > 0.0 ? top - slab : joined8(c.ba, kept_from, kept_range)));
}

// How clear of the cloud a ray from q to the sun stays, by the mock-up's fourteen steps: above 0 in
// the sun, below in a cast shadow (the nearest it comes, so that between two rays the edge of a
// shadow can be found smoothly).
float sunlit(vec3 q) {
	float s = 0.35;
	vec3 r = q;
	float clear = 0.5;
	for (int i = 0; i < 14; i++) {
		r += SUN * s;
		if (r.z > high) { break; }   // nothing stands higher
		clear = min(clear, -cloud(r));
		s *= 1.22;
	}
	return max(clear, -0.5);
}

void fragment() {
	vec2 p0 = UV * span;
	if (mode != 0) {
		// The layer's own shadow.
		vec4 c = textureLod(layout, UV, 0.0);
		float top = joined8(c.rg, kept_from, kept_range);
		float own = 0.5;
		if (slab > 0.0 || top > joined8(c.ba, kept_from, kept_range)) {
			vec3 q = vec3(p0, top);
			vec3 slope = vec3(0.0);
			for (int i = 0; i < 6; i++) {
				vec3 axis = i < 2 ? vec3(1.0, 0.0, 0.0) : (i < 4 ? vec3(0.0, 1.0, 0.0) : vec3(0.0, 0.0, 1.0));
				float side = (i & 1) == 0 ? -1.0 : 1.0;
				slope -= axis * side * cloud(q + axis * side * 0.14);
			}
			own = sunlit(q + normalize(slope + 1e-6) * 0.25);
		}
		// Its shadow on what lies below.
		float cast = 0.5;
		if (mode == 1) {
			vec3 r = vec3(p0, cast_level);
			float rise = (high - cast_level) / 96.0;
			for (int i = 0; i < 96; i++) {
				r += SUN * (rise / SUN.z);
				cast = min(cast, -cloud(r));
			}
		}
		COLOR = vec4(clamp(0.5 + own, 0.0, 1.0), clamp(0.5 + cast, 0.0, 1.0), 0.0, 1.0);
	} else {
		// The ray: the point seen at height z is p0 + (0, -u_cot * z).
		float z = high;
		float prev = high + 0.45;
		vec2 kept = vec2(0.0);
		for (int i = 0; i < 220; i++) {
			float c = cloud(vec3(p0.x, p0.y - u_cot * z, z));
			if (c > 0.0) {
				float lo = z;
				float hi = prev;
				for (int j = 0; j < 9; j++) {
					float mid = 0.5 * (lo + hi);
					if (cloud(vec3(p0.x, p0.y - u_cot * mid, mid)) > 0.0) { lo = mid; } else { hi = mid; }
				}
				kept = packed16(lo, VIEW_FROM, VIEW_RANGE);
				break;
			}
			prev = z;
			z -= clamp(-c * 0.3, 0.09, 0.45);
			if (z < low) { break; }
		}
		COLOR = vec4(kept, 0.0, 1.0);
	}
}
