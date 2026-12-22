shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// The space behind the planetary system (PlanetModels.backdrop; docs/reference/art-style.md,
// **Planets**): one plane under the system, drawn in one pass. Deep space, a sparse field of small
// hard-edged stars (dots, and four-pointed sparkles for the largest), and up to seven comic nebula
// plates: lobed shapes in deep saturated colours, ink-edged, a halftone of their own lighter tone
// thickening towards their upper left. Every size of the stars, the ink and the dots is in pixels
// (from the screen-space rate of change of the plane's position), so they hold at every zoom and
// under a perspective camera. Nothing here is as bright as a planet's lit band. Nothing moves.

uniform vec4 space : source_color = vec4(0.051, 0.043, 0.102, 1.0);
uniform vec4 ink_color : source_color = vec4(0.106, 0.102, 0.18, 1.0);
uniform vec4 star_tint : source_color = vec4(0.72, 0.85, 0.91, 1.0);
// Per plate: its middle (x, z on the plane), its radius (0 for none) and the turn of its lobes.
uniform vec4 plates[7];
uniform vec4 plate_colors[7] : source_color;
uniform float seed = 0.0;

// The stars' grid in world units, the share of cells that hold one, the share of those that are
// sparkles, and their radii in pixels (a dot's, a sparkle's arm).
const float STAR_CELL = 0.7;
const float STAR_SHARE = 0.3;
const float SPARKLE_SHARE = 0.1;
const float DOT_PX = 1.1;
const float SPARKLE_PX = 4.0;
// The world units a pixel covers at which the stars are as dense as STAR_SHARE says (a view about
// 22 units high at 720 px); where a pixel covers more, they thin.
const float STAR_PX = 0.03;
// The plates' ink line and their halftone's period, in pixels at a 720 px viewport height, the
// dots' tone (the plate's colour times this), and how far the lobes bulge.
const float INK_PX = 2.2;
const float DOT_PERIOD = 6.0;
const float DOT_TONE = 1.5;
const vec2 LIT_SIDE = vec2(-0.7, -0.7);

varying vec2 plane;

void vertex() {
	plane = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7)) + seed * 0.618) * 43758.5453);
}

// The signed distance (world units, roughly) from `p` to plate `k`'s lobed edge: negative inside.
float plate_distance(vec2 p, vec4 plate) {
	vec2 d = p - plate.xy;
	float angle = atan(d.y, d.x);
	float edge = plate.z * (1.0 + 0.2 * sin(3.0 * angle + plate.w) + 0.09 * sin(5.0 * angle + 2.0 * plate.w));
	return length(d) - edge;
}

// 1 inside a halftone dot of the given coverage at this pixel, antialiased over a pixel.
float dots(vec2 frag, float viewport_height, float coverage) {
	float cells_per_px = 720.0 / (viewport_height * DOT_PERIOD);
	vec2 q = frag * cells_per_px;
	q = vec2(q.x + q.y, q.x - q.y) * 0.70710678;
	float d = length(fract(q) - 0.5);
	float radius = sqrt(coverage / PI);
	return 1.0 - smoothstep(radius - 0.5 * cells_per_px, radius + 0.5 * cells_per_px, d);
}

void fragment() {
	float px = max(length(vec2(dFdx(plane.x), dFdy(plane.x))), length(vec2(dFdx(plane.y), dFdy(plane.y))));
	px = max(px, 1e-5);
	float scale = VIEWPORT_SIZE.y / 720.0;
	vec3 colour = space.rgb;
	float covered = 0.0;
	for (int k = 0; k < 7; k++) {
		vec4 plate = plates[k];
		if (plate.z <= 0.0) {
			continue;
		}
		float d = plate_distance(plane, plate);
		float ink = INK_PX * scale * px;
		if (d < ink) {
			vec3 fill = plate_colors[k].rgb;
			// The halftone thickens towards the lit side and the plate's middle.
			vec2 offset = (plane - plate.xy) / plate.z;
			float lean = clamp(0.5 + 0.5 * dot(offset, LIT_SIDE) + 0.35 * clamp(-d / plate.z, 0.0, 1.0), 0.0, 1.0);
			float dot_mask = dots(FRAGCOORD.xy, VIEWPORT_SIZE.y, 0.08 + 0.5 * lean * lean);
			fill = mix(fill, min(fill * DOT_TONE, vec3(0.5)), dot_mask);
			float line = smoothstep(-ink - px, -ink + px, d);
			colour = mix(fill, ink_color.rgb, line);
			covered = 1.0;
		}
	}
	// The stars: one at most a cell, off the plates' fill.
	// Where a pixel covers more of the plane than at STAR_PX (far up a perspective view), fewer of
	// the cells keep their star, so the stars stay as sparse on the screen.
	vec2 cell = floor(plane / STAR_CELL);
	float pick = hash(cell);
	float thin = min(1.0, pow(STAR_PX / px, 2.0));
	if (pick < STAR_SHARE * thin) {
		vec2 centre = (cell + 0.2 + 0.6 * vec2(hash(cell + 17.0), hash(cell + 41.0))) * STAR_CELL;
		vec2 to = (plane - centre) / (px * scale);
		float tone = 0.55 + 0.35 * hash(cell + 7.0);
		float star;
		if (pick < STAR_SHARE * thin * SPARKLE_SHARE) {
			vec2 a = abs(to);
			float arm = max(1.0 - smoothstep(0.0, 1.0, min(a.x, a.y) - 0.3 * (SPARKLE_PX - max(a.x, a.y)) * 0.25), 0.0);
			star = (max(a.x, a.y) < SPARKLE_PX ? arm : 0.0);
			star = max(star, 1.0 - smoothstep(DOT_PX, DOT_PX + 1.0, length(to)));
		} else {
			star = 1.0 - smoothstep(DOT_PX * (0.7 + 0.6 * hash(cell + 3.0)), DOT_PX * (0.7 + 0.6 * hash(cell + 3.0)) + 1.0,
				length(to));
		}
		colour = mix(colour, star_tint.rgb * tone, star * (1.0 - 0.6 * covered));
	}
	ALBEDO = colour;
}
