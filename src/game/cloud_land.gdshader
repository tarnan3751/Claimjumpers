shader_type canvas_item;
render_mode blend_disabled;

// The land's shadow on a gas giant's cloud, drawn once (CloudSea; docs/reference/art-style.md,
// **Liquids**): for each point of the ground, how far towards the sun the land's edge lies (FAR
// where none lies within 36, 144 steps: a shadow from further falls under every cloud), over the square `shore_reach` each way round the origin. The land is a
// flat-topped block with sheer sides, as the mock-up's was, so a place on the cloud is in its shadow
// when its ray to the sun is still under the land's level where it comes to the land's edge, and the
// game finds that with one lookup of this. Kept in two 8-bit channels (split8 over FAR).

#include "cloud_maths.gdshaderinc"

uniform sampler2D shore_map : filter_linear, repeat_disable;
uniform float shore_reach = 128.0;
// Towards the sun across the ground (unit).
uniform vec2 sun_ground = vec2(-0.5, 0.866);

const float FAR = 64.0;
const float STEP = 0.25;

float shore(vec2 p) {
	return textureLod(shore_map, p / (2.0 * shore_reach) + 0.5, 0.0).r;
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * shore_reach;
	float found = FAR;
	float s = 0.0;
	for (int i = 0; i < 144; i++) {
		if (shore(p + sun_ground * s) < 0.0) {
			float lo = max(s - STEP, 0.0);
			float hi = s;
			for (int j = 0; j < 4; j++) {
				float mid = 0.5 * (lo + hi);
				if (shore(p + sun_ground * mid) < 0.0) { hi = mid; } else { lo = mid; }
			}
			found = hi;
			break;
		}
		s += STEP;
	}
	COLOR = vec4(split8(found, 0.0, FAR), 0.0, 1.0);
}
