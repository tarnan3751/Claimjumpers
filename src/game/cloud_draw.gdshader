shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

// A gas giant's cloud sea, on the screen (CloudSea): the walk's picture (cloud_walk.gdshader) inked
// and drawn over the whole view, each pixel at the depth its ray met the cloud at, so the game's own
// land, buildings and troops stand in front of it wherever they are nearer. The ink is the mock-up's
// second pass as it stood: a line wherever the height the rays met breaks between a pixel and its
// neighbours (one form standing before another), as strong as the strongest of the five takes it.
// Where the walk met land the pixel is left to the game's land.

uniform sampler2D walk : filter_nearest, repeat_disable;
uniform vec3 INK = vec3(0.106, 0.102, 0.18);
// The walk's camera (cloud_walk.gdshader's).
uniform vec2 u_res = vec2(1280.0, 720.0);
uniform float u_zoom = 24.0;
uniform vec2 u_focus = vec2(0.0);
uniform vec2 ACROSS = vec2(0.7071, 0.7071);
uniform vec2 AWAY = vec2(-0.7071, 0.7071);
uniform float u_sin = 0.5;
uniform float u_cot = 1.732;
// 1 where the renderer keeps depth from 0 to 1 over clip space's -1 to 1 (GL Compatibility, the
// game's); 0 where clip space's own is kept.
uniform float depth_flip = 1.0;
// How far the whole sea lies under the mock-up's (cloud_walk.gdshader's).
uniform float sink = 0.7;

const float BOTTOM = -26.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 0.5, 1.0);
}

// A texel of the walk: its colour, the strength its ink is taken at, the height its ray met, its code.
void texel(ivec2 at, ivec2 size, out vec3 colour, out float strength, out float z, out float code) {
	vec4 c = texelFetch(walk, clamp(at, ivec2(0), size - 1), 0);
	code = floor(c.r * 0.5 + 0.01);
	colour = vec3(c.r - 2.0 * code, c.g, c.b);
	strength = code > 2.5 ? 0.8 : (code > 1.5 ? 1.0 : (code > 0.5 ? 0.15 : 0.0));
	z = c.a;
}

void fragment() {
	ivec2 size = textureSize(walk, 0);
	ivec2 at = ivec2(SCREEN_UV * vec2(size));
	vec3 colour;
	vec3 other;
	float code;
	float skip;
	float sc;
	float sl;
	float sr;
	float sd;
	float su;
	float zc;
	float zl;
	float zr;
	float zd;
	float zu;
	texel(at, size, colour, sc, zc, code);
	texel(at - ivec2(1, 0), size, other, sl, zl, skip);
	texel(at + ivec2(1, 0), size, other, sr, zr, skip);
	texel(at - ivec2(0, 1), size, other, sd, zd, skip);
	texel(at + ivec2(0, 1), size, other, su, zu, skip);
	if (code > 2.5) {
		discard;
	}
	float lap = max(abs(zl + zr - 2.0 * zc), abs(zd + zu - 2.0 * zc));
	float take = max(sc, max(max(sl, sr), max(sd, su)));
	float e = smoothstep(0.45, 0.9, lap) * take;
	vec3 shown = mix(colour, INK, e);
	// The picture holds display values, and this renderer puts an unshaded colour on the screen as
	// it is given.
	ALBEDO = shown;
	// The depth of the place the ray met.
	float hit = zc + BOTTOM - sink;
	vec2 s = vec2((SCREEN_UV.x - 0.5) * u_res.x / u_res.y, 0.5 - SCREEN_UV.y);
	vec2 p = u_focus + (s.x * ACROSS + (s.y / u_sin) * AWAY) * u_zoom - AWAY * u_cot * hit;
	vec4 clip = PROJECTION_MATRIX * VIEW_MATRIX * vec4(p.x, hit, p.y, 1.0);
	float depth = clip.z / clip.w;
	DEPTH = mix(depth, depth * 0.5 + 0.5, depth_flip);
}
