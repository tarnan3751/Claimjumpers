extends RefCounted
## The infantry's models (docs/reference/art-style.md, **Units**): the ranger, the breacher and the
## jet trooper, colonists (Figures.colonist), and the brawler, an automaton (Figures.automaton),
## each with what it wears and carries built on the figure's joints (Figures.joints), each piece a
## function of its own taking its joint's transform. What a figure wears and carries is drawn in the
## figures' thinner ink (Figures.FIGURE_INK), like the figure's limbs, but for the packs on their
## backs, in the figures' heavier line for their masses (Figures.FIGURE_INK_MASS), as the backpack.
## The tier repaints the trim, the glows and the brawler's armour (UnitModels.trim, UnitModels.glow,
## UnitModels.hull), and a colonist's armour (UnitModels.crew_look: its helmet, its stripe, its
## pads, knee plates and boots, and what a unit adds of its own: the breacher's thigh plates, the jet
## trooper's wings), and the brawler carries its shoulder plates (_plate); the suits keep the
## colonist's cream and the packs the army's orange. Each troop has an armour weight of its own: the
## ranger light (the colonist's own plates), the breacher heavy (pauldrons, lames, thigh plates), the
## jet trooper a flight harness (a jetpack with wings).

## The ranger's blaster, held across the chest: how far it reaches behind the grip hand and past
## it to the muzzle at the colonist's size (times the unit's scale), and the way it points as
## carried (port arms: up across the chest to the left, 61 degrees over level, brought down level as
## it aims: Rig.PORT about the grip under Rig.AIM, which raises the arms; it then points 21 degrees
## to the left, and BattleUnits turns the ranger by as much while it aims).
const STOCK_LENGTH := 0.12
const BARREL_LENGTH := 0.32
const PORT_ARMS := Vector3(0.35, 0.8, 0.45)

## The troops' colonist scales: the ranger and the jet trooper 0.9 tall, the breacher 0.96, all
## under the brawler; and the brawler's automaton scale (about 1.0 tall to its antenna, crouched).
const RANGER_SCALE := 0.9 / Figures.COLONIST_HEIGHT
const BREACHER_SCALE := 0.96 / Figures.COLONIST_HEIGHT
const JET_SCALE := 0.9 / Figures.COLONIST_HEIGHT
const BRAWLER_SCALE := 1.08

## How much broader the breacher's pauldrons are than the colonist's pads (Figures.Look.pad_size).
const PAULDRON_SIZE := 1.4

## How far the jet trooper's carbine points down from its forearm's line (degrees), so the arm
## breaks at the fist and the gun reads apart from it.
const CARBINE_TILT := 12.0

## How far the jet trooper's wings are pitched back against its lean in flight (degrees, the
## flying pose's torso lean), so they lie near level.
const WING_PITCH := 16.0

## How high the jet trooper's lower sole hovers.
const JET_HOVER := 0.5

## The breacher's fuse lamp: blinking a hot red, at every tier, since it says the pack is live. Its
## off phase is BLINK's shared floor (0.35, effects.gdshaderinc), a dark red; brighter off phases
## wait on that floor, not on the lamp's colour.
static var FUSE := Surf.make(MaterialKit.Layer.GLOW, Color("ff1408"), 1.0, Surf.UNLIT | Surf.BLINK, true, false)
## The breacher's hazard paint: a solid hazard yellow on the flat layer and one ink-black band
## across each painted part, so its secondary colour reads yellow at the battle zoom (the hazard
## layer's fine stripes blended to khaki there) and the band still reads as a stripe close up.
static var HAZARD_YELLOW := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.HAZARD)
static var HAZARD_ROUND := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.HAZARD, 1.0, Surf.LIT, true)
static var HAZARD_BAND := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.INK)
## The jet trooper's flames, fire rather than the tier's glow, the same at every tier (the tier's
## near-white glows above Chrome washed them out): a white-hot band at the nozzle's mouth and an
## ENERGY cyan cone, unlit, pulsing, not inked.
static var FLAME_CORE := Surf.make(MaterialKit.Layer.GLOW, Color.WHITE, 1.0, Surf.UNLIT | Surf.PULSE, true, false)
static var FLAME := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.UNLIT | Surf.PULSE, true, false)
## The ranger's power cell, its signature from behind: a bright ENERGY cyan, the same at every tier
## (the tier's glows turn magenta and white-hot above Chrome), unlit, pulsing.
static var CELL := Surf.make(MaterialKit.Layer.GLOW, MaterialKit.ENERGY, 1.0, Surf.UNLIT | Surf.PULSE, true)
## The muzzle flashes on the troops' guns (LowPolyMesh.star): a white-hot star tinted the shot's
## cyan, unlit on the flat layer (the glow layer's stripes banded it), never inked, casting no shadow, opened facing the camera only as a shot leaves (Rig.flash_amount); its
## radius on the ranger's blaster and the jet trooper's carbine, big enough to read at camera size 24.
static var FLASH_STAR := Surf.make(MaterialKit.Layer.FLAT, Color("c8fbff"), 1.0, Surf.UNLIT, false, false)
const RANGER_FLASH := 0.24
const JET_FLASH := 0.2
const FLASH_POINTS := 8
## The army orange on the flat layer, for the infantry's small orange gear (none over 0.25 across),
## where the plate layer's panel seams would cut a part into quarters.
static var ORANGE_SMALL := Surf.make(MaterialKit.Layer.FLAT, MaterialKit.ARMY)


## The ranger, the light trooper: the colonist at RANGER_SCALE in its light armour (the colonist's
## own pads, knee plates and boots, the tier's: UnitModels.crew_look) with a fat comic blaster
## carried at port arms, up across its chest, a comms pod with a stub antenna on its helmet's left
## (its helmet's mark) and an orange pack over its backpack carrying a cyan power cell (its
## signature from behind), on the troops' rig (Figures.troop_rig, Rig.RANGER): it walks with its
## whole body, the blaster in its right hand (on the hand's wrist, Rig.TJ_GUN), shouldered to aim and
## kicked by each shot, a muzzle flash on its muzzle (LowPolyMesh.star); the blaster's muzzle is its
## `muzzle` socket.
static func build_ranger(p: Parts) -> void:
	var m := p.body
	var pose := _low_ready()
	var k := RANGER_SCALE
	var j := Figures.joints(Vector3.ZERO, 0.0, pose, Figures.PRIMARY_HEADS, k)
	var rigging := Figures.troop_rig(j, Rig.RANGER)
	m.deep = true
	Figures.colonist(m, Vector3.ZERO, 0.0, pose, Figures.PRIMARY_HEADS, k, true, rigging, UnitModels.crew_look(p.tier))
	var ink := m.ink
	m.ink = Figures.FIGURE_INK
	var grip := _hand(j, 1, k)
	Figures.stamp(m, [rigging.hands[1], rigging.elbows[1], rigging.shoulders[1], rigging.torso])
	_rifle(m, grip, k, p.tier)
	m.star(m.sockets["muzzle"].position, RANGER_FLASH * k, FLASH_POINTS, FLASH_STAR)
	Figures.stamp(m, [rigging.neck, rigging.torso])
	_comms_pod(m, j.neck, k, UnitModels.crew_look(p.tier))
	Figures.stamp(m, [rigging.torso])
	_ranger_pack(m, j.waist, _torso_top(j, k), k)
	Figures.stamp(m, [])
	m.ink = ink
	m.deep = false


## The breacher, the heavy trooper: the colonist at BREACHER_SCALE in heavy blast armour of the
## tier's plate (UnitModels.crew_look): a blast collar round the back and sides of its helmet (its
## helmet's mark), broad layered pauldrons and plates down the fronts of its thighs; a hazard-banded charge held in both hands in front,
## and on its back a frame carrying two hazard-yellow charge canisters, banded black, under the
## helmet's height, so the helmet and shoulders show over and beside them from behind, the fuse lamp
## blinking red on a mast on the right one. On the troops' rig (Figures.troop_rig, Rig.BREACHER): it
## lugs the charge in a heavy waddle, runs in on its target and dives on it, the charge held in both
## hands (on the right forearm; both arms move as one while it lives, so the hands stay on it), the
## thigh plates with its hips.
static func build_breacher(p: Parts) -> void:
	var m := p.body
	var pose := _carry()
	var k := BREACHER_SCALE
	var j := Figures.joints(Vector3.ZERO, 0.0, pose, Figures.PRIMARY_HEADS, k)
	var rigging := Figures.troop_rig(j, Rig.BREACHER)
	m.deep = true
	var look := UnitModels.crew_look(p.tier)
	look.pad_size = PAULDRON_SIZE
	look.backpack = false
	Figures.colonist(m, Vector3.ZERO, 0.0, pose, Figures.PRIMARY_HEADS, k, true, rigging, look)
	var ink := m.ink
	m.ink = Figures.FIGURE_INK
	var top := _torso_top(j, k)
	Figures.stamp(m, [rigging.neck, rigging.torso])
	_blast_collar(m, j.neck, k)
	Figures.stamp(m, [rigging.torso])
	for s: int in 2:
		Figures.stamp(m, [rigging.torso])
		_lame(m, j.waist, j.shoulders[s].origin, k, Figures.SIDES[s])
		Figures.stamp(m, [rigging.hips[s]])
		_thigh_plate(m, j.hips[s], k, look)
	Figures.stamp(m, [rigging.elbows[1], rigging.shoulders[1], rigging.torso])
	_charge(m, _hand(j, 1, k), _hand(j, 0, k), j.waist, k)
	Figures.stamp(m, [rigging.torso])
	_charge_pack(m, j.waist, top, k)
	Figures.stamp(m, [])
	m.ink = ink
	m.deep = false


## The jet trooper: the colonist at JET_SCALE flying, legs trailing, 0.5 over the ground, in a
## flight harness: a swept fin crest along its helmet's stripe (its helmet's mark), a carbine in its
## right hand, angled down from the fist, and a jetpack on its back with two swept, tapered wings
## framing its shoulders and two nozzles under the pack's corners blowing flame cones; every part
## bobs together. On the troops' rig (Figures.troop_rig, Rig.JET; its bank is the battle's, on the
## whole instance): its legs swing with its flight, its free arm balances, the right arm raises the
## carbine to fire as it hovers and kicks with each shot (a muzzle flash on the muzzle), and the
## flames (Rig.TJ_THRUST) flicker, grow as it sets off or brakes, shorten as it hovers and sputter
## out as it dies; the carbine's muzzle is its `muzzle` socket, the nozzles' mouths `exhaust` and
## `exhaust_2`.
static func build_jet_trooper(p: Parts) -> void:
	var m := p.body
	var pose := _flying()
	var k := JET_SCALE
	var foot := Vector3(0, JET_HOVER, 0)
	m.flags = Surf.BOB
	var j := Figures.joints(foot, 0.0, pose, Figures.PRIMARY_HEADS, k)
	var rigging := Figures.troop_rig(j, Rig.JET)
	m.deep = true
	var look := UnitModels.crew_look(p.tier)
	look.backpack = false
	Figures.colonist(m, foot, 0.0, pose, Figures.PRIMARY_HEADS, k, true, rigging, look)
	var ink := m.ink
	m.ink = Figures.FIGURE_INK
	Figures.stamp(m, [rigging.neck, rigging.torso])
	_fin_crest(m, j.neck, k, look)
	Figures.stamp(m, [rigging.torso])
	_jetpack(m, j.waist, _torso_top(j, k), k, look, rigging.torso)
	Figures.stamp(m, [rigging.hands[1], rigging.elbows[1], rigging.shoulders[1], rigging.torso])
	_carbine(m, j.wrists[1], k, p.tier)
	m.star(m.sockets["muzzle"].position, JET_FLASH * k, FLASH_POINTS, FLASH_STAR)
	Figures.stamp(m, [])
	m.ink = ink
	m.flags = 0
	m.deep = false


## The brawler: the automaton made heavier, crouched low with its guard up: big orange fists, a
## boxer's yoke of broad shoulder plates (its tier piece) and an armoured girdle of the tier's hull
## round its middle. Rigged: its legs walk (Figures.walk_rig) and its arms counter-swing (Figures.swing_arms),
## and as it attacks its fists punch in turn, the left on even blows (Rig.SHOULDER, ELBOW); the
## fists' fronts are its `muzzle` (left) and `muzzle_2` (right) sockets, where its blows land.
static func build_brawler(p: Parts) -> void:
	var m := p.body
	var pose := _guard()
	var s := BRAWLER_SCALE
	var k := s * Figures.AUTOMATON_HEIGHT / Figures.COLONIST_HEIGHT
	var j := Figures.joints(Vector3.ZERO, 0.0, pose, Figures.PRIMARY_HEADS, s, true)
	var rigging := Figures.walk_rig(j)
	Figures.swing_arms(rigging, j)
	Figures.automaton(m, Vector3.ZERO, 0.0, pose, Figures.PRIMARY_HEADS, s, rigging)
	var ink := m.ink
	m.ink = Figures.FIGURE_INK
	Figures.stamp(m, [])
	_girdle(m, j.waist, _torso_top(j, k), k, p.tier)
	for side: int in 2:
		_shoulder_plate(m, j.waist, j.shoulders[side].origin, k, Figures.SIDES[side], p.tier)
		Figures.stamp(m, [rigging.elbows[side], rigging.shoulders[side]])
		_fist(m, j.wrists[side], k, p.tier)
		m.socket("muzzle" if side == 0 else "muzzle_2", j.wrists[side] * (Vector3(0, -0.12, 0) * k),
			-j.wrists[side].basis.y.normalized())
		Figures.stamp(m, [])
	m.ink = ink


# --- Poses ---------------------------------------------------------------------------

## The blaster's carry, on the neutral pose (Figures.neutral) the rig walks from: the right hand at
## the grip in front of the chest, its elbow bent hard, the left forearm across the chest to the
## fore end beside it, so the blaster stands against the cream torso, pointing up across it to the
## left (PORT_ARMS), and breaks the figure's outline from the front and the back.
static func _low_ready() -> Figures.Pose:
	var pose := Figures.neutral()
	pose.shoulder_swing = PackedFloat32Array([82.0, 13.0])
	pose.shoulder_out = PackedFloat32Array([-26.0, -30.5])
	pose.elbow = PackedFloat32Array([11.0, 85.0])
	return pose


## Standing straight (Figures.neutral, the pose the rig walks from) with both hands forward at the
## belly, a little apart, holding the charge across: the two arms alike, so the rig moves them as one
## and the hands stay on the charge (Rig, **the troops' rig**).
static func _carry() -> Figures.Pose:
	var pose := Figures.neutral()
	pose.shoulder_swing = PackedFloat32Array([6.0, 6.0])
	pose.shoulder_out = PackedFloat32Array([-4.0, -4.0])
	pose.elbow = PackedFloat32Array([88.0, 88.0])
	return pose


## Flying: leaning into the flight, head up, the left arm a little back and out, the right reaching
## forward and in a little with the carbine carried low, pointing forward and down (Rig.AIM raises
## it level), the legs trailing with the knees bent and the toes pointed.
static func _flying() -> Figures.Pose:
	var pose := Figures.Pose.new()
	pose.torso = Vector3(16, 4, 0)
	pose.head = Vector3(-14, -6, 0)
	pose.shoulder_swing = PackedFloat32Array([-12.0, 18.0])
	pose.shoulder_out = PackedFloat32Array([26.0, -12.0])
	pose.elbow = PackedFloat32Array([24.0, 88.0])
	pose.hip_swing = PackedFloat32Array([-14.0, -4.0])
	pose.hip_out = PackedFloat32Array([5.0, 6.0])
	pose.knee = PackedFloat32Array([38.0, 24.0])
	pose.foot_pitch = PackedFloat32Array([34.0, 28.0])
	return pose


## The brawler's guard: crouched, feet wide, leaning in, both fists up in front of the chest; the
## legs alike, so they walk alike.
static func _guard() -> Figures.Pose:
	var pose := Figures.Pose.new()
	pose.torso = Vector3(12, 8, 0)
	pose.head = Vector3(-8, -6, 0)
	pose.shoulder_swing = PackedFloat32Array([40.0, 30.0])
	pose.shoulder_out = PackedFloat32Array([30.0, 26.0])
	pose.elbow = PackedFloat32Array([82.0, 92.0])
	pose.hip_swing = PackedFloat32Array([11.0, 11.0])
	pose.hip_out = PackedFloat32Array([15.0, 15.0])
	pose.knee = PackedFloat32Array([29.0, 29.0])
	pose.foot_pitch = PackedFloat32Array([0.0, 0.0])
	return pose


# --- Shared ----------------------------------------------------------------------------

## The middle of side `s`'s hand, from the wrist down, of a figure `k` times the colonist's size.
static func _hand(j: Figures.Joints, s: int, k: float) -> Vector3:
	return j.wrists[s] * Vector3(0, -0.042 * k, 0)


## The torso's height from the waist to its collar (Figures' torso top), of a figure `k` times the
## colonist's size.
static func _torso_top(j: Figures.Joints, k: float) -> float:
	return (j.waist.affine_inverse() * j.neck.origin).y - 0.015 * k


## The helmet's centre in the neck joint's space and its radius, of a colonist `k` times the
## colonist's size (Figures' helmet: the head unit's top 0.925 over the neck).
static func _helmet_centre(k: float) -> Vector3:
	var head := Figures.COLONIST_HEIGHT * k / Figures.PRIMARY_HEADS
	return Vector3(0, head * 0.425, 0)


static func _helmet_radius(k: float) -> float:
	return Figures.COLONIST_HEIGHT * k / Figures.PRIMARY_HEADS * 0.5


# --- The ranger's ------------------------------------------------------------------------

## The blaster from the grip hand `grip` up across the chest (PORT_ARMS) to its muzzle (BARREL_LENGTH
## from the grip), at `k` times the colonist's size: a fat comic blaster with a gun's parts in order,
## the second thing the eye finds on a ranger after its helmet: a hull-mid stock behind the grip
## (lighter than the belt and the glove it sits against), a fat gunmetal receiver (0.11) with a sight
## block on top and a dark magazine under it, a chunky shroud (0.13; cream at Base, against the
## orange gloves, the tier's trim above: _shroud) with a band of the tier's glow round it, a fat
## gunmetal barrel (0.045) and at its mouth a flared muzzle glowing in the tier's glow, under half
## the helmet across (0.11), its mouth the `muzzle` socket.
static func _rifle(m: LowPolyMesh, grip: Vector3, k: float, tier: int) -> void:
	var along := PORT_ARMS.normalized()
	var under := (Vector3.DOWN - along * along.dot(Vector3.DOWN)).normalized()
	Parts.beam(m, grip - along * STOCK_LENGTH * k, grip - along * 0.02 * k, 0.07 * k, Figures.JOINT_LIMB, 0.02 * k)
	Parts.beam(m, grip - along * 0.04 * k, grip + along * 0.1 * k, 0.11 * k, Parts.GUNMETAL, 0.028 * k)
	var sight := grip - under * 0.06 * k
	Parts.beam(m, sight, sight + along * 0.07 * k, 0.04 * k, _shroud(tier), 0.012 * k)
	var mag := grip + along * 0.05 * k
	Parts.beam(m, mag, mag + under * 0.095 * k, 0.05 * k, Parts.HULL_DARK, 0.014 * k)
	var shroud := grip + along * 0.22 * k
	Parts.beam(m, grip + along * 0.09 * k, shroud, 0.13 * k, _shroud(tier), 0.034 * k)
	Parts.beam(m, grip + along * 0.15 * k, grip + along * 0.175 * k, 0.137 * k, UnitModels.glow(tier), 0.012 * k)
	var muzzle := grip + along * BARREL_LENGTH * k
	var mouth := muzzle - along * 0.05 * k
	Parts.pipe(m, shroud, mouth, 0.045 * k, Parts.GUNMETAL, 10, false)
	m.lathe(PackedVector2Array([Vector2(0.047 * k, 0.0), Vector2(0.055 * k, 0.05 * k), Vector2(0.0, 0.05 * k)]), 10, mouth,
		UnitModels.glow(tier, Surf.PULSE), Parts.facing(along))
	m.socket("muzzle", muzzle, along)


## The paint of a weapon's light part (the ranger's shroud and sight, the jet trooper's carbine's):
## cream at Base on the flat layer, apart from the orange gloves holding it, and the tier's trim
## from Gold, so every weapon has one part that is not dark and it carries the tier.
static func _shroud(tier: int) -> Surf:
	return Figures.SUIT_FLAT if tier == Parts.Tier.BASE else UnitModels.trim(tier)


## The ranger's pack on the waist `xf`'s back (the torso `top` high, `k` times the colonist's size):
## a shell over the lower part of the suit's backpack, under its tank, army orange at every tier, so
## the ranger shows the army's colour from behind and from above, and across its back a power cell
## glowing ENERGY cyan (CELL) in gunmetal end caps, feeding the blaster: the ranger's bright mark
## from behind, as the breacher's yellow canisters and the jet trooper's wings are theirs.
static func _ranger_pack(m: LowPolyMesh, xf: Transform3D, top: float, k: float) -> void:
	var ink := m.ink
	m.ink = Figures.FIGURE_INK_MASS
	var pack := Vector3(0, top * 0.36 - 0.005 * k, -0.1 * k)
	m.box_chamfered(Vector3(0.18, 0.17, 0.1) * k, 0.035 * k, xf * pack, ORANGE_SMALL, UnitModels.euler(xf))
	m.ink = ink
	var cell := pack + Vector3(-0.075, 0.075, -0.06) * k
	var across := UnitModels.euler(xf, Vector3(0, 0, -90))
	m.lathe(PackedVector2Array([Vector2(0.036 * k, 0), Vector2(0.036 * k, 0.15 * k)]), 10, xf * cell, CELL, across)
	for end: float in [0.0, 1.0]:
		m.lathe(PackedVector2Array([Vector2(0.042 * k, 0), Vector2(0.042 * k, 0.02 * k), Vector2(0, 0.02 * k)]), 10,
			xf * (cell + Vector3(end * 0.14 - 0.006, 0, 0) * k), Parts.GUNMETAL, across)


## The ranger's comms pod on the neck joint `neck` (`k` times the colonist's size): a squat drum of
## `look`'s plate on the helmet's left side over the ear, and from its top a short stub antenna
## (0.13 long, 0.024 thick) ending in an orange bulb, the ranger's helmet mark.
static func _comms_pod(m: LowPolyMesh, neck: Transform3D, k: float, look: Figures.Look) -> void:
	var r := _helmet_radius(k)
	var centre := _helmet_centre(k)
	var side := UnitModels.euler(neck, Vector3(0, 0, -90))
	var pod := centre + Vector3(r * 0.9, -r * 0.08, -r * 0.08)
	m.prism(0.05 * k, 0.044 * k, 0.04 * k, 10, neck * pod, look.plate, side)
	var foot := pod + Vector3(0.02, 0.03, -0.015) * k
	var lean := UnitModels.euler(neck, Vector3(-14, 0, -10))
	m.lathe(PackedVector2Array([Vector2(0.012 * k, 0), Vector2(0.01 * k, 0.13 * k)]), 6, neck * foot, Parts.ROD, lean)
	m.orb(0.026 * k, 8, 3, neck * foot + LowPolyMesh.turn(Vector3(0, 0.14 * k, 0), lean), Figures.BULB)


# --- The breacher's ------------------------------------------------------------------------

## The breacher's blast collar on the neck joint `neck` (`k` times the colonist's size): a thick
## curved ring of hull-mid blast armour (as the pauldrons' lames) standing round the back and the
## sides of the helmet's lower half up to the cheeks, open in front under the visor, the breacher's
## helmet mark: from the front it frames the visor like a heavy gorget, from behind it is a steel
## band between the helmet and the orange pauldrons.
static func _blast_collar(m: LowPolyMesh, neck: Transform3D, k: float) -> void:
	m.lathe(PackedVector2Array([
		Vector2(0.098 * k, -0.035 * k), Vector2(0.126 * k, 0.02 * k), Vector2(0.124 * k, 0.1 * k),
		Vector2(0.108 * k, 0.1 * k), Vector2(0.106 * k, 0.02 * k), Vector2(0.084 * k, -0.035 * k),
	]), 14, neck.origin, Figures.JOINT_LIMB, UnitModels.euler(neck), 125.0, 415.0)


## The lame under a pauldron (the colonist's pad at PAULDRON_SIZE) over the shoulder joint
## `shoulder` on side `side`: a wider, lower hull-mid dome under the pad's outer edge, so the
## breacher's shoulder reads layered, heavy blast armour.
static func _lame(m: LowPolyMesh, waist: Transform3D, shoulder: Vector3, k: float, side: float) -> void:
	m.dome(0.086 * k, 0.03 * k, 10, 2, shoulder + waist.basis * Vector3(side * 0.04, -0.006, 0) * k, Figures.JOINT_LIMB,
		UnitModels.euler(waist, Vector3(0, 0, -side * 40.0)))


## A plate down the front of the thigh from the hip joint `xf`: a curved sector of `look`'s plate,
## standing proud of the thigh, the breacher's tasset.
static func _thigh_plate(m: LowPolyMesh, xf: Transform3D, k: float, look: Figures.Look) -> void:
	m.lathe(PackedVector2Array([
		Vector2(0.062 * k, -0.01 * k), Vector2(0.066 * k, -0.05 * k), Vector2(0.058 * k, -0.095 * k),
		Vector2(0.048 * k, -0.095 * k), Vector2(0.056 * k, -0.05 * k), Vector2(0.052 * k, -0.01 * k),
	]), 12, xf.origin, look.plate, UnitModels.euler(xf), 25.0, 155.0)


## The charge held across between the hands `right` and `left`, in front of the waist `xf`: a fat
## hazard-yellow cylinder with one black band round its middle and low gunmetal end cones under the
## gloves.
static func _charge(m: LowPolyMesh, right: Vector3, left: Vector3, xf: Transform3D, k: float) -> void:
	var across := (left - right).normalized()
	var centre := (left + right) * 0.5 + xf.basis * Vector3(0, 0, 0.012 * k)
	var radius := 0.064 * k
	var half := 0.09 * k
	var turn := Parts.facing(across)
	m.lathe(PackedVector2Array([Vector2(radius, 0), Vector2(radius, half * 2.0)]), 10, centre - across * half,
		HAZARD_YELLOW, turn)
	m.lathe(PackedVector2Array([Vector2(radius + 0.004 * k, 0), Vector2(radius + 0.004 * k, 0.036 * k)]), 10,
		centre - across * 0.018 * k, HAZARD_BAND, turn)
	for end: float in [-1.0, 1.0]:
		m.lathe(PackedVector2Array([Vector2(radius + 0.006 * k, 0), Vector2(0, 0.03 * k)]), 8,
			centre + across * end * (half - 0.004 * k), Parts.GUNMETAL, Parts.facing(across * end))


## The charge pack on the waist `xf`'s back (the torso `top` high): a gunmetal frame over the
## suit's backpack carrying two upright charge canisters side by side, each hazard yellow with a
## black band round it and gunmetal domed caps, their tops at the shoulders, under the helmet, so the
## helmet and the pauldrons show over and beside them from behind; on the right one's cap the fuse
## lamp on a short mast, blinking a hot red, standing beside the helmet.
static func _charge_pack(m: LowPolyMesh, xf: Transform3D, top: float, k: float) -> void:
	var ink := m.ink
	m.ink = Figures.FIGURE_INK_MASS
	var frame := Vector3(0, top * 0.1, -0.12 * k)
	m.box_chamfered(Vector3(0.24, 0.05, 0.07) * k, 0.018 * k, xf * frame, Parts.GUNMETAL, UnitModels.euler(xf))
	var tall := top * 0.82
	var radius := 0.06 * k
	var up := UnitModels.euler(xf)
	for side: float in Figures.SIDES:
		var foot := frame + Vector3(side * 0.064 * k, 0.03 * k, -0.035 * k)
		m.lathe(PackedVector2Array([Vector2(radius, 0), Vector2(radius, tall)]), 10, xf * foot, HAZARD_ROUND, up)
		m.lathe(PackedVector2Array([Vector2(radius + 0.004 * k, 0), Vector2(radius + 0.004 * k, 0.034 * k)]), 10,
			xf * (foot + Vector3(0, tall * 0.56, 0)), HAZARD_BAND, up)
		m.dome(radius + 0.004 * k, 0.03 * k, 10, 2, xf * (foot + Vector3(0, tall, 0)), Parts.GUNMETAL, up)
	m.ink = ink
	var mast := frame + Vector3(-0.064 * k, 0.03 * k + tall + 0.025 * k, -0.035 * k)
	m.lathe(PackedVector2Array([Vector2(0.012 * k, 0), Vector2(0.01 * k, 0.05 * k)]), 6, xf * mast, Parts.ROD, up)
	m.orb(0.036 * k, 8, 3, xf * (mast + Vector3(0, 0.07 * k, 0)), FUSE)


# --- The jet trooper's ------------------------------------------------------------------------

## The jet trooper's fin crest on the neck joint `neck` (`k` times the colonist's size): a swept fin
## of `look`'s plate standing along the helmet's stripe, low over the visor and rising to a raked
## tip past the nape, its helmet mark: a flyer's crest the eye finds from the front and the side.
static func _fin_crest(m: LowPolyMesh, neck: Transform3D, k: float, look: Figures.Look) -> void:
	var r := _helmet_radius(k)
	var c := _helmet_centre(k)
	_slab(m, neck, PackedVector3Array([
		c + Vector3(0, 0.93, 0.33) * r, c + Vector3(0, 1.04, 0.05) * r,
		c + Vector3(0, 1.26, -1.1) * r, c + Vector3(0, 0.62, -0.8) * r,
	]), Vector3(0.032 * k, 0, 0), look.plate)


## The carbine in the hand on the wrist joint `wrist` (`k` times the colonist's size): one-handed, a
## gun apart from the arm holding it: it points CARBINE_TILT down from the forearm's line, so the arm
## breaks at the fist, its receiver sits over the glove with a dark magazine out under it ahead of
## the fist and a short stock behind; a chunky shroud (_shroud), a gunmetal barrel and a flared
## muzzle in the tier's glow, its mouth the `muzzle` socket.
static func _carbine(m: LowPolyMesh, wrist: Transform3D, k: float, tier: int) -> void:
	var arm := -wrist.basis.y.normalized()
	var over := wrist.basis.z.normalized()
	var tilt := deg_to_rad(CARBINE_TILT)
	var along := (arm * cos(tilt) - over * sin(tilt)).normalized()
	var up := (over - along * along.dot(over)).normalized()
	var body := wrist * Vector3(0, -0.042 * k, 0) + up * 0.05 * k
	Parts.beam(m, body - along * 0.05 * k, body + along * 0.07 * k, 0.07 * k, Parts.GUNMETAL, 0.02 * k)
	Parts.beam(m, body - along * 0.12 * k, body - along * 0.045 * k, 0.05 * k, Parts.GUNMETAL, 0.015 * k)
	var mag := body + along * 0.04 * k
	Parts.beam(m, mag, mag - up * 0.08 * k, 0.034 * k, Parts.HULL_DARK, 0.01 * k)
	var shroud := body + along * 0.15 * k
	Parts.beam(m, body + along * 0.065 * k, shroud, 0.066 * k, _shroud(tier), 0.02 * k)
	var muzzle := body + along * 0.24 * k
	var mouth := muzzle - along * 0.035 * k
	Parts.pipe(m, shroud, mouth, 0.02 * k, Parts.GUNMETAL, 10, false)
	m.lathe(PackedVector2Array([Vector2(0.024 * k, 0.0), Vector2(0.034 * k, 0.035 * k), Vector2(0.0, 0.035 * k)]), 10, mouth,
		UnitModels.glow(tier, Surf.PULSE), Parts.facing(along))
	m.socket("muzzle", muzzle, along)


## The jetpack on the waist `xf`'s back (`k` times the colonist's size): a pack over the suit's
## backpack (army orange at every tier), two swept wings out of its sides at the shoulder blades
## (_wing), and two gunmetal nozzles tucked under its outer corners, splayed a little so both flames
## show from behind, blowing pulsing flames down past the legs.
static func _jetpack(m: LowPolyMesh, xf: Transform3D, top: float, k: float, look: Figures.Look, body: Vector4) -> void:
	var pack := Vector3(0, top * 0.22, -0.165 * k)
	var ink := m.ink
	m.ink = Figures.FIGURE_INK_MASS
	m.box_chamfered(Vector3(0.22, 0.25, 0.11) * k, 0.035 * k, xf * pack, ORANGE_SMALL, UnitModels.euler(xf))
	m.ink = ink
	for side: float in Figures.SIDES:
		var bell := pack + Vector3(side * 0.085, 0.035, -0.015) * k
		_nozzle(m, xf * Transform3D(Basis.from_euler(Vector3(deg_to_rad(-18), 0, deg_to_rad(side * 16))), bell), k, body,
			"exhaust" if side > 0.0 else "exhaust_2")
		_wing(m, xf, pack + Vector3(side * 0.09, 0.14, 0.0) * k, side, k, look)


## A nozzle hanging from `xf` along its -Y, on the figure's `body` joint: a gunmetal bell and a fat
## flame out of its mouth, 0.056 across at its base and 0.24 long at the colonist's size (a fifth
## under a leg's length), the same at every tier: its first third white-hot (FLAME_CORE), the rest a cyan cone (FLAME), both on
## the jet trooper's thrust (Rig.TJ_THRUST) about the mouth, the socket `exhaust`.
static func _nozzle(m: LowPolyMesh, xf: Transform3D, k: float, body: Vector4, exhaust: String) -> void:
	var down := UnitModels.euler(xf, Vector3(180, 0, 0))
	m.lathe(PackedVector2Array([Vector2(0.034 * k, 0.0), Vector2(0.058 * k, 0.07 * k)]), 10, xf.origin, Parts.GUNMETAL, down)
	var mouth := xf * Vector3(0, -0.066 * k, 0)
	Figures.stamp(m, [Rig.part(Rig.troop(Rig.JET, Rig.TJ_THRUST), mouth), body])
	m.lathe(PackedVector2Array([Vector2(0.056 * k, 0.0), Vector2(0.046 * k, 0.072 * k)]), 10, mouth, FLAME_CORE, down)
	m.cone(0.046 * k, 0.168 * k, 10, xf * Vector3(0, -0.138 * k, 0), FLAME, down)
	m.socket(exhaust, mouth, xf.basis * Vector3.DOWN)
	Figures.stamp(m, [body])


## A wing out of the jetpack's side `side` from `root` in the waist `xf`'s space: a swept, tapered
## slab of the tier's plate (`look`'s, orange at Base), its root chord 0.18 and its tip 0.09, 0.22
## out at the colonist's size, its trailing edge swept back, pitched back against the figure's lean
## (WING_PITCH) so it lies near level in flight and the camera sees its top, tilted up only 6
## degrees, so from the front the far wing does not stand up behind the head: the pair reads as one
## swept pair framing the shoulders, not a plank or a cross.
static func _wing(m: LowPolyMesh, xf: Transform3D, root: Vector3, side: float, k: float, look: Figures.Look) -> void:
	var lift := deg_to_rad(6.0)
	var level := Basis.from_euler(Vector3(deg_to_rad(-WING_PITCH), 0, 0))
	var out := level * Vector3(side * cos(lift), sin(lift), 0)
	var up := level * Vector3(-side * sin(lift), cos(lift), 0)
	var back := level * Vector3(0, 0, -1)
	var span := 0.22 * k
	_slab(m, xf, PackedVector3Array([
		root + back * -0.05 * k, root + back * 0.13 * k,
		root + out * span + back * 0.19 * k, root + out * span + back * 0.1 * k,
	]), up * 0.026 * k, look.plate)


## A flat slab in the waist `xf`'s space: the convex outline `corners` (in order round it), `thick`
## through along the offset given, its faces wound outward.
static func _slab(m: LowPolyMesh, xf: Transform3D, corners: PackedVector3Array, thick: Vector3, surface: Surf) -> void:
	var n := corners.size()
	var top := PackedVector3Array()
	var under := PackedVector3Array()
	for c: Vector3 in corners:
		top.append(xf * (c + thick * 0.5))
		under.append(xf * (c - thick * 0.5))
	var centre := Vector3.ZERO
	for c: Vector3 in top:
		centre += c
	for c: Vector3 in under:
		centre += c
	centre /= float(n * 2)
	_outward(m, top, centre, surface)
	_outward(m, under, centre, surface)
	for i: int in n:
		var a := (i + 1) % n
		_outward(m, PackedVector3Array([top[i], top[a], under[a], under[i]]), centre, surface)


## The convex face `corners`, wound so it faces away from `centre`. A packed array is shared with
## the caller, so it is reversed on a copy, never in place.
static func _outward(m: LowPolyMesh, corners: PackedVector3Array, centre: Vector3, surface: Surf) -> void:
	var normal := (corners[1] - corners[0]).cross(corners[2] - corners[0])
	var middle := Vector3.ZERO
	for c: Vector3 in corners:
		middle += c
	middle /= float(corners.size())
	var face := corners
	if normal.dot(middle - centre) < 0.0:
		face = corners.duplicate()
		face.reverse()
	m.polygon(face, surface)


# --- The brawler's ------------------------------------------------------------------------

## The girdle on the waist `xf`: a thick armour band of the tier's hull round the belly, under
## the orange chest.
static func _girdle(m: LowPolyMesh, xf: Transform3D, top: float, k: float, tier: int) -> void:
	m.lathe(PackedVector2Array([
		Vector2(0.104 * k, top * 0.2), Vector2(0.118 * k, top * 0.32), Vector2(0.108 * k, top * 0.46),
	]), 12, xf.origin, UnitModels.hull(tier, true), UnitModels.euler(xf))


## The brawler's tier piece: orange at Base, the tier's trim from Gold (gold, the cyan strip, the
## violet strip, Crown's filigree), so its shoulder plates stay bright on the dark tiers.
static func _plate(tier: int) -> Surf:
	return Figures.ARMY_SMALL if tier == Parts.Tier.BASE else UnitModels.trim(tier, true)


## A broad shoulder plate over the shoulder joint `shoulder` on side `side`, tilted out, a strip
## along its outer edge in orange. The plate is the tier's trim from Gold (the tier piece, _plate)
## and hull mid at Base, where an orange plate ran into the orange fists and thigh plates and the
## brawler read as one orange lump; the orange edge keeps its orange at every tier.
static func _shoulder_plate(m: LowPolyMesh, waist: Transform3D, shoulder: Vector3, k: float, side: float,
		tier: int) -> void:
	var xf := Transform3D(waist.basis * Basis.from_euler(Vector3(0, 0, deg_to_rad(-side * 24.0))),
		shoulder + waist.basis * Vector3(side * 0.04, 0.035, 0) * k)
	m.box_chamfered(Vector3(0.22, 0.06, 0.2) * k, 0.03 * k, xf.origin,
		Figures.JOINT_FLAT if tier == Parts.Tier.BASE else _plate(tier), UnitModels.euler(xf))
	m.box_chamfered(Vector3(0.03, 0.068, 0.202) * k, 0.012 * k, xf * (Vector3(side * 0.098, 0, 0) * k), ORANGE_SMALL,
		UnitModels.euler(xf))


## A big fist on the wrist joint `xf`, over the automaton's hand: an army-orange mitt nearly twice
## its size at every tier, so the brawler reads as two big fists on the dark field, a knuckle band
## of the tier's trim across it (cream at Base, where the trim is hull mid, so the fist shows its
## knuckles).
static func _fist(m: LowPolyMesh, xf: Transform3D, k: float, tier: int) -> void:
	var down := UnitModels.euler(xf, Vector3(180, 0, 0))
	m.lathe(PackedVector2Array([
		Vector2(0.056 * k, -0.014 * k), Vector2(0.088 * k, 0.036 * k), Vector2(0.078 * k, 0.106 * k), Vector2(0, 0.122 * k),
	]), 10, xf.origin, Figures.ARMY_SMALL, down)
	m.lathe(PackedVector2Array([Vector2(0.091 * k, 0.058 * k), Vector2(0.089 * k, 0.086 * k)]), 10,
		xf.origin, Figures.SUIT_FLAT if tier == Parts.Tier.BASE else UnitModels.trim(tier, true), down)
