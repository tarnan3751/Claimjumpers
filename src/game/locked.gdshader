shader_type canvas_item;

// A locked build card's picture (Hud._refresh_entries; docs/reference/hud.md, **Cards**): drawn at
// full alpha, its color half way to its own gray, the gray leaning a little toward the panels'
// violet, so the building still reads but plainly is not on offer yet.

const float DESATURATE = 0.5;
const vec3 VIOLET = vec3(0.84, 0.82, 1.0);

void fragment() {
	float gray = dot(COLOR.rgb, vec3(0.299, 0.587, 0.114));
	COLOR.rgb = mix(COLOR.rgb, gray * VIOLET, DESATURATE);
}
