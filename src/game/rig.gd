class_name Rig
extends RefCounted
## The part rig (docs/reference/art-style.md, **Rig**): the channels a model's parts move with in
## the vertex shader, and their angles, mirrored here for the CPU, so a view can pose a point the
## way the shaders pose the part it is on (a muzzle socket on a rigged arm, posed()).
##
## A rigged part carries two joints per vertex (LowPolyMesh.rig and rig2): its own (pivot,
## channel) in CUSTOM1 and the one it hangs from in CUSTOM2, both in the model's space as built.
## The shaders move a vertex by its own joint first, then by the parent's, so a shin turns about
## the knee and then, with the thigh, about the hip. Each channel takes its amount from the battle
## instance's state (INSTANCE_CUSTOM, effects.gdshaderinc): x the gait's phase in steps (two a
## cycle) while y >= 0, or on a hovering model (which never hops) BANK_BASE plus its bank in
## radians, so a level flight is told from the zero state of a model drawn outside a battle; while
## y < 0, x is the fire phase f plus 2 for an odd shot (the parity p, so a twin weapon's two sides
## take turns): f is the seconds since the last shot, up to STRIKE_SECONDS (its strike: a kick, a
## punch, in seconds, so a gun recoils the same however fast it fires), then STRIKE_SECONDS plus
## WIND_SHARE times the wind-up (0 to 1 over the WIND_SECONDS before its next shot is due, so a
## strike can be anticipated: BattleUnits); y the gait's share while >= 0, minus the aim's share
## while < 0; w the death's fade, whose first DIE_SPAN poses the model dying (die = smoothstep(0,
## DIE_SPAN, w), 0 to 1, and live = 1 - die): the figures' hips and knees fold and their arms fling
## up, the aim, the arms' swing and the punch fading out under it; a walker's legs fold to a kneel;
## a flame goes out. Any instance outside a battle's MultiMeshes reads zeros: every channel at rest,
## the model as built.
##
## The channel table. Each row is the same in effects.gdshaderinc (rig_amount and its callers);
## change both together. walk = max(y, 0), s = sin(PI x), aim = max(-y, 0), p = 1 for x >= 2
## else 0, f = x - 2 p, shot = min(f, STRIKE_SECONDS) (seconds since the shot), wind = clamp((f -
## STRIKE_SECONDS) / WIND_SHARE, 0, 1), kick(span) = aim (1 - smoothstep(0, span, shot)), strike =
## smoothstep(0, PUNCH_OUT, shot), punch = aim strike (1 - smoothstep(PUNCH_HOLD, PUNCH_BACK, shot)) on
## the side whose turn it is (left on p 0, right on p 1), cock = aim (1 - strike) on that side (it starts
## cocked) and aim wind on the other (it winds up for the next blow),
## flying = 1 when BANK_BASE - 1 <= x < HEAVY_FROM and y >= 0 (a hovering model in battle) else 0,
## a walker's x being its phase plus HEAVY_BASE (the shaders' gait does not hop it), and
## battle = 1 when y < 0 or flying, else 0.
## Most channels turn about an axis through the pivot; SLIDE moves by the stamp's vector and
## THRUST scales about the pivot.
##
##   id  channel        kind   angle or amount
##   1   HIP_L          X      -HIP_SWING walk s - BRACE_HIP_L aim - DIE_HIP_L die: the left thigh
##                             forward while s > 0, and as it aims (a shooter's stagger)
##   2   HIP_R          X      +HIP_SWING walk s - DIE_HIP_R die
##   3   KNEE_L         X      KNEE_BEND walk max(-s, 0) + BRACE_KNEE aim + DIE_KNEE die: the left knee
##                             bends while its leg is behind, and as it aims
##   4   KNEE_R         X      KNEE_BEND walk max(s, 0) + DIE_KNEE die
##   5   AIM            X      -(AIM_RAISE aim + RECOIL_KICK kick(KICK_AIM) - SETTLE aim wind) live -
##                             DIE_AIM die: the arms and the gun raised to aim, settling as a shot
##                             comes, kicked up by each, flung up dying
##   6   SHOULDER_L     X      (ARM_SWING walk s (the arm's counter-swing) - PUNCH_SWING punch(left)
##                             + COCK_SWING cock(left)) live - DIE_SHOULDER_L die
##   7   SHOULDER_R     X      (-ARM_SWING walk s - PUNCH_SWING punch(right) + COCK_SWING cock(right))
##                             live - DIE_SHOULDER_R die
##   8   ELBOW_L        X      (-ELBOW_BEND walk max(-s, 0) + PUNCH_REACH punch(left) - COCK_BEND
##                             cock(left)) live + DIE_ELBOW die: bent further as the arm swings forward,
##                             straightened by a punch, bent further cocked
##   9   ELBOW_R        X      (-ELBOW_BEND walk max(s, 0) + PUNCH_REACH punch(right) - COCK_BEND
##                             cock(right)) live + DIE_ELBOW die
##   10  WHEEL          X      PI x while y >= 0, else 0: a turn every cycle, so the phase's wrap at 2
##                             never jumps; still while it aims (BattleUnits rolls it to a stop at a
##                             whole step first, where a wheel is turned as at 0)
##   12  BANK           Z      (x - BANK_BASE) flying (a hovering model's roll into a turn)
##   13  SLIDE          move   the stamp's vector times kick(KICK_SLIDE) - PREROLL aim wind: a barrel's
##                             recoil, eased forward into battery as a shot comes
##   14  BAY_L          Z      BAY_OPEN smoothstep(0, 1, aim): a bay door hinged on its left edge
##   15  BAY_R          Z      -BAY_OPEN smoothstep(0, 1, aim)
##   16  SLIDE_L        move   the stamp's vector times kick(KICK_PAIR) - PREROLL aim wind on p 0: the
##                             left gun of a pair
##   17  SLIDE_R        move   the stamp's vector times kick(KICK_PAIR) - PREROLL aim wind on p 1
##   18  HIP_HEAVY_L    X      -HEAVY_HIP walk heavy_step(x) - DIE_HEAVY_HIP die: a walker's hips at half
##                             the swing, the planted leg going back at an even pace (heavy_step)
##   19  HIP_HEAVY_R    X      -HEAVY_HIP walk heavy_step(x + 1) - DIE_HEAVY_HIP die
##   20  KNEE_HEAVY_L   X      HEAVY_KNEE walk max(cos(PI x), 0) + DIE_HEAVY_KNEE die: a walker's knee
##                             bends as its leg swings forward, most as it passes under the hip
##   21  KNEE_HEAVY_R   X      HEAVY_KNEE walk max(-cos(PI x), 0) + DIE_HEAVY_KNEE die
##   22  THRUST         scale  (1 + THRUST_FLUTTER battle sin(TAU (THRUST_RATE anim_time + 0.37 pivot.x))
##                             - THRUST_IDLE aim) live: a flame flickering in battle (still outside one,
##                             as every row is at a zero state), shorter while it hovers to fire, out
##                             as it dies
##   23  PORT           X      PORT_DROP aim live + DIE_PORT die: a gun carried at port arms, about its
##                             grip under the aim group, brought down level to aim, along the body dying
##
## A vertex carrying Surf.MARCH (a building's figure, LowPolyMesh.flags) reads the state
## (2 fract(MARCH_RATE anim_time), 1) in place of a zero one: it walks on the clock, the same as the
## shaders' march (effect_rig). Any other state it reads as it is. Nothing poses a point on a
## marching part on the CPU, so angle() and posed() take the state as given.
##
## Reserved: 11 YAW (Y). A model that needs a channel at another amplitude gets a variant row of
## its own with its own id and constant, never per-instance data: the instance's state is the same
## four numbers for every model.

const HIP_L := 1
const HIP_R := 2
const KNEE_L := 3
const KNEE_R := 4
const AIM := 5
const SHOULDER_L := 6
const SHOULDER_R := 7
const ELBOW_L := 8
const ELBOW_R := 9
const WHEEL := 10
const BANK := 12
const SLIDE := 13
const BAY_L := 14
const BAY_R := 15
const SLIDE_L := 16
const SLIDE_R := 17
const HIP_HEAVY_L := 18
const HIP_HEAVY_R := 19
const KNEE_HEAVY_L := 20
const KNEE_HEAVY_R := 21
const THRUST := 22
const PORT := 23


## Radians, as effects.gdshaderinc has them: the hips' swing either way (44 degrees), the knee's
## bend (70), the aim's raise (30, the arms brought up to aim) and a shot's kick (24); an arm's
## counter-swing (35) and its elbow's bend (30); a punch's swing forward at the shoulder (50) and
## its reach at the elbow (80); a bay door's opening (80); a walker's hips (22) and knees (40).
const HIP_SWING := 0.7679
const KNEE_BEND := 1.2217
const AIM_RAISE := 0.5236
const RECOIL_KICK := 0.4189
const ARM_SWING := 0.6109
const ELBOW_BEND := 0.5236
const PUNCH_SWING := 0.8727
const PUNCH_REACH := 1.3963
const BAY_OPEN := 1.3963
const HEAVY_HIP := 0.384
const HEAVY_KNEE := 0.6981
## The fire phase: how long a shot's strike runs (seconds), the share of the phase after it the
## wind-up takes, and how long before the next shot is due the wind-up starts (BattleUnits). The
## seconds a shot's kick takes to ease back: the aim group's (a rifle), a barrel's, a pair's; and a
## punch's to go out and back.
const STRIKE_SECONDS := 0.5
const WIND_SHARE := 0.49
const WIND_SECONDS := 0.25
const KICK_AIM := 0.12
const KICK_SLIDE := 0.35
const KICK_PAIR := 0.3
## The wind-up's pre-roll before a shot: a barrel eases forward this share of its kick, an aimed
## group settles this much (radians, down).
const PREROLL := 0.15
const SETTLE := 0.05
## A gun carried at port arms (PORT, about its grip, under the aim group) is brought down this far
## as it aims, so it ends level (the ranger's blaster: 61 degrees up as carried, plus AIM_RAISE);
## and a figure braces as it aims: its left thigh forward and its left knee bent, the right leg
## straight under it (one swung back would dig its toe into the ground).
const PORT_DROP := 1.582
## A carried gun's turn on its grip as its figure dies, so with the arms flung it ends along the
## fallen body, past its head, not propping it up.
const DIE_PORT := 1.8
const BRACE_HIP_L := 0.3
const BRACE_KNEE := 0.35
## A punch (seconds from its blow): out to its full reach by PUNCH_OUT, held to PUNCH_HOLD, back by
## PUNCH_BACK, fast out and slower back; the cock, the arm pulled back COCK_SWING at the shoulder and
## COCK_BEND more at the elbow.
const PUNCH_OUT := 0.06
const PUNCH_HOLD := 0.125
const PUNCH_BACK := 0.33
const COCK_SWING := 0.44
const COCK_BEND := 0.52
## THRUST: the flicker's reach and rate (a second), and how much shorter a flame is at full aim.
const THRUST_FLUTTER := 0.2
const THRUST_RATE := 9.0
const THRUST_IDLE := 0.35
## What a hovering model's x carries besides its bank (BattleUnits): a zero state is not a flight;
## what a walker's carries besides its gait's phase (effects.gdshaderinc's GAIT_HEAVY_BASE), and
## from where an x is a walker's.
const BANK_BASE := 4.0
const HEAVY_BASE := 8.0
const HEAVY_FROM := 6.0
## MARCH: walk cycles a second on the clock (two steps each).
const MARCH_RATE := 0.6
## The death's pose: its share of the fade, and radians at its end: the figures' hips (left, right;
## forward) and knees, the aim group's fling (up), each arm's fling at the shoulder and the elbows'
## straightening; a walker's hips (forward) and knees.
const DIE_SPAN := 0.4
const DIE_HIP_L := 0.5
const DIE_HIP_R := 0.85
const DIE_KNEE := 1.25
const DIE_AIM := 2.3
const DIE_SHOULDER_L := 2.4
const DIE_SHOULDER_R := 1.7
const DIE_ELBOW := 0.7
const DIE_HEAVY_HIP := 0.6
const DIE_HEAVY_KNEE := 1.1


## A rig stamp (LowPolyMesh.rig, rig2): `channel` about `pivot` in the model's space (for SLIDE,
## SLIDE_L and SLIDE_R, `pivot` is the recoil's vector).
static func part(channel: int, pivot: Vector3) -> Vector4:
	return Vector4(pivot.x, pivot.y, pivot.z, channel)


## How far `channel` moves for the instance state `state` (INSTANCE_CUSTOM): radians for a turning
## channel, the share of the vector for a slide, the scale for THRUST (whose pivot's x is `pivot_x`).
static func angle(channel: int, state: Color, pivot_x: float = 0.0) -> float:
	var walk := maxf(state.g, 0.0)
	var s := sin(PI * state.r)
	var aim := maxf(-state.g, 0.0)
	var odd := 1.0 if state.r >= 2.0 else 0.0
	var fire := state.r - 2.0 * odd
	var shot := minf(fire, STRIKE_SECONDS)
	var wind := clampf((fire - STRIKE_SECONDS) / WIND_SHARE, 0.0, 1.0)
	var strike := smoothstep(0.0, PUNCH_OUT, shot)
	var punch := aim * strike * (1.0 - smoothstep(PUNCH_HOLD, PUNCH_BACK, shot))
	var cock_left := aim * lerpf(1.0 - strike, wind, odd)
	var cock_right := aim * lerpf(wind, 1.0 - strike, odd)
	var flying := 1.0 if state.g >= 0.0 and state.r >= BANK_BASE - 1.0 and state.r < HEAVY_FROM else 0.0
	var battle := 1.0 if state.g < 0.0 else flying
	var die := smoothstep(0.0, DIE_SPAN, state.a)
	var live := 1.0 - die
	match channel:
		HIP_L:
			return -HIP_SWING * walk * s - BRACE_HIP_L * aim - DIE_HIP_L * die
		HIP_R:
			return HIP_SWING * walk * s - DIE_HIP_R * die
		KNEE_L:
			return KNEE_BEND * walk * maxf(-s, 0.0) + BRACE_KNEE * aim + DIE_KNEE * die
		KNEE_R:
			return KNEE_BEND * walk * maxf(s, 0.0) + DIE_KNEE * die
		AIM:
			return -(AIM_RAISE * aim + RECOIL_KICK * _kick(aim, shot, KICK_AIM) - SETTLE * aim * wind) * live - DIE_AIM * die
		SHOULDER_L:
			return (ARM_SWING * walk * s - PUNCH_SWING * punch * (1.0 - odd) + COCK_SWING * cock_left) * live \
				- DIE_SHOULDER_L * die
		SHOULDER_R:
			return (-ARM_SWING * walk * s - PUNCH_SWING * punch * odd + COCK_SWING * cock_right) * live \
				- DIE_SHOULDER_R * die
		ELBOW_L:
			return (-ELBOW_BEND * walk * maxf(-s, 0.0) + PUNCH_REACH * punch * (1.0 - odd) - COCK_BEND * cock_left) \
				* live + DIE_ELBOW * die
		ELBOW_R:
			return (-ELBOW_BEND * walk * maxf(s, 0.0) + PUNCH_REACH * punch * odd - COCK_BEND * cock_right) * live \
				+ DIE_ELBOW * die
		WHEEL:
			return PI * state.r if state.g >= 0.0 else 0.0
		BANK:
			return (state.r - BANK_BASE) * flying
		SLIDE:
			return _kick(aim, shot, KICK_SLIDE) - PREROLL * aim * wind
		BAY_L:
			return BAY_OPEN * smoothstep(0.0, 1.0, aim)
		BAY_R:
			return -BAY_OPEN * smoothstep(0.0, 1.0, aim)
		SLIDE_L:
			return (_kick(aim, shot, KICK_PAIR) - PREROLL * aim * wind) * (1.0 - odd)
		SLIDE_R:
			return (_kick(aim, shot, KICK_PAIR) - PREROLL * aim * wind) * odd
		HIP_HEAVY_L:
			return -HEAVY_HIP * walk * heavy_step(state.r) - DIE_HEAVY_HIP * die
		HIP_HEAVY_R:
			return -HEAVY_HIP * walk * heavy_step(state.r + 1.0) - DIE_HEAVY_HIP * die
		KNEE_HEAVY_L:
			return HEAVY_KNEE * walk * maxf(cos(PI * state.r), 0.0) + DIE_HEAVY_KNEE * die
		KNEE_HEAVY_R:
			return HEAVY_KNEE * walk * maxf(-cos(PI * state.r), 0.0) + DIE_HEAVY_KNEE * die
		PORT:
			return PORT_DROP * aim * live + DIE_PORT * die
		THRUST:
			return (1.0 + THRUST_FLUTTER * battle * sin(TAU * (THRUST_RATE * Motion.clock() + 0.37 * pivot_x))
				- THRUST_IDLE * aim) * live
	return 0.0


## A walker's left thigh's reach forward at the gait's phase `x` (1 forward, -1 back; the right's is at
## x + 1): planted from x 0.5 to 1.5, it goes back at an even pace, so the foot on the ground keeps
## its place as the body moves over it; then it swings forward on a curve that leaves and meets that
## pace, a little past either end.
static func heavy_step(x: float) -> float:
	var u := fposmod(x - 0.5, 2.0)
	if u < 1.0:
		return 1.0 - 2.0 * u
	var t := u - 1.0
	return -(((8.0 * t - 12.0) * t + 2.0) * t + 1.0)


## A shot's kick at `aim`'s share, `shot` seconds after it, easing back over `span` seconds.
static func _kick(aim: float, shot: float, span: float) -> float:
	return aim * (1.0 - smoothstep(0.0, span, shot))


## The axis a turning `channel` turns about, in the model's space.
static func axis(channel: int) -> Vector3:
	if channel == BANK or channel == BAY_L or channel == BAY_R:
		return Vector3.BACK
	return Vector3.RIGHT


## `point` (the model's space, as built) posed as the shaders pose a vertex rigged with `rig` and
## `rig2` (and on a troop, Surf.RIG_DEEP, `rig3` and `rig4`) for the instance state `state`; `d`, the
## state's drive (drive()) where the caller has it, else worked out here when a troop's joint needs it.
static func posed(point: Vector3, rig: Vector4, rig2: Vector4, state: Color, rig3: Vector4 = Vector4.ZERO,
		rig4: Vector4 = Vector4.ZERO, d: Drive = null) -> Vector3:
	if d == null and maxf(maxf(rig.w, rig2.w), maxf(rig3.w, rig4.w)) >= TROOP_BASE - 0.5:
		d = fill(_scratch, state, Motion.clock())
	return _move(_move(_move(_move(point, rig, state, true, d), rig2, state, true, d), rig3, state, true, d), rig4,
		state, true, d)


## `direction` turned as posed() turns a point, its pivots left out.
static func posed_direction(direction: Vector3, rig: Vector4, rig2: Vector4, state: Color, rig3: Vector4 = Vector4.ZERO,
		rig4: Vector4 = Vector4.ZERO, d: Drive = null) -> Vector3:
	if d == null and maxf(maxf(rig.w, rig2.w), maxf(rig3.w, rig4.w)) >= TROOP_BASE - 0.5:
		d = fill(_scratch, state, Motion.clock())
	return _move(_move(_move(_move(direction, rig, state, false, d), rig2, state, false, d), rig3, state, false, d),
		rig4, state, false, d)


static func _move(v: Vector3, joint: Vector4, state: Color, point: bool, d: Drive) -> Vector3:
	var channel := roundi(joint.w)
	if channel == 0:
		return v
	var pivot := Vector3(joint.x, joint.y, joint.z)
	if channel >= TROOP_BASE:
		var angles := troop_angles(channel, d, joint.x)
		if (channel - TROOP_BASE) % TROOP_STRIDE == TJ_THRUST:
			return pivot + (v - pivot) * angles.x if point else v
		if not point:
			pivot = Vector3.ZERO
		return pivot + troop_basis(angles) * (v - pivot)
	var a := angle(channel, state, joint.x)
	if channel == SLIDE or channel == SLIDE_L or channel == SLIDE_R:
		return v + pivot * a if point else v
	if channel == THRUST:
		return pivot + (v - pivot) * a if point else v
	if not point:
		pivot = Vector3.ZERO
	return pivot + Basis(axis(channel), a) * (v - pivot)


# --- The troops' rig ------------------------------------------------------------------
#
# The human troops (the ranger, the breacher and the jet trooper: models/infantry.gd) carry a
# deeper rig of their own: every vertex up to four joints (LowPolyMesh.rig, rig2, rig3, rig4;
# CUSTOM1, CUSTOM2, CUSTOM0 and CUSTOM3, Surf.RIG_DEEP), each a joint of the figure's skeleton
# (TJ_TORSO to TJ_THRUST) on a channel of its own per style (troop()), turned by three angles
# (X, then Y, then Z outermost first: Basis(X, a.x) * Basis(Y, a.y) * Basis(Z, a.z)) about its
# pivot, or scaled (TJ_THRUST). A troop's state reads more than the legacy rows':
#   x   the gait's phase in steps (two a cycle) while y >= 0; the fire phase plus 2 on an odd shot
#       while y < 0 (as the legacy rows); a jet trooper's BANK_BASE plus its bank while it flies
#   y   the walk's share (0 to 1), and once that is full 1 plus a run's share (the breacher's
#       run-in); minus the aim's share while < 0 (a breacher's: minus its dive's progress); a jet
#       trooper's flight drag while it flies, (drag + 1) / 3, drag 1 cruising, up to 2 as it sets
#       off and down to -1 as it brakes, so its legs swing with its inertia
#   z   2 persona + hit: the persona 1 to 8 from the unit's id (0 outside a battle, so a zero state
#       is the model as built), which varies its gait and picks its death (persona mod 3); the
#       hit 1 as a shot lands, falling to 0 over BattleUnits.FLINCH_SECONDS (a flinch; the toon
#       shader's white flash is its first FLASH_SHARE)
#   w   the death's fade, as the legacy rows
# The poses are tables (TROOP_POSES: per style, its aim and its three deaths, the breacher's dive
# in three keys), the gait a function (_gait) and the rest terms of the drive (troop_angles); the
# same tables and functions are in effects.gdshaderinc (troop_angles there), which the rig
# scenario checks against these numbers. Change both together.

const TROOP_BASE := 64
const TROOP_STRIDE := 16
const TROOP_JOINTS := 14
## The styles.
const RANGER := 0
const BREACHER := 1
const JET := 2
const STYLES := 3
## The channels that read the aim's share or the fire phase: a model with any of them aims while
## it attacks (BattleUnits). The last two are the ranger's and the jet trooper's gun shoulders
## (troop(RANGER, TJ_SHOULDER_R), troop(JET, TJ_SHOULDER_R)).
const AIMING: Array[int] = [AIM, SHOULDER_L, SHOULDER_R, ELBOW_L, ELBOW_R, SLIDE, BAY_L, BAY_R, SLIDE_L,
	SLIDE_R, THRUST, PORT, TROOP_BASE + 3, TROOP_BASE + 2 * TROOP_STRIDE + 3]
## The joints: a channel is troop(style, joint).
const TJ_TORSO := 0
const TJ_NECK := 1
const TJ_SHOULDER_L := 2
const TJ_SHOULDER_R := 3
const TJ_ELBOW_L := 4
const TJ_ELBOW_R := 5
const TJ_HIP_L := 6
const TJ_HIP_R := 7
const TJ_KNEE_L := 8
const TJ_KNEE_R := 9
const TJ_ANKLE_L := 10
const TJ_ANKLE_R := 11
const TJ_GUN := 12
const TJ_THRUST := 13
## The poses of TROOP_POSES, per style: its aim (a ranger's stance, a jet trooper's hover), its three
## deaths, and the breacher's dive: crouched, launching and flying at its target.
const TP_AIM := 0
const TP_DEATH := 1
const TP_CROUCH := 4
const TP_LAUNCH := 5
const TP_FLY := 6
const TROOP_POSE_COUNT := 7
## The gait (_gait) per style, walking and the breacher's run: the hips' half swing, the stance's
## share of a cycle, the knee's bend in the swing and under load, the foot's push off and its toe up
## (radians, shares).
## Six numbers a style.
const GAIT_WALK: Array[float] = [
	0.64, 0.38, 1.45, 0.16, 0.4, 0.22,
	0.78, 0.44, 1.3, 0.3, 0.3, 0.18,
	0.0, 0.5, 0.0, 0.0, 0.0, 0.0,
]
const GAIT_RUN: Array[float] = [0.92, 0.36, 1.7, 0.32, 0.5, 0.25]
## The upper body's walk per style: the torso's twist against the hips, its sway over the planted
## foot, its lean forward and its dip at each footfall; the arms' bounce twice a cycle (the ranger's
## blaster, the breacher's charge), the head's share of the twist and the sway it takes back.
## Seven numbers a style.
const SWAY_WALK: Array[float] = [
	0.16, 0.06, 0.2, 0.07, 0.1, 0.7, 0.6,
	0.1, 0.2, 0.2, 0.09, 0.14, 0.6, 0.7,
	0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
]
## The breacher's run: its torso's lean, its twist, the charge raised (both shoulders, radians) and
## its pump with the stride.
const RUN_LEAN := 0.42
const RUN_TWIST := 0.16
const RUN_RAISE := -0.5
const RUN_PUMP := 0.16
## A shot's kick (the ranger's and the jet trooper's, troop_kick): up to its height over KICK_ATTACK
## (two frames at 60 a second, from the frame the shot leaves on), then eased home over KICK_SECONDS;
## at its height the gun arms up (radians at both shoulders, the jet trooper's right), the torso
## rocked back and the head jolted; the settle as the next shot comes; the flash's life (seconds) on
## the muzzle (Surf.STAR).
const KICK_ATTACK := 0.035
const KICK_SECONDS := 0.32
## The breacher has no shot, but its dive reads the kick it had before KICK_ATTACK, eased out over
## DIVE_KICK_SECONDS from its gait's phase (its arms up and its torso back near the phase's start,
## where BattleUnits poses its dive's tables), and its slam is placed by those: kept as it was.
const DIVE_KICK_SECONDS := 0.16
const KICK_ARMS := 0.45
const KICK_TORSO := 0.2
const KICK_NECK := 0.1
const KICK_SETTLE := 0.05
const FLASH_LIFE := 0.09
## A hit's flinch (hit squared): the torso snapped back, swung to a side the persona picks, the
## head thrown back, the knees buckled, the arms jerked down.
const FLINCH_TORSO := 0.7
const FLINCH_TWIST := 0.8
const FLINCH_NECK := 0.6
const FLINCH_KNEE := 0.5
const FLINCH_ARMS := 0.5
## The toon shader's white flash: the first FLASH_SHARE of a hit's flinch.
const FLASH_SHARE := 0.4
## Breathing between shots (radians) and its rate (a second).
const BREATH := 0.035
const BREATH_RATE := 0.9
## A death's landing: the limbs flop FLOP more of their death pose, from the fade FLOP_FROM over
## FLOP_SPAN, as the body lands.
const FLOP := 0.12
const FLOP_FROM := 0.42
const FLOP_SPAN := 0.18
## Its last twitch: TWITCH of its death pose given back and taken again, from the fade TWITCH_FROM
## over TWITCH_SPAN, so the body is still for no more than a third of a second before its dust.
const TWITCH := 0.1
const TWITCH_FROM := 0.66
const TWITCH_SPAN := 0.16
## A turn's lead (the state's turn: w below 0 while alive): the head (TURN_NECK) and the torso
## (TURN_TORSO) turned into the turn ahead of the body (radians at the full turn).
const TURN_NECK := 0.6
## How far the head is lifted against the torso's lean in a walk or a run, beyond taking the lean
## back (radians): its visor stays towards the play camera, which looks down on it.
const NECK_LIFT := 0.12
const TURN_TORSO := 0.3
## The jet trooper: its legs' swing per drag (radians), their slow drift and its rate (a second),
## the phase between the two legs (radians: short of PI, so they are never mirror images), the
## legs' swing out with the bank, the torso's lean into it, the free arm's balance; its flames' growth
## with drag and their cut as it hovers; its flail dying (rates a second).
const JET_TRAIL := 1.0
const JET_FLUTTER := 0.4
const JET_FLUTTER_RATE := 1.2
const JET_FLUTTER_SPLIT := 2.4
const JET_BANK_LEGS := 0.9
const JET_BANK_TORSO := 0.5
const JET_BALANCE := 0.9
const JET_THRUST_DRAG := 0.9
const JET_THRUST_HOVER := 0.25
const JET_FLAIL := 0.8
const JET_FLAIL_RATE := 1.3
## The jet trooper's weave in flight: its torso rolling and pitching (radians) at its rate (a second),
## its free arm steadying on a beat of its own (radians, and its rate a second, which the legs' never
## locks to), and its flames stretching with each surge.
const JET_WEAVE := 0.05
const JET_WEAVE_RATE := 0.5
const JET_ARM_WORK := 0.36
const JET_ARM_RATE := 0.86
const JET_SURGE := 0.45
## The breacher's dive keys over its progress (0 to 1): crouched to CROUCH_TO, launching from
## LAUNCH_FROM, flying from FLY_FROM.
const CROUCH_TO := 0.25
const LAUNCH_FROM := 0.3
const FLY_FROM := 0.55

## The poses, (style * TROOP_POSE_COUNT + pose) * TROOP_JOINTS + joint, Euler radians (X, Y, Z;
## a thrust's scale in x). Each death is added at the death's share on top of the live pose fading
## out; the aim at the aim's share. The same numbers are in effects.gdshaderinc's TROOP_POSES.
const TROOP_POSES: Array[Vector3] = [
	# The ranger. Its aim: braced, the left foot forward, the torso turned right and leaning into
	# the blaster, shouldered with both elbows bent (the arms' and the gun's angles solved so both
	# gloves stay on it; the rig scenario checks the fore hand).
	Vector3(0.18, -1.196, 0.0), Vector3(-0.08, 1.15, 0.0), Vector3(0.238, 0.098, 0.543), Vector3(-0.241, -0.249, 0.028),
	Vector3(-0.77, 0, 0), Vector3(-0.251, 0, 0), Vector3(-0.55, 0.0, 0.08), Vector3(0.45, 0.0, -0.08),
	Vector3(0.6, 0, 0), Vector3(0.25, 0, 0), Vector3(-0.05, 0, 0), Vector3(-0.7, 0, 0),
	Vector3(0.31, 0.341, -1.082), Vector3(0, 0, 0),
	# Knocked back onto its back: the knees drawn up and apart, the torso twisted, the arms flung out
	# wide and bent unalike, the blaster thrown off to a side.
	Vector3(-0.3, 0.5, 0.2), Vector3(-0.4, 0.4, 0.3), Vector3(-1.6, 0.4, 1.0), Vector3(-0.6, -0.4, -1.3),
	Vector3(-1.0, 0, 0), Vector3(-1.3, 0, 0), Vector3(-1.2, 0.0, 0.2), Vector3(-0.4, 0.0, -0.3),
	Vector3(1.6, 0, 0), Vector3(0.9, 0, 0), Vector3(0.4, 0, 0), Vector3(0.2, 0, 0),
	Vector3(1.8, 0.8, 0.9), Vector3(0, 0, 0),
	# Pitched forward onto its face: curled at the hips and the knees, one arm out to its side and the
	# other back along it, both bent, the head turned, the blaster fallen to a side.
	Vector3(0.6, -0.4, 0.2), Vector3(0.4, -0.6, 0.0), Vector3(-0.4, 0.3, 0.9), Vector3(0.6, -0.3, -0.7),
	Vector3(-1.3, 0, 0), Vector3(-0.9, 0, 0), Vector3(-1.1, 0.0, 0.15), Vector3(-0.5, 0.0, -0.2),
	Vector3(1.7, 0, 0), Vector3(1.2, 0, 0), Vector3(0.3, 0, 0), Vector3(0.5, 0, 0),
	Vector3(1.2, 1.0, 0.8), Vector3(0, 0, 0),
	# Spun and dropped: crumpled on its knees, slumped and bent to a side, the arms loose.
	Vector3(0.55, 0.4, 0.35), Vector3(0.4, 0.5, -0.4), Vector3(-0.3, 0.0, 0.9), Vector3(0.6, 0.0, -0.3),
	Vector3(-0.8, 0, 0), Vector3(0.6, 0, 0), Vector3(-1.3, 0.0, 0.25), Vector3(-1.0, 0.0, -0.3),
	Vector3(2.0, 0, 0), Vector3(1.8, 0, 0), Vector3(0.6, 0, 0), Vector3(0.5, 0, 0),
	Vector3(0.9, 1.2, -0.6), Vector3(0, 0, 0),
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	# The breacher. No aim.
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	# Knocked back onto its back: the knees drawn up, the arms flung out wide and bent.
	Vector3(-0.3, 0.4, 0.2), Vector3(-0.4, 0.4, 0.3), Vector3(-1.5, 0.3, 0.9), Vector3(-0.7, -0.3, -1.2),
	Vector3(-0.9, 0, 0), Vector3(-1.2, 0, 0), Vector3(-1.2, 0.0, 0.2), Vector3(-0.5, 0.0, -0.3),
	Vector3(1.6, 0, 0), Vector3(1.0, 0, 0), Vector3(0.4, 0, 0), Vector3(0.2, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# Pitched forward onto its charge: curled at the hips and the knees, the arms bent unalike.
	Vector3(0.6, -0.3, 0.2), Vector3(0.4, -0.5, 0.0), Vector3(-0.5, 0.3, 0.9), Vector3(0.5, -0.3, -0.8),
	Vector3(-1.2, 0, 0), Vector3(-0.9, 0, 0), Vector3(-1.2, 0.0, 0.15), Vector3(-0.6, 0.0, -0.2),
	Vector3(1.8, 0, 0), Vector3(1.3, 0, 0), Vector3(0.3, 0, 0), Vector3(0.5, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# Spun and dropped.
	Vector3(0.6, 0.4, 0.4), Vector3(0.45, 0.5, -0.4), Vector3(-0.2, 0.0, 1.0), Vector3(0.5, 0.0, -0.4),
	Vector3(-0.6, 0, 0), Vector3(0.5, 0, 0), Vector3(-1.4, 0.0, 0.3), Vector3(-1.1, 0.0, -0.3),
	Vector3(2.1, 0, 0), Vector3(1.9, 0, 0), Vector3(0.6, 0, 0), Vector3(0.5, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# Crouched: knees deep, the torso folded over the charge, the charge pulled in under it.
	Vector3(0.55, 0.0, 0.0), Vector3(-0.35, 0.0, 0.0), Vector3(0.35, 0, 0), Vector3(0.35, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(-0.95, 0.0, 0.06), Vector3(-0.75, 0.0, -0.06),
	Vector3(1.5, 0, 0), Vector3(1.3, 0, 0), Vector3(-0.55, 0, 0), Vector3(-0.55, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# Launching: the legs driving it off the ground, the charge swung up over the head.
	Vector3(0.2, 0.0, 0.0), Vector3(-0.55, 0.0, 0.0), Vector3(-2.3, 0, 0), Vector3(-2.3, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(0.3, 0.0, 0.0), Vector3(-0.2, 0.0, 0.0),
	Vector3(0.2, 0, 0), Vector3(0.9, 0, 0), Vector3(0.5, 0, 0), Vector3(0.1, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# Flying at the wall: stretched out, the charge thrust ahead at arm's length, the legs trailing.
	Vector3(-0.1, 0.0, 0.0), Vector3(-0.75, 0.0, 0.0), Vector3(-1.65, 0, 0), Vector3(-1.65, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0), Vector3(0.45, 0.0, 0.1), Vector3(0.2, 0.0, -0.1),
	Vector3(0.9, 0, 0), Vector3(0.4, 0, 0), Vector3(0.6, 0, 0), Vector3(0.5, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# The jet trooper. Its hover to fire: upright, the legs swung under it with the knees bent, the
	# carbine raised level, the free arm out.
	Vector3(-0.12, 0.0, 0.0), Vector3(0.15, 0.0, 0.0), Vector3(0.1, 0.0, 0.35), Vector3(-0.586, 0.45, -0.632),
	Vector3(0, 0, 0), Vector3(0.612, 0, 0), Vector3(-0.35, 0.0, 0.0), Vector3(-0.15, 0.0, 0.0),
	Vector3(0.25, 0, 0), Vector3(0.45, 0, 0), Vector3(-0.2, 0, 0), Vector3(-0.1, 0, 0),
	Vector3(0, 0, 0), Vector3(0, 0, 0),
	# Its deaths: the jetpack failing, every limb thrown out (the flail rides on top).
	Vector3(-0.4, 0.3, 0.3), Vector3(-0.5, 0.0, 0.3), Vector3(-1.8, 0.0, 0.8), Vector3(-1.2, 0.0, -0.9),
	Vector3(0.4, 0, 0), Vector3(-0.5, 0, 0), Vector3(-0.6, 0.0, 0.3), Vector3(0.2, 0.0, -0.3),
	Vector3(0.9, 0, 0), Vector3(0.3, 0, 0), Vector3(0.2, 0, 0), Vector3(0.3, 0, 0),
	Vector3(1.2, 0.5, 0.0), Vector3(0, 0, 0),
	Vector3(0.6, -0.3, -0.3), Vector3(0.5, 0.0, -0.2), Vector3(-0.6, 0.0, 1.2), Vector3(-2.0, 0.0, -0.5),
	Vector3(-0.6, 0, 0), Vector3(0.2, 0, 0), Vector3(0.3, 0.0, 0.4), Vector3(-0.5, 0.0, -0.4),
	Vector3(0.4, 0, 0), Vector3(1.0, 0, 0), Vector3(0.4, 0, 0), Vector3(0.1, 0, 0),
	Vector3(-1.0, -0.4, 0.0), Vector3(0, 0, 0),
	Vector3(0.2, 0.6, 0.5), Vector3(0.3, 0.4, -0.5), Vector3(-1.0, 0.0, 1.4), Vector3(-0.8, 0.0, -1.3),
	Vector3(0.6, 0, 0), Vector3(0.6, 0, 0), Vector3(-0.9, 0.0, 0.5), Vector3(-0.2, 0.0, -0.5),
	Vector3(1.2, 0, 0), Vector3(1.3, 0, 0), Vector3(0.5, 0, 0), Vector3(0.4, 0, 0),
	Vector3(0.8, 1.0, 0.0), Vector3(0, 0, 0),
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
	Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO,
]


## What a troop's channels are driven by, worked out once a state (drive()), as the shaders work it
## out once a vertex.
class Drive:
	extends RefCounted
	var x := 0.0
	var y := 0.0
	var w := 0.0
	var clock := 0.0
	var persona := 0.0
	var battle := 0.0
	var walk := 0.0
	var run := 0.0
	var aim := 0.0
	var shot := 0.0
	var wind := 0.0
	var kick := 0.0
	var flinch := 0.0
	var die := 0.0
	var live := 1.0
	var variant := 0
	var v1 := 0.0
	var v2 := 0.0
	var turn := 0.0


## The drive posed() and posed_direction() fill when their caller passes none.
static var _scratch := Drive.new()


## The channel of `joint` in `style`.
static func troop(style: int, joint: int) -> int:
	return TROOP_BASE + style * TROOP_STRIDE + joint


## The style of a troop's channel, -1 for any other.
static func troop_style(channel: int) -> int:
	if channel < TROOP_BASE or channel >= TROOP_BASE + STYLES * TROOP_STRIDE:
		return -1
	return (channel - TROOP_BASE) / TROOP_STRIDE


## The persona of a battle's unit `id`, 1 to 8 (so units deployed one after another take the three
## deaths in turn), and the state's z for it with `hit` (0 to 1).
static func persona_of(id: int) -> int:
	return 1 + id % 8


static func troop_z(persona: int, hit: float) -> float:
	return 2.0 * persona + clampf(hit, 0.0, 0.999)


## A persona whose death is `variant` (0 to 2).
static func persona_for_death(variant: int) -> int:
	return 3 + variant


## The drive of the state `state` at `clock` (the animation clock), a new one.
static func drive(state: Color, clock: float) -> Drive:
	return fill(Drive.new(), state, clock)


## `d` made the drive of the state `state` at `clock`, in place (no allocation: posed() fills its
## own scratch drive so, for a socket posed every frame).
static func fill(d: Drive, state: Color, clock: float) -> Drive:
	d.x = state.r
	d.y = state.g
	d.w = state.a
	d.clock = clock
	d.persona = floorf(state.b * 0.5)
	var hit := state.b - 2.0 * d.persona
	d.battle = 1.0 if d.persona >= 1.0 else 0.0
	d.walk = clampf(state.g, 0.0, 1.0)
	d.run = clampf(state.g - 1.0, 0.0, 1.0)
	d.aim = maxf(-state.g, 0.0)
	var odd := 1.0 if state.r >= 2.0 else 0.0
	var fire := state.r - 2.0 * odd
	d.shot = minf(fire, STRIKE_SECONDS)
	d.wind = clampf((fire - STRIKE_SECONDS) / WIND_SHARE, 0.0, 1.0)
	d.kick = d.aim * troop_kick(d.shot)
	d.flinch = d.battle * hit * hit
	d.die = smoothstep(0.0, DIE_SPAN, state.a)
	d.live = 1.0 - d.die
	d.variant = int(d.persona) % 3
	d.v1 = fposmod(d.persona * 0.618034, 1.0)
	d.v2 = fposmod(d.persona * 0.381966 + 0.27, 1.0)
	d.turn = clampf((-state.a - 0.5) / 0.49, -1.0, 1.0) if state.a < 0.0 else 0.0
	return d


## A troop's kick (0 to 1) `shot` seconds after its shot: risen by KICK_ATTACK, home by KICK_ATTACK
## plus KICK_SECONDS, both eased, so it leaves and comes back to rest without a jump (BattleUnits'
## body layer kicks by it too, in step).
static func troop_kick(shot: float) -> float:
	return smoothstep(0.0, KICK_ATTACK, shot) * (1.0 - smoothstep(KICK_ATTACK, KICK_ATTACK + KICK_SECONDS, shot))


## A leg's gait at its cycle's share `u` (0 as its heel comes down) by `g` (GAIT_WALK, GAIT_RUN): (the
## hip's swing, the knee's bend, the ankle's pitch). Planted, the foot goes back in a straight line
## under the hip (the hip's sine linear in the cycle), the knee giving under the load and the heel
## rising at the end as the toe pushes off; in the air it swings forward on a curve that leaves and
## meets the ground's pace, the knee bent to clear the ground and the toe raised to land on its heel.
## The ankle keeps the foot flat while it is planted; the hip allows for the knee's bend, so the
## planted ankle keeps its straight line.
static func _gait(u: float, g: Array[float], at: int) -> Vector3:
	var duty := g[at + 1]
	var s := 0.0
	var knee := 0.0
	var pitch := 0.0
	if u < duty:
		var p := u / duty
		s = 1.0 - 2.0 * p
		knee = g[at + 3] * sin(PI * p)
		pitch = g[at + 4] * smoothstep(0.6, 1.0, p) - g[at + 5] * (1.0 - smoothstep(0.0, 0.2, p))
	else:
		var t := (u - duty) / (1.0 - duty)
		var m := -2.0 * (1.0 - duty) / duty
		var t2 := t * t
		var t3 := t2 * t
		s = -(2.0 * t3 - 3.0 * t2 + 1.0) + (t3 - 2.0 * t2 + t) * m + (-2.0 * t3 + 3.0 * t2) + (t3 - t2) * m
		knee = g[at + 2] * sin(PI * t)
		pitch = lerpf(g[at + 4], -g[at + 5], smoothstep(0.0, 0.45, t))
	# The ankle's reach forward is the thigh's and the shin's (equal: Figures._body) together,
	# 2 sin(hip + knee / 2) cos(knee / 2) of a segment: the hip that puts it on the straight line
	# whatever the knee's bend.
	var hip := -asin(clampf(sin(g[at]) * s / cos(knee * 0.5), -0.95, 0.95)) - knee * 0.5
	return Vector3(hip, knee, pitch - hip - knee)


## One of TROOP_POSES.
static func _pose(style: int, pose: int, joint: int) -> Vector3:
	return TROOP_POSES[(style * TROOP_POSE_COUNT + pose) * TROOP_JOINTS + joint]


## The breacher's dive at its progress `k`: crouched, launching, flying (TP_CROUCH to TP_FLY).
static func _dive_pose(joint: int, k: float) -> Vector3:
	var crouch := smoothstep(0.0, CROUCH_TO, k) * (1.0 - smoothstep(LAUNCH_FROM, 0.5, k))
	var launch := smoothstep(LAUNCH_FROM, 0.5, k) * (1.0 - smoothstep(FLY_FROM, 0.8, k))
	var fly := smoothstep(FLY_FROM, 0.8, k)
	return _pose(BREACHER, TP_CROUCH, joint) * crouch + _pose(BREACHER, TP_LAUNCH, joint) * launch \
		+ _pose(BREACHER, TP_FLY, joint) * fly


## The angles (X, Y, Z radians; a thrust's scale in x) of the troop's channel `channel` driven by
## `d`; `pivot_x`, its pivot's x (a flame's flicker).
static func troop_angles(channel: int, d: Drive, pivot_x: float = 0.0) -> Vector3:
	var c := channel - TROOP_BASE
	var style := c / TROOP_STRIDE
	var joint := c % TROOP_STRIDE
	var side := joint % 2
	var sgn := 1.0 - 2.0 * side
	var x := d.x
	var live := Vector3.ZERO
	var die := d.die
	if style == JET:
		return _jet(joint, side, sgn, d, pivot_x)
	var sw := style * 7
	var step := cos(PI * x)
	var bob := cos(TAU * x)
	var duty: float = GAIT_WALK[style * 6 + 1]
	var lateral := cos(PI * (x - duty))
	var breath := d.battle * sin(TAU * BREATH_RATE * d.clock + d.persona * 1.7)
	var dive := d.aim if style == BREACHER else 0.0
	var aim := d.aim if style == RANGER else 0.0
	var kick := d.kick if style == RANGER else d.aim * (1.0 - smoothstep(0.0, DIVE_KICK_SECONDS, d.shot))
	var walk := d.walk
	var run := d.run
	if dive > 0.0:
		# The dive takes over from the stride it began in (x keeps the gait's phase): no death pose
		# under it, since a breacher that dives dies by its blast.
		die = 0.0
		walk = 1.0 - smoothstep(0.0, CROUCH_TO, dive)
		run = walk
	match joint:
		TJ_TORSO:
			var twist := SWAY_WALK[sw] * (0.8 + 0.4 * d.v1) * lerpf(1.0, RUN_TWIST / maxf(SWAY_WALK[sw], 0.001), run)
			live = Vector3(SWAY_WALK[sw + 2] + SWAY_WALK[sw + 3] * bob + RUN_LEAN * run, twist * step, -SWAY_WALK[sw + 1] * lateral) * walk
			live.x += d.battle * (d.v2 - 0.5) * 0.1 + BREATH * breath * (1.0 - walk)
			live += _pose(style, TP_AIM, joint) * aim
			live.x += -KICK_TORSO * kick - FLINCH_TORSO * d.flinch
			live.y += FLINCH_TWIST * (d.v1 - 0.5) * d.flinch + TURN_TORSO * d.turn
		TJ_NECK:
			var twist := SWAY_WALK[sw] * (0.8 + 0.4 * d.v1)
			live = Vector3(-(SWAY_WALK[sw + 2] + SWAY_WALK[sw + 3] * bob) - NECK_LIFT, -SWAY_WALK[sw + 5] * twist * step
				+ (d.v1 - 0.5) * 0.3, SWAY_WALK[sw + 6] * SWAY_WALK[sw + 1] * lateral) * walk
			live.x -= RUN_LEAN * run
			live += _pose(style, TP_AIM, joint) * aim
			live.x += KICK_NECK * kick - FLINCH_NECK * d.flinch - BREATH * 0.5 * breath
			live.y += TURN_NECK * d.turn
		TJ_SHOULDER_L, TJ_SHOULDER_R:
			# Both arms move as one about the shoulders' line (the same X outermost), so the hands stay
			# on the gun or the charge.
			var lift := SWAY_WALK[sw + 4] * cos(TAU * x - 0.6) * walk + (RUN_RAISE + RUN_PUMP * step) * run
			live = _pose(style, TP_AIM, joint) * aim
			live.x += lift - KICK_ARMS * kick + KICK_SETTLE * aim * d.wind + FLINCH_ARMS * d.flinch \
				+ BREATH * 0.6 * breath
		TJ_ELBOW_L, TJ_ELBOW_R:
			live = _pose(style, TP_AIM, joint) * aim
			if style == BREACHER:
				live.x += -0.08 * bob * walk - 0.35 * run
		TJ_HIP_L, TJ_HIP_R, TJ_KNEE_L, TJ_KNEE_R, TJ_ANKLE_L, TJ_ANKLE_R:
			var u := fposmod(x * 0.5 + 0.5 * side, 1.0)
			var g := _gait(u, GAIT_WALK, style * 6)
			if run > 0.0:
				g = g.lerp(_gait(u, GAIT_RUN, 0), run)
			var part := (joint - TJ_HIP_L) / 2
			live.x = g[part] * walk
			if part == 0 and style == BREACHER:
				live.z = 0.06 * sgn * lateral * walk
			live += _pose(style, TP_AIM, joint) * aim
			if part == 1:
				live.x += FLINCH_KNEE * d.flinch
			elif part == 2:
				live.x -= FLINCH_KNEE * d.flinch
		TJ_GUN:
			live = _pose(style, TP_AIM, joint) * aim
	var angles := live * d.live
	if dive > 0.0:
		angles += _dive_pose(joint, dive)
	if die > 0.0:
		angles += _pose(style, TP_DEATH + d.variant, joint) * (die + _settle(d.w))
	return angles


## A death's settle at its fade `w`: the limbs' flop as it lands and its last twitch (FLOP, TWITCH).
static func _settle(w: float) -> float:
	return FLOP * sin(PI * clampf((w - FLOP_FROM) / FLOP_SPAN, 0.0, 1.0)) \
		- TWITCH * sin(PI * clampf((w - TWITCH_FROM) / TWITCH_SPAN, 0.0, 1.0))


## The jet trooper's channels (troop_angles).
static func _jet(joint: int, side: int, sgn: float, d: Drive, pivot_x: float) -> Vector3:
	var flying := d.battle if d.y >= 0.0 else 0.0
	var drag := (d.y * 3.0 - 1.0) * flying + (1.0 - flying)
	var bank := (d.x - BANK_BASE) * flying
	var aim := d.aim
	var flutter := sin(TAU * JET_FLUTTER_RATE * d.clock + JET_FLUTTER_SPLIT * side + d.persona)
	var beat := sin(TAU * JET_ARM_RATE * d.clock + d.persona + 1.0)
	var flail := sin(TAU * JET_FLAIL_RATE * d.clock + 2.1 * side + float(joint))
	var weave := sin(TAU * JET_WEAVE_RATE * d.clock + d.persona)
	var live := _pose(JET, TP_AIM, joint) * aim
	match joint:
		TJ_TORSO:
			live.z += -JET_BANK_TORSO * bank + JET_WEAVE * weave * flying
			live.x += JET_WEAVE * 0.5 * cos(TAU * JET_WEAVE_RATE * 0.7 * d.clock + d.persona) * flying
			live.y += TURN_TORSO * d.turn
			live.x += -KICK_TORSO * d.kick - FLINCH_TORSO * d.flinch
			live.y += FLINCH_TWIST * (d.v1 - 0.5) * d.flinch
		TJ_NECK:
			live.z += JET_BANK_TORSO * 0.6 * bank - JET_WEAVE * 0.6 * weave * flying
			live.x += KICK_NECK * d.kick - FLINCH_NECK * d.flinch
			live.y += TURN_NECK * d.turn
		TJ_SHOULDER_L:
			live.x += JET_BALANCE * (drag - 1.0) * flying + JET_ARM_WORK * beat * flying
			live.z += JET_BALANCE * absf(bank) + 0.08 * beat * d.battle - JET_ARM_WORK * 0.25 * weave * flying
		TJ_SHOULDER_R:
			live.x += -KICK_ARMS * d.kick + KICK_SETTLE * aim * d.wind + FLINCH_ARMS * d.flinch
		TJ_HIP_L, TJ_HIP_R:
			live.x += (JET_TRAIL * (drag - 1.0) * flying + JET_FLUTTER * flutter * d.battle) + FLINCH_KNEE * d.flinch
			live.z += JET_BANK_LEGS * bank
		TJ_KNEE_L, TJ_KNEE_R:
			live.x += 0.3 * maxf(drag - 1.0, 0.0) * flying + 0.6 * JET_FLUTTER * (1.0 + flutter) * d.battle
		TJ_THRUST:
			var thrust := 1.0 + THRUST_FLUTTER * d.battle * sin(TAU * (THRUST_RATE * d.clock + 0.37 * pivot_x)) \
				+ JET_THRUST_DRAG * clampf(absf(drag - 1.0), 0.0, 1.0) * flying - JET_THRUST_HOVER * aim \
				+ JET_SURGE * (0.5 + 0.5 * weave) * flying
			var sputter := 1.0 if fposmod(d.clock * 7.0 + d.persona * 0.3, 1.0) < 0.45 else 0.2
			return Vector3(thrust * d.live + 0.8 * sputter * d.die * (1.0 - smoothstep(0.5, 0.85, d.w)), 0.0, 0.0)
	var angles := live * d.live
	if d.die > 0.0:
		var pose := _pose(JET, TP_DEATH + d.variant, joint)
		if joint >= TJ_SHOULDER_L and joint <= TJ_ANKLE_R:
			pose.x += JET_FLAIL * flail
		angles += pose * d.die
	return angles


## The rotation of the troop angles `a`: X outermost, then Y, then Z.
static func troop_basis(a: Vector3) -> Basis:
	return Basis(Vector3.RIGHT, a.x) * Basis(Vector3.UP, a.y) * Basis(Vector3.BACK, a.z)


## The muzzle flash's size (0 to 1) on a troop's muzzle (Surf.STAR) for the drive `d`.
static func flash_amount(d: Drive) -> float:
	return d.aim * d.live * (1.0 - smoothstep(0.0, FLASH_LIFE, d.shot))
