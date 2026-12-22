shader_type canvas_item;

// The system map's wipe (SystemMap, docs/reference/hud.md, **System map**): an iris in the HUD's
// ink and action style. Ink everywhere outside a starburst round `centre`, its points `reach`
// pixels out at most, with a yellow band and an ink line along its edge, and the ink's halftone
// dots thinning away from it. `reach` 0 is all ink; past the screen's corners nothing shows.
// Drawn on a ColorRect over the whole screen; `size` is its size in pixels.

uniform vec2 size = vec2(1280.0, 720.0);
uniform vec2 centre = vec2(640.0, 360.0);
uniform float reach = 2000.0;
uniform vec4 ink : source_color = vec4(0.051, 0.039, 0.102, 1.0);
uniform vec4 band : source_color = vec4(1.0, 0.882, 0.208, 1.0);

// The burst's points, how deep its notches cut (a share of the reach), its turn; the band's and
// the line's widths, and the dots' period and how far out they reach.
const float POINTS = 12.0;
const float NOTCH = 0.16;
const float TURN = 0.26;
const float BAND = 14.0;
const float LINE = 5.0;
const float DOT_PERIOD = 12.0;
const float DOT_REACH = 120.0;

void fragment() {
	// The rect's modulate comes in through COLOR: a quick opening fades the iris out by it.
	float fade = COLOR.a;
	vec2 at = UV * size - centre;
	float angle = atan(at.y, at.x) + TURN;
	// A sawtooth round the burst: 1 at a point, 0 in a notch.
	float saw = abs(fract(angle * POINTS / 6.2831853) * 2.0 - 1.0);
	float edge = reach * (1.0 - NOTCH * saw);
	float past = length(at) - edge;
	vec4 colour = vec4(0.0);
	if (past > -BAND - LINE) {
		colour = band;
	}
	if (past > -LINE) {
		colour = ink;
	}
	if (past > 0.0) {
		// The ink beyond, with lighter halftone dots near the edge fading out.
		vec2 cell = mod(UV * size, DOT_PERIOD) - DOT_PERIOD * 0.5;
		float dot_radius = DOT_PERIOD * 0.32 * clamp(1.0 - past / DOT_REACH, 0.0, 1.0);
		colour = length(cell) < dot_radius ? mix(ink, band, 0.18) : ink;
	}
	COLOR = vec4(colour.rgb, colour.a * fade);
}
