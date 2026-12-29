class_name BattleUnits
extends Node3D
## One side's units in battle (docs/reference/battle-view.md), the attacker's or, `defending`, the
## defender's garrison: every unit of a type drawn from
## one MultiMesh of its body and one of its outline (UnitModels.meshes, in the tier of their
## side's level), so an army costs a few draws a type however many there are. Units are known by the
## sim's ids, which begin at _first: 1 for the attacker's, BattleSim.GARRISON_IDS + 1 for the garrison's.
##
## Each instance's transform carries where the unit is and which way it faces, its custom data
## (INSTANCE_CUSTOM, effects.gdshaderinc) what the shaders animate: x the gait's phase in steps
## walked, y how much of the gait shows, z twice the unit's persona plus its hit (Rig.troop_z), w the
## death's fade. A hovering type's x
## is Rig.BANK_BASE plus its bank in radians instead (Rig.BANK): its turn rate (the drawn
## heading's change a second) times BANK_GAIN, at most BANK_MAX, eased at BANK_EASE. A type whose mesh carries a channel that
## reads the aim (Rig.AIMING: the ranger's arms, a gun's slide, the brawler's punch, the bomber's bay)
## aims while it attacks: its gait eases out, then its aim's share rises to 1 (AIM_EASE), and while
## it shows y is minus that share and x the fire phase (_fire_phase: the seconds since its shot, then
## the wind-up to its next, Rig), plus 2 after
## an odd shot (the shot's index, from 0, mod 2: the parity a twin weapon's sides take turns on,
## `muzzle` the left on even shots, `muzzle_2` the right on odd ones; Rig); leaving the attack, the
## aim eases out before the gait or the bank comes back, so nothing snaps. While it aims, a type
## whose aimed muzzle (on Rig.AIM) does not point straight ahead (the ranger's rifle, carried
## across its body) turns by the yaw of its level direction off +Z, so the muzzle points at its
## target; a muzzle within AIM_YAW_VERTICAL of straight up or down gives no yaw. A wheeled type steps at
## WHEEL_STRIDE, half its wheels' turn, so its wheels (Rig.WHEEL) roll with the ground. Positions are
## interpolated here only, between the sim's last two ticks (after_step keeps both); the sim is
## read, never changed. A walking ground unit hops (the gait) at a step per STRIDE of its height
## walked (a walker at a step its legs reach, its x Rig.HEAVY_BASE more, which the shaders walk
## without a hop); a wheeled one only jolts (GAIT_SHARE); a hovering or flying one bobs by its own surface
## flags. A unit turns smoothly toward where it last moved, or toward the building it attacks, or the
## unit of the other side (`foes`) it fights.
## A unit's shots (shoot()) are drawn by its type's weapon record (Weapons, BattleEffects.fire),
## leaving the record's sockets in turn, one a shot (the shot's index, from 0, picks it: a twin
## weapon's `muzzle` on even shots, `muzzle_2` on odd ones; the bomber's `bay`), where the model
## has them (Rig.posed, as the shaders pose the part it is on) with a muzzle flash, or its middle; a blow that brings no shot (a
## melee unit's, read from the sim's UNIT_HIT events) starts the fire phase and counts as a shot all
## the same, so the brawler's fists punch in turn; socket_point() gives any of its
## sockets (`muzzle`, `muzzle_2`, `bay`, `exhaust`, …) as last drawn. An aiming unit's shot is held
## until its aim's share reaches AIM_READY, so a bolt never leaves a rifle still rising. A hit
## flashes it (the hit in its state, over HIT_SPAN: the toon shader whitens its first share) and
## flinches it (_body, the body layer: a shot's kick, a hit's flinch,
## a hovering type's rock and lean, a melee blow's lunge, all on the instance's transform). A death
## plays over its class's seconds (death_seconds(): FIGURE_DEATH, MACHINE_DEATH), the rig posing the
## model dying from its fade (w), and at its end the unit is drawn no more; the fall is the
## instance's transform, so every part and the outline go together. A figure (a ground type walking
## on Rig.HIP_L and HIP_R) is knocked back as it topples along the screen's width; a walker (on the
## heavy hips) drops where it stands as its legs fold; any other ground machine rolls over its side's
## bottom edge (DEATH_ROLL, DEATH_ROLL_DEFAULT) and settles to the ground, a hovering one dropping
## first; an air unit spirals down, nose first, to the ground over its whole death; a charging unit
## dives onto its target (charge()). Each falls over the first FALL_SHARE of its death, faster as it
## goes, and lies where it fell; through all of it the lowest of the model's extreme points (_hull,
## and _hull_dead as the rig poses it dying) is kept at or above the ground, so no part ever shows
## through it, and a falling aircraft comes to rest on it. A thrown unit (a grav trap) flies to where it
## landed on an arc.
## Damaged units show a health bar (BattleEffects.bar), its fill eased toward the hull left, in their
## side's color (ENERGY for the attacker's, DEFENSE for the garrison's). Each of the garrison's stands on a
## ring in that red as long as it lives (BattleEffects.mark), and one on the ground is lifted over the walls
## it crosses (_over_walls), coming down at WALL_FALL at most when the wall goes from under it.
## An air unit is drawn FLIGHT_MIDDLE high in battle (its model's middle that far over the ground,
## higher than it is built, so it flies over the walls and the roofs): the lift is on its instance's
## transform, so its sockets, its bar, its shadow, its bank and its fall go with it; it appears at
## that height and its death spirals down from it to the ground. Its aim point is its lifted middle;
## rest_point() is its middle as built, where its death's effects go.
##
## From FAR_ZOOM out the MultiMeshes draw each type's far version (UnitModels.meshes, far: fewer
## sides), where a unit is a few dozen pixels tall: a full army in its near version would take the
## battle over the Cost ceilings (docs/reference/art-style.md), since every instance of a
## MultiMesh is drawn wherever the camera looks.

## How long a death lasts, until the body is gone: a figure's, and a machine's or an aircraft's
## (BattleView's effects read death_seconds()).
const FIGURE_DEATH := 0.75
const MACHINE_DEATH := 0.6
## The share of a death the fall takes (an aircraft's is the whole of it: it is gone as it hits the
## ground, under its crash's blast); the body lies where it fell for the rest, and is gone at its end.
const FALL_SHARE := 0.45
## A figure's topple (80 degrees, backward along the screen's width: _fall_way) as it is knocked
## back KNOCK_BACK, and its bounce as it
## lands (BOUNCE high, over BOUNCE_SHARE of the death); a walker's drop where it stands, pitched
## forward (12 degrees) and rolled to one side (6) as its legs fold, squashed LAND_SQUASH as it lands
## (over BOUNCE_SHARE); a ground machine's roll over its side (110 for the light dune runner, 35 for
## the rest), a hovering one's drop first, over HOVER_FAIL of its fall, as its hover fails; and an
## aircraft's spin (turns), nose-down pitch (25) and roll (30) on its way down.
const TOPPLE := 1.3963
const KNOCK_BACK := 0.16
## A troop spun and dropped (its third death) turns this far about its height as it falls.
const SPUN := 1.3
const BOUNCE := 0.05
const BOUNCE_SHARE := 0.12
## A human troop's fall (the ranger's and the breacher's, and the jet trooper's from the air): its
## travel along its fall's way (_travel) gathers speed with its topple, from rest, until it meets the
## ground, then skids on, slowed evenly as by friction, to rest over SKID_SHARE of its death; how far
## a troop knocked back, pitched forward (PITCHED_TRAVEL of it) or spun and dropped (SPUN_TRAVEL of
## it) goes. As it lands it settles (_settle, over SETTLE_SHARE, within the skid): a bounce BOUNCE
## high, then a second contact SETTLE_SECOND as high, its body's topple giving back REBOUND (radians)
## at the first; and two puffs of dust LAND_DUST across rise along it where it meets the ground.
const SKID_SHARE := 0.2
const TROOP_KNOCK := 0.12
const PITCHED_TRAVEL := 0.5
const SPUN_TRAVEL := 0.4
const SETTLE_SHARE := 0.18
const SETTLE_SPLIT := 0.64
const SETTLE_SECOND := 0.3
const REBOUND := 0.12
const LAND_DUST := 0.2
## The share of the jet trooper's death at which it meets the ground, brought down from its flight
## (it travels JET_KNOCK as a troop does, its turns going with its travel, so they ease out as it
## skids to rest).
const JET_LAND := 0.65
const JET_KNOCK := 0.12
## How long a troop's last shot or shell aimed at it sets the way it falls (seconds): one that dies
## later (to a trap, or a shell's splash aimed at another) falls as one with none known (_fall_way).
const KNOCK_FRESH := 1.5
const WALKER_PITCH := 0.2094
const WALKER_ROLL := 0.1047
const LAND_SQUASH := 0.1
const HOVER_FAIL := 0.35
## A charging unit's (the breacher's, Weapons.Kind.CHARGE) run-in, its lean forward as it closes on
## its target (CHARGE_LEAN at the face, from CHARGE_RUN_IN world units out), and its dive onto it:
## timed from the sim's steps (after_step), not from the frames that happen to be drawn, to end on
## the step its blow (the sim's, whose blast BattleView draws at once) is due, the ticks its speed
## takes to bring it within its reach; CHARGE_DIVE seconds, pitching CHARGE_PITCH (70 degrees) as it
## leaps at the wall and CHARGE_HOP up (_dive), its body gone under its blast. A dive given up
## (below) is not begun again on the same target. Its blow poses it at least CHARGE_LATE of the way
## through the dive at once, whatever was running, never back (charge()), so the frame its blow is
## drawn in always shows it diving, never upright, at any frame rate: at most CHARGE_LAST of the way
## through, so the dive's own end (its body gone, its death over) never comes before that frame.
const CHARGE_LEAN := 0.12
const CHARGE_RUN_IN := 1.5
const CHARGE_DIVE := 0.42
const CHARGE_PITCH := 1.2217
const CHARGE_HOP := 0.16
## A troop's dive (the breacher's: Rig's TP_CROUCH to TP_FLY over its progress): it pitches from
## CHARGE_PITCH_FROM of the dive on, and leaves the ground at Rig.LAUNCH_FROM, rising CHARGE_HOP by
## its middle and still in the air as it slams; its front (the charge, thrust ahead) ends on the wall
## the player sees (_wall_gap: the building's drawn outline, a wall's footprint), so it slams the
## charge onto it rather than falling short or into the building.
const CHARGE_PITCH_FROM := 0.4
## A building's drawn outline (_outline): its body's vertices between OUTLINE_LOW and OUTLINE_HIGH
## over the ground, the furthest from its center in each of OUTLINE_SECTORS sectors round it; and the
## height the charge slams at (slam_point), where its blast is drawn.
const OUTLINE_SECTORS := 64
const OUTLINE_LOW := 0.25
const OUTLINE_HIGH := 1.0
const SLAM_HEIGHT := 0.35
## Half the width of the corridor a diving breacher's body sweeps (world units): a drawn part counts
## as in its way only inside it (_wall_gap).
const SLAM_HALF_WIDTH := 0.15
## How far short of the drawn wall the charge's front stops (the outline's own sampling's slack), so
## it meets the wall rather than entering it.
const CHARGE_FACE := 0.08
## How fast a breacher's run-in share follows its closing on its target (a second).
const RUN_EASE := 3.0
## A troop's turn lead (Rig: its head and torso turned into a turn ahead of its body): its share per
## radian a second of the drawn heading's turn, and how fast it follows (the share of the way a
## second, as an exponential rate). Carried in the state's w while it lives (Rig.drive).
const TURN_GAIN := 0.3
const TURN_EASE := 12.0
## How high a running troop's body rises in its stride's flight, both feet off the ground (world
## units).
const FLIGHT_HOP := 0.012
## The samples a troop's ground tables take over a gait cycle (two steps) and over a dive.
const LIFT_SAMPLES := 32
const DIVE_SAMPLES := 16
const CHARGE_LATE := 0.9
const CHARGE_LAST := 0.99
## A dive whose blow has not come CHARGE_WAIT after it ended (another breacher's blast took its wall,
## or its target changed) is given up: the breacher gets back up over CHARGE_RISE and walks on.
const CHARGE_WAIT := 0.1
## How much later than its straight-line estimate a charging unit's blow comes (the sim walks it
## to the middle of a cell in reach, round its path's corners): three ticks, as the bunch measures.
const CHARGE_LAG := 0.15
const CHARGE_RISE := 0.25
## Every how many vertices one is posed for a model's extreme points posed dead (_dead_extremes).
const DEAD_SAMPLE := 3
## A troop's soles: its ankles' vertices within this of the lowest of them (_troop_tables).
const SOLE_BAND := 0.03
## How far over the ground a fallen model's lowest extreme point is kept (its extreme points are a
## few vertices, so a vertex between them may lie a little lower).
const GROUND_MARGIN := 0.03
const DEATH_ROLL := {"dune_runner": 1.9199, "hover_tank": 1.2217}
const DEATH_ROLL_DEFAULT := 0.6109
const SPIRAL_TURNS := 1.5
const DIVE_PITCH := 0.4363
const DIVE_ROLL := 0.5236
## A death's seconds per type, over its class's (a jet trooper's jetpack failing takes longer than an
## aircraft's crash: it flails as it falls).
const DEATH_SECONDS := {"jet_trooper": 0.85}
## A jet trooper's fall: its turns about its own height as it drops (an aircraft spirals SPIRAL_TURNS).
const JET_TURNS := 0.35
## Its lurch up as its jetpack sputters (world units), over the first share of its fall.
const JET_LURCH := 0.18
## Its flight's weave on the whole instance (_body): its roll either way (radians) at its rate (a
## second, Rig.JET_WEAVE_RATE's, on the same clock and phase, so the torso leans the way the body
## rolls), and its bob (world units) and nod (radians) at twice the rate.
const JET_ROLL := 0.035
const JET_WEAVE_RATE := 0.5
const JET_BOB := 0.06
const JET_NOD := 0.08
## The share of its death over which its weave eases out.
const WEAVE_FADE := 0.3
const JET_LURCH_SHARE := 0.3
## How fast the gait's share follows walking or standing (a second), and how fast a unit turns
## (the share of the way a second, as an exponential rate), per type and for any other: the infantry
## snap round, the heavy machines swing. A walker turning on the spot faster than TURN_STEPPING
## (radians a second) steps through the turn: its gait shows, its phase moving by the arc its hips
## turn through, and it aims only once it faces its target.
const GAIT_EASE := 8.0
const TURN_RATE := {"dune_runner": 9.0, "skimmer": 8.0, "jet_trooper": 8.0, "gunship": 6.0, "hover_tank": 5.0,
	"siege_walker": 5.0, "bomber": 4.0, "titan": 3.5}
const TURN_RATE_DEFAULT := 12.0
const TURN_STEPPING := 0.6
## A step's length as a share of the model's height, and the least movement a frame that counts
## as walking (world units). A walker's step is its legs' instead: twice its hip's height times the
## sine of its hips' swing (Rig.HEAVY_HIP at its gait's share), so the planted foot keeps its place.
const STRIDE := 0.45
const WALKING := 0.0005
## The gait's share at full stride per ground type, 1 for any other: a jolt rather than a hop for a
## unit on wheels; a shorter swing for the titan, so its step fits its legs and its weight.
const GAIT_SHARE := {"dune_runner": 0.3, "titan": 0.7}
## A wheeled type's step (world units): half its wheels' circumference, since Rig.WHEEL turns them
## half a turn a step.
const WHEEL_STRIDE := {"dune_runner": PI * UnitModels.VehicleModels.RUNNER_WHEEL}
## How fast a wheeled type stopping to aim rolls on to a whole step (steps a second), so its wheels
## stand as Rig.WHEEL holds them while it aims: half a turn a step, and a wheel's cap reads the
## same turned half round.
const ROLL_OUT := 4.0
## A hovering unit's bank: radians per radian a second of turn, the most either way (25 degrees
## in the air, 12 for a ground unit hovering low, whose hull would dip into the ground), and how
## fast it follows (the share of the way a second, as an exponential rate).
const BANK_GAIN := 0.2
const BANK_MAX := 0.4363
const BANK_MAX_GROUND := 0.2094
const BANK_EASE := 10.0
## The way a unit faces as it is deployed, before it turns onto its course (toward the camera's
## right): so every unit, an aircraft too, turns onto its course, banking if it hovers.
const DEPLOY_YAW := PI * 0.25
## Where a unit's gait starts, by its id: the id times the golden ratio's fraction, wrapped (steps),
## so units deployed together never hop in step, and a replay walks them the same.
const PHASE_SPREAD := 0.618034
## A thrown unit's flight.
const THROW_SECONDS := 0.45
const THROW_HEIGHT := 1.6
## How high an air unit's middle flies in battle (world units over the ground), per type; its
## model's own height over its origin is made up to it by a lift on the instance.
const FLIGHT_MIDDLE := {"jet_trooper": 1.5, "skimmer": 2.0, "gunship": 4.0, "bomber": 4.0}
## How fast a health bar's fill follows the hull, and how high over a unit's top it floats.
const BAR_EASE := 10.0
const BAR_OVER := 0.25
## A garrison unit's ring: its radius against half its model's width and length on average, between the least
## and the most (world units), and how high it lies, clear of the marks on the ground; under an aircraft it
## hangs this far below the hull.
const MARK_SHARE := 1.35
const MARK_LEAST := 0.42
const MARK_MOST := 1.3
const MARK_UP := 0.04
const MARK_UNDER := 0.12
## How far from a wall's cell a garrison unit begins to rise over it (world units).
const WALL_RISE := 0.35
## How fast one comes down at the most (world units a second): off a wall it walked over, or with one that
## is destroyed under it.
const WALL_FALL := 6.0
## The camera size from which the far versions are drawn.
const FAR_ZOOM := 20.0
## How fast a rigged unit's aim's share follows attacking or not (a second), and the share from
## which its held shot is fired.
const AIM_EASE := 10.0
## How near to vertical (radians) an aimed muzzle's direction gives its type no turn as it aims.
const AIM_YAW_VERTICAL := 0.5236
const AIM_READY := 0.9
## A deploy's sound (deploy_ground, deploy_air) varies its pitch this much, so a smear walks.
const DEPLOY_JITTER := 0.1
## The body layer (_body): a shot's kick on the whole body, per type, as (the pitch back, radians;
## the shove back, world units; the lift, world units; the seconds it takes to ease home), from the
## shot (a burst's each round). A hovering type springs past its rest once on the way home. A troop
## (the ranger, the jet trooper) kicks as its rig's arms do instead (Rig.troop_kick: risen over two
## frames, eased home), so the two stay in step; its seconds go unused.
const RECOIL := {
	"ranger": Vector4(0.04, 0.05, 0.0, 0.14), "jet_trooper": Vector4(0.1, 0.2, 0.0, 0.3),
	"dune_runner": Vector4(0.12, 0.06, 0.0, 0.1), "skimmer": Vector4(0.0, 0.12, 0.0, 0.18),
	"siege_walker": Vector4(0.18, 0.12, 0.0, 0.32), "hover_tank": Vector4(0.25, 0.22, 0.0, 0.5),
	"titan": Vector4(0.12, 0.12, 0.0, 0.42), "gunship": Vector4(0.2, 0.05, 0.0, 0.25),
	"bomber": Vector4(0.08, 0.0, 0.22, 0.7),
}
## A hit's flinch over FLINCH_SECONDS, eased out: a figure squashes by FLINCH_SQUASH (and widens
## half as much) and is shoved back FLINCH_SHOVE; a machine is shoved back and pitched back by
## FLINCH_PITCH; an aircraft drops FLINCH_DROP as well.
## A troop's flinch is its rig's (Rig.FLINCH_*), over TROOP_FLINCH_SECONDS, with only TROOP_SQUASH
## of a squash here. Every unit's state carries its hit over HIT_SPAN, 1 as the shot lands and 0
## HIT_SPAN on (Rig.troop_z): the toon shader whitens its first Rig.FLASH_SHARE (0.12 s), a troop's
## rig flinches by it.
const FLINCH_SECONDS := 0.22
const TROOP_FLINCH_SECONDS := 0.3
const HIT_SPAN := 0.3
## A figure's kick also squashes it this much (and widens it half as much), so it reads at the play
## camera's 25 pixels; a troop's kick is in its arms and shoulders (Rig.KICK_*), not squashed.
const KICK_SQUASH := 0.2
const FLINCH_SQUASH := 0.2
const TROOP_SQUASH := 0.06
const FLINCH_SHOVE := 0.1
const FLINCH_PITCH := 0.1
const FLINCH_DROP := 0.1
## A hovering type's rock as it sets off and stops (radians, nose down as it sets off, up as it
## stops), from how far its moving share lags behind its moving (eased at GO_EASE a second), and its
## lean into its flight at full speed (radians, nose down).
const ROCK := {"jet_trooper": 0.15, "skimmer": 0.12, "hover_tank": 0.12, "gunship": 0.14, "bomber": 0.06}
## A melee type's (the brawler's, Weapons.Kind.MELEE) blows: it is drawn standing at its target's
## face, its fist's reach at a punch's full stretch short of it and STAND_INSET into the footprint,
## stepping in over the last STAND_RAMP of its way to its reach (a view's offset, at most STAND_OFF,
## eased at STAND_EASE world units a second; the sim's place is untouched); each blow lunges it LUNGE
## forward and pitches it LUNGE_PITCH as the fist goes out, and its wind-up rocks it back WIND_PITCH.
const STAND_OFF := 0.7
const STAND_INSET := 0.2
const STAND_RAMP := 1.5
const STAND_EASE := 2.0
const LUNGE := 0.08
const LUNGE_PITCH := 0.12
const WIND_PITCH := 0.06
const LEAN := {"jet_trooper": 0.44, "skimmer": 0.1, "hover_tank": 0.04, "gunship": 0.14}
const GO_EASE := 4.0
## How little of a rock or a lean is left before the body layer stops looking at it.
const GO_STILL := 0.01
## An air unit with a fixed forward gun attacking: its nose pitched down at what it shoots (the
## near face of its target, BattleView.HIT_HEIGHT up), at most this much (radians), per type, in
## its attack's share.
const ATTACK_PITCH := {"gunship": 0.8, "jet_trooper": 0.35}

## Plays a deploy's sound; BattleView gives it before setup().
var audio: Audio
## The other side's units, null for none; BattleView gives it when there are any.
var foes: BattleUnits
## The standing walls' levels by cell, which BattleView gives the garrison's units and keeps: they cross
## them.
var walls: Dictionary[Vector2i, int] = {}
var _sim: BattleSim
## Whether these are the garrison's units, and the sim's id of the first of them.
var _defends: bool = false
var _first: int = 1
var _grid: Vector2i
## Each building's center on the ground (world x and z), for a unit facing its target, and its
## footprint's size in cells, for how far a unit stands from its face.
var _centers: Dictionary[int, Vector2] = {}
var _sizes: Dictionary[int, int] = {}

## Per unit type in the battle (its index in the sim's list of types): the MultiMeshes, the
## buffer they share, how many are drawn this frame, the gait's share while it walks, a step's
## length, the lift an air unit flies at over its model's height (FLIGHT_MIDDLE), the model's top
## and its middle's height as drawn (where shots hit and leave), the lift included.
var _types := PackedStringArray()
var _type_of_name: Dictionary[String, int] = {}
var _bodies: Array[MultiMesh] = []
var _outlines: Array[MultiMesh] = []
var _near: Array[BuildingModels.Meshes] = []
var _far: Array[BuildingModels.Meshes] = []
## Whether the far versions are drawn now.
var _far_shown: bool = false
var _buffers: Array[BattleEffects.Instances] = []
var _drawn := PackedInt32Array()
## Per type, its ring's radius (MARK_SHARE), and how high the ring lies.
var _mark_radius := PackedFloat32Array()
var _mark_height := PackedFloat32Array()
## Per type, how many it drew last frame: a type that draws none two frames running uploads nothing.
var _drawn_last := PackedInt32Array()
var _hop := PackedFloat32Array()
var _stride := PackedFloat32Array()
## Per type, whether it rolls on wheels (WHEEL_STRIDE).
var _wheeled := PackedByteArray()
## Per type, a walker's hips' height (its legs' length) and half their spacing (0 for any other
## type); its turn rate (TURN_RATE) and its share of the way turned this frame.
var _leg := PackedFloat32Array()
var _hip_out := PackedFloat32Array()
var _turn_rate := PackedFloat32Array()
var _turn := PackedFloat32Array()
var _altitude := PackedFloat32Array()
var _top := PackedFloat32Array()
var _middle := PackedFloat32Array()
## Per type: whether it aims (its mesh carries a channel of Rig.AIMING), whether it hovers (its
## x carries its bank), the seconds between its shots, its sockets by name and its `muzzle` socket (null
## for none), the yaw it turns by at full aim so that muzzle points ahead, and its weapon record.
var _aims := PackedByteArray()
var _hovers := PackedByteArray()
var _bank_max := PackedFloat32Array()
var _fire_seconds := PackedFloat32Array()
var _sockets: Array[Dictionary] = []
var _muzzles: Array[LowPolyMesh.Socket] = []
var _aim_yaw := PackedFloat32Array()
var _weapons: Array[Weapons.Weapon] = []
## Per type, 1 for an air unit (catalog.unit_class); the air units deployed and alive.
var _air := PackedByteArray()
var _air_count := 0
## Per type: how it dies (Fall), how long that takes, how far a machine rolls, its model's bounds
## (the lowest point, over which an aircraft and a hovering machine come down) and its extreme
## points (_extremes) as built and posed dead (the death's pose at its end, Rig), which a falling
## model is kept above the ground by; whether it charges (the breacher).
enum Fall { FIGURE, WALKER, MACHINE, AIRCRAFT }
var _fall := PackedInt32Array()
var _death_seconds := PackedFloat32Array()
var _roll := PackedFloat32Array()
var _box: Array[AABB] = []
var _hull: Array[PackedVector3Array] = []
## Per type, its extreme points posed dead, for each of the three deaths (Rig's variants; every
## one the same but on a troop), type * 3 + variant.
var _hull_dead: Array[PackedVector3Array] = []
## The extreme points posed dead, by mesh, kept from battle to battle (_dead_extremes): three each.
static var _dead_hulls: Dictionary[Mesh, Array] = {}
## A troop mesh's ground tables (_troop_tables), kept from battle to battle.
static var _troop_cache: Dictionary[Mesh, Array] = {}
var _charges := PackedByteArray()
## Per type: whether it strikes in melee, its fist's reach forward at a punch's full stretch, and its
## reach in the sim (world units).
var _melee := PackedByteArray()
var _reach := PackedFloat32Array()
var _range := PackedFloat32Array()
## Per type, its body layer (_body): its shot's kick (RECOIL), its rock and lean (ROCK, LEAN) and the
## point its body pitches about (its feet on the ground, or a hovering or flying one's middle).
var _recoil := PackedVector4Array()
var _rock := PackedFloat32Array()
var _lean := PackedFloat32Array()
var _attack_pitch := PackedFloat32Array()
## Per type: how long after a shot its body kicks (RECOIL's seconds, a burst's later rounds' too),
## past which, with no flinch, a unit skips the body layer; how near its target's center a melee type
## starts to step in to stand at its face (STAND_RAMP past its reach) and a charging type to lean in
## (CHARGE_RUN_IN), from a corner of the biggest footprint (0 for any other type); its speed (world
## units a second).
var _kick_for := PackedFloat32Array()
## Per type, a troop's (Rig, **the troops' rig**): its style (-1 for any other type); its body's lift
## over a gait cycle (LIFT_SAMPLES, at the full walk and the breacher's full run) and fully aimed, so
## its lowest sole stands on the ground (the bob comes from its legs); its step walking and running
## (what its planted foot travels a step, so it does not slide); over its dive (DIVE_SAMPLES), the
## lift that keeps its lowest point on the ground, and how far forward its front reaches over its
## end, where its blow may land (_dive_front).
var _style := PackedInt32Array()
var _lift_walk: Array[PackedFloat32Array] = []
var _lift_run: Array[PackedFloat32Array] = []
var _lift_aim := PackedFloat32Array()
var _run_stride := PackedFloat32Array()
var _dive_low: Array[PackedFloat32Array] = []
var _dive_front := PackedFloat32Array()
## Each building's drawn outline (_outline), made by prepare_outlines() as the battle opens; and
## by building type and level, the drawn outlines measured so far, kept from battle to battle.
var _drawn_walls: Dictionary[int, PackedFloat32Array] = {}
static var _outlines_by_model: Dictionary[String, PackedFloat32Array] = {}
## Harness hooks, read by no game code: the microseconds prepare_outlines() took, and of them its
## pass over the walls (which every battle with a charging unit pays again; the views' outlines are
## kept by model); 0 when it made none.
var outlines_usec := 0
var walls_usec := 0
## Per type: how long a burst's later rounds keep coming after a shot (0 for one round), and their gap.
var _burst_for := PackedFloat32Array()
var _burst_gap := PackedFloat32Array()
var _near_from := PackedFloat32Array()
var _speed := PackedFloat32Array()
var _pivot := PackedVector3Array()

## Per unit (_index), as many as the sim has deployed: its type, its place at the last two ticks
## and as last drawn (world x and z), its heading, gait phase and share, when its hit flash began,
## when it died (-1 alive), when a throw began (-1 none) and from where, its health bar's fill.
var _count := 0
var _type := PackedInt32Array()
var _prev := PackedVector2Array()
var _cur := PackedVector2Array()
var _shown := PackedVector2Array()
var _yaw := PackedFloat32Array()
var _phase := PackedFloat32Array()
var _gait := PackedFloat32Array()
var _flash_at := PackedFloat32Array()
var _death_at := PackedFloat32Array()
var _throw_at := PackedFloat32Array()
var _throw_from := PackedVector2Array()
var _bar := PackedFloat32Array()
## Per unit: its aim's share (its attack's, for any type; an aiming type's rig reads it), its bank,
## how many shots it has fired, when its last shot left (-1
## none), its instance state and transform as last drawn (Rig), and the shot it holds until it is
## ready (shoot()): when it was fired (-1 none), where to, at which building or unit, with what impact.
var _aim := PackedFloat32Array()
var _bank := PackedFloat32Array()
var _shots := PackedInt32Array()
var _fired_at := PackedFloat32Array()
var _state := PackedColorArray()
var _drawn_as: Array[Transform3D] = []
var _held_at := PackedFloat32Array()
## Per unit: its moving share for its body's rock and lean, eased at GO_EASE; when a charging unit
## began its dive (-1 none).
var _go := PackedFloat32Array()
var _dive_at := PackedFloat32Array()
## Per unit: its persona (Rig.persona_of: its gait's and its death's variety), and a breacher's
## run-in share (eased at RUN_EASE).
var _persona := PackedInt32Array()
var _run := PackedFloat32Array()
## Per unit, a troop's turn lead (-1 to 1, TURN_GAIN).
var _turning := PackedFloat32Array()
## Per unit: its fall once it has fallen and is posed dead (its landing's bounce or squash on top),
## kept, and whether it does.
var _lain: Array[Transform3D] = []
var _lies := PackedByteArray()
## Per unit, a jet trooper's velocity as last drawn alive (world x and z, a second), carried into its
## fall.
var _drift := PackedVector2Array()
## Per unit, a troop's: which way along the screen's width (_fall_way) it lies from the defense whose
## shot or shell last came at it (_knock_from), 1 or -1, so it falls away from it if it dies within
## KNOCK_FRESH of it; 0 none known; and when it came, on the view's clock.
var _knock := PackedFloat32Array()
var _knock_at := PackedFloat32Array()
## Per unit: a melee unit's offset from its place in the sim to where it is drawn standing (world x
## and z), and the offset it eases toward, worked out once a sim step (_step_near).
var _offset := PackedVector2Array()
var _stand_to := PackedVector2Array()
## Per unit, a charging one's, worked out once a sim step (_step_near): how far it has still to go to
## its reach (world units; INF far from its target), its lean's share as it runs in, and the target
## of the dive it began; whether its blow came (charge()), when it began getting up from a dive
## given up (-1 none), and whether it gave up a dive on that target (it dives on it no more).
var _gap_left := PackedFloat32Array()
var _lean_k := PackedFloat32Array()
var _dive_for := PackedInt32Array()
var _charged := PackedByteArray()
var _rise_at := PackedFloat32Array()
var _spent := PackedByteArray()
## Per unit, a diving breacher's gap to the wall it dives at, as last drawn (_wall_gap).
var _slam_gap := PackedFloat32Array()
## Per unit: whether the last step brought it a blow (UNIT_HIT), not yet matched by a shot.
var _blow := PackedByteArray()
var _held_to := PackedVector3Array()
var _held_building := PackedInt32Array()
var _held_unit := PackedInt32Array()
var _held_impact := PackedFloat32Array()
## Per unit: how high the wall under it lifts it, as last drawn (_over_walls).
var _over := PackedFloat32Array()


## Call once, before adding to the tree: a MultiMesh pair for each type of `army` (unit: count),
## in the tier of its level in `levels`, for the battle `sim` on a field of `grid`; `centers` are
## the buildings' centers and `sizes` their footprints' sizes. `area` bounds every instance. `defending`
## for the garrison's units, `army` then being the garrison.
func setup(sim: BattleSim, catalog: Catalog, army: Dictionary, levels: Dictionary, grid: Vector2i,
		centers: Dictionary[int, Vector2], sizes: Dictionary[int, int], area: AABB, defending: bool = false) -> void:
	_sim = sim
	_defends = defending
	_first = BattleSim.GARRISON_IDS + 1 if defending else 1
	_grid = grid
	_centers = centers
	_sizes = sizes
	var widest := 1
	for size: int in sizes.values():
		widest = maxi(widest, size)
	var names := PackedStringArray()
	for unit: String in army:
		if catalog.has_unit(unit) and int(army[unit]) > 0:
			names.append(unit)
	names.sort()
	var capacity := 0
	for unit: String in names:
		capacity += int(army[unit])
	_resize(capacity)
	for unit: String in names:
		var level := clampi(int(levels.get(unit, 1)), 1, catalog.unit_max_level(unit))
		var tier := UnitModels.tier_of(catalog, unit, level)
		var meshes := UnitModels.meshes(unit, tier)
		_near.append(meshes)
		_far.append(UnitModels.meshes(unit, tier, true))
		var count := int(army[unit])
		_type_of_name[unit] = _types.size()
		_types.append(unit)
		_bodies.append(_multimesh(meshes.body, count, area, true))
		_outlines.append(_multimesh(meshes.outline, count, area, false))
		_buffers.append(BattleEffects.Instances.new(count))
		_drawn.append(0)
		_drawn_last.append(0)
		var box := meshes.body.get_aabb()
		var hovers := _has_flag(meshes.body, Surf.BOB)
		_aims.append(1 if _aiming(meshes.body) else 0)
		_hovers.append(1 if hovers else 0)
		_fire_seconds.append(maxf(0.05, int(catalog.unit_level_stats(unit, level).get("fire_ms", 1000)) / 1000.0))
		_sockets.append(meshes.sockets)
		var muzzle: LowPolyMesh.Socket = meshes.sockets.get("muzzle")
		_muzzles.append(muzzle)
		_aim_yaw.append(_muzzle_yaw(muzzle))
		_weapons.append(Weapons.of(unit))
		var ground := catalog.unit_class(unit) == "ground"
		_air.append(0 if ground else 1)
		_bank_max.append(BANK_MAX_GROUND if ground else BANK_MAX)
		_hop.append(0.0 if hovers or not ground else float(GAIT_SHARE.get(unit, 1.0)))
		var altitude := 0.0
		if not ground:
			altitude = float(FLIGHT_MIDDLE.get(unit, box.get_center().y)) - box.get_center().y
		_altitude.append(altitude)
		_top.append(box.end.y + altitude)
		_middle.append(box.get_center().y + altitude)
		_mark_radius.append(clampf((box.size.x + box.size.z) * 0.25 * MARK_SHARE, MARK_LEAST, MARK_MOST))
		_mark_height.append(MARK_UP if ground else altitude + box.position.y - MARK_UNDER)
		var style := _troop_style(meshes.body)
		_style.append(style)
		var fall := Fall.MACHINE
		if not ground:
			fall = Fall.AIRCRAFT
		elif _has_channel(meshes.body, Rig.HIP_L) or style == Rig.RANGER or style == Rig.BREACHER:
			fall = Fall.FIGURE
		elif _has_channel(meshes.body, Rig.HIP_HEAVY_L):
			fall = Fall.WALKER
		_fall.append(fall)
		var hip := _joint(meshes.body, Rig.HIP_HEAVY_L) if fall == Fall.WALKER else Vector3.ZERO
		var leg := hip.y
		_leg.append(leg)
		_hip_out.append(absf(hip.x))
		_turn_rate.append(float(TURN_RATE.get(unit, TURN_RATE_DEFAULT)))
		_wheeled.append(1 if WHEEL_STRIDE.has(unit) else 0)
		_turn.append(0.0)
		if fall == Fall.WALKER:
			_stride.append(2.0 * leg * sin(Rig.HEAVY_HIP * _hop[_hop.size() - 1]))
		else:
			_stride.append(float(WHEEL_STRIDE.get(unit, STRIDE * box.size.y)))
		_death_seconds.append(float(DEATH_SECONDS.get(unit, FIGURE_DEATH if fall == Fall.FIGURE else MACHINE_DEATH)))
		_roll.append(float(DEATH_ROLL.get(unit, DEATH_ROLL_DEFAULT)))
		_box.append(box)
		_hull.append(_extremes(meshes.body))
		# Only a walking type's legs (or a troop's limbs) fold dying, so only its lowest point moves.
		var deads: Array = _dead_extremes(meshes.body) if fall == Fall.FIGURE or fall == Fall.WALKER or style >= 0 \
			else [_hull[_hull.size() - 1], _hull[_hull.size() - 1], _hull[_hull.size() - 1]]
		for variant: int in 3:
			_hull_dead.append(deads[variant])
		_charges.append(1 if _weapons[_weapons.size() - 1].kind == Weapons.Kind.CHARGE else 0)
		var melee := _weapons[_weapons.size() - 1].kind == Weapons.Kind.MELEE and muzzle != null
		_melee.append(1 if melee else 0)
		_reach.append(Rig.posed(muzzle.position, muzzle.rig, muzzle.rig2,
			Color(Rig.PUNCH_HOLD, -1.0, 0.0, 0.0)).z if melee else 0.0)
		_range.append(int(catalog.unit_level_stats(unit, level).get("range_units", 0)) / 1000.0)
		var charging := _charges[_charges.size() - 1] == 1
		_near_from.append((_range[_range.size() - 1] + STAND_RAMP if melee else CHARGE_RUN_IN) + widest * 0.7072
			if melee or charging else 0.0)
		_speed.append(catalog.unit_speed(unit) / 1000.0)
		var tables: Array = _troop_tables(meshes.body, style) if style == Rig.RANGER or style == Rig.BREACHER else []
		if tables.is_empty():
			_lift_walk.append(PackedFloat32Array())
			_lift_run.append(PackedFloat32Array())
			_lift_aim.append(0.0)
			_run_stride.append(_stride[_stride.size() - 1])
			_dive_low.append(PackedFloat32Array())
			_dive_front.append(0.0)
		else:
			_lift_walk.append(tables[0])
			_lift_run.append(tables[1])
			_lift_aim.append(tables[2])
			_stride[_stride.size() - 1] = tables[3]
			_run_stride.append(tables[4])
			_dive_low.append(tables[5])
			_dive_front.append(float(tables[6]))
		var recoil: Vector4 = RECOIL.get(unit, Vector4.ZERO)
		_recoil.append(recoil)
		_rock.append(float(ROCK.get(unit, 0.0)))
		_lean.append(float(LEAN.get(unit, 0.0)))
		_attack_pitch.append(float(ATTACK_PITCH.get(unit, 0.0)))
		var weapon := Weapons.of(unit)
		_burst_for.append((weapon.burst - 1) * weapon.burst_gap + (weapon.burst_gap if weapon.burst > 1 else 0.0))
		_burst_gap.append(weapon.burst_gap)
		_kick_for.append(recoil.w + _burst_for[_burst_for.size() - 1])
		_pivot.append(box.get_center() if hovers or not ground else Vector3.ZERO)


## Unit `id`'s place in the arrays, -1 for one not of this side or not deployed yet.
func _index(id: int) -> int:
	var u := id - _first
	return u if u >= 0 and u < _count else -1


## The unit of the other side unit `u` is on (BattleSim.unit_foe), 0 for none or with that side not drawn.
func _foe_of(u: int) -> int:
	return _sim.unit_foe(_first + u) if foes != null else 0


## The world point a unit's enemies' shots are aimed at: its middle.
func aim_point(id: int) -> Vector3:
	var u := _index(id)
	if u < 0:
		return Vector3.ZERO
	var at := _cur[u] + _offset[u]
	return Vector3(at.x, _middle[_type[u]] + _over[u], at.y)


## Unit `id`'s middle as its model is built, without an air unit's flight lift (FLIGHT_MIDDLE): the
## height a death's effects are set at, since its fall brings it down from the flight; over the wall it
## stands on (standing_height).
func rest_point(id: int) -> Vector3:
	var u := _index(id)
	if u < 0:
		return Vector3.ZERO
	var at := _cur[u] + _offset[u]
	return Vector3(at.x, _middle[_type[u]] - _altitude[_type[u]] + _over[u], at.y)


## How high what unit `id` stands on is, as last drawn: the wall under one of the garrison, else the ground, 0.
func standing_height(id: int) -> float:
	var u := _index(id)
	return _over[u] if u >= 0 else 0.0


## Unit `id`'s instance state as last drawn (INSTANCE_CUSTOM: Rig), zeros for an unknown id.
func drawn_state(id: int) -> Color:
	var u := _index(id)
	if u < 0:
		return Color(0, 0, 0, 0)
	return _state[u]


## Harness hooks, read by no game code: unit `id`'s instance transform as last drawn (identity for
## an unknown id), and its step's length (world units walked a step; 0 for an unknown id).
func drawn_transform(id: int) -> Transform3D:
	var u := _index(id)
	if u < 0:
		return Transform3D.IDENTITY
	return _drawn_as[u]


func stride(id: int) -> float:
	var u := _index(id)
	if u < 0:
		return 0.0
	return _stride[_type[u]]


## Harness hook, read by no game code: whether unit `id` is getting back up from a dive it gave up.
func rising(id: int) -> bool:
	var u := _index(id)
	return u >= 0 and _rise_at[u] >= 0.0


## Unit `id`'s socket `name` in the world as last drawn (Rig.posed, as the shaders pose the part it
## is on), or its middle where its model has no such socket.
func socket_point(id: int, name: String) -> Vector3:
	var u := _index(id)
	if u < 0:
		return Vector3.ZERO
	var socket: LowPolyMesh.Socket = _sockets[_type[u]].get(name)
	var drawn := _drawn_as[u]
	if socket == null:
		return Vector3(drawn.origin.x, _middle[_type[u]], drawn.origin.z)
	return drawn * Rig.posed(socket.position, socket.rig, socket.rig2, _state[u], socket.rig3, socket.rig4)


## Whether unit `id`'s model has the socket `name`.
func has_socket(id: int, name: String) -> bool:
	var u := _index(id)
	return u >= 0 and _sockets[_type[u]].has(name)


## Unit `id` fired at `to` (a hit on `building`, or on `unit` of the other side; 0 for the one it is not,
## and a unit is aimed at where it is as the shot leaves) at `now`: its type's weapon from its next socket,
## making an impact of `impact` radius at least on arrival, with a muzzle flash where the model has
## the socket; a rigged unit holds it until its aim's share reaches AIM_READY. Fired on the next
## draw, unless the unit is dying by then: no shot is drawn, only its hit reported (`arrived`).
func shoot(id: int, to: Vector3, building: int, unit: int, impact: float, now: float) -> void:
	var u := _index(id)
	if u < 0:
		return
	_held_at[u] = now
	_held_to[u] = to
	_held_building[u] = building
	_held_unit[u] = unit
	_held_impact[u] = impact


## Reads the units after a sim step, at `now` on the view's clock: those deployed in it start where
## they stand, each with its class's deploy sound, the rest move their last tick's place to the one
## before; each unit that struck a blow in it is marked, and each troop a defense or a unit shot at in it
## keeps the side the shot came from (_knock_from); a charging unit whose blow is due within
## CHARGE_DIVE (and before the next step's) begins its dive, dated to end on the step it is due.
func after_step(now: float) -> void:
	var events := _sim.events
	for i: int in events.count:
		if events.kind[i] == BattleEvents.UNIT_HIT or events.kind[i] == BattleEvents.UNIT_FIGHT:
			var struck := _index(events.source[i])
			if struck >= 0:
				_blow[struck] = 1
	var total := _sim.garrison_count() if _defends else _sim.unit_count()
	for u: int in _count:
		_prev[u] = _cur[u]
		_cur[u] = _world(_sim.unit_position(_first + u))
		if _near_from[_type[u]] > 0.0 and _death_at[u] < 0.0:
			_step_near(u, _type[u])
			if _charges[_type[u]] == 1:
				_time_dive(u, _type[u], now)
	while _count < total:
		var u := _count
		_count += 1
		var at := _world(_sim.unit_position(_first + u))
		_type[u] = _type_of_name.get(_sim.unit_type(_first + u), 0)
		_prev[u] = at
		_cur[u] = at
		_shown[u] = at
		_yaw[u] = DEPLOY_YAW
		_phase[u] = fmod((u + 1) * PHASE_SPREAD, 1.0) * 2.0
		_gait[u] = 0.0
		_flash_at[u] = -1.0
		_death_at[u] = -1.0
		_throw_at[u] = -1.0
		_bar[u] = 1.0
		_aim[u] = 0.0
		_bank[u] = 0.0
		_shots[u] = 0
		_fired_at[u] = -1.0
		_state[u] = Color(0, 0, 0, 0)
		_drawn_as[u] = Transform3D(Basis.IDENTITY, Vector3(at.x, 0.0, at.y))
		_held_at[u] = -1.0
		_blow[u] = 0
		_go[u] = 0.0
		_dive_at[u] = -1.0
		_persona[u] = Rig.persona_of(_first + u)
		_run[u] = 0.0
		_turning[u] = 0.0
		_offset[u] = Vector2.ZERO
		_stand_to[u] = Vector2.ZERO
		_gap_left[u] = INF
		_lean_k[u] = 0.0
		_dive_for[u] = 0
		_slam_gap[u] = 0.0
		_charged[u] = 0
		_rise_at[u] = -1.0
		_spent[u] = 0
		_lies[u] = 0
		_knock[u] = 0.0
		_knock_at[u] = 0.0
		_drift[u] = Vector2.ZERO
		_over[u] = 0.0
		var air := _air[_type[u]] == 1
		if air:
			_air_count += 1
		audio.play(&"deploy_air" if air else &"deploy_ground", DEPLOY_JITTER)
	# After the units deployed in the step, which may be shot in it.
	for i: int in events.count:
		var kind := events.kind[i]
		if kind != BattleEvents.SHOT and kind != BattleEvents.SHELL and kind != BattleEvents.UNIT_FIGHT:
			continue
		var shot := _index(events.target[i])
		if shot < 0:
			continue
		if kind == BattleEvents.UNIT_FIGHT:
			_knock_from(shot, _world(Vector2i(events.from_x[i], events.from_y[i])), now)
		elif _centers.has(events.source[i]):
			_knock_from(shot, _centers[events.source[i]], now)


## Unit `id` was hit: it flashes from `now`.
func hit(id: int, now: float) -> void:
	var u := _index(id)
	if u >= 0:
		_flash_at[u] = now


## How long unit `id`'s death lasts, in seconds, until its body is gone (its class's: FIGURE_DEATH
## or MACHINE_DEATH; a charging unit's its dive, CHARGE_DIVE).
func death_seconds(id: int) -> float:
	var u := _index(id)
	if u < 0:
		return MACHINE_DEATH
	if _charged[u] == 1:
		return CHARGE_DIVE
	return _death_seconds[_type[u]]


## Unit `id` (a charging type) set off its charge at `now`: it is posed between CHARGE_LATE and
## CHARGE_LAST of the way through its dive (a dive timed from the steps, _time_dive, is near there
## already and one further on goes on as it was; one begun late, given up, or none, is put at
## CHARGE_LATE; one already over, run out between two frames at a low frame rate, is held at
## CHARGE_LAST, the same pose to the eye), and is gone under its blast over the rest of it (its
## death, which the sim brings on the same tick, runs from the dive), so the frame its blow is drawn
## in always shows it diving, at any frame rate, and never further back than it was; at `building`,
## the one its blow struck (the wall it dives at, whatever dive ran before).
func charge(id: int, now: float, building: int) -> void:
	var u := _index(id)
	if u >= 0:
		_dive_for[u] = building
		var late := now - CHARGE_DIVE * CHARGE_LATE
		_charged[u] = 1
		_dive_at[u] = late if _dive_at[u] < 0.0 else maxf(minf(_dive_at[u], late), now - CHARGE_DIVE * CHARGE_LAST)
		_rise_at[u] = -1.0


## Charging unit `u` of type `t`, after a step at `now`: while it walks with no dive running, the
## steps its speed takes to close its gap to its reach (_gap_left) date its blow; once that falls
## before the next step's end plus CHARGE_DIVE, its dive begins, dated CHARGE_DIVE before the blow
## and never before `now` (later when the blow is a step off), so it ends as the blow comes whatever
## the frames and never starts part-way. A target it gave a dive up on gets no second dive (its rise
## runs out, and if the blow comes after all charge() poses it): only a new target does, which may
## cut a rise short.
func _time_dive(u: int, t: int, now: float) -> void:
	if _dive_at[u] >= 0.0 or _charged[u] == 1 or _sim.unit_state(_first + u) != BattleArmy.WALKING \
			or _gap_left[u] == INF or _speed[t] <= 0.0:
		return
	var target := _sim.unit_target(_first + u)
	if _spent[u] == 1 and target == _dive_for[u]:
		return
	var steps := ceilf(maxf(_gap_left[u], 0.0) / (_speed[t] * BattleView.TICK_SECONDS))
	var blow := now + steps * BattleView.TICK_SECONDS + CHARGE_LAG
	if blow - CHARGE_DIVE <= now + BattleView.TICK_SECONDS:
		_dive_at[u] = maxf(blow - CHARGE_DIVE, now)
		_dive_for[u] = target
		_spent[u] = 0
		_rise_at[u] = -1.0


## Whether unit `id`'s charge went off (charge()): its death is its dive's end, under its blast.
func charging(id: int) -> bool:
	var u := _index(id)
	return u >= 0 and _charged[u] == 1


## Unit `id`'s body's middle as last drawn (its model's middle through its drawn transform, its fall
## and its flight in it): where an effect that covers the body goes.
func body_point(id: int) -> Vector3:
	var u := _index(id)
	if u < 0:
		return Vector3.ZERO
	return _drawn_as[u] * _box[_type[u]].get_center()


## Unit `id` died: it falls and fades from `now`.
func die(id: int, now: float) -> void:
	var u := _index(id)
	if u >= 0 and _death_at[u] < 0.0:
		# A diving unit's death runs from its dive, which its blow ends.
		_death_at[u] = _dive_at[u] if _charged[u] == 1 else now
		if _air[_type[u]] == 1:
			_air_count -= 1


## How many air units are deployed and alive (BattleView holds the engines' loop while any is).
func air_alive() -> int:
	return _air_count


## Unit `id` was thrown from the field point `from`: it flies from there to its new place from `now`.
func throw_unit(id: int, from: Vector2i, now: float) -> void:
	var u := _index(id)
	if u >= 0:
		_throw_at[u] = now
		_throw_from[u] = _world(from)


## Draws every unit at `alpha` of the way from the last tick but one to the last, at `now`, the
## battle's clock, `delta` seconds of it after the last frame, in the far versions when `far`;
## damaged ones get a bar in `effects`.
func draw(alpha: float, now: float, delta: float, effects: BattleEffects, far: bool) -> void:
	if far != _far_shown:
		_far_shown = far
		for t: int in _types.size():
			var meshes := _far[t] if far else _near[t]
			_bodies[t].mesh = meshes.body
			_outlines[t].mesh = meshes.outline
	_drawn.fill(0)
	for t: int in _types.size():
		_turn[t] = 1.0 - exp(-_turn_rate[t] * delta)
	var ease_gait := minf(1.0, GAIT_EASE * delta)
	var ease_bar := minf(1.0, BAR_EASE * delta)
	var ease_aim := minf(1.0, AIM_EASE * delta)
	var ease_bank := 1.0 - exp(-BANK_EASE * delta)
	var ease_go := 1.0 - exp(-GO_EASE * delta)
	for u: int in _count:
		var t := _type[u]
		var dying := _death_at[u] >= 0.0
		var fade := 0.0
		if dying:
			fade = (now - _death_at[u]) / (CHARGE_DIVE if _charged[u] == 1 else _death_seconds[t])
			if fade >= 1.0:
				continue
			fade = maxf(fade, 0.0)
		var id := _first + u
		var at := _prev[u].lerp(_cur[u], alpha)
		var lift := 0.0
		if _throw_at[u] >= 0.0:
			var k := (now - _throw_at[u]) / THROW_SECONDS
			if k >= 1.0:
				_throw_at[u] = -1.0
			else:
				at = _throw_from[u].lerp(_cur[u], k)
				lift = THROW_HEIGHT * 4.0 * k * (1.0 - k)
		elif dying and _style[t] >= 0 and _charged[u] == 0:
			# A dying troop falls from where it was drawn as it died: its fall's travel is its own
			# (_travel), never the rest of its last step; a jet trooper's flight carries it on, slowing
			# to rest as it meets the ground (_carried).
			at = _shown[u]
			if _style[t] == Rig.JET:
				var lands := JET_LAND * _death_seconds[t]
				var since := now - _death_at[u]
				at += _drift[u] * (_carried(since, lands) - _carried(maxf(since - delta, 0.0), lands))
		var state := _sim.unit_state(id)
		var target := _sim.unit_target(id)
		var foe := _foe_of(u)
		if _melee[t] == 1:
			# Held as it dies, so a body falling at the wall stays there.
			if not dying:
				_offset[u] = _offset[u].move_toward(_stand_to[u], STAND_EASE * delta)
			at += _offset[u]
		elif _charges[t] == 1 and not dying:
			if _dive_at[u] >= 0.0 and _charged[u] == 0 and state != BattleArmy.DEAD \
					and (now - _dive_at[u] > CHARGE_DIVE + CHARGE_WAIT or target != _dive_for[u]):
				_give_up_dive(u, now)
		var moved := at.distance_to(_shown[u])
		if _style[t] == Rig.JET and not dying and delta > 0.0:
			_drift[u] = (at - _shown[u]) / delta
		_shown[u] = at
		var facing := Vector2.ZERO
		var diving_at := _dive_for[u] if _dive_at[u] >= 0.0 and _dive_for[u] != 0 else target
		if _charges[t] == 1 and (_dive_at[u] >= 0.0 or _charged[u] == 1) and _centers.has(diving_at):
			# A diving breacher faces the wall it dives at and closes the gap to it (_dive).
			_slam_gap[u] = _wall_gap(diving_at, at)
			facing = _centers[diving_at] - at
		elif state == BattleArmy.ATTACKING and foe != 0:
			var stands := foes.aim_point(foe)
			facing = Vector2(stands.x, stands.z) - at
		elif state == BattleArmy.ATTACKING and _centers.has(target):
			facing = _centers[target] - at
		else:
			var heading := _sim.unit_heading(id)
			facing = Vector2(heading.x, heading.y)
		if _defends and _air[t] == 0:
			_over[u] = maxf(_over_walls(at), _over[u] - WALL_FALL * delta)
		var was := _yaw[u]
		if facing.length_squared() > 0.0001 and (not dying or _charged[u] == 1):
			_yaw[u] = lerp_angle(_yaw[u], atan2(facing.x, facing.y), _turn[t])
		var stepping := false
		if _leg[t] > 0.0:
			var swung := absf(angle_difference(was, _yaw[u]))
			stepping = swung > TURN_STEPPING * delta and lift == 0.0 and not dying
			if stepping:
				moved += swung * _hip_out[t]
		var aiming := _aims[t] == 1 and state == BattleArmy.ATTACKING and not dying
		var walking := (moved > WALKING and lift == 0.0 and not dying and not aiming) or stepping
		# A breacher's run-in eases out before its gait does (_run_shown shows a run only at a full gait).
		var striding := (walking and _aim[u] == 0.0) or (_run[u] > 0.0 and not dying and _dive_at[u] < 0.0)
		_gait[u] = move_toward(_gait[u], 1.0 if striding else 0.0, ease_gait)
		var moving := 1.0 if walking else 0.0
		if _hovers[t] == 1 or _charges[t] == 1:
			_go[u] = lerpf(_go[u], moving, ease_go)
		if _aims[t] == 1 or _attack_pitch[t] > 0.0:
			var attacking := state == BattleArmy.ATTACKING and not dying
			_aim[u] = move_toward(_aim[u], 1.0 if attacking and _gait[u] == 0.0 and _bank[u] == 0.0 else 0.0, ease_aim)
		_phase[u] = fmod(_phase[u] + moved / lerpf(_stride[t], _run_stride[t], _run_shown(u)), 2.0)
		if _wheeled[t] == 1 and aiming and _gait[u] > 0.0:
			_phase[u] = move_toward(_phase[u], roundf(_phase[u]), ROLL_OUT * delta)
		if _hovers[t] == 1 and delta > 0.0:
			if aiming or _aim[u] > 0.0 or dying:
				_bank[u] = move_toward(_bank[u], 0.0, _bank_max[t] * ease_aim)
			else:
				var turned := -angle_difference(was, _yaw[u]) / delta
				var banking := clampf(turned * BANK_GAIN, -_bank_max[t], _bank_max[t])
				_bank[u] = lerpf(_bank[u], banking, ease_bank)
		var hit := 0.0
		if _flash_at[u] >= 0.0:
			var since := now - _flash_at[u]
			hit = 1.0 - since / HIT_SPAN if since >= 0.0 and since < HIT_SPAN else 0.0
		var style := _style[t]
		if style >= 0 and delta > 0.0:
			var rate := -angle_difference(was, _yaw[u]) / delta
			_turning[u] = lerpf(_turning[u], clampf(rate * TURN_GAIN, -1.0, 1.0) if not dying else 0.0,
				1.0 - exp(-TURN_EASE * delta))
		if style >= 0 and _hovers[t] == 0:
			# A walking troop's run-in share (the breacher's), eased.
			var running := _lean_k[u] * _go[u] if walking and _charges[t] == 1 else 0.0
			_run[u] = move_toward(_run[u], running, RUN_EASE * delta)
		# A troop's shot leaves on the frame its kick starts, from its muzzle as drawn on it (its flash
		# is on the muzzle, Surf.STAR); any other's after the frame, as before.
		var fire_now := false
		if style >= 0:
			fire_now = _release(u, t, now, dying, aiming, effects)
		var placed := Transform3D(Basis(Vector3.UP, _yaw[u] + _aim_yaw[t] * _aim[u]),
			Vector3(at.x, lift + _over[u] + _altitude[t], at.y))
		var dive := -1.0
		if dying:
			if style == Rig.JET:
				# Its bank, its lean and its flight's weave as it was hit, easing out as it falls (_bank and
				# _go ease to 0 while it dies, the weave over WEAVE_FADE of its death).
				var weave := _weave(u, 1.0 - smoothstep(0.0, WEAVE_FADE, fade))
				var roll := Basis(Vector3.RIGHT, weave.z + _lean[t] * _go[u]) * Basis(Vector3.BACK, _bank[u] + weave.x)
				placed = placed * Transform3D(roll, _pivot[t] - roll * _pivot[t] + Vector3(0.0, weave.y, 0.0))
			placed = placed * _fallen(u, t, fade)
			if _charged[u] == 1:
				dive = minf(fade, 1.0)
			elif style >= 0:
				# A troop's dust as it meets the ground, on the frame it does.
				var lands := (JET_LAND if style == Rig.JET else FALL_SHARE) * _death_seconds[t]
				var since := now - _death_at[u]
				if since >= lands and since - delta < lands:
					# Along its body as it lies, either side of its middle, so it shows past it.
					var box := _box[t]
					for k: int in 2:
						var at_end := placed * (box.get_center() + Vector3(0.0, box.size.y * (0.7 * k - 0.35), 0.0))
						effects.puff(Vector3(at_end.x, _over[u] + LAND_DUST * 0.5, at_end.z), LAND_DUST, Weapons.DUST, now, 0.45, 0.12)
		elif _dive_at[u] >= 0.0 and now >= _dive_at[u]:
			dive = minf((now - _dive_at[u]) / CHARGE_DIVE, 1.0)
			placed = placed * _dive(u, t, dive)
		elif _rise_at[u] >= 0.0:
			var up := (now - _rise_at[u]) / CHARGE_RISE
			if up >= 1.0:
				_rise_at[u] = -1.0
			else:
				dive = 1.0 - smoothstep(0.0, 1.0, up)
				placed = placed * _dive(u, t, dive)
		elif style >= 0 or now - _fired_at[u] < _kick_for[t] or now - _flash_at[u] < _flinch_seconds(t) \
				or (_leg[t] > 0.0 and _gait[u] > 0.0) or (_melee[t] == 1 and _aim[u] > 0.0 and (now - _fired_at[u] < Rig.PUNCH_BACK
					or now - _fired_at[u] > _fire_seconds[t] - Rig.WIND_SECONDS)) \
				or (_charges[t] == 1 and _lean_k[u] > 0.0 and _go[u] > 0.0) or (_attack_pitch[t] > 0.0 and _aim[u] > 0.0) \
				or (_hovers[t] == 1 and (absf(moving - _go[u]) > GO_STILL or (_lean[t] > 0.0 and _go[u] > GO_STILL))):
			placed = placed * _body(u, t, now, moving)
		var basis := placed.basis
		var origin := placed.origin
		var x := _phase[u]
		if _hovers[t] == 1:
			x = Rig.BANK_BASE + _bank[u]
		elif _fall[t] == Fall.WALKER:
			x += Rig.HEAVY_BASE
		var z := Rig.troop_z(_persona[u], hit)
		# A living troop's w carries its turn lead (Rig.drive), below 0; its death's fade from 0 up.
		var custom := Color(x, _gait[u] * _hop[t], z, fade if dying or style < 0 else -(0.5 + 0.49 * _turning[u]))
		if style >= 0 and _hovers[t] == 0:
			custom.g = _gait[u] + _run_shown(u)
		elif style == Rig.JET:
			# Its flight's drag: cruising 1, more as it sets off, less as it brakes (Rig).
			custom.g = clampf((_go[u] + 1.5 * (moving - _go[u]) + 1.0) / 3.0, 0.0, 1.0)
		if dive >= 0.0:
			custom.g = -dive
		if _aims[t] == 1 and _aim[u] > 0.0:
			# The fire phase (_fire_phase), inline: the seconds since the shot, else the wind-up.
			var fire := Rig.STRIKE_SECONDS
			if _fired_at[u] >= 0.0:
				var since := now - _fired_at[u]
				if style >= 0 and since < Rig.STRIKE_SECONDS:
					fire = _kicked(t, since)
				elif since < _burst_for[t]:
					fire = fmod(since, _burst_gap[t])
				elif since < Rig.STRIKE_SECONDS:
					fire = since
				else:
					fire += Rig.WIND_SHARE * clampf(1.0 - (_fire_seconds[t] - since) / Rig.WIND_SECONDS, 0.0, 1.0)
			custom = Color(fire + 2.0 * ((_shots[u] + 1) % 2), -_aim[u], z, custom.a)
		_state[u] = custom
		_drawn_as[u] = Transform3D(basis, origin)
		_buffers[t].put(_drawn[t], basis, origin, Color.WHITE, custom)
		if style < 0:
			fire_now = _release(u, t, now, dying, aiming, effects)
		if fire_now:
			var from := _muzzle_at(u, basis, origin)
			var to := _held_to[u] if _held_unit[u] == 0 else foes.aim_point(_held_unit[u])
			effects.fire(_weapons[t], from, to, _held_building[u], _held_unit[u], _held_impact[u], now,
				_socket_of(u) != null and style < 0, 0.0, id)
		_drawn[t] += 1
		if not dying:
			var whole := float(_sim.unit_max_hp(id))
			var left := float(_sim.unit_hp(id)) / whole if whole > 0.0 else 1.0
			_bar[u] = lerpf(_bar[u], left, ease_bar)
			if left < 1.0:
				effects.bar(Vector3(at.x, _top[t] + BAR_OVER + lift + _over[u], at.y), _bar[u],
					MaterialKit.DEFENSE if _defends else MaterialKit.ENERGY)
			if _defends:
				effects.mark(Vector3(at.x, _mark_height[t] + _over[u], at.y), _mark_radius[t], MaterialKit.DEFENSE)
	var started := Time.get_ticks_usec() if Profile.enabled else 0
	for t: int in _types.size():
		if _drawn[t] == 0 and _drawn_last[t] == 0:
			continue
		_drawn_last[t] = _drawn[t]
		_bodies[t].buffer = _buffers[t].data
		_bodies[t].visible_instance_count = _drawn[t]
		_outlines[t].buffer = _buffers[t].data
		_outlines[t].visible_instance_count = _drawn[t]
	if Profile.enabled:
		Profile.since(&"units_upload", started)


## Unit `u` of type `t`'s blow and held shot at `now`: a blow no shot follows (a melee unit's)
## starts its fire phase; a shot held as it died is dropped, its hit reported (`effects.arrived`); a
## held shot whose aim is ready (AIM_READY, or not `aiming`) is released, its fire phase started.
## Whether a shot is to be fired now (from its muzzle as drawn).
func _release(u: int, t: int, now: float, dying: bool, aiming: bool, effects: BattleEffects) -> bool:
	if _blow[u] == 1:
		_blow[u] = 0
		if _held_at[u] < 0.0:
			_fired_at[u] = now
			_shots[u] += 1
	if _held_at[u] >= 0.0 and dying:
		# Held as it died (its blow and its death on one tick, or its aim still rising): no shot
		# leaves a dying unit, but the sim's hit stands, so what it hit is flashed and heard.
		_held_at[u] = -1.0
		if effects.arrived.is_valid() and (_held_building[u] != 0 or _held_unit[u] != 0):
			effects.arrived.call(_held_building[u], _held_unit[u], false)
	elif _held_at[u] >= 0.0 and (_aims[t] == 0 or _aim[u] >= AIM_READY or not aiming):
		_held_at[u] = -1.0
		_fired_at[u] = now
		_shots[u] += 1
		return true
	return false


## Unit `u` of type `t`'s body layer at `now`, `moving` 1 while it walks or flies, else 0: a
## transform in its model's space, under its fall, that moves every part and the outline together.
## Its last shot's kick (RECOIL: pitched back about its feet, or a hovering or flying one's middle,
## and shoved back, instantly, easing home; a burst's each round kicks again; a hovering type springs
## past its rest once; a lift rises and settles), a melee blow's lunge and its wind-up's rock back
## (LUNGE, WIND_PITCH), an air unit's dive at what it shoots (ATTACK_PITCH), a hit's flinch (FLINCH_SECONDS: a figure squashed
## and shoved, a machine shoved and pitched back, an aircraft dropped too), a hovering type's rock
## as it sets off and stops and its lean into its flight (ROCK, LEAN), and a charging type's lean as
## it runs in on its target (CHARGE_LEAN). The identity when none acts.
func _body(u: int, t: int, now: float, moving: float) -> Transform3D:
	var pitch := 0.0
	var shove := 0.0
	var rise := 0.0
	var squash := 0.0
	var recoil := _recoil[t]
	if recoil.w > 0.0 and _fired_at[u] >= 0.0:
		var since := now - _fired_at[u]
		if _style[t] >= 0:
			# A troop's body kicks as its rig's arms do (Rig.troop_kick), in step with them.
			var kick := Rig.troop_kick(_kicked(t, since))
			pitch -= recoil.x * kick
			shove -= recoil.y * kick
		elif since < _burst_for[t]:
			since = fmod(since, _burst_gap[t])
		if since < recoil.w and _style[t] < 0:
			var x := since / recoil.w
			var k := (1.0 - x) * (1.0 - x)
			if _hovers[t] == 1:
				k *= cos(2.5 * PI * x)
			pitch -= recoil.x * k
			shove -= recoil.y * k
			if _fall[t] == Fall.FIGURE and _style[t] < 0:
				squash += KICK_SQUASH * k
			rise += recoil.z * smoothstep(0.0, 0.25, x) * (1.0 - smoothstep(0.25, 1.0, x))
	if _flash_at[u] >= 0.0:
		var since := now - _flash_at[u]
		var flinch := _flinch_seconds(t)
		if since >= 0.0 and since < flinch:
			var k := 1.0 - since / flinch
			k *= k
			shove -= FLINCH_SHOVE * k
			match _fall[t]:
				Fall.FIGURE:
					squash += TROOP_SQUASH * k if _style[t] >= 0 else FLINCH_SQUASH * k
				Fall.AIRCRAFT:
					rise -= FLINCH_DROP * k
					pitch -= FLINCH_PITCH * k
				_:
					pitch -= FLINCH_PITCH * k
	if _hovers[t] == 1:
		pitch += _lean[t] * _go[u] + _rock[t] * (moving - _go[u])
	if _attack_pitch[t] > 0.0 and _aim[u] > 0.0:
		var target := _sim.unit_target(_first + u)
		var foe := _foe_of(u)
		if foe != 0:
			# Down at a unit under it, up at an aircraft over it.
			var to := foes.aim_point(foe)
			var down := atan2(_middle[t] - to.y, maxf(_shown[u].distance_to(Vector2(to.x, to.z)), 0.01))
			pitch += clampf(down, -_attack_pitch[t], _attack_pitch[t]) * _aim[u]
		elif _centers.has(target):
			var down := atan2(_middle[t] - BattleView.HIT_HEIGHT, maxf(_face_gap(_shown[u], target), 0.01))
			pitch += minf(down, _attack_pitch[t]) * _aim[u]
	if _leg[t] > 0.0 and _gait[u] > 0.0:
		# The planted leg's tilt lifts its foot off the ground: the body comes down by as much.
		var x := _phase[u]
		var planted := Rig.heavy_step(x) if fposmod(x - 0.5, 2.0) < 1.0 else Rig.heavy_step(x + 1.0)
		rise -= _leg[t] * (1.0 - cos(Rig.HEAVY_HIP * _gait[u] * _hop[t] * planted))
	if _melee[t] == 1 and _aim[u] > 0.0 and _fired_at[u] >= 0.0:
		var since := now - _fired_at[u]
		var strike := smoothstep(0.0, Rig.PUNCH_OUT, since) * (1.0 - smoothstep(Rig.PUNCH_HOLD, Rig.PUNCH_BACK, since))
		var wind := clampf((_fire_phase(u, t, now) - Rig.STRIKE_SECONDS) / Rig.WIND_SHARE, 0.0, 1.0)
		shove += LUNGE * strike * _aim[u]
		pitch += (LUNGE_PITCH * strike - WIND_PITCH * wind) * _aim[u]
	if _charges[t] == 1:
		pitch += CHARGE_LEAN * _go[u] * _lean_k[u]
	rise += _troop_lift(u, t)
	var bank := _bank[u] if _style[t] == Rig.JET else 0.0
	if _style[t] == Rig.JET and _aim[u] < 1.0:
		var weave := _weave(u, 1.0)
		bank += weave.x
		rise += weave.y
		pitch += weave.z
	if pitch == 0.0 and shove == 0.0 and rise == 0.0 and squash == 0.0 and bank == 0.0:
		return Transform3D.IDENTITY
	var basis := Basis(Vector3.RIGHT, pitch)
	if bank != 0.0:
		# A jet trooper banks as a whole (its rig has no BANK): about its middle, under its pitch.
		basis = basis * Basis(Vector3.BACK, bank)
	if squash != 0.0:
		basis = basis * Basis.from_scale(Vector3(1.0 + squash * 0.5, 1.0 - squash, 1.0 + squash * 0.5))
	var pivot := _pivot[t]
	return Transform3D(basis, pivot - basis * pivot + Vector3(0.0, rise, shove))


## A jet trooper `u`'s flight weave in the share `k` (1 alive): a roll from side to side and a bob
## and a nod twice as fast, out of step with the others (its persona), less as it settles to fire,
## as (roll radians, bob world units, nod radians). It runs on the animation clock (Motion.clock(),
## the shaders' anim_time) with its persona as its phase, as its torso's weave does (Rig._jet), so
## the two stay in step whatever the battle's speed.
func _weave(u: int, k: float) -> Vector3:
	var weave := (1.0 - _aim[u]) * (0.4 + 0.6 * _go[u]) * k
	var beat := TAU * JET_WEAVE_RATE * Motion.clock() + _persona[u]
	return Vector3(JET_ROLL * sin(beat), JET_BOB * sin(2.0 * beat), JET_NOD * sin(2.0 * beat + 0.8)) * weave


## A walking troop `u` of type `t`'s lift (world units, down where negative): its ground tables'
## at its phase, walking and running in their shares, and aimed in its aim's share, so its lowest
## sole stands on the ground as its legs walk, brace or run (none for any other type).
func _troop_lift(u: int, t: int) -> float:
	var walk := _lift_walk[t]
	if walk.is_empty():
		return 0.0
	var at := _phase[u] * 0.5 * LIFT_SAMPLES
	var i := int(at) % LIFT_SAMPLES
	var k := at - floorf(at)
	var j := (i + 1) % LIFT_SAMPLES
	var run := _lift_run[t]
	var walked := lerpf(walk[i], walk[j], k)
	var ran := lerpf(run[i], run[j], k)
	return _gait[u] * lerpf(walked, ran, _run_shown(u)) + _aim[u] * _lift_aim[t]


## A walking troop `u`'s run share as its state shows it: none until its gait is full, then its
## run-in's (_run). Its state's y is its gait plus this, so the shaders' walk (y up to 1) and run
## (y over 1) are its gait and this exactly, and its lift and its step follow the same.
func _run_shown(u: int) -> float:
	return _run[u] if _gait[u] >= 1.0 else 0.0


## How long a hit's flinch on type `t` runs: a troop's (TROOP_FLINCH_SECONDS), any other's.
func _flinch_seconds(t: int) -> float:
	return TROOP_FLINCH_SECONDS if _style[t] >= 0 else FLINCH_SECONDS


## Unit `u` of type `t`'s fire phase at `now` (Rig): the seconds since its last shot (a burst's
## last round, so each round kicks), up to
## Rig.STRIKE_SECONDS, then over the Rig.WIND_SECONDS before its next is due (its type's seconds
## between shots after the last) Rig.STRIKE_SECONDS plus Rig.WIND_SHARE times the wind-up's share;
## Rig.STRIKE_SECONDS, at rest, before its first.
func _fire_phase(u: int, t: int, now: float) -> float:
	if _fired_at[u] < 0.0:
		return Rig.STRIKE_SECONDS
	var since := now - _fired_at[u]
	if since < _burst_for[t]:
		return fmod(since, _burst_gap[t])
	if since < Rig.STRIKE_SECONDS:
		return since
	var wind := clampf(1.0 - (_fire_seconds[t] - since) / Rig.WIND_SECONDS, 0.0, 1.0)
	return Rig.STRIKE_SECONDS + Rig.WIND_SHARE * wind


## How high a garrison unit at the ground point `at` stands on a wall: a wall's own height over its cell,
## rising to it over the last WALL_RISE before it, 0 clear of them all.
func _over_walls(at: Vector2) -> float:
	var place := at + Vector2(_grid) * 0.5
	var over := 0.0
	for k: int in 4:
		var cell := Vector2i(floori(place.x + (WALL_RISE if k % 2 == 0 else -WALL_RISE)),
			floori(place.y + (WALL_RISE if k < 2 else -WALL_RISE)))
		var level: int = walls.get(cell, 0)
		if level == 0:
			continue
		var gap := place.distance_to(place.clamp(Vector2(cell), Vector2(cell + Vector2i.ONE)))
		over = maxf(over, BuildingModels.WallModels.post_height(level) * smoothstep(0.0, 1.0, 1.0 - gap / WALL_RISE))
	return over


## A troop of type `t`'s seconds into its shot's kick (Rig.troop_kick), `since` seconds after its
## burst's first round: a later round (`_burst_gap` apart) takes it back to its kick's height
## (Rig.KICK_ATTACK), not to its start, so a burst holds the kick up and never drops it; its star,
## reading the same phase, opens again smaller (about 0.6) and closes sooner. A
## single-round weapon (_burst_for 0; its _burst_gap is the Weapons default, 0.07, never used) has
## no later round.
func _kicked(t: int, since: float) -> float:
	since = maxf(since, 0.0)
	if _burst_for[t] <= 0.0 or _burst_gap[t] <= 0.0:
		return since
	var again := minf(floorf(since / _burst_gap[t]) * _burst_gap[t], _burst_for[t] - _burst_gap[t])
	return since - again + (Rig.KICK_ATTACK if again > 0.0 else 0.0)


## How many units are drawn this frame, every type.
func drawn() -> int:
	var total := 0
	for n: int in _drawn:
		total += n
	return total


## Unit `u` of type `t` `fade` of the way through its death, in its model's space: fallen as its
## class falls (Fall) over FALL_SHARE of it (an aircraft over all of it, the jet trooper over
## JET_LAND), faster as it goes, a hovering or flying one brought down to the ground (from its
## flight's lift, _altitude, too), and lifted so the lowest of its extreme points is never below the
## ground: those as built and those posed dead, in the share the rig has posed it dead
## (Rig.DIE_SPAN). A human troop travels as it falls and skids to rest (_travel) and settles as it
## lands (_settle). A charging unit dives (_dive).
func _fallen(u: int, t: int, fade: float) -> Transform3D:
	if _charged[u] == 1:
		return _dive(u, t, fade)
	var troop := _style[t] >= 0
	var share := FALL_SHARE
	if _style[t] == Rig.JET:
		share = JET_LAND
	elif _fall[t] == Fall.AIRCRAFT:
		share = 1.0
	var landed := clampf((fade - share) / BOUNCE_SHARE, 0.0, 1.0) if fade > share else 0.0
	if _lies[u] == 1:
		return _lain[u] if troop else _landing(t, _lain[u], landed)
	var lin := minf(fade / share, 1.0)
	var fall := lin * lin
	var travel := _travel(fade, share) if troop else 0.0
	var settle := _settle(fade, share) if troop else 0.0
	var box := _box[t]
	var pivot := Vector3.ZERO
	var turn := Basis.IDENTITY
	var shift := Vector3.ZERO
	var drop := 0.0
	var side := 1.0 if u % 2 == 0 else -1.0
	match _fall[t]:
		Fall.FIGURE when troop:
			# A troop's three deaths (its persona's, as its rig poses it): knocked back onto its
			# back, pitched forward onto its face, or spun and dropped to a side.
			# Each falls along the screen's width (_fall_way), so it lies across the screen, never
			# foreshortened along the view: turned first so its back (knocked back), its front
			# (pitched forward) or its side (spun and dropped) goes down that way. Its topple gives
			# back a little as it bounces.
			var away := _fall_way(u, t)
			var facing := atan2(away.x, away.z)
			var axis := Vector3(away.z, 0.0, -away.x)
			var rebound := REBOUND * settle
			match _persona[u] % 3:
				0:
					turn = Basis(axis, TOPPLE * fall - rebound) * Basis(Vector3.UP, wrapf(facing + PI, -PI, PI) * smoothstep(0.0, 0.6, lin))
					shift = away * TROOP_KNOCK * travel
				1:
					turn = Basis(axis, TOPPLE * 0.9 * fall - rebound) * Basis(Vector3.UP, facing * smoothstep(0.0, 0.6, lin))
					shift = away * TROOP_KNOCK * PITCHED_TRAVEL * travel
				_:
					turn = Basis(axis, TOPPLE * 0.85 * fall - rebound) * Basis(Vector3.UP, SPUN * side * fall)
					shift = away * TROOP_KNOCK * SPUN_TRAVEL * travel
		Fall.FIGURE:
			var away := _fall_way(u, t)
			turn = Basis(Vector3(away.z, 0.0, -away.x), TOPPLE * fall)
			shift = away * KNOCK_BACK * lin
		Fall.WALKER:
			turn = Basis(Vector3.RIGHT, WALKER_PITCH * fall) * Basis(Vector3.BACK, side * WALKER_ROLL * fall)
			drop = box.size.y * fall
		Fall.MACHINE:
			var roll := fall
			drop = box.position.y * fall
			if _hovers[t] == 1:
				drop = box.position.y * smoothstep(0.0, HOVER_FAIL, lin)
				roll = clampf((lin - HOVER_FAIL) / (1.0 - HOVER_FAIL), 0.0, 1.0)
				roll *= roll
			pivot = Vector3(side * box.end.x, 0.0, 0.0)
			turn = Basis(Vector3.BACK, -side * _roll[t] * roll)
		Fall.AIRCRAFT when troop:
			# The jet trooper: its turns go with its travel, so they ease out as it skids to rest.
			pivot = box.get_center()
			turn = Basis(Vector3.UP, TAU * JET_TURNS * travel) * Basis(Vector3.RIGHT, DIVE_PITCH * travel) \
				* Basis(Vector3.BACK, DIVE_ROLL * travel)
			shift = _fall_way(u, t) * JET_KNOCK * travel
		Fall.AIRCRAFT:
			pivot = box.get_center()
			turn = Basis(Vector3.UP, TAU * SPIRAL_TURNS * fall) * Basis(Vector3.RIGHT, DIVE_PITCH * fall) \
				* Basis(Vector3.BACK, DIVE_ROLL * fall)
			drop = box.end.y * fall
	var fallen := Transform3D(turn, pivot - turn * pivot + shift)
	var dead := smoothstep(0.0, Rig.DIE_SPAN, fade)
	var lowest := _lowest(fallen, _hull_dead[t * 3 + _persona[u] % 3] if dead >= 0.5 else _hull[t])
	var altitude := _altitude[t]
	if _style[t] == Rig.JET:
		# Its jetpack fails: a jolt up as it sputters (JET_LURCH at its height, a third of the way
		# through, easing into the fall), then the fall, brought down so its lowest point meets the
		# ground as it lands, faster as it goes; never below the ground on the way, whatever its
		# pose (the two terms meet as it lands, so the floor adds no step there). Its lowest point
		# steps as the dead hull takes over (dead 0.5, a fifth of the way through its death), the
		# height by that step times the fall's share then (about 0.1): 0.003 for the jet trooper.
		var lurch := clampf(fade / JET_LURCH_SHARE, 0.0, 1.0)
		fallen.origin.y += maxf(JET_LURCH * 6.75 * lurch * (1.0 - lurch) * (1.0 - lurch)
			- (altitude + lowest - GROUND_MARGIN) * fall, GROUND_MARGIN * fall - lowest - altitude)
	else:
		fallen.origin.y += maxf(-drop - altitude * fall, GROUND_MARGIN * fall - lowest - altitude)
	if troop:
		fallen.origin.y += BOUNCE * settle
		# Its skid (and its settle, within it) over, it lies still.
		if fade >= share + SKID_SHARE and dead >= 1.0:
			_lain[u] = fallen
			_lies[u] = 1
		return fallen
	if lin >= 1.0 and dead >= 1.0:
		_lain[u] = fallen
		_lies[u] = 1
	return _landing(t, fallen, landed)


## How far through its travel a troop falling over `share` of its death is at `fade`, 0 to 1: from
## rest, its speed growing with its topple's (the travel as the square of the fall's progress) until
## it meets the ground, then skidding on, slowed evenly to rest over SKID_SHARE, the speed it lands at
## the speed its skid starts at, so it never steps.
static func _travel(fade: float, share: float) -> float:
	var fallen := share / (share + SKID_SHARE)
	if fade < share:
		var k := fade / share
		return fallen * k * k
	var skid := minf((fade - share) / SKID_SHARE, 1.0)
	return fallen + (1.0 - fallen) * (1.0 - (1.0 - skid) * (1.0 - skid))


## How far a jet trooper's flight has carried it `since` seconds into its death, landing at `lands`
## (in seconds of its velocity as it died): at its flight's speed at first, slowed evenly to rest as
## it meets the ground.
static func _carried(since: float, lands: float) -> float:
	if since >= lands:
		return lands * 0.5
	return since - since * since / (2.0 * lands)


## A troop's settle at `fade` of its death, having met the ground at `share` of it: its height, as a
## share of BOUNCE, over SETTLE_SHARE: a bounce over SETTLE_SPLIT of it, then a second contact
## SETTLE_SECOND as high (as long as its height asks, for the same pull); 0 before and after.
static func _settle(fade: float, share: float) -> float:
	var k := (fade - share) / SETTLE_SHARE
	if k <= 0.0 or k >= 1.0:
		return 0.0
	if k < SETTLE_SPLIT:
		return sin(PI * k / SETTLE_SPLIT)
	return SETTLE_SECOND * sin(PI * (k - SETTLE_SPLIT) / (1.0 - SETTLE_SPLIT))


## A fall `fallen` of type `t`, `landed` of the way through its landing: a figure bounces, a walker
## is squashed about the ground.
func _landing(t: int, fallen: Transform3D, landed: float) -> Transform3D:
	if landed <= 0.0 or landed >= 1.0:
		return fallen
	var landing := sin(PI * landed)
	if _fall[t] == Fall.FIGURE:
		fallen.origin.y += BOUNCE * landing
	elif _fall[t] == Fall.WALKER:
		fallen = Transform3D.IDENTITY.scaled(Vector3(1.0, 1.0 - LAND_SQUASH * landing, 1.0)) * fallen
	return fallen


## The way figure `u` of type `t` falls, in its model's space: along the screen's width (the
## battle camera's fixed yaw, IsoCamera.YAW_DEG), so it lies across the screen and reads as fallen;
## a troop away from the defense or the unit whose shot or shell last came at it within KNOCK_FRESH of its
## death
## (_knock), any other figure, or a troop with none, on the side behind it rather than before it.
func _fall_way(u: int, t: int) -> Vector3:
	var across := Basis(Vector3.UP, deg_to_rad(IsoCamera.YAW_DEG)) * Vector3.RIGHT
	var facing := Basis(Vector3.UP, _yaw[u] + _aim_yaw[t] * _aim[u])
	if _knock[u] != 0.0 and _death_at[u] - _knock_at[u] <= KNOCK_FRESH:
		return facing.inverse() * across * _knock[u]
	var away := facing.inverse() * across
	return -away if away.z > 0.0 else away


## Troop `u` was shot at from `place` (a shot or a shell aimed at it) at `now`: which way
## along the screen's width it lies from it, and when, the way it falls if it dies within
## KNOCK_FRESH (_fall_way). A unit already dying keeps its own.
func _knock_from(u: int, place: Vector2, now: float) -> void:
	if _style[_type[u]] < 0 or _death_at[u] >= 0.0:
		return
	var across := Basis(Vector3.UP, deg_to_rad(IsoCamera.YAW_DEG)) * Vector3.RIGHT
	var from := _cur[u] - place
	_knock[u] = signf(from.x * across.x + from.y * across.z)
	_knock_at[u] = now


## A charging unit `u` of type `t` `k` of the way through its dive (CHARGE_DIVE; its rig crouches,
## launches and flies it at its target, Rig): pitched forward about its feet from CHARGE_PITCH_FROM
## of the way on (_dive_turn), off the ground from Rig.LAUNCH_FROM, rising CHARGE_HOP by the middle
## of its flight and held there, leaping forward to the wall it dives at (_slam_gap as last drawn,
## less its front's reach, _dive_front), so its charge slams onto the wall while it is in the air; its
## lowest point (_dive_low) on the ground until it leaves it.
func _dive(u: int, t: int, k: float) -> Transform3D:
	var low := _dive_low[t]
	var lift := 0.0
	if not low.is_empty():
		var at := k * DIVE_SAMPLES
		var i := mini(int(at), DIVE_SAMPLES - 1)
		lift = -lerpf(low[i], low[i + 1], at - i)
	var air := clampf((k - Rig.LAUNCH_FROM) / (1.0 - Rig.LAUNCH_FROM), 0.0, 1.0)
	var reach := clampf(_slam_gap[u] - _dive_front[t] - CHARGE_FACE, -1.0, 3.0) * smoothstep(0.0, 1.0, air)
	return Transform3D(_dive_turn(k), Vector3(0.0, lift + GROUND_MARGIN + CHARGE_HOP * smoothstep(0.0, 0.5, air), reach))


## How far the ground point `at` is from building `id`'s drawn wall, along the line to its center
## (world units, 0 or less at it): its distance from the center less how far out along that line the
## furthest drawn part inside the corridor its body sweeps (SLAM_HALF_WIDTH either side) stands.
func _wall_gap(id: int, at: Vector2) -> float:
	var d := at - _centers[id]
	var angle := atan2(d.y, d.x)
	var r := _outline(id)
	var reach := 0.0
	for k: int in OUTLINE_SECTORS:
		var off := angle_difference(angle, TAU * (k + 0.5) / OUTLINE_SECTORS)
		if absf(off) < PI * 0.5 and absf(r[k] * sin(off)) <= SLAM_HALF_WIDTH:
			reach = maxf(reach, r[k] * cos(off))
	return d.length() - reach


## Where unit `id`'s charge slams onto building `building` (BattleView draws its blast there): the
## building's drawn wall toward the unit, SLAM_HEIGHT up.
func slam_point(id: int, building: int) -> Vector3:
	var u := _index(id)
	if u < 0 or not _centers.has(building):
		return Vector3.ZERO
	var center := _centers[building]
	var d := (_shown[u] - center)
	var away := d.normalized() if d.length_squared() > 0.0001 else Vector2.RIGHT
	var wall := center + away * _outline_at(building, atan2(away.y, away.x))
	return Vector3(wall.x, SLAM_HEIGHT, wall.y)


## Building `id`'s drawn outline's reach from its center at the angle `angle` (radians, round world
## +Y from +X toward +Z): its sector's (_outline).
func _outline_at(id: int, angle: float) -> float:
	var r := _outline(id)
	return r[int(fposmod(angle / TAU, 1.0) * OUTLINE_SECTORS) % OUTLINE_SECTORS]


## Building `id`'s drawn outline (prepare_outlines), or for one it was not given its footprint's
## square, made once and kept (a dive at a building prepare_outlines skipped: none can be made while
## the army brings a charging unit, since it is made then for every building).
func _outline(id: int) -> PackedFloat32Array:
	if not _drawn_walls.has(id):
		_drawn_walls[id] = _square_outline(_sizes.get(id, 1) * 0.5)
	return _drawn_walls[id]


## Makes every building's drawn outline as the battle opens, so no dive measures one in the draw:
## per sector round its center (OUTLINE_SECTORS), the furthest of its view's vertices (`views`, by
## building id; every one, its moving parts included) between OUTLINE_LOW and OUTLINE_HIGH over the
## ground, never past its footprint's square; a sector nothing is drawn in takes its nearest drawn
## neighbor's. Kept by type and level (`models`,
## by building id) from battle to battle, so a model is measured once. A wall (no view) is measured
## from the merged walls' mesh (`walls`), its vertices over its own cell, in one pass over the mesh;
## any other building with no view takes its footprint's square. Nothing is made when the army
## brings no charging unit (a weapon of Weapons.Kind.CHARGE: _charges), since only a dive reads them;
## a building with none reads its footprint's square (_outline).
func prepare_outlines(views: Dictionary, models: Dictionary[int, String], walls: MeshInstance3D) -> void:
	outlines_usec = 0
	walls_usec = 0
	if not 1 in _charges:
		return
	var started := Time.get_ticks_usec()
	var cells: Dictionary[Vector2i, int] = {}
	for id: int in _centers:
		if not views.has(id) and _sizes.get(id, 1) == 1:
			cells[Vector2i(floori(_centers[id].x), floori(_centers[id].y))] = id
	var walled := _measure_walls(walls, cells)
	walls_usec = Time.get_ticks_usec() - started
	for id: int in _centers:
		var half: float = _sizes.get(id, 1) * 0.5
		var view: Node3D = views.get(id)
		if view == null:
			_drawn_walls[id] = _finish_outline(walled[id], half) if walled.has(id) else _square_outline(half)
			continue
		var key: String = models.get(id, "")
		if not _outlines_by_model.has(key):
			_outlines_by_model[key] = _measure_outline(view, half)
		_drawn_walls[id] = _outlines_by_model[key]
	outlines_usec = Time.get_ticks_usec() - started


## A footprint's square outline, `half` its half side.
static func _square_outline(half: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(OUTLINE_SECTORS)
	for k: int in OUTLINE_SECTORS:
		var angle := TAU * (k + 0.5) / OUTLINE_SECTORS
		r[k] = half / maxf(absf(cos(angle)), absf(sin(angle)))
	return r


## The drawn outline of `view` (a building's, its origin on the ground at its center) inside a square
## of half side `half` (prepare_outlines), from its meshes' vertices in its own space.
static func _measure_outline(view: Node3D, half: float) -> PackedFloat32Array:
	var r := PackedFloat32Array()
	r.resize(OUTLINE_SECTORS)
	for child: Node in view.find_children("*", "MeshInstance3D", true, false):
		var instance := child as MeshInstance3D
		if instance.mesh == null:
			continue
		var xf := Transform3D.IDENTITY
		var node: Node = instance
		while node != view and node is Node3D:
			xf = (node as Node3D).transform * xf
			node = node.get_parent()
		for surface: int in instance.mesh.get_surface_count():
			var vertices: PackedVector3Array = instance.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
			for i: int in vertices.size():
				var p := xf * vertices[i]
				if p.y < OUTLINE_LOW or p.y > OUTLINE_HIGH:
					continue
				var sector := int(fposmod(atan2(p.z, p.x) / TAU, 1.0) * OUTLINE_SECTORS) % OUTLINE_SECTORS
				r[sector] = maxf(r[sector], Vector2(p.x, p.z).length())
	return _finish_outline(r, half)


## The walls' outlines from the merged walls' mesh `walls` (world space), by wall: its vertices
## between OUTLINE_LOW and OUTLINE_HIGH over its own cell (`cells`, the wall by its cell), the
## furthest from the cell's middle in each sector, unfinished (_finish_outline).
func _measure_walls(walls: MeshInstance3D, cells: Dictionary[Vector2i, int]) -> Dictionary[int, PackedFloat32Array]:
	var out: Dictionary[int, PackedFloat32Array] = {}
	if walls == null or walls.mesh == null or cells.is_empty():
		return out
	var xf := walls.transform
	for surface: int in walls.mesh.get_surface_count():
		var vertices: PackedVector3Array = walls.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for i: int in vertices.size():
			var p := xf * vertices[i]
			if p.y < OUTLINE_LOW or p.y > OUTLINE_HIGH:
				continue
			var id: int = cells.get(Vector2i(floori(p.x), floori(p.z)), 0)
			if id == 0:
				continue
			if not out.has(id):
				var fresh := PackedFloat32Array()
				fresh.resize(OUTLINE_SECTORS)
				out[id] = fresh
			var d := Vector2(p.x - _centers[id].x, p.z - _centers[id].y)
			var sector := int(fposmod(atan2(d.y, d.x) / TAU, 1.0) * OUTLINE_SECTORS) % OUTLINE_SECTORS
			out[id][sector] = maxf(out[id][sector], d.length())
	return out


## A measured outline `r` (the furthest drawn point per sector, 0 where none) finished: never past
## the footprint's square (`half` its half side), a sector with nothing drawn taking its nearest drawn
## neighbor's (the square where nothing is drawn at all).
static func _finish_outline(r: PackedFloat32Array, half: float) -> PackedFloat32Array:
	var square := _square_outline(half)
	var filled := PackedFloat32Array()
	filled.resize(OUTLINE_SECTORS)
	for k: int in OUTLINE_SECTORS:
		var found := 0.0
		for n: int in OUTLINE_SECTORS / 2 + 1:
			found = maxf(r[(k + n) % OUTLINE_SECTORS], r[(k - n + OUTLINE_SECTORS) % OUTLINE_SECTORS])
			if found > 0.0:
				break
		filled[k] = minf(found, square[k]) if found > 0.0 else square[k]
	return filled


## A dive's pitch at `k` of the way through it (_dive).
static func _dive_turn(k: float) -> Basis:
	return Basis(Vector3.RIGHT, CHARGE_PITCH * smoothstep(CHARGE_PITCH_FROM, 1.0, k))


## The lowest of `points` (a model's extreme points) moved by `by`.
static func _lowest(by: Transform3D, points: PackedVector3Array) -> float:
	var lowest := INF
	for point: Vector3 in points:
		lowest = minf(lowest, (by * point).y)
	return lowest


## The socket unit `u`'s last counted shot leaves (`_shots` is stepped before it is read): its
## weapon record's sockets in turn, the shot's index from 0 picking one; null where the model has
## none.
func _socket_of(u: int) -> LowPolyMesh.Socket:
	var names := _weapons[_type[u]].sockets
	if names.is_empty():
		return null
	return _sockets[_type[u]].get(names[(_shots[u] - 1) % names.size()])


## Unit `u`'s muzzle in the world, drawn with `basis` at `origin`: the socket of its last counted
## shot (_socket_of), posed by the state it was last drawn in, or its middle.
func _muzzle_at(u: int, basis: Basis, origin: Vector3) -> Vector3:
	var socket := _socket_of(u)
	if socket == null:
		return Vector3(origin.x, _middle[_type[u]], origin.z)
	return origin + basis * Rig.posed(socket.position, socket.rig, socket.rig2, _state[u], socket.rig3, socket.rig4)


## Where a melee unit of type `t`, at the ground point `at`, with `target` its target, is drawn
## standing off it (its offset):
## toward its target's face, as far as its fist's reach at a punch's full stretch leaves short of it
## and STAND_INSET in, at most STAND_OFF, stepped in over the last STAND_RAMP of its way to its reach;
## none while it has no building as its target.
func _stand_off(t: int, target: int, at: Vector2) -> Vector2:
	if not _centers.has(target):
		return Vector2.ZERO
	var gap := _face_gap(at, target)
	if gap <= 0.0:
		return Vector2.ZERO
	var center := _centers[target]
	var half: float = _sizes.get(target, 1) * 0.5
	var face := at.clamp(center - Vector2(half, half), center + Vector2(half, half))
	var want := clampf(gap + STAND_INSET - _reach[t], 0.0, STAND_OFF) \
		* clampf(1.0 - (gap - _range[t]) / STAND_RAMP, 0.0, 1.0)
	return (face - at) / gap * want


## Where a melee unit of type `t`, at the ground point `at`, is drawn standing off the unit `foe` it fights
## (its offset): as _stand_off stands it off a building, its fist reaching the other's side.
func _stand_off_unit(t: int, foe: int, at: Vector2) -> Vector2:
	var line := _world(_sim.unit_position(foe)) - at
	var apart := line.length()
	if apart < 0.0001:
		return Vector2.ZERO
	var want := clampf(apart - foes.half_width(foe) - _reach[t], 0.0, STAND_OFF) \
		* clampf(1.0 - (apart - _range[t]) / STAND_RAMP, 0.0, 1.0)
	return line / apart * want


## Half how wide unit `id`'s model is, 0 for an unknown id.
func half_width(id: int) -> float:
	var u := _index(id)
	if u < 0:
		return 0.0
	var size := _box[_type[u]].size
	return minf(size.x, size.z) * 0.5


## A melee or charging unit `u` of type `t`, once a sim step, from its place in the sim and its target:
## a melee one's stand-off to ease toward (_stand_off, none far from its target); a charging one's
## way still to go to its reach and its run-in lean's share (none far from it). Only a melee one ever
## fights a unit: a charging one goes for its building past them all.
func _step_near(u: int, t: int) -> void:
	var target := _sim.unit_target(_first + u)
	var foe := _foe_of(u)
	var at := _cur[u]
	if foe != 0:
		_stand_to[u] = _stand_off_unit(t, foe, at)
		return
	var near := _centers.has(target) and at.distance_squared_to(_centers[target]) < _near_from[t] * _near_from[t]
	if _melee[t] == 1:
		_stand_to[u] = _stand_off(t, target, at) if near else Vector2.ZERO
		return
	var gap := _face_gap(at, target) if near else INF
	_gap_left[u] = gap - _range[t]
	_lean_k[u] = clampf(1.0 - gap / CHARGE_RUN_IN, 0.0, 1.0)


## Unit `u` gives up the dive it began, its blow not come: it gets back up from `now`, and dives on
## that target no more (_time_dive).
func _give_up_dive(u: int, now: float) -> void:
	_dive_at[u] = -1.0
	_rise_at[u] = now
	_spent[u] = 1


## How far the ground point `at` is from building `building`'s footprint (world units, 0 inside it).
func _face_gap(at: Vector2, building: int) -> float:
	var center := _centers[building]
	var half: float = _sizes.get(building, 1) * 0.5
	return at.distance_to(at.clamp(center - Vector2(half, half), center + Vector2(half, half)))


## The ground point (world x and z) of a field point.
func _world(at: Vector2i) -> Vector2:
	return Vector2(at.x / 1000.0 - _grid.x * 0.5, at.y / 1000.0 - _grid.y * 0.5)


func _resize(capacity: int) -> void:
	_type.resize(capacity)
	_prev.resize(capacity)
	_cur.resize(capacity)
	_shown.resize(capacity)
	_yaw.resize(capacity)
	_phase.resize(capacity)
	_gait.resize(capacity)
	_flash_at.resize(capacity)
	_death_at.resize(capacity)
	_throw_at.resize(capacity)
	_throw_from.resize(capacity)
	_bar.resize(capacity)
	_aim.resize(capacity)
	_bank.resize(capacity)
	_shots.resize(capacity)
	_drawn_as.resize(capacity)
	_fired_at.resize(capacity)
	_state.resize(capacity)
	_held_at.resize(capacity)
	_go.resize(capacity)
	_dive_at.resize(capacity)
	_persona.resize(capacity)
	_run.resize(capacity)
	_turning.resize(capacity)
	_slam_gap.resize(capacity)
	_lain.resize(capacity)
	_lies.resize(capacity)
	_knock.resize(capacity)
	_knock_at.resize(capacity)
	_drift.resize(capacity)
	_offset.resize(capacity)
	_stand_to.resize(capacity)
	_gap_left.resize(capacity)
	_lean_k.resize(capacity)
	_dive_for.resize(capacity)
	_charged.resize(capacity)
	_rise_at.resize(capacity)
	_spent.resize(capacity)
	_blow.resize(capacity)
	_held_to.resize(capacity)
	_held_building.resize(capacity)
	_held_unit.resize(capacity)
	_held_impact.resize(capacity)
	_over.resize(capacity)


## Whether any part of a mesh has the surface flag `flag`: Surf.BOB for a hovering or flying
## unit's.
static func _has_flag(mesh: Mesh, flag: int) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	var uv2s: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
	for uv2: Vector2 in uv2s:
		if (roundi(uv2.y) & flag) != 0:
			return true
	return false


## The yaw a type turns by at full aim so that its aimed `muzzle` (on Rig.AIM, posed aimed) points
## ahead: minus its level direction's angle off +Z, or 0 for none, or within AIM_YAW_VERTICAL of
## vertical.
static func _muzzle_yaw(muzzle: LowPolyMesh.Socket) -> float:
	if muzzle == null:
		return 0.0
	var troop := Rig.troop_style(roundi(muzzle.rig.w)) >= 0 or Rig.troop_style(roundi(muzzle.rig2.w)) >= 0
	if not troop and roundi(muzzle.rig.w) != Rig.AIM and roundi(muzzle.rig2.w) != Rig.AIM:
		return 0.0
	var aimed := Color(Rig.STRIKE_SECONDS, -1, 0, 0) if troop else Color(1, -1, 0, 0)
	var ahead := Rig.posed_direction(muzzle.direction, muzzle.rig, muzzle.rig2, aimed, muzzle.rig3, muzzle.rig4).normalized()
	if absf(ahead.y) > cos(AIM_YAW_VERTICAL):
		return 0.0
	return -atan2(ahead.x, ahead.z)


## A mesh's extreme points (_extremes) posed dead (the rig's death pose at its end, Rig), from every
## DEAD_SAMPLE-th vertex, for each of the three deaths (a troop's personas, Rig.persona_for_death; any
## other's are one): worked out once a mesh and kept (_dead_hulls), since they depend on the mesh
## alone.
static func _dead_extremes(mesh: Mesh) -> Array:
	if _dead_hulls.has(mesh):
		return _dead_hulls[mesh]
	var arrays := mesh.surface_get_arrays(0)
	var all: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints := _joint_arrays(mesh)
	var troop := _troop_style(mesh) >= 0
	var hulls := []
	for variant: int in 3:
		if variant > 0 and not troop:
			hulls.append(hulls[0])
			continue
		var dead := Color(0, 0, Rig.troop_z(Rig.persona_for_death(variant), 0.0) if troop else 0.0, 1)
		var vertices := PackedVector3Array()
		# A jet trooper's limbs flail dying (Rig.JET_FLAIL, on the clock): posed at both ends of the
		# flail, so neither swing shows through the ground.
		for clock: float in [0.0, 0.5 / Rig.JET_FLAIL_RATE]:
			var d := Rig.drive(dead, clock)
			for i: int in range(0, all.size(), DEAD_SAMPLE):
				vertices.append(_posed_vertex(all[i], joints, i, dead, d))
		hulls.append(_extremes_of(vertices))
	_dead_hulls[mesh] = hulls
	return hulls


## A mesh's joints a vertex: its CUSTOM1 and CUSTOM2 and, on a troop's (Surf.RIG_DEEP), its CUSTOM0
## and CUSTOM3, in that order (Rig.posed's rig to rig4); empty arrays where it has none.
static func _joint_arrays(mesh: Mesh) -> Array[PackedFloat32Array]:
	var arrays := mesh.surface_get_arrays(0)
	var joints: Array[PackedFloat32Array] = []
	var deep := _has_flag(mesh, Surf.RIG_DEEP)
	for slot: int in [Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM3]:
		var custom: PackedFloat32Array = PackedFloat32Array()
		if arrays[slot] != null and (deep or slot == Mesh.ARRAY_CUSTOM1 or slot == Mesh.ARRAY_CUSTOM2):
			custom = arrays[slot]
		joints.append(custom)
	return joints


## Vertex `i`'s joint at `level` (0 to 3) of `joints` (_joint_arrays), zero where it has none.
static func _joint_at(joints: Array[PackedFloat32Array], level: int, i: int) -> Vector4:
	var custom := joints[level]
	if custom.size() <= i * 4 + 3:
		return Vector4.ZERO
	return Vector4(custom[i * 4], custom[i * 4 + 1], custom[i * 4 + 2], custom[i * 4 + 3])


## `point`, vertex `i` of a mesh with `joints`, posed for `state` (its drive `d`).
static func _posed_vertex(point: Vector3, joints: Array[PackedFloat32Array], i: int, state: Color, d: Rig.Drive) -> Vector3:
	var rig := _joint_at(joints, 0, i)
	var rig2 := _joint_at(joints, 1, i)
	if rig.w == 0.0 and rig2.w == 0.0:
		return point
	return Rig.posed(point, rig, rig2, state, _joint_at(joints, 2, i), _joint_at(joints, 3, i), d)


## The troop style of a mesh (Rig.troop_style of its first troop joint), -1 for none.
static func _troop_style(mesh: Mesh) -> int:
	var arrays := mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_CUSTOM1] == null:
		return -1
	var joints: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
	for i: int in range(3, joints.size(), 4):
		var style := Rig.troop_style(roundi(joints[i]))
		if style >= 0:
			return style
	return -1


## A walking troop's ground tables (_lift_walk and the rest), from its mesh posed through Rig: its
## soles (the vertices on its ankles within SOLE_BAND of the lowest) posed over a gait cycle, walking
## and running (the breacher's), and aimed, each lift the one that stands the lowest sole on the
## ground; its step walking and running, the left ankle's travel back over its stance (Rig.GAIT_WALK's
## share of the cycle) a step; and over its dive, pitched as _dive pitches it, the lift that keeps its
## lowest sampled point on the ground and, at its end, how far forward it reaches. Kept by mesh.
static func _troop_tables(mesh: Mesh, style: int) -> Array:
	if _troop_cache.has(mesh):
		return _troop_cache[mesh]
	var arrays := mesh.surface_get_arrays(0)
	var all: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var joints := _joint_arrays(mesh)
	var ankles: Array[int] = [Rig.troop(style, Rig.TJ_ANKLE_L), Rig.troop(style, Rig.TJ_ANKLE_R)]
	var lowest := INF
	for i: int in all.size():
		if roundi(_joint_at(joints, 0, i).w) in ankles:
			lowest = minf(lowest, all[i].y)
	var soles: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var ankle := Vector4.ZERO
	var ankle_i := -1
	for i: int in all.size():
		var own := roundi(_joint_at(joints, 0, i).w)
		for s: int in 2:
			if own == ankles[s] and all[i].y < lowest + SOLE_BAND:
				soles[s].append(i)
		if own == ankles[0] and ankle_i < 0:
			ankle_i = i
			ankle = _joint_at(joints, 0, i)
	# The lift that stands the lowest sole of the feet `on` (both, or the planted ones) on the ground.
	var lift := func(state: Color, on: Array[int]) -> float:
		var d := Rig.drive(state, 0.0)
		var low := INF
		for s: int in on:
			for i: int in soles[s]:
				low = minf(low, _posed_vertex(all[i], joints, i, state, d).y)
		return -low if low < INF else NAN
	# Over a cycle, the planted feet's lift; in a stride's flight (no foot planted, a run's) the
	# lift goes straight from its take-off's to its landing's.
	var cycle := func(y: float, duty: float) -> PackedFloat32Array:
		var lifts := PackedFloat32Array()
		for k: int in LIFT_SAMPLES:
			var x := 2.0 * k / LIFT_SAMPLES
			var on: Array[int] = []
			for s: int in 2:
				if fposmod(x * 0.5 + 0.5 * s, 1.0) < duty:
					on.append(s)
			lifts.append(lift.call(Color(x, y, 0.0, 0.0), on))
		for k: int in LIFT_SAMPLES:
			if not is_nan(lifts[k]):
				continue
			var before := k
			var after := k
			while is_nan(lifts[before]):
				before = (before + LIFT_SAMPLES - 1) % LIFT_SAMPLES
			while is_nan(lifts[after]):
				after = (after + 1) % LIFT_SAMPLES
			var span := (after - before + LIFT_SAMPLES) % LIFT_SAMPLES
			var into := (k - before + LIFT_SAMPLES) % LIFT_SAMPLES
			lifts[k] = lerpf(lifts[before], lifts[after], float(into) / span) + FLIGHT_HOP * sin(PI * into / span)
		return lifts
	var both: Array[int] = [0, 1]
	var walk: PackedFloat32Array = cycle.call(1.0, Rig.GAIT_WALK[style * 6 + 1])
	var run: PackedFloat32Array = cycle.call(2.0, Rig.GAIT_RUN[1]) if style == Rig.BREACHER else walk
	var aimed: float = lift.call(Color(Rig.STRIKE_SECONDS, -1.0, 0.0, 0.0), both) if style == Rig.RANGER else 0.0
	var pivot := Vector3(ankle.x, ankle.y, ankle.z)
	var travel := func(y: float, duty: float) -> float:
		if ankle_i < 0:
			return 0.01
		var start := Color(0.0, y, 0.0, 0.0)
		var end := Color(2.0 * duty, y, 0.0, 0.0)
		var from := Rig.posed(pivot, Vector4.ZERO, _joint_at(joints, 1, ankle_i), start, _joint_at(joints, 2, ankle_i))
		var to := Rig.posed(pivot, Vector4.ZERO, _joint_at(joints, 1, ankle_i), end, _joint_at(joints, 2, ankle_i))
		return maxf((from.z - to.z) / (2.0 * duty), 0.01)
	var walk_stride: float = travel.call(1.0, Rig.GAIT_WALK[style * 6 + 1])
	var run_stride: float = travel.call(2.0, Rig.GAIT_RUN[1]) if style == Rig.BREACHER else walk_stride
	var dive_low := PackedFloat32Array()
	var front := 0.0
	if style == Rig.BREACHER:
		for k: int in DIVE_SAMPLES + 1:
			var progress := float(k) / DIVE_SAMPLES
			var state := Color(0.0, -progress, 0.0, 0.0)
			var d := Rig.drive(state, 0.0)
			var turn := _dive_turn(progress)
			var low := INF
			for i: int in range(0, all.size(), DEAD_SAMPLE):
				var at := turn * _posed_vertex(all[i], joints, i, state, d)
				low = minf(low, at.y)
				if progress >= Rig.FLY_FROM + 0.3:
					front = maxf(front, at.z)
			dive_low.append(low)
	var tables := [walk, run, aimed, walk_stride, run_stride, dive_low, front]
	_troop_cache[mesh] = tables
	return tables


## The vertices of a mesh furthest along each of the 26 directions to a cube's faces, edges and
## corners: whichever way the model is turned, its lowest vertex is one of these or close to it.
static func _extremes(mesh: Mesh) -> PackedVector3Array:
	return _extremes_of(mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX])


## The points of `vertices` furthest along each of the 26 directions (_extremes).
static func _extremes_of(vertices: PackedVector3Array) -> PackedVector3Array:
	var points := PackedVector3Array()
	for x: int in range(-1, 2):
		for y: int in range(-1, 2):
			for z: int in range(-1, 2):
				if x == 0 and y == 0 and z == 0:
					continue
				var along := Vector3(x, y, z)
				var best := vertices[0]
				for v: Vector3 in vertices:
					if v.dot(along) > best.dot(along):
						best = v
				points.append(best)
	return points


## The pivot of the first part of a mesh rigged on `channel` as its own joint (zero for none): a
## walker's left hip joint's on Rig.HIP_HEAVY_L.
static func _joint(mesh: Mesh, channel: int) -> Vector3:
	var arrays := mesh.surface_get_arrays(0)
	if arrays[Mesh.ARRAY_CUSTOM1] == null:
		return Vector3.ZERO
	var joints: PackedFloat32Array = arrays[Mesh.ARRAY_CUSTOM1]
	for i: int in range(3, joints.size(), 4):
		if roundi(joints[i]) == channel:
			return Vector3(joints[i - 3], joints[i - 2], joints[i - 1])
	return Vector3.ZERO


## Whether any part of a mesh is rigged on `channel`, as its own joint or its parent's.
static func _has_channel(mesh: Mesh, channel: int) -> bool:
	var arrays := mesh.surface_get_arrays(0)
	for slot: int in [Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2]:
		if arrays[slot] == null:
			return false
		var joints: PackedFloat32Array = arrays[slot]
		for i: int in range(3, joints.size(), 4):
			if roundi(joints[i]) == channel:
				return true
	return false


## Whether any part of a mesh is rigged on a channel that reads the aim (Rig.AIMING), as its own
## joint or its parent's.
static func _aiming(mesh: Mesh) -> bool:
	for channel: int in Rig.AIMING:
		if _has_channel(mesh, channel):
			return true
	return false


func _multimesh(mesh: Mesh, count: int, area: AABB, shadow: bool) -> MultiMesh:
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = mesh
	multimesh.instance_count = count
	multimesh.visible_instance_count = 0
	multimesh.custom_aabb = area
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = multimesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow \
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)
	return multimesh
