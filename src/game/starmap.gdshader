shader_type canvas_item;

// The system map's way in and out (SystemMap, docs/reference/hud.md, **System map**): the star map
// switching on over the base. A rectangle centred on the screen, `opening` pixels across and tall,
// shows the system inside, under a cyan tint and dark scanlines (`tint`), with a bright cyan edge
// and its glow along its top and bottom (`glow`); outside it the base, dimmed under ink (`dim`).
// One side is live, under this rect, and the other a still picture of the screen (`picture`, read
// at SCREEN_UV): `side` 1 the base is the picture (the way in), 2 the system is (the way out), 0
// there is none (a quick open's fade from ink: the opening shut, `dim` 1 to 0). Drawn on a
// ColorRect over the whole screen; `size` is its size and `scale` its height over 720, the sizes
// below being the mock's at 720 px tall.

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec2 opening = vec2(0.0, 0.0);
uniform float scale = 1.0;
uniform float dim = 0.0;
uniform float tint = 0.0;
uniform float glow = 0.0;
uniform int side = 0;
uniform sampler2D picture : filter_nearest;
uniform vec4 ink : source_color = vec4(0.051, 0.039, 0.102, 1.0);
uniform vec4 cyan : source_color = vec4(0.243, 0.863, 1.0, 1.0);

// The tint's and the scanlines' strengths at their fullest; a scanline's pitch (dark for half of
// it); the edge's thickness, the glow's spread and its strength at the edge; the least width the
// opening shows at.
const float TINT = 0.45;
const float SCAN = 0.22;
const float PITCH = 4.0;
const float EDGE = 5.0;
const float SPREAD = 12.0;
const float HALO = 0.5;
const float SHOWS = 2.0;

void fragment() {
	vec2 at = abs(UV * size - size * 0.5);
	vec2 half_open = opening * 0.5;
	bool shows = opening.x >= SHOWS * scale;
	bool inside = shows && at.x <= half_open.x && at.y <= half_open.y;
	// Premultiplied: the colour laid over what is under the rect, and its coverage.
	vec3 colour = vec3(0.0);
	float cover = 0.0;
	if (inside) {
		// Scanlines a whole number of the screen's pixels apart.
		float pitch = max(2.0, floor(PITCH * scale / (SCREEN_PIXEL_SIZE.y * size.y) + 0.5));
		float scan = mod(FRAGCOORD.y, pitch) < pitch * 0.5 ? SCAN * tint : 0.0;
		float wash = TINT * tint;
		colour = cyan.rgb * wash * (1.0 - scan) + ink.rgb * scan;
		cover = 1.0 - (1.0 - wash) * (1.0 - scan);
		if (side == 2) {
			colour += texture(picture, SCREEN_UV).rgb * (1.0 - cover);
			cover = 1.0;
		}
	} else if (side == 1) {
		colour = mix(texture(picture, SCREEN_UV).rgb, ink.rgb, dim);
		cover = 1.0;
	} else {
		colour = ink.rgb * dim;
		cover = dim;
	}
	if (shows && glow > 0.0) {
		// The edges: solid on the top and bottom lines, a soft halo round them.
		float dx = max(at.x - half_open.x, 0.0);
		float dy = max(abs(at.y - half_open.y) - EDGE * 0.5 * scale, 0.0);
		float reach = length(vec2(dx, dy));
		float spread = SPREAD * scale;
		float edge = reach <= 0.0 ? 1.0 : HALO * exp(-reach * reach / (2.0 * spread * spread));
		float light = edge * glow;
		colour = cyan.rgb * light + colour * (1.0 - light);
		cover = light + cover * (1.0 - light);
	}
	COLOR = vec4(cover > 0.0 ? colour / cover : vec3(0.0), cover);
}
