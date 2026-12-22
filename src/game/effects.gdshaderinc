// The surface flags a kit mesh carries in UV2.y and the time-driven effects they turn on
// (docs/reference/art-style.md, **Animation**), shared by toon.gdshader (through
// toon_common.gdshaderinc), ink.gdshader and holo.gdshader, so an outline follows its part and a
// hologram moves like any other. The flags are bits of the integer in UV2.y; a part's phase, 0 to
// 1 in 1/254 steps, is in COLOR.a (surf_phase) and offsets its effect's cycle. No per-instance
// uniforms: every instance of a mesh animates alike, from anim_time, but for a battle's MultiMesh
// instances, whose custom data carries their gait, hit flash and fade (effect_gait, below), and for
// MOVE parts, which hold still on a held building's own material copies (MOVE_HELD, move_clock,
// below).

// The game's animation clock in seconds, wrapping every hour: main.gd sets it once a frame from
// the clock Motion.clock() returns, so the moving parts BuildingView poses keep step with these
// effects (a muzzle's BLINK on its barrel's kick). Declared under [shader_globals] in
// project.godot. Used instead of TIME, whose zero is the engine's first drawn frame.
global uniform float anim_time;
// SPREAD: how far apart, in seconds, the clocks of the buildings run (Motion.spread(), which
// main.gd sets when it changes): a building's parts (Surf.SPREAD, stamped on every building
// model's vertices) run on anim_time plus their building's spread_share times this, so identical
// buildings never move in lockstep. 0 while the harness holds the clock (Motion.fix_clock), so a
// fixed clock draws every building at that very moment. Declared under [shader_globals] in
// project.godot.
global uniform float anim_spread;

const int FLAG_UNLIT = 1;
const int FLAG_GLOSSY = 2;
const int FLAG_PULSE = 4;
const int FLAG_BLINK = 8;
const int FLAG_FLICKER = 16;
const int FLAG_FLOW = 32;
const int FLAG_FLOW_U = 64;
const int FLAG_BOB = 128;
const int FLAG_JITTER = 256;
const int FLAG_HOLO = 512;
const int FLAG_LIGHTNING = 1024;
const int FLAG_RISE = 2048;
const int FLAG_MOVE = 4096;
const int FLAG_RIG = 8192;
const int FLAG_MARCH = 16384;
const int FLAG_SPREAD = 32768;
const int FLAG_SWELL = 65536;
const int FLAG_RIBBON = 131072;
const int FLAG_RIG_DEEP = 524288;
const int FLAG_STAR = 1048576;

// PULSE: the colour swells between PULSE_LOW and 1 on a sine of PULSE_PERIOD seconds, and towards
// the top of the swell up to PULSE_WHITE of white is mixed in, so the trough stays the part's own
// colour, never a dull, switched-off one, and the peak flares.
const float PULSE_PERIOD = 1.6;
const float PULSE_LOW = 0.78;
const float PULSE_WHITE = 0.12;
// BLINK: lit BLINK_ON seconds of every BLINK_PERIOD with BLINK_WHITE of white mixed in, and at
// BLINK_LOW the rest: dimmed, still its colour.
const float BLINK_PERIOD = 1.2;
const float BLINK_ON = 0.2;
const float BLINK_LOW = 0.6;
const float BLINK_WHITE = 0.3;
// FLICKER: a new on/off draw FLICKER_RATE times a second, on FLICKER_ON of the time.
const float FLICKER_RATE = 24.0;
const float FLICKER_ON = 0.4;
// FLOW, FLOW_U: texture repeats a second per unit of (phase - 0.5).
const float FLOW_SPEED = 4.0;
// BOB: a lift along world Y of BOB_HEIGHT on a sine of BOB_PERIOD seconds.
const float BOB_PERIOD = 2.4;
const float BOB_HEIGHT = 0.08;
// JITTER: each vertex moves up to JITTER_REACH units, to a new spot JITTER_RATE times a second.
const float JITTER_RATE = 20.0;
const float JITTER_REACH = 0.04;
// LIGHTNING: with FLICKER and JITTER, a lightning arc's slower crackle, the same on every arc: a
// new on/off draw LIGHTNING_FLICKER_RATE times a second, on LIGHTNING_ON of the time, and a new
// shake LIGHTNING_JITTER_RATE times a second. On an arc's ribbons (RIBBON, LowPolyMesh.ribbon, which
// only Parts.arc makes) the shake is keyed on the texture V (the length along the arc) and the
// phase, not on the vertex, so every vertex at one corner of the arc moves together and its
// ribbons never part, and across them (U, 0 to 1) the toon shader whitens it towards the middle by
// up to LIGHTNING_CORE: a white-hot core in a sheath of its colour. Any other lightning part (a
// battle's bolt of pipes, weld sparks) shakes by its vertices' positions as JITTER does.
const float LIGHTNING_FLICKER_RATE = 7.0;
const float LIGHTNING_ON = 0.6;
const float LIGHTNING_JITTER_RATE = 5.0;
const float LIGHTNING_CORE = 0.85;
// RISE: a climb of RISE_HEIGHT along world Y over RISE_PERIOD seconds from the part's phase, eased
// out (fast off the mouth, slowing at the top), drifting RISE_DRIFT world units sideways along a
// straight line by the top, then a restart (holo.gdshader fades it in at the start and out by the
// top, so the restart does not show). With SWELL (smoke, Parts.puffs) the part also swells, each
// vertex pushed out along its normal by up to SWELL_GROW world units, and drifts SWELL_DRIFT
// instead, turned about Y by its phase times SWELL_TURN turns and growing with the square of the
// climb, so the puffs of one stack fan out at the top; on the hologram surface it is denser than a
// hologram (holo.gdshader's SMOKE_ALPHA), so a puff reads as smoke at the play camera.
const float RISE_PERIOD = 3.0;
const float RISE_HEIGHT = 0.7;
const vec3 RISE_DRIFT = vec3(0.12, 0.0, 0.08);
const float SWELL_GROW = 0.1;
const float SWELL_DRIFT = 0.16;
const float SWELL_TURN = 2.4;

int surf_flags(vec2 uv2) {
	return int(uv2.y + 0.5);
}

bool has_flag(int flags, int bit) {
	return (flags & bit) != 0;
}

// A part's phase from its vertex colour's alpha, which holds it in 254 steps (LowPolyMesh._emit
// writes (round(phase * 254) + 0.25) / 255, the same byte whether the store rounds or truncates),
// so 0.5, a FLOW part standing still, comes back exactly.
float surf_phase(vec4 colour) {
	return round(colour.a * 255.0) / 254.0;
}

float effect_hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

// SPREAD: a building's bucket of anim_spread, 0 to SPREAD_BUCKETS - 1, from where it stands: the
// cell under its origin (the floor of x and z plus a quarter, so a footprint's centre, on a whole
// or a half unit, is never on a cell's edge) through an integer hash, which Motion.spread_bucket
// mirrors exactly on the CPU. A building's body and outline stand over its cell. A moving part's
// node, whose origin may stand over another cell as it turns or rides, is marked with its
// building's bucket instead (Motion.mark: its local x stretched by (bucket + 1) / 16384), which
// spread_share reads first, as the ratio of its basis's first two columns, so every node of a
// building runs on the building's clock, the clock BuildingView poses it at.
const int SPREAD_BUCKETS = 128;
const float MARK_STEPS = 16384.0;

int spread_bucket(vec3 origin) {
	ivec2 cell = ivec2(floor(origin.xz + 0.25));
	uint h = (uint(cell.x + 1024) * 73856093u) ^ (uint(cell.y + 1024) * 19349663u);
	h = h ^ (h >> 15u);
	h = h * 2246822519u;
	h = h ^ (h >> 13u);
	return int(((h & 65535u) * uint(SPREAD_BUCKETS)) >> 16u);
}

// The instance's share of anim_spread, 0 to 1: its mark's bucket, else its cell's.
float spread_share(mat4 model) {
	int mark = int(round((length(model[0].xyz) / length(model[1].xyz) - 1.0) * MARK_STEPS));
	int bucket = mark >= 1 && mark <= SPREAD_BUCKETS ? mark - 1 : spread_bucket(model[3].xyz);
	return float(bucket) / float(SPREAD_BUCKETS);
}

// The clock a vertex's effects and moves run on: anim_time, offset on a building's parts (SPREAD)
// by its share of anim_spread.
float effect_clock(int flags, mat4 model) {
	if (!has_flag(flags, FLAG_SPREAD) || anim_spread <= 0.0) {
		return anim_time;
	}
	return anim_time + spread_share(model) * anim_spread;
}

// MOVE (LowPolyMesh.set_motion and stamp_motion, Motion.channel0 and channel3): a part that moves
// about its pivot as Motion.transform_at moves a moving part's node, a building's idle part folded
// into its body (BuildingModels) or a unit's rotor. Per vertex, CUSTOM0 is the pivot (xyz, in the
// mesh's space) and a code, (kind * 4 + easing) * 2 + phase, the phase 0 to 1; CUSTOM3 is the axis
// times the magnitude (xyz: a SPIN's radians a second, a SWING's amplitude in radians, a SLIDE's in
// units) and the period in seconds (w; a SPIN's is unused). The kinds and the easings are Motion's,
// in its order: SPIN, SWING, SLIDE; LINEAR, SMOOTH, HAMMER, RECOIL. A mesh with no moving part
// carries neither channel, so they are read only under the flag.
//
// The part moves on move_clock(hold, clock): its clock (effect_clock), or while a held copy's
// move_hold is set (not 0) that time, on the building's own clock, at which it holds its pose
// (BuildingView, while the building is busy, disabled or lifted); its surface effects run on its
// clock either way. Its FLICKER and JITTER act in its own space, before
// it moves, and its BOB and RISE after, as on a moving part's node (move_after_flags).
// The hold: a shader that defines MOVE_HELD before including this file (toon_move, ink_move and
// holo_move) declares the move_hold uniform, a plain material uniform set on a held building's own
// copies of its materials (MaterialKit.moving), and moves its parts on move_clock(move_hold); any
// other moves them on the clock alone. No instance uniform: those take a block of the global shader
// buffer per instance, which runs out (255 instances on the development Mac, fewer on a phone) and
// is not given back when the material changes.
#ifdef MOVE_HELD
uniform float move_hold = 0.0;
#define MOVE_HOLD move_hold
#else
#define MOVE_HOLD 0.0
#endif

// A construction site's model (BuildingView, MaterialKit.site): a shader that defines REVEAL
// declares reveal_y, the world height the building is built up to, and draws only what is below it
// (site_overlay.gdshader draws the rest as a hologram), or with reveal_above only what is above it.
// Material uniforms on the site's own copies.
#ifdef REVEAL
uniform float reveal_y = 1000.0;
// 1 on an upgrade's standing model, drawn only above reveal_y, as the next level replaces it from
// the ground up.
uniform float reveal_above = 0.0;

bool reveal_hides(float y) {
	return reveal_above > 0.5 ? y < reveal_y : y > reveal_y;
}
#endif

// GHOST_OVER (toon_ghost, ink_ghost: an invalid placement ghost): the instance is drawn GHOST_LIFT
// world units nearer the camera, along the view, which an orthographic camera does not see but the
// depth test does: the ghost shows over the building that blocks it while its own faces still hide
// each other and its outline stays on it.
const float GHOST_LIFT = 2.5;

// `vertex` (in the mesh's space) moved GHOST_LIFT towards the camera (`toward`, the view's +Z in
// the world). `model` scales uniformly.
vec3 ghost_lifted(vec3 vertex, mat4 model, vec3 toward) {
	return vertex + transpose(mat3(model)) * toward * GHOST_LIFT / dot(model[0].xyz, model[0].xyz);
}

const int MOVE_SPIN = 0;
const int MOVE_SWING = 1;
const int MOVE_EASE_LINEAR = 0;
const int MOVE_EASE_SMOOTH = 1;
const int MOVE_EASE_HAMMER = 2;

float move_clock(float hold, float clock) {
	return hold != 0.0 ? hold : clock;
}

// Motion.wave's shape at the cycle's share u, from -1 to 1 (Motion.recoil for RECOIL).
float move_wave(int easing, float u) {
	if (easing == MOVE_EASE_LINEAR) {
		return 1.0 - 4.0 * abs(u - 0.5);
	}
	if (easing == MOVE_EASE_SMOOTH) {
		return sin(TAU * u);
	}
	if (easing == MOVE_EASE_HAMMER) {
		if (u < 0.7) {
			return -1.0 + 2.0 * smoothstep(0.0, 0.7, u);
		}
		if (u < 0.8) {
			float fall = (u - 0.7) / 0.1;
			return 1.0 - 2.0 * fall * fall;
		}
		return -1.0;
	}
	if (u < 0.1) {
		float kick = u / 0.1;
		return -1.0 + 2.0 * (1.0 - (1.0 - kick) * (1.0 - kick));
	}
	if (u < 0.8) {
		return 1.0 - 2.0 * smoothstep(0.1, 0.8, u);
	}
	return -1.0;
}

// The flags effect_vertex takes after a vertex has moved: a MOVE part's FLICKER and JITTER are
// done (effect_move).
int move_after_flags(int flags) {
	return has_flag(flags, FLAG_MOVE) ? flags & ~(FLAG_FLICKER | FLAG_JITTER) : flags;
}

// The battle's per-instance state (BattleUnits and BattleEffects draw from MultiMeshes whose
// custom data reaches the shaders as INSTANCE_CUSTOM): x the gait's phase, in steps; y how much of
// the gait shows, 0 standing (or hovering) to 1 striding; z twice the unit's persona plus its hit
// (rig_hit_flash: the toon shader whitens the hit's first TROOP_FLASH_SHARE; troop_drive); w the
// fade, 0 to 1 (below 0 a living troop's turn lead, troop_drive). While a rigged unit aims, y is minus the aim's share and x the fire phase instead (RIG,
// below), and the gait shows nothing. Every other instance reads zeros, so nothing here changes it.
//
// The gait (effect_gait) is the Clash hop: once a step the model lifts GAIT_HOP off the ground on
// a half sine and lands squashed by GAIT_SQUASH, leaning forward (+Z) by GAIT_LEAN and swaying
// GAIT_SWAY to either side in turn, each a shear growing with the vertex's height, so the feet
// stay planted while the head moves most. A walker's gait (its x GAIT_HEAVY_BASE more than its
// phase, so a walker is told apart: BattleUnits) does not hop: its weight lands at each footfall,
// the model squashed by GAIT_HEAVY_SQUASH as its legs reach their full stretch, and it leans and
// sways less (GAIT_HEAVY_LEAN, GAIT_HEAVY_SWAY). While a unit aims (y < 0) it breathes, so it
// never stands frozen between shots: it swells GAIT_BREATH of each vertex's height on a sine of
// GAIT_BREATH_RATE a second and sways GAIT_BREATH_SWAY at half that rate, in its aim's share, each
// unit on a phase of its own from where it stands (`origin`, on `clock`). The hit flash whitens the colour by FLASH_WHITE at its
// height (toon.gdshader); the fade thins the outline over its last INK_FADE_FROM to 1 (ink.gdshader,
// so a fallen body keeps its line until it is gone) and a hologram's alpha (holo.gdshader), and
// poses a rigged model in its death (RIG: the die term), while BattleUnits fells the instance.
const float GAIT_HOP = 0.09;
const float GAIT_SQUASH = 0.1;
const float GAIT_LEAN = 0.16;
const float GAIT_SWAY = 0.05;
const float GAIT_HEAVY_BASE = 8.0;
const float GAIT_HEAVY_FROM = 6.0;
const float GAIT_HEAVY_SQUASH = 0.04;
const float GAIT_HEAVY_LEAN = 0.06;
const float GAIT_HEAVY_SWAY = 0.03;
const float GAIT_BREATH = 0.02;
const float GAIT_BREATH_RATE = 0.9;
const float GAIT_BREATH_SWAY = 0.012;
const float FLASH_WHITE = 0.75;
const float INK_FADE_FROM = 0.85;

vec3 effect_gait(vec3 vertex, vec4 custom, float clock, vec3 origin) {
	if (custom.y < 0.0) {
		float breath = TAU * GAIT_BREATH_RATE * clock + dot(origin.xz, vec2(0.731, 0.419));
		vec3 breathed = vertex;
		breathed.y = vertex.y * (1.0 - GAIT_BREATH * custom.y * sin(breath));
		breathed.x -= vertex.y * GAIT_BREATH_SWAY * custom.y * sin(0.5 * breath);
		return breathed;
	}
	if (custom.y == 0.0) {
		return vertex;
	}
	float stride = sin(PI * custom.x);
	float lift = abs(stride);
	vec3 moved = vertex;
	if (custom.x >= GAIT_HEAVY_FROM) {
		moved.y = vertex.y * (1.0 - GAIT_HEAVY_SQUASH * custom.y * pow(lift, 6.0));
		moved.z += vertex.y * GAIT_HEAVY_LEAN * custom.y;
		moved.x += vertex.y * GAIT_HEAVY_SWAY * custom.y * stride;
		return moved;
	}
	moved.y = vertex.y * (1.0 - GAIT_SQUASH * custom.y * (1.0 - lift)) + GAIT_HOP * custom.y * lift;
	moved.z += vertex.y * GAIT_LEAN * custom.y;
	moved.x += vertex.y * GAIT_SWAY * custom.y * stride;
	return moved;
}

// RIG (LowPolyMesh.rig, docs/reference/art-style.md, **Rig**): a vertex moved by its own joint
// (CUSTOM1: pivot xyz, channel) and then by the joint it hangs from (CUSTOM2), each by the amount
// its channel takes from the instance's state: x the gait's phase while y >= 0 (a hovering
// model's bank plus RIG_BANK_BASE, so a zero state is not a flight), the fire phase plus 2 on an
// odd shot while y < 0 (the seconds since the shot up to RIG_STRIKE_SECONDS, then that plus
// RIG_WIND_SHARE times the wind-up to the next); y the gait's share while >= 0 and minus the aim's
// share while < 0; w the
// death's fade, whose first RIG_DIE_SPAN poses the model dying (die, 0 to 1): the figures' hips
// and knees fold and their arms fling up (the aim, the arms' swing and the punch fade out under
// it), a walker's legs fold under it to a kneel, a flame goes out. Most
// channels turn about an axis through the pivot; SLIDE, SLIDE_L and SLIDE_R move by the stamp's
// vector, THRUST scales about its pivot (flickering only in battle). The channel table
// is Rig's (src/game/rig.gd), which mirrors these functions for the CPU: change both together. A
// normal is turned the same way about zero pivots, and neither moved nor scaled. A mesh with no
// rigged part carries neither channel, so they are read only under the flag.
//
// MARCH (Surf.MARCH): a rigged part of a model that is not drawn in a battle's MultiMesh (a
// building's figure), whose instance state is zero, walks on its clock instead: x the gait's
// phase 2 fract(RIG_MARCH_RATE clock), two steps a cycle, and y 1, the full gait. Under any
// other state (a battle's instance) the flag does nothing.
const int RIG_HIP_L = 1;
const int RIG_HIP_R = 2;
const int RIG_KNEE_L = 3;
const int RIG_KNEE_R = 4;
const int RIG_AIM = 5;
const int RIG_SHOULDER_L = 6;
const int RIG_SHOULDER_R = 7;
const int RIG_ELBOW_L = 8;
const int RIG_ELBOW_R = 9;
const int RIG_WHEEL = 10;
const int RIG_BANK = 12;
const int RIG_SLIDE = 13;
const int RIG_BAY_L = 14;
const int RIG_BAY_R = 15;
const int RIG_SLIDE_L = 16;
const int RIG_SLIDE_R = 17;
const int RIG_HIP_HEAVY_L = 18;
const int RIG_HIP_HEAVY_R = 19;
const int RIG_KNEE_HEAVY_L = 20;
const int RIG_KNEE_HEAVY_R = 21;
const int RIG_THRUST = 22;
const int RIG_PORT = 23;
// Radians, as Rig has them: 44, 70, 30 and 24 degrees; 35 and 30; 50 and 80; 80; 22 and 40.
const float RIG_HIP_SWING = 0.7679;
const float RIG_KNEE_BEND = 1.2217;
const float RIG_AIM_RAISE = 0.5236;
const float RIG_RECOIL_KICK = 0.4189;
const float RIG_ARM_SWING = 0.6109;
const float RIG_ELBOW_BEND = 0.5236;
const float RIG_PUNCH_SWING = 0.8727;
const float RIG_PUNCH_REACH = 1.3963;
const float RIG_BAY_OPEN = 1.3963;
const float RIG_HEAVY_HIP = 0.384;
const float RIG_HEAVY_KNEE = 0.6981;
const float RIG_STRIKE_SECONDS = 0.5;
const float RIG_WIND_SHARE = 0.49;
const float RIG_KICK_AIM = 0.12;
const float RIG_KICK_SLIDE = 0.35;
const float RIG_KICK_PAIR = 0.3;
// The wind-up's pre-roll before a shot: a barrel eases forward this share of its kick, an aimed
// group settles this much (radians, down).
const float RIG_PREROLL = 0.15;
const float RIG_SETTLE = 0.05;
// A gun carried at port arms (PORT, about its grip, under the aim group) is brought down this far
// as it aims, so it ends level; and a figure braces as it aims: its left thigh forward and its left
// knee bent, the right leg straight under it (radians).
const float RIG_PORT_DROP = 1.582;
// A carried gun's turn on its grip as its figure dies, so with the arms flung it ends along the
// fallen body, past its head, not propping it up.
const float RIG_DIE_PORT = 1.8;
const float RIG_BRACE_HIP_L = 0.3;
const float RIG_BRACE_KNEE = 0.35;
// A punch (seconds from its blow): out to its full reach by RIG_PUNCH_OUT, held to RIG_PUNCH_HOLD,
// back by RIG_PUNCH_BACK; the side whose turn it is starts cocked, and over the wind-up the other
// side cocks for the next blow: pulled back RIG_COCK_SWING at the shoulder, RIG_COCK_BEND more at
// the elbow.
const float RIG_PUNCH_OUT = 0.06;
const float RIG_PUNCH_HOLD = 0.125;
const float RIG_PUNCH_BACK = 0.33;
const float RIG_COCK_SWING = 0.44;
const float RIG_COCK_BEND = 0.52;
const float RIG_THRUST_FLUTTER = 0.2;
const float RIG_THRUST_RATE = 9.0;
const float RIG_THRUST_IDLE = 0.35;
const float RIG_BANK_BASE = 4.0;
const float RIG_MARCH_RATE = 0.6;
// The death's pose (die): its share of the fade, and radians at its end: the figures' hips (left,
// right; forward) and knees, the aim group's fling (up), each arm's fling at the shoulder and the
// elbows' straightening; a walker's hips (forward) and knees.
const float RIG_DIE_SPAN = 0.4;
const float RIG_DIE_HIP_L = 0.5;
const float RIG_DIE_HIP_R = 0.85;
const float RIG_DIE_KNEE = 1.25;
const float RIG_DIE_AIM = 2.3;
const float RIG_DIE_SHOULDER_L = 2.4;
const float RIG_DIE_SHOULDER_R = 1.7;
const float RIG_DIE_ELBOW = 0.7;
const float RIG_DIE_HEAVY_HIP = 0.6;
const float RIG_DIE_HEAVY_KNEE = 1.1;

// A walker's left thigh's reach forward at the gait's phase `x` (1 forward, -1 back; the right's is
// at x + 1): planted from x 0.5 to 1.5, it goes back at an even pace, so the foot on the ground keeps
// its place as the body moves over it; then it swings forward on a curve that leaves and meets that
// pace, a little past either end.
float rig_heavy_step(float x) {
	float u = mod(x - 0.5, 2.0);
	if (u < 1.0) {
		return 1.0 - 2.0 * u;
	}
	float t = u - 1.0;
	return -(((8.0 * t - 12.0) * t + 2.0) * t + 1.0);
}

// A shot's kick at `aim`'s share, `shot` seconds after it, easing back over `span` seconds.
float rig_kick(float aim, float shot, float span) {
	return aim * (1.0 - smoothstep(0.0, span, shot));
}

// How far `channel` moves for `state`: radians for a turning channel, the share of the vector for
// a slide, the scale for THRUST (whose pivot's x is `pivot_x`).
float rig_amount(int channel, vec4 state, float pivot_x) {
	float walk = max(state.y, 0.0);
	float s = sin(PI * state.x);
	float aim = max(-state.y, 0.0);
	float odd = state.x >= 2.0 ? 1.0 : 0.0;
	float fire = state.x - 2.0 * odd;
	float shot = min(fire, RIG_STRIKE_SECONDS);
	float wind = clamp((fire - RIG_STRIKE_SECONDS) / RIG_WIND_SHARE, 0.0, 1.0);
	float strike = smoothstep(0.0, RIG_PUNCH_OUT, shot);
	float punch = aim * strike * (1.0 - smoothstep(RIG_PUNCH_HOLD, RIG_PUNCH_BACK, shot));
	float cock_left = aim * mix(1.0 - strike, wind, odd);
	float cock_right = aim * mix(wind, 1.0 - strike, odd);
	float flying = state.y >= 0.0 && state.x >= RIG_BANK_BASE - 1.0 && state.x < GAIT_HEAVY_FROM ? 1.0 : 0.0;
	float battle = state.y < 0.0 ? 1.0 : flying;
	float die = smoothstep(0.0, RIG_DIE_SPAN, state.w);
	float live = 1.0 - die;
	if (channel == RIG_HIP_L) {
		return -RIG_HIP_SWING * walk * s - RIG_BRACE_HIP_L * aim - RIG_DIE_HIP_L * die;
	}
	if (channel == RIG_HIP_R) {
		return RIG_HIP_SWING * walk * s - RIG_DIE_HIP_R * die;
	}
	if (channel == RIG_KNEE_L) {
		return RIG_KNEE_BEND * walk * max(-s, 0.0) + RIG_BRACE_KNEE * aim + RIG_DIE_KNEE * die;
	}
	if (channel == RIG_KNEE_R) {
		return RIG_KNEE_BEND * walk * max(s, 0.0) + RIG_DIE_KNEE * die;
	}
	if (channel == RIG_AIM) {
		return -(RIG_AIM_RAISE * aim + RIG_RECOIL_KICK * rig_kick(aim, shot, RIG_KICK_AIM) - RIG_SETTLE * aim * wind) * live
			- RIG_DIE_AIM * die;
	}
	if (channel == RIG_SHOULDER_L) {
		return (RIG_ARM_SWING * walk * s - RIG_PUNCH_SWING * punch * (1.0 - odd) + RIG_COCK_SWING * cock_left) * live
			- RIG_DIE_SHOULDER_L * die;
	}
	if (channel == RIG_SHOULDER_R) {
		return (-RIG_ARM_SWING * walk * s - RIG_PUNCH_SWING * punch * odd + RIG_COCK_SWING * cock_right) * live
			- RIG_DIE_SHOULDER_R * die;
	}
	if (channel == RIG_ELBOW_L) {
		return (-RIG_ELBOW_BEND * walk * max(-s, 0.0) + RIG_PUNCH_REACH * punch * (1.0 - odd) - RIG_COCK_BEND * cock_left)
			* live + RIG_DIE_ELBOW * die;
	}
	if (channel == RIG_ELBOW_R) {
		return (-RIG_ELBOW_BEND * walk * max(s, 0.0) + RIG_PUNCH_REACH * punch * odd - RIG_COCK_BEND * cock_right) * live
			+ RIG_DIE_ELBOW * die;
	}
	if (channel == RIG_WHEEL) {
		return state.y >= 0.0 ? PI * state.x : 0.0;
	}
	if (channel == RIG_BANK) {
		return (state.x - RIG_BANK_BASE) * flying;
	}
	if (channel == RIG_SLIDE) {
		return rig_kick(aim, shot, RIG_KICK_SLIDE) - RIG_PREROLL * aim * wind;
	}
	if (channel == RIG_BAY_L) {
		return RIG_BAY_OPEN * smoothstep(0.0, 1.0, aim);
	}
	if (channel == RIG_BAY_R) {
		return -RIG_BAY_OPEN * smoothstep(0.0, 1.0, aim);
	}
	if (channel == RIG_SLIDE_L) {
		return (rig_kick(aim, shot, RIG_KICK_PAIR) - RIG_PREROLL * aim * wind) * (1.0 - odd);
	}
	if (channel == RIG_SLIDE_R) {
		return (rig_kick(aim, shot, RIG_KICK_PAIR) - RIG_PREROLL * aim * wind) * odd;
	}
	if (channel == RIG_HIP_HEAVY_L) {
		return -RIG_HEAVY_HIP * walk * rig_heavy_step(state.x) - RIG_DIE_HEAVY_HIP * die;
	}
	if (channel == RIG_HIP_HEAVY_R) {
		return -RIG_HEAVY_HIP * walk * rig_heavy_step(state.x + 1.0) - RIG_DIE_HEAVY_HIP * die;
	}
	if (channel == RIG_KNEE_HEAVY_L) {
		return RIG_HEAVY_KNEE * walk * max(cos(PI * state.x), 0.0) + RIG_DIE_HEAVY_KNEE * die;
	}
	if (channel == RIG_KNEE_HEAVY_R) {
		return RIG_HEAVY_KNEE * walk * max(-cos(PI * state.x), 0.0) + RIG_DIE_HEAVY_KNEE * die;
	}
	if (channel == RIG_PORT) {
		return RIG_PORT_DROP * aim * live + RIG_DIE_PORT * die;
	}
	if (channel == RIG_THRUST) {
		return (1.0 + RIG_THRUST_FLUTTER * battle * sin(TAU * (RIG_THRUST_RATE * anim_time + 0.37 * pivot_x))
			- RIG_THRUST_IDLE * aim) * live;
	}
	return 0.0;
}

// The axis a turning channel turns about, in the model's space: Z for the bank and the bay doors,
// X for the rest.
vec3 rig_axis(int channel) {
	if (channel == RIG_BANK || channel == RIG_BAY_L || channel == RIG_BAY_R) {
		return vec3(0.0, 0.0, 1.0);
	}
	return vec3(1.0, 0.0, 0.0);
}

// `v` (a point) and `n` (its normal) moved by the joint `joint` (pivot xyz, channel), the amount
// found once for both: turned as Godot's Basis(axis, angle) turns them, a point about the pivot.
void rig_move(inout vec3 v, inout vec3 n, vec4 joint, vec4 state) {
	int channel = int(joint.w + 0.5);
	if (channel == 0) {
		return;
	}
	float a = rig_amount(channel, state, joint.x);
	if (channel == RIG_SLIDE || channel == RIG_SLIDE_L || channel == RIG_SLIDE_R) {
		v += joint.xyz * a;
		return;
	}
	if (channel == RIG_THRUST) {
		v = joint.xyz + (v - joint.xyz) * a;
		return;
	}
	vec3 k = rig_axis(channel);
	float c = cos(a);
	float s = sin(a);
	vec3 off = v - joint.xyz;
	v = joint.xyz + off * c + cross(k, off) * s + k * dot(k, off) * (1.0 - c);
	n = n * c + cross(k, n) * s + k * dot(k, n) * (1.0 - c);
}

// The troops' rig (Rig, **the troops' rig**: the ranger, the breacher and the jet trooper): a
// vertex flagged RIG_DEEP carries four joints (CUSTOM1, CUSTOM2, CUSTOM0, CUSTOM3: its own first),
// each a joint of the figure on a channel of its style (RIG_TROOP_BASE + style * RIG_TROOP_STRIDE +
// joint) turned by three angles, X outermost, then Y, then Z (troop_angles), or scaled (the
// thrust). Its state's z is 2 persona + hit (troop_drive). The functions mirror Rig's exactly, the
// tables (TROOP_*) are its numbers: change both together; the rig scenario reads these tables back.
// BEGIN TROOP CONSTANTS (Rig's, the rig scenario checks them)
const int RIG_TROOP_BASE = 64;
const int RIG_TROOP_STRIDE = 16;
const int TROOP_JOINTS = 14;
const int TROOP_POSE_COUNT = 7;
const int TROOP_RANGER = 0;
const int TROOP_BREACHER = 1;
const int TROOP_JET = 2;
const int TJ_TORSO = 0;
const int TJ_NECK = 1;
const int TJ_SHOULDER_L = 2;
const int TJ_SHOULDER_R = 3;
const int TJ_ELBOW_L = 4;
const int TJ_ELBOW_R = 5;
const int TJ_HIP_L = 6;
const int TJ_ANKLE_R = 11;
const int TJ_GUN = 12;
const int TJ_THRUST = 13;
const int TP_AIM = 0;
const int TP_DEATH = 1;
const int TP_CROUCH = 4;
const int TP_LAUNCH = 5;
const int TP_FLY = 6;
const float TROOP_RUN_LEAN = 0.42;
const float TROOP_RUN_TWIST = 0.16;
const float TROOP_RUN_RAISE = -0.5;
const float TROOP_RUN_PUMP = 0.16;
const float TROOP_KICK_ATTACK = 0.035;
const float TROOP_KICK_SECONDS = 0.32;
const float TROOP_DIVE_KICK_SECONDS = 0.16;
const float TROOP_KICK_ARMS = 0.45;
const float TROOP_KICK_TORSO = 0.2;
const float TROOP_KICK_NECK = 0.1;
const float TROOP_KICK_SETTLE = 0.05;
const float TROOP_FLASH_LIFE = 0.09;
const float TROOP_FLINCH_TORSO = 0.7;
const float TROOP_FLINCH_TWIST = 0.8;
const float TROOP_FLINCH_NECK = 0.6;
const float TROOP_FLINCH_KNEE = 0.5;
const float TROOP_FLINCH_ARMS = 0.5;
const float TROOP_FLASH_SHARE = 0.4;
const float TROOP_BREATH = 0.035;
const float TROOP_BREATH_RATE = 0.9;
const float TROOP_FLOP = 0.12;
const float TROOP_FLOP_FROM = 0.42;
const float TROOP_FLOP_SPAN = 0.18;
const float TROOP_TWITCH = 0.1;
const float TROOP_TWITCH_FROM = 0.66;
const float TROOP_TWITCH_SPAN = 0.16;
const float TROOP_TURN_NECK = 0.6;
const float TROOP_NECK_LIFT = 0.12;
const float TROOP_TURN_TORSO = 0.3;
const float JET_WEAVE = 0.05;
const float JET_WEAVE_RATE = 0.5;
const float JET_ARM_WORK = 0.36;
const float JET_ARM_RATE = 0.86;
const float JET_SURGE = 0.45;
const float JET_TRAIL = 1.0;
const float JET_FLUTTER = 0.4;
const float JET_FLUTTER_RATE = 1.2;
const float JET_FLUTTER_SPLIT = 2.4;
const float JET_BANK_LEGS = 0.9;
const float JET_BANK_TORSO = 0.5;
const float JET_BALANCE = 0.9;
const float JET_THRUST_DRAG = 0.9;
const float JET_THRUST_HOVER = 0.25;
const float JET_FLAIL = 0.8;
const float JET_FLAIL_RATE = 2.6;
const float TROOP_CROUCH_TO = 0.25;
// A muzzle flash is built this share of its size (LowPolyMesh.STAR_BUILT), so its bounds stay the gun's.
const float STAR_BUILT = 0.02;
const float TROOP_LAUNCH_FROM = 0.3;
const float TROOP_FLY_FROM = 0.55;
// END TROOP CONSTANTS
// BEGIN TROOP TABLES (Rig.GAIT_WALK, GAIT_RUN, SWAY_WALK, TROOP_POSES; the rig scenario checks them)
const float TROOP_GAIT_WALK[18] = float[](
	0.64, 0.38, 1.45, 0.16, 0.4, 0.22,
	0.78, 0.44, 1.3, 0.3, 0.3, 0.18,
	0.0, 0.5, 0.0, 0.0, 0.0, 0.0
);
const float TROOP_GAIT_RUN[6] = float[](
	0.92, 0.36, 1.7, 0.32, 0.5, 0.25
);
const float TROOP_SWAY_WALK[21] = float[](
	0.16, 0.06, 0.2, 0.07, 0.1, 0.7, 0.6,
	0.1, 0.2, 0.2, 0.09, 0.14, 0.6, 0.7,
	0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
);
const vec3 TROOP_POSES[294] = vec3[](
	vec3(0.18, -1.196, 0.0), vec3(-0.08, 1.15, 0.0), vec3(0.238, 0.098, 0.543), vec3(-0.241, -0.249, 0.028),
	vec3(-0.77, 0.0, 0.0), vec3(-0.251, 0.0, 0.0), vec3(-0.55, 0.0, 0.08), vec3(0.45, 0.0, -0.08),
	vec3(0.6, 0.0, 0.0), vec3(0.25, 0.0, 0.0), vec3(-0.05, 0.0, 0.0), vec3(-0.7, 0.0, 0.0),
	vec3(0.31, 0.341, -1.082), vec3(0.0, 0.0, 0.0), vec3(-0.3, 0.5, 0.2), vec3(-0.4, 0.4, 0.3),
	vec3(-1.6, 0.4, 1.0), vec3(-0.6, -0.4, -1.3), vec3(-1.0, 0.0, 0.0), vec3(-1.3, 0.0, 0.0),
	vec3(-1.2, 0.0, 0.2), vec3(-0.4, 0.0, -0.3), vec3(1.6, 0.0, 0.0), vec3(0.9, 0.0, 0.0),
	vec3(0.4, 0.0, 0.0), vec3(0.2, 0.0, 0.0), vec3(1.8, 0.8, 0.9), vec3(0.0, 0.0, 0.0),
	vec3(0.6, -0.4, 0.2), vec3(0.4, -0.6, 0.0), vec3(-0.4, 0.3, 0.9), vec3(0.6, -0.3, -0.7),
	vec3(-1.3, 0.0, 0.0), vec3(-0.9, 0.0, 0.0), vec3(-1.1, 0.0, 0.15), vec3(-0.5, 0.0, -0.2),
	vec3(1.7, 0.0, 0.0), vec3(1.2, 0.0, 0.0), vec3(0.3, 0.0, 0.0), vec3(0.5, 0.0, 0.0),
	vec3(1.2, 1.0, 0.8), vec3(0.0, 0.0, 0.0), vec3(0.55, 0.4, 0.35), vec3(0.4, 0.5, -0.4),
	vec3(-0.3, 0.0, 0.9), vec3(0.6, 0.0, -0.3), vec3(-0.8, 0.0, 0.0), vec3(0.6, 0.0, 0.0),
	vec3(-1.3, 0.0, 0.25), vec3(-1.0, 0.0, -0.3), vec3(2.0, 0.0, 0.0), vec3(1.8, 0.0, 0.0),
	vec3(0.6, 0.0, 0.0), vec3(0.5, 0.0, 0.0), vec3(0.9, 1.2, -0.6), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(-0.3, 0.4, 0.2), vec3(-0.4, 0.4, 0.3), vec3(-1.5, 0.3, 0.9), vec3(-0.7, -0.3, -1.2),
	vec3(-0.9, 0.0, 0.0), vec3(-1.2, 0.0, 0.0), vec3(-1.2, 0.0, 0.2), vec3(-0.5, 0.0, -0.3),
	vec3(1.6, 0.0, 0.0), vec3(1.0, 0.0, 0.0), vec3(0.4, 0.0, 0.0), vec3(0.2, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.6, -0.3, 0.2), vec3(0.4, -0.5, 0.0),
	vec3(-0.5, 0.3, 0.9), vec3(0.5, -0.3, -0.8), vec3(-1.2, 0.0, 0.0), vec3(-0.9, 0.0, 0.0),
	vec3(-1.2, 0.0, 0.15), vec3(-0.6, 0.0, -0.2), vec3(1.8, 0.0, 0.0), vec3(1.3, 0.0, 0.0),
	vec3(0.3, 0.0, 0.0), vec3(0.5, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.6, 0.4, 0.4), vec3(0.45, 0.5, -0.4), vec3(-0.2, 0.0, 1.0), vec3(0.5, 0.0, -0.4),
	vec3(-0.6, 0.0, 0.0), vec3(0.5, 0.0, 0.0), vec3(-1.4, 0.0, 0.3), vec3(-1.1, 0.0, -0.3),
	vec3(2.1, 0.0, 0.0), vec3(1.9, 0.0, 0.0), vec3(0.6, 0.0, 0.0), vec3(0.5, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.55, 0.0, 0.0), vec3(-0.35, 0.0, 0.0),
	vec3(0.35, 0.0, 0.0), vec3(0.35, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(-0.95, 0.0, 0.06), vec3(-0.75, 0.0, -0.06), vec3(1.5, 0.0, 0.0), vec3(1.3, 0.0, 0.0),
	vec3(-0.55, 0.0, 0.0), vec3(-0.55, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.2, 0.0, 0.0), vec3(-0.55, 0.0, 0.0), vec3(-2.3, 0.0, 0.0), vec3(-2.3, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.3, 0.0, 0.0), vec3(-0.2, 0.0, 0.0),
	vec3(0.2, 0.0, 0.0), vec3(0.9, 0.0, 0.0), vec3(0.5, 0.0, 0.0), vec3(0.1, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(-0.1, 0.0, 0.0), vec3(-0.75, 0.0, 0.0),
	vec3(-1.65, 0.0, 0.0), vec3(-1.65, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.45, 0.0, 0.1), vec3(0.2, 0.0, -0.1), vec3(0.9, 0.0, 0.0), vec3(0.4, 0.0, 0.0),
	vec3(0.6, 0.0, 0.0), vec3(0.5, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(-0.12, 0.0, 0.0), vec3(0.15, 0.0, 0.0), vec3(0.1, 0.0, 0.35), vec3(-0.586, 0.45, -0.632),
	vec3(0.0, 0.0, 0.0), vec3(0.612, 0.0, 0.0), vec3(-0.35, 0.0, 0.0), vec3(-0.15, 0.0, 0.0),
	vec3(0.25, 0.0, 0.0), vec3(0.45, 0.0, 0.0), vec3(-0.2, 0.0, 0.0), vec3(-0.1, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(-0.4, 0.3, 0.3), vec3(-0.5, 0.0, 0.3),
	vec3(-1.8, 0.0, 0.8), vec3(-1.2, 0.0, -0.9), vec3(0.4, 0.0, 0.0), vec3(-0.5, 0.0, 0.0),
	vec3(-0.6, 0.0, 0.3), vec3(0.2, 0.0, -0.3), vec3(0.9, 0.0, 0.0), vec3(0.3, 0.0, 0.0),
	vec3(0.2, 0.0, 0.0), vec3(0.3, 0.0, 0.0), vec3(1.2, 0.5, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.6, -0.3, -0.3), vec3(0.5, 0.0, -0.2), vec3(-0.6, 0.0, 1.2), vec3(-2.0, 0.0, -0.5),
	vec3(-0.6, 0.0, 0.0), vec3(0.2, 0.0, 0.0), vec3(0.3, 0.0, 0.4), vec3(-0.5, 0.0, -0.4),
	vec3(0.4, 0.0, 0.0), vec3(1.0, 0.0, 0.0), vec3(0.4, 0.0, 0.0), vec3(0.1, 0.0, 0.0),
	vec3(-1.0, -0.4, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.2, 0.6, 0.5), vec3(0.3, 0.4, -0.5),
	vec3(-1.0, 0.0, 1.4), vec3(-0.8, 0.0, -1.3), vec3(0.6, 0.0, 0.0), vec3(0.6, 0.0, 0.0),
	vec3(-0.9, 0.0, 0.5), vec3(-0.2, 0.0, -0.5), vec3(1.2, 0.0, 0.0), vec3(1.3, 0.0, 0.0),
	vec3(0.5, 0.0, 0.0), vec3(0.4, 0.0, 0.0), vec3(0.8, 1.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0),
	vec3(0.0, 0.0, 0.0), vec3(0.0, 0.0, 0.0)
);
// END TROOP TABLES

struct TroopDrive {
	float x;
	float y;
	float w;
	float clock;
	float persona;
	float battle;
	float walk;
	float run;
	float aim;
	float shot;
	float wind;
	float kick;
	float flinch;
	float die;
	float live;
	int variant;
	float v1;
	float v2;
	float turn;
};

TroopDrive troop_drive(vec4 state, float clock) {
	TroopDrive d;
	d.x = state.x;
	d.y = state.y;
	d.w = state.w;
	d.clock = clock;
	d.persona = floor(state.z * 0.5);
	float hit = state.z - 2.0 * d.persona;
	d.battle = d.persona >= 1.0 ? 1.0 : 0.0;
	d.walk = clamp(state.y, 0.0, 1.0);
	d.run = clamp(state.y - 1.0, 0.0, 1.0);
	d.aim = max(-state.y, 0.0);
	float odd = state.x >= 2.0 ? 1.0 : 0.0;
	float fire = state.x - 2.0 * odd;
	d.shot = min(fire, RIG_STRIKE_SECONDS);
	d.wind = clamp((fire - RIG_STRIKE_SECONDS) / RIG_WIND_SHARE, 0.0, 1.0);
	d.kick = d.aim * smoothstep(0.0, TROOP_KICK_ATTACK, d.shot)
		* (1.0 - smoothstep(TROOP_KICK_ATTACK, TROOP_KICK_ATTACK + TROOP_KICK_SECONDS, d.shot));
	d.flinch = d.battle * hit * hit;
	d.die = smoothstep(0.0, RIG_DIE_SPAN, state.w);
	d.live = 1.0 - d.die;
	d.variant = int(d.persona) % 3;
	d.v1 = fract(d.persona * 0.618034);
	d.v2 = fract(d.persona * 0.381966 + 0.27);
	d.turn = state.w < 0.0 ? clamp((-state.w - 0.5) / 0.49, -1.0, 1.0) : 0.0;
	return d;
}

// The toon shader's white flash from a battle instance's z (2 persona + hit): the hit's first
// TROOP_FLASH_SHARE, 0 outside a battle.
float rig_hit_flash(float z) {
	float hit = z - 2.0 * floor(z * 0.5);
	return clamp((hit - (1.0 - TROOP_FLASH_SHARE)) / TROOP_FLASH_SHARE, 0.0, 1.0);
}

// A leg's gait at its cycle's share u by the six numbers of a TROOP_GAIT_* row from `at`: the hip's
// swing, the knee's bend, the ankle's pitch (Rig._gait).
vec3 troop_gait(float u, float theta, float duty, float swing, float stance, float push, float toe) {
	float s;
	float knee;
	float pitch;
	if (u < duty) {
		float p = u / duty;
		s = 1.0 - 2.0 * p;
		knee = stance * sin(PI * p);
		pitch = push * smoothstep(0.6, 1.0, p) - toe * (1.0 - smoothstep(0.0, 0.2, p));
	} else {
		float t = (u - duty) / (1.0 - duty);
		float m = -2.0 * (1.0 - duty) / duty;
		float t2 = t * t;
		float t3 = t2 * t;
		s = -(2.0 * t3 - 3.0 * t2 + 1.0) + (t3 - 2.0 * t2 + t) * m + (-2.0 * t3 + 3.0 * t2) + (t3 - t2) * m;
		knee = swing * sin(PI * t);
		pitch = mix(push, -toe, smoothstep(0.0, 0.45, t));
	}
	float hip = -asin(clamp(sin(theta) * s / cos(knee * 0.5), -0.95, 0.95)) - knee * 0.5;
	return vec3(hip, knee, pitch - hip - knee);
}

vec3 troop_pose(int style, int pose, int joint) {
	return TROOP_POSES[(style * TROOP_POSE_COUNT + pose) * TROOP_JOINTS + joint];
}

vec3 troop_dive_pose(int joint, float k) {
	float crouch = smoothstep(0.0, TROOP_CROUCH_TO, k) * (1.0 - smoothstep(TROOP_LAUNCH_FROM, 0.5, k));
	float launch = smoothstep(TROOP_LAUNCH_FROM, 0.5, k) * (1.0 - smoothstep(TROOP_FLY_FROM, 0.8, k));
	float fly = smoothstep(TROOP_FLY_FROM, 0.8, k);
	return troop_pose(TROOP_BREACHER, TP_CROUCH, joint) * crouch + troop_pose(TROOP_BREACHER, TP_LAUNCH, joint) * launch
		+ troop_pose(TROOP_BREACHER, TP_FLY, joint) * fly;
}

vec3 troop_jet(int joint, int side, float sgn, TroopDrive d, float pivot_x) {
	float flying = d.y >= 0.0 ? d.battle : 0.0;
	float drag = (d.y * 3.0 - 1.0) * flying + (1.0 - flying);
	float bank = (d.x - RIG_BANK_BASE) * flying;
	float aim = d.aim;
	float flutter = sin(TAU * JET_FLUTTER_RATE * d.clock + JET_FLUTTER_SPLIT * float(side) + d.persona);
	float beat = sin(TAU * JET_ARM_RATE * d.clock + d.persona + 1.0);
	float flail = sin(TAU * JET_FLAIL_RATE * d.clock + 2.1 * float(side) + float(joint));
	float weave = sin(TAU * JET_WEAVE_RATE * d.clock + d.persona);
	vec3 live = troop_pose(TROOP_JET, TP_AIM, joint) * aim;
	if (joint == TJ_TORSO) {
		live.z += -JET_BANK_TORSO * bank + JET_WEAVE * weave * flying;
		live.x += JET_WEAVE * 0.5 * cos(TAU * JET_WEAVE_RATE * 0.7 * d.clock + d.persona) * flying;
		live.y += TROOP_TURN_TORSO * d.turn;
		live.x += -TROOP_KICK_TORSO * d.kick - TROOP_FLINCH_TORSO * d.flinch;
		live.y += TROOP_FLINCH_TWIST * (d.v1 - 0.5) * d.flinch;
	} else if (joint == TJ_NECK) {
		live.z += JET_BANK_TORSO * 0.6 * bank - JET_WEAVE * 0.6 * weave * flying;
		live.x += TROOP_KICK_NECK * d.kick - TROOP_FLINCH_NECK * d.flinch;
		live.y += TROOP_TURN_NECK * d.turn;
	} else if (joint == TJ_SHOULDER_L) {
		live.x += JET_BALANCE * (drag - 1.0) * flying + JET_ARM_WORK * beat * flying;
		live.z += JET_BALANCE * abs(bank) + 0.08 * beat * d.battle - JET_ARM_WORK * 0.25 * weave * flying;
	} else if (joint == TJ_SHOULDER_R) {
		live.x += -TROOP_KICK_ARMS * d.kick + TROOP_KICK_SETTLE * aim * d.wind + TROOP_FLINCH_ARMS * d.flinch;
	} else if (joint == TJ_HIP_L || joint == TJ_HIP_L + 1) {
		live.x += (JET_TRAIL * (drag - 1.0) * flying + JET_FLUTTER * flutter * d.battle) + TROOP_FLINCH_KNEE * d.flinch;
		live.z += JET_BANK_LEGS * bank;
	} else if (joint == TJ_HIP_L + 2 || joint == TJ_HIP_L + 3) {
		live.x += 0.3 * max(drag - 1.0, 0.0) * flying + 0.6 * JET_FLUTTER * (1.0 + flutter) * d.battle;
	} else if (joint == TJ_THRUST) {
		float thrust = 1.0 + RIG_THRUST_FLUTTER * d.battle * sin(TAU * (RIG_THRUST_RATE * d.clock + 0.37 * pivot_x))
			+ JET_THRUST_DRAG * clamp(abs(drag - 1.0), 0.0, 1.0) * flying - JET_THRUST_HOVER * aim
			+ JET_SURGE * (0.5 + 0.5 * weave) * flying;
		float sputter = fract(d.clock * 7.0 + d.persona * 0.3) < 0.45 ? 1.0 : 0.2;
		return vec3(thrust * d.live + 0.8 * sputter * d.die * (1.0 - smoothstep(0.5, 0.85, d.w)), 0.0, 0.0);
	}
	vec3 angles = live * d.live;
	if (d.die > 0.0) {
		vec3 pose = troop_pose(TROOP_JET, TP_DEATH + d.variant, joint);
		if (joint >= TJ_SHOULDER_L && joint <= TJ_ANKLE_R) {
			pose.x += JET_FLAIL * flail;
		}
		angles += pose * d.die;
	}
	return angles;
}

// The angles (X, Y, Z radians; a thrust's scale in x) of the troop channel `channel` driven by `d`
// (Rig.troop_angles).
vec3 troop_angles(int channel, TroopDrive d, float pivot_x) {
	int c = channel - RIG_TROOP_BASE;
	int style = c / RIG_TROOP_STRIDE;
	int joint = c - style * RIG_TROOP_STRIDE;
	int side = joint % 2;
	float sgn = 1.0 - 2.0 * float(side);
	if (style == TROOP_JET) {
		return troop_jet(joint, side, sgn, d, pivot_x);
	}
	float x = d.x;
	vec3 live = vec3(0.0);
	float die = d.die;
	int sw = style * 7;
	int gw = style * 6;
	float step = cos(PI * x);
	float bob = cos(TAU * x);
	float duty = TROOP_GAIT_WALK[gw + 1];
	float lateral = cos(PI * (x - duty));
	float breath = d.battle * sin(TAU * TROOP_BREATH_RATE * d.clock + d.persona * 1.7);
	float dive = style == TROOP_BREACHER ? d.aim : 0.0;
	float aim = style == TROOP_RANGER ? d.aim : 0.0;
	float kick = style == TROOP_RANGER ? d.kick : d.aim * (1.0 - smoothstep(0.0, TROOP_DIVE_KICK_SECONDS, d.shot));
	float walk = d.walk;
	float run = d.run;
	if (dive > 0.0) {
		die = 0.0;
		walk = 1.0 - smoothstep(0.0, TROOP_CROUCH_TO, dive);
		run = walk;
	}
	if (joint == TJ_TORSO) {
		float twist = TROOP_SWAY_WALK[sw] * (0.8 + 0.4 * d.v1) * mix(1.0, TROOP_RUN_TWIST / max(TROOP_SWAY_WALK[sw], 0.001), run);
		live = vec3(TROOP_SWAY_WALK[sw + 2] + TROOP_SWAY_WALK[sw + 3] * bob + TROOP_RUN_LEAN * run, twist * step,
			-TROOP_SWAY_WALK[sw + 1] * lateral) * walk;
		live.x += d.battle * (d.v2 - 0.5) * 0.1 + TROOP_BREATH * breath * (1.0 - walk);
		live += troop_pose(style, TP_AIM, joint) * aim;
		live.x += -TROOP_KICK_TORSO * kick - TROOP_FLINCH_TORSO * d.flinch;
		live.y += TROOP_FLINCH_TWIST * (d.v1 - 0.5) * d.flinch + TROOP_TURN_TORSO * d.turn;
	} else if (joint == TJ_NECK) {
		float twist = TROOP_SWAY_WALK[sw] * (0.8 + 0.4 * d.v1);
		live = vec3(-(TROOP_SWAY_WALK[sw + 2] + TROOP_SWAY_WALK[sw + 3] * bob) - TROOP_NECK_LIFT,
			-TROOP_SWAY_WALK[sw + 5] * twist * step + (d.v1 - 0.5) * 0.3,
			TROOP_SWAY_WALK[sw + 6] * TROOP_SWAY_WALK[sw + 1] * lateral) * walk;
		live.x -= TROOP_RUN_LEAN * run;
		live += troop_pose(style, TP_AIM, joint) * aim;
		live.x += TROOP_KICK_NECK * kick - TROOP_FLINCH_NECK * d.flinch - TROOP_BREATH * 0.5 * breath;
		live.y += TROOP_TURN_NECK * d.turn;
	} else if (joint == TJ_SHOULDER_L || joint == TJ_SHOULDER_R) {
		float lift = TROOP_SWAY_WALK[sw + 4] * cos(TAU * x - 0.6) * walk + (TROOP_RUN_RAISE + TROOP_RUN_PUMP * step) * run;
		live = troop_pose(style, TP_AIM, joint) * aim;
		live.x += lift - TROOP_KICK_ARMS * kick + TROOP_KICK_SETTLE * aim * d.wind + TROOP_FLINCH_ARMS * d.flinch
			+ TROOP_BREATH * 0.6 * breath;
	} else if (joint == TJ_ELBOW_L || joint == TJ_ELBOW_R) {
		live = troop_pose(style, TP_AIM, joint) * aim;
		if (style == TROOP_BREACHER) {
			live.x += -0.08 * bob * walk - 0.35 * run;
		}
	} else if (joint >= TJ_HIP_L && joint <= TJ_ANKLE_R) {
		float u = fract(x * 0.5 + 0.5 * float(side));
		vec3 g = troop_gait(u, TROOP_GAIT_WALK[gw], TROOP_GAIT_WALK[gw + 1], TROOP_GAIT_WALK[gw + 2],
			TROOP_GAIT_WALK[gw + 3], TROOP_GAIT_WALK[gw + 4], TROOP_GAIT_WALK[gw + 5]);
		if (run > 0.0) {
			g = mix(g, troop_gait(u, TROOP_GAIT_RUN[0], TROOP_GAIT_RUN[1], TROOP_GAIT_RUN[2], TROOP_GAIT_RUN[3],
				TROOP_GAIT_RUN[4], TROOP_GAIT_RUN[5]), run);
		}
		int part = (joint - TJ_HIP_L) / 2;
		live.x = g[part] * walk;
		if (part == 0 && style == TROOP_BREACHER) {
			live.z = 0.06 * sgn * lateral * walk;
		}
		live += troop_pose(style, TP_AIM, joint) * aim;
		if (part == 1) {
			live.x += TROOP_FLINCH_KNEE * d.flinch;
		} else if (part == 2) {
			live.x -= TROOP_FLINCH_KNEE * d.flinch;
		}
	} else if (joint == TJ_GUN) {
		live = troop_pose(style, TP_AIM, joint) * aim;
	}
	vec3 angles = live * d.live;
	if (dive > 0.0) {
		angles += troop_dive_pose(joint, dive);
	}
	if (die > 0.0) {
		float settle = TROOP_FLOP * sin(PI * clamp((d.w - TROOP_FLOP_FROM) / TROOP_FLOP_SPAN, 0.0, 1.0))
			- TROOP_TWITCH * sin(PI * clamp((d.w - TROOP_TWITCH_FROM) / TROOP_TWITCH_SPAN, 0.0, 1.0));
		angles += troop_pose(style, TP_DEATH + d.variant, joint) * (die + settle);
	}
	return angles;
}

// The muzzle flash's size (0 to 1) for `d` (Rig.flash_amount).
float troop_flash(TroopDrive d) {
	return d.aim * d.live * (1.0 - smoothstep(0.0, TROOP_FLASH_LIFE, d.shot));
}

// `v` and `n` moved by the troop joint `joint` (pivot xyz, channel): turned X outermost, then Y,
// then Z, about the pivot, as Rig.troop_basis turns them, or scaled (the thrust); a legacy joint as
// rig_move moves it.
void troop_move(inout vec3 v, inout vec3 n, vec4 joint, vec4 state, TroopDrive d) {
	int channel = int(joint.w + 0.5);
	if (channel == 0) {
		return;
	}
	if (channel < RIG_TROOP_BASE) {
		rig_move(v, n, joint, state);
		return;
	}
	vec3 a = troop_angles(channel, d, joint.x);
	if ((channel - RIG_TROOP_BASE) % RIG_TROOP_STRIDE == TJ_THRUST) {
		v = joint.xyz + (v - joint.xyz) * a.x;
		return;
	}
	float cx = cos(a.x);
	float sx = sin(a.x);
	float cy = cos(a.y);
	float sy = sin(a.y);
	float cz = cos(a.z);
	float sz = sin(a.z);
	mat3 r = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cx, sx), vec3(0.0, -sx, cx))
		* mat3(vec3(cy, 0.0, -sy), vec3(0.0, 1.0, 0.0), vec3(sy, 0.0, cy))
		* mat3(vec3(cz, sz, 0.0), vec3(-sz, cz, 0.0), vec3(0.0, 0.0, 1.0));
	v = joint.xyz + r * (v - joint.xyz);
	n = r * n;
}

// A rigged vertex and its normal posed: by its own joint, then by its parent's (on the clock's
// march under MARCH at a zero state, on `clock`); a troop's (RIG_DEEP) by its four, `third` and
// `fourth` after the parent; a muzzle flash's (STAR) corners first put on its centre (their offsets
// are their UVs, `uv`), which effect_star opens again.
void effect_rig(int flags, vec4 joint, vec4 parent, vec4 third, vec4 fourth, vec4 state, float clock, vec2 uv,
		inout vec3 v, inout vec3 n) {
	if (!has_flag(flags, FLAG_RIG)) {
		return;
	}
	if (has_flag(flags, FLAG_RIG_DEEP)) {
		if (has_flag(flags, FLAG_STAR)) {
			v -= vec3(uv, 0.0) * STAR_BUILT;
		}
		TroopDrive d = troop_drive(state, clock);
		troop_move(v, n, joint, state, d);
		troop_move(v, n, parent, state, d);
		troop_move(v, n, third, state, d);
		troop_move(v, n, fourth, state, d);
		return;
	}
	vec4 posed = state;
	if (has_flag(flags, FLAG_MARCH) && state.x == 0.0 && state.y == 0.0) {
		posed.xy = vec2(2.0 * fract(RIG_MARCH_RATE * clock), 1.0);
	}
	rig_move(v, n, joint, posed);
	rig_move(v, n, parent, posed);
}

// A muzzle flash's corner (STAR), its centre posed at `v` in the mesh's space: opened by its offset
// `uv` in the camera's plane (`inv_view`'s right and up), as far as the shot's flash says, and drawn a
// little towards the camera, out of the muzzle's bell. `model` scales uniformly.
vec3 effect_star(vec3 v, vec2 uv, vec4 state, float clock, mat4 model, mat4 inv_view) {
	float amount = troop_flash(troop_drive(state, clock));
	vec3 out_world = (inv_view[0].xyz * uv.x + inv_view[1].xyz * uv.y + inv_view[2].xyz * 0.08) * amount;
	return v + transpose(mat3(model)) * out_world / dot(model[0].xyz, model[0].xyz);
}

// The gait (effect_gait), but on a troop's vertex (RIG_DEEP), whose body moves by its rig.
vec3 effect_gait_of(int flags, vec3 vertex, vec4 custom, float clock, vec3 origin) {
	return has_flag(flags, FLAG_RIG_DEEP) ? vertex : effect_gait(vertex, custom, clock, origin);
}

// How far through its climb a RISE part is at `clock`, 0 to 1.
float rise_progress(float clock, float phase) {
	return fract(clock / RISE_PERIOD + phase);
}

// Where a vertex of a part goes at `clock`, in the mesh's own space: BOB lifts it along world Y,
// RISE climbs it and drifts it in world space (with SWELL also pushing it out along its `normal`),
// JITTER shakes it, and FLICKER collapses the whole part to the origin while it is off, so it
// draws nothing (a discard would cost every fragment of the shared material its early depth
// test); LIGHTNING slows FLICKER and JITTER to the lightning rates, and on a RIBBON keys the shake
// on `tex_v`, the vertex's texture V. `model` turns only about axes and scales uniformly, so its inverse is
// its transpose over the scale squared.
vec3 effect_vertex(vec3 vertex, vec3 normal, float tex_v, int flags, float phase, mat4 model, float clock) {
	bool lightning = has_flag(flags, FLAG_LIGHTNING);
	float flicker_rate = lightning ? LIGHTNING_FLICKER_RATE : FLICKER_RATE;
	float flicker_on = lightning ? LIGHTNING_ON : FLICKER_ON;
	if (has_flag(flags, FLAG_FLICKER)
			&& effect_hash(vec3(floor(clock * flicker_rate), phase * 97.0, 7.0)) >= flicker_on) {
		return vec3(0.0);
	}
	vec3 moved = vertex;
	float scale_sq = dot(model[0].xyz, model[0].xyz);
	if (has_flag(flags, FLAG_BOB)) {
		float lift = BOB_HEIGHT * sin(TAU * (clock / BOB_PERIOD + phase));
		moved += transpose(mat3(model)) * vec3(0.0, lift, 0.0) / scale_sq;
	}
	if (has_flag(flags, FLAG_RISE)) {
		float t = rise_progress(clock, phase);
		float climb = 1.0 - (1.0 - t) * (1.0 - t);
		vec3 drift = RISE_DRIFT * climb;
		if (has_flag(flags, FLAG_SWELL)) {
			float turn = TAU * SWELL_TURN * phase;
			drift = vec3(cos(turn), 0.0, sin(turn)) * SWELL_DRIFT * climb * climb;
			moved += normalize(normal) * SWELL_GROW * climb / sqrt(scale_sq);
		}
		moved += transpose(mat3(model)) * (vec3(0.0, climb * RISE_HEIGHT, 0.0) + drift) / scale_sq;
	}
	if (has_flag(flags, FLAG_JITTER)) {
		float step = floor(clock * (lightning ? LIGHTNING_JITTER_RATE : JITTER_RATE));
		vec3 cell = has_flag(flags, FLAG_RIBBON) ? vec3(round(tex_v * 1000.0), phase * 97.0, step)
			: floor(vertex * 1000.0) + step;
		vec3 shake = vec3(effect_hash(cell), effect_hash(cell + 17.0), effect_hash(cell + 41.0)) * 2.0 - 1.0;
		moved += shake * JITTER_REACH;
	}
	return moved;
}

// `colour` as PULSE and BLINK light it at `clock`: dimmed in a trough, white mixed in at a peak.
vec3 effect_colour(vec3 colour, int flags, float phase, float clock) {
	vec3 lit = colour;
	if (has_flag(flags, FLAG_PULSE)) {
		float swell = 0.5 + 0.5 * sin(TAU * (clock / PULSE_PERIOD + phase));
		lit = mix(lit * mix(PULSE_LOW, 1.0, swell), vec3(1.0), PULSE_WHITE * swell * swell);
	}
	if (has_flag(flags, FLAG_BLINK)) {
		bool on = fract(clock / BLINK_PERIOD + phase) < BLINK_ON / BLINK_PERIOD;
		lit = on ? mix(lit, vec3(1.0), BLINK_WHITE) : lit * BLINK_LOW;
	}
	return lit;
}

// The part's texture coordinates at `clock`: FLOW scrolls them along V, FLOW_U along U.
vec2 effect_uv(vec2 uv, int flags, float phase, float clock) {
	float shift = mod(clock * (phase - 0.5) * FLOW_SPEED, 1.0);
	if (has_flag(flags, FLAG_FLOW)) {
		uv.y -= shift;
	}
	if (has_flag(flags, FLAG_FLOW_U)) {
		uv.x -= shift;
	}
	return uv;
}

// A MOVE vertex `v` and its normal `n` moved at `time` (move_clock), its effects at `clock`: in its
// own space its FLICKER and JITTER (keyed on `tex_v`, its texture V, on a RIBBON), then turned
// about the axis through the pivot as Godot's Basis(axis, angle) turns (SPIN, SWING; the normal
// too) or slid along it (SLIDE).
void effect_move(int flags, vec4 c0, vec4 c3, float time, float clock, float phase, float tex_v, inout vec3 v,
		inout vec3 n) {
	if (!has_flag(flags, FLAG_MOVE)) {
		return;
	}
	int code = int(floor(c0.w * 0.5));
	float move_phase = c0.w - 2.0 * float(code);
	int kind = code / 4;
	int easing = code - kind * 4;
	vec3 local = effect_vertex(v - c0.xyz, n, tex_v, flags & (FLAG_FLICKER | FLAG_JITTER | FLAG_LIGHTNING | FLAG_RIBBON), phase,
		mat4(1.0), clock);
	float wave = move_wave(easing, fract(time / c3.w + move_phase));
	float magnitude = length(c3.xyz);
	if (kind > MOVE_SWING) {
		v = c0.xyz + local + c3.xyz * wave;
		return;
	}
	if (magnitude <= 0.0) {
		v = c0.xyz + local;
		return;
	}
	vec3 k = c3.xyz / magnitude;
	float a = kind == MOVE_SPIN ? magnitude * time : magnitude * wave;
	float c = cos(a);
	float s = sin(a);
	v = c0.xyz + local * c + cross(k, local) * s + k * dot(k, local) * (1.0 - c);
	n = n * c + cross(k, n) * s + k * dot(k, n) * (1.0 - c);
}
