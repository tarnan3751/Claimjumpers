# The human troops pass (2026-12-21)

The record of the human troops pass of 2026-12-21: the human troops only (the ranger, the breacher,
the jet trooper) critiqued, then their models and animations comprehensively improved by a team of
agents. The troops stay recognisably the same, though their sizes and armour may differ a little. The
coordinator reviewed every round itself and committed as it went. Status: **built**, 2026-12-21 (main
`f2c418c`, thirteen commits on `2c9d21a`; `docs/project_overview.md` §3.1, **The human troops
pass**). Nothing in `src/core`, `data/` or the tests changed: the pass is the
game layer, the harness and the docs. How the figures and their motion work now is in
`docs/reference/art-style.md` (**Figures**, **Units**, **The troops' rig**) and
`docs/reference/battle-view.md` (**Units**).

## 1. The critique it started from

The coordinator rendered `unit_gallery`, `figures` and `anim_units` at `2c9d21a` and read the
stills and frame strips, enlarged. The animation was worse than the models.

- **Models.** Legs as two short tubes pressed together, kneepad orbs clipping through them; the
  shadow stipple turning the limbs to grey mush; a visor scribbled over by the glass layer's streak;
  shoulder pads as balls bigger than the hands, unlit glowing blobs at Chrome and Obsidian; tiers
  that repainted only the helmet and pads; the ranger's muzzle bell as big as its head; the
  breacher a dark slab on legs from behind, the usual view; the jet trooper's wings two flat planks
  and its gun arm one long limb; all three lost among the cream-and-orange machines.
- **Animation.** Only the legs moved; the gait floated over its shadow; the ranger fired with both
  arms locked straight and the gun at head height, and recoiled as one rigid plank; its flash floated
  off the muzzle; from behind its firing was invisible; every death was the same toppled mannequin;
  the breacher snapped to a pitch in one frame and clipped into its wall; the jet trooper was a
  sliding statue. The root cause: a figure's rig was hips, knees and one arm group, two joints deep.

## 2. How it ran

Two developers in parallel, each in a clone of its own, on disjoint files: **lane M**, the
models (the segment shapes and paints in `models/figures.gd`, the gear in `models/infantry.gd`,
`UnitModels.crew_look`, the gallery), and **lane A**, the rig and every animation (`rig.gd`, the
shaders' vertex side, `battle_units.gd`, the poses and the stamps). Lane M landed first each round
and lane A rebased onto it. Every round went: delivery, the coordinator's own review from renders
(its own clone, its own runs, crops enlarged), feedback to the same developer, an independent
reviewer on the code, the findings folded, the fold's diff read, the series landed and pushed.

| Series | Commits | What it did |
| --- | --- | --- |
| Models 1 | `1bb087e`..`f65dc6b` (4) | `Surf.SOLID` for small figure parts; the `troop_gallery` scenario; the colonist's legs, knees, visor, pads and armour paint; the three troops reworked and grown |
| Models 2 | `36547aa`..`a8652e5` (3) | The torso shaded solid; a helmet mark per troop, the blaster fattened back, the wings lowered, the nozzles tucked in; the other colonists shot in the gallery |
| Animation 1 | `ede6001`, `a9323bd` | The troops' whole-body rig, four joints deep; the shouldered aim, the recoil in the arms, the in-mesh muzzle star, the hit flinch, three deaths, the dive, the jet's flight; the `anim_troops` scenario |
| Animation 2 | `8102d78`, `8df7bc7` | The gait made a run with the visor kept in view; the breacher slammed onto the drawn wall; the deaths crumpled across the screen; the blaster outboard in the aim; the carry and the jet's bent gun arm; a turn lead; the jet's weave |
| Animation 3 | `0c0d8dc`, `f2c418c` | The drawn outlines made only for an army with a charging unit; the jet trooper's wider leg kick |

## 3. What changed

**The figure** (`Figures.colonist`, so pilots, the patrol, the hologram cadet and the buildings'
troopers share it): legs 0.36 of the height on hips set wider than the thighs, so a gap shows; a
thigh, a knee orb inside the limbs under a curved knee plate, a calf, a greave on a dark sole; one
dark visor band with one glint; glove-sized shoulder pads, lit at every tier; the limbs and the
torso shaded solid (`Surf.SOLID`: the same bands, no dots; the helmet keeps the halftone, and the
global stipple is untouched). `Figures.Look` dresses the armour, and `crew_look` climbs the helmet,
pads, knee plates and boots up the ladder: orange, gold, chrome edged cyan, violet under an obsidian
helmet, Crown's gold filigree. The suit stays cream and the chest, gloves and packs orange at every
tier.

**The troops.** The ranger 0.90 tall (0.97 to its antenna's bulb), the breacher 0.96, the jet
trooper 0.90 (0.96 with its fin and flames), through the builders' scale only. The ranger: a fat
comic blaster with a gun's parts in order and a muzzle just under half the helmet, a comms pod and
stub antenna on the helmet, a cyan power cell on the pack. The breacher: pauldrons over lames, thigh
plates, a blast collar, two banded hazard canisters on a frame below the helmet's height, a bright
fuse. The jet trooper: swept tapered wings low on the pack, nozzles under its corners, a fin crest,
the carbine carried across the body on a bent arm.

**The rig** (`art-style.md`, **The troops' rig**). A troop vertex carries up to four joints
(`CUSTOM1`, `2`, `0`, `3`, behind `Surf.RIG_DEEP`): torso, neck, shoulders, elbows, hips, knees,
ankles, the gun hand, the flames. The poses are tables in `Rig` mirrored in `effects.gdshaderinc`,
and the `rig` scenario parses the shader's tables and its 67 troop constants and checks them against
`Rig`'s, so the CPU's sockets are where the drawn model has them. The instance state's z carries a
persona (1 to 8 from the unit's id: it varies the gait and picks the death) and the hit; w below 0
is a living troop's turn lead. Units are still MultiMesh instances, one body and one outline draw a
type; no skeleton, no instance uniform, no allocation in the draw.

**The motion.** A run whose lift and stride are solved per mesh from the planted sole (the ranger
about 3.6 steps a second, the breacher a heavy jog of about 5, a short low flight, slide under 3
cm), the torso twisting and the neck lifting so the visor stays toward the camera; the ranger braced
side-on with the blaster shouldered outboard, so it shows beside the helmet from behind; the kick in
the arms and shoulders; a cyan-white star in the mesh on the muzzle, the bolt leaving on the frame
its shot is drawn; a flinch that reads at size 10; three deaths by persona, each falling across the
screen and ending crumpled, with a flop and a last twitch; the breacher's run-in, coil, leap with
the charge overhead and slam onto the wall the player sees, the blast drawn at the charge; the jet
trooper weaving, kicking and working its free arm, hovering to fire, lurching and flailing as its
jetpack fails.

## 4. Budgets and the measured figures (the development Mac)

- **Triangles** (body; Base and Gold / Chrome and up): ranger 1,774 / 1,814 near and 1,094 / 1,118
  far; breacher 1,864 / 1,904 and 1,044 / 1,068; jet trooper 1,626 / 1,666 and 986 / 1,010. The
  three troops' budget is 2,000 near and 1,150 far by the exception of §6; every other unit keeps
  1,800. The seated colonist is 1,430 (966 without legs); the Cadet Academy and the hangar grew 68
  a level and stay inside their limits (the tightest, academy 5, 2,864 of 3,000).
- **A battle** (`battle_view`, 158 units at the widest zoom): 564 draw calls of 1,600, 1.95 million
  primitives of 2.1 million (93%; 1.93 million before the pass's models), about 1 ms of render CPU of
  6.
- **The units' draw on the CPU** (`profile`, 51 units, tick 200): from 0.32 ms to 0.44 at the widest
  zoom and from 0.29 to 0.40 at the start zoom, on a machine with other lanes running; the rise of
  about 0.1 ms is the troops' lift, state and body layer. Draw calls unchanged.
- **The dive's outlines**: nothing in a battle whose army brings no charging unit; with a breacher,
  about 63 to 66 ms as the first such battle on the maxed base opens, 16 ms of it the walls' pass,
  which every battle with a breacher pays again (the buildings' outlines are kept by type and level).
- **The slam**, cast against the target's drawn triangles from three directions on a silo and on a
  line of walls: between 7 cm short and 2.7 cm in.

## 5. Decisions open to revision

Decisions of the pass, each reversible in the model or the view:

- `PRIMARY_HEADS` 3.5 kept; the legs lengthened to 0.36 of the height; the troops grown about 12%.
- Base armour stays army orange, so the troops still read as themselves; they part from the machines
  by silhouette, size and each unit's mark, not by colour.
- Obsidian plates are a lit lavender under a dark helmet, so no limb is dark.
- The fixes to the shared colonist reach pilots and the buildings' figures.
- The limbs and torso shaded solid; the fine halftone itself not retuned.
- The helmet marks (comms pod, blast collar in hull-mid, fin crest), the ranger's cyan cell at every
  tier, the breacher's canisters in place of its pack.
- The troops run rather than walk; the ranger's side-on shouldered aim and its port-arms carry.
- The muzzle flash as an in-mesh star (0.24 and 0.2 across at the colonist's size), in place of the
  effects flash for the troops.
- Kicks and flinches exaggerated for the play camera; a troop's flinch 0.3 s, other units' 0.22.
- Three deaths; the jet trooper's 0.85 s with a lurch; the figure's still 0.75 s.
- The dive 0.42 s before the blow, onto the drawn wall, the blast at the slam point.

## 6. The geometry exception

Granted by the coordinator under the geometry-exception rule of 2026-12-03
(`model-animation-pass-2.md` §6): the three human troops only may
carry up to 2,000 body triangles near and 1,150 far (from 1,800), on condition the battle's ceilings
hold, which they do (§4). It paid for the blaster's shape, the helmet marks and the wings.

## 7. What review caught

- **Models 1** (FAIL, then PASS): the wings' side walls twisted, since a helper reversed its
  caller's packed array in place; the new gallery failing headless; a greave left open at its top;
  the ranger over its height cap with a whip antenna.
- **Models 2** (PASS WITH FIXES): two gallery shots framed behind a sign and in a line.
- **Animation 1** (FAIL, then PASS): the flinch lengthened for every unit, not only the troops; a
  `Drive` allocated every frame for each dying troop's sockets; a jet trooper's bank snapping out at
  death; the breacher's state disagreeing with the CPU's lift while its gait eased; a muzzle check
  that compared a value with itself; three checks loosened.
- **Animation 2** (FAIL, then PASS): a late charge able to dive at a building it had given up on;
  the jet's weave popping at death; the outlines measured inside the draw; and a slam check that
  measured the outline against itself, which, once it cast rays at the drawn triangles, showed the
  breacher stopping 0.3 to 1.4 short of round and thin walls.
- **The coordinator's own rounds**: the first blaster overshot into a stick; a hair-thin whip
  antenna; one head on three units; the wings an X from the front; the first charge reading as
  tripping over, belly down a body length short; the jet still a statue; two deaths ending as the
  old plank and as a foreshortened lump; the face lost in the run, the helmet's stripe where the
  visor should be; the gun hidden from behind.

## 8. What is left

- **A phone.** The troops' vertex cost (four joints, three-angle turns), the units' draw on the CPU
  and the outlines' setup are measured on the Mac only.
- **A troop-only shader variant.** The troop tables and code are compiled into every toon, ink and
  hologram material; a vertex of any other mesh pays one flag test. Keeping them out of the other
  materials waits on a phone's compile times.
- **The brawler and the buildings' figures** (the patrol, the hologram cadet, the marching troopers)
  keep the old two-joint rows: the new legs and visor, the old walk.
- **The aim and the carry are solved by hand** for the present arms and blaster; the `rig`
  scenario's glove check fails if either changes, and they are re-solved then.
- **The dive's outline is sampled** from drawn vertices in 64 sectors: on a building with thin parts
  or an open frame a breacher can stop up to about a sector's error short.
- **At the default zoom** a troop is about 30 pixels tall: the stars, the wings, the canisters and
  the falls read; the torso's sway in the run does not.

## 9. Seeing it again

`tools/harness/run.sh troop_gallery --rendered` (about 15 s: every tier from the front, the back and
the side, the three beside a dune runner and a hover tank at sizes 10 and 24, the far versions, the
other colonists); `tools/harness/run.sh anim_troops --rendered` (about a minute: each troop's turn,
run, stop, fire, hit, deaths and, for the breacher, its charge and six slams, close and from behind
at sizes 10 and 24, and a mixed squad); `tools/harness/run.sh anim_units --rendered --timeout 900`
for the whole army.

## 10. The first round of corrections (2026-12-21)

The troops were checked in recordings made frame by frame at the game's 60 frames a second (a
scratch scenario of the coordinator's, not in the repository: each clip is the battle stepped a
sixtieth of a second a frame and saved). The first set of recordings looked choppy for the
recording's own reasons (33 frames a second, a camera that followed the unit's tick position, 20 a
second, instead of its drawn one, loops cut mid-stride); the second set was the game's own motion,
and showed three faults:

- The jet trooper's legs moved too fast in flight and read as running in the air: their speed was
  to fall to a third to 40% of what it was, and their swing to less than half.
- The ranger's shooting animation was sharp and juddery.
- The death animation's slide, on all three troops, looked unfinished.

Three lanes ran at once, one Opus developer each, each series reviewed by the coordinator from its
own recordings and by an independent reviewer, then landed in order (the later lanes rebased; none
conflicted):

| Commit | What changed |
| --- | --- |
| `1074617` Slow the jet trooper's legs and free arm in flight | the legs' drift from 1.6 to 0.6 cycles a second (a 1.67 s cycle) and from 1.0 to 0.4 radians at the hip, the knees with it; the two legs 2.4 radians apart, no longer exact opposites; the free arm on a beat of its own (0.43 a second, 0.36 radians from 0.9) |
| `2f0107e` Ease the troops' shot kick and keep the body in step with it | the kick rises over 0.035 s (two frames; it was whole on the shot's frame) and eases home over 0.32 s (from 0.16), its height unchanged; the body's recoil follows the same curve (the judder: the body sprang home in three frames while the arms still hung, a double beat); a burst's later round holds the kick up, so the jet trooper's pose no longer drops a frame after its burst |
| `3391c11` Ease the troops' death falls into a skid and a settle | a dying troop falls from where it was drawn (it was carried on by the sim's place: the rest of its last tick in a battle, a walk's speed in a staged death); its travel grows with its topple from rest, then skids to rest over a fifth of the death (0.12, 0.06 and 0.048 by variant, from 0.16, 0.08 and 0.064); a bounce, a second contact and the topple giving back 0.12 radians; two puffs of dust as it lands; the jet trooper carries its flight into the fall, slowing to rest as it lands at 0.65 of its death, its turns easing out with its skid |
| `807fcbd` Knock a dying troop away from the defence that shot it | still across the screen's width, but to the side away from the defence whose shot or shell was last aimed at it within 1.5 s of its death; none in that window, the old rule |

**What review caught**: the burst's phase came out right only by how a `min` clamped it; the knock's
side had no age, so a troop shot early and killed much later by a trap fell away from a far turret;
the jet trooper's fall had lost the floor that keeps its lowest point over the ground; comments in
two scenarios describing the troop as kicked on the shot's frame.

**Decisions open to revision**: the jet trooper's free arm slowed on a beat of its own
rather than with the legs; a body still falls across the screen, only its side taken from the shot;
the side is the last shot or shell aimed at the troop, not a traced killing hit; the jet trooper
keeps its flight's speed into its fall rather than dropping where it hung; the second round of the
jet trooper's burst opens its star smaller (about 0.6), since the star shares the kick's phase.

**Left by it**: the breacher has no shot but its dive's tables are posed where the old kick was
whole, and its slam is placed by them, so it keeps the old curve (`Rig.DIVE_KICK_SECONDS`); the
machines with bursts (the dune runner, the gunship) still drop their slide's kick partway a frame
after the burst; the stale-side rule has no harness check; `anim_troops`' jet trooper walk strip
(0.8 s) now shows under half a leg cycle; the jet trooper's knees sit straighter on average (their
bend scales with the swing); the recording scenario is scratch, and would serve as a real one if
clips are needed again.

## 11. The second round, and the recordings' clock (2026-12-21)

In the fixed clips the jet trooper waggled left and right as it moved: both the body's and the
torso's rolls were to be cut to about a third, and in its death the arm and leg swing was still too
fast as it fell, to be cut to about half.

The developer on it found that the recordings themselves were wrong, and the coordinator confirmed
it: the animation clock (`Motion.clock()`, the shaders' `anim_time`) runs on wall time, the
recordings stepped the battle a sixtieth of a second a frame, and a frame took two to 3.6 sixtieths
to save. Every part on the animation clock played that much too fast: the jet trooper's legs, free
arm, torso roll, flames and flail (about 2 times in the flight close-ups, 3.6 at the play zoom, 3.2
in the death clip). The run, the aim, the shot's kick and a death's travel are on the battle's clock
and were right. The harness's own stepped strips had the same fault. So the legs judged
too fast were playing at about 3.2 cycles a second, not 1.6, and the 0.6 of §10 was chosen while
it played at about 1.2.

The same clips were then compared at true speed, the build, `main` and a proposal side by side: the
new roll speed read right, but the angle was still too large, the body bobbing side to side about 30
degrees where about half that was wanted; the fall read right.

| Commit | What changed |
| --- | --- |
| `d71c453` Hold the animation clock in step with a stepped battle's strips | the harness's driver holds the animation clock a step a frame while a scenario steps the battle, so every stepped strip shows the game's real speeds; `anim_troops` checks the two clocks kept step through each of its strips |
| `138dda2` Calm the jet trooper's weave and keep its two rolls in step | the body's roll from 0.22 to 0.035 radians and the torso's from 0.3 to 0.05; both on one beat of 0.5 a second, on the animation clock and the same phase (they ran at 0.9 and 1.1 on two clocks and drifted, up to 28 degrees together; now about 5); the free arm's share of the weave halved |
| `a334d75` Run the jet trooper's legs and free arm at the speed seen in the clips | the legs' drift from 0.6 back up to 1.2 cycles a second and the arm's beat from 0.43 to 0.86, the swings as §10 left them |
| `ce642ec` Slow the jet trooper's flail as it falls | from 2.6 to 1.3 swings a second, about one through its fall |

**Decisions open to revision**: the shared beat of 0.5 a second for the two rolls (their size cut to
a third; the speed reads right at true speed); the legs at 1.2, the speed at which §10's 0.6 was in
fact seen in the clips, set by eye and confirmed at true speed rather than from a stated number; the
fall's flail halved, the rest of the fall unchanged since it read right at true speed.

**Left by it**: the hold fixes the clock, so the buildings' idle spread is 0 through a stepped
strip; the recording scenario is still scratch (it holds the clock itself).
