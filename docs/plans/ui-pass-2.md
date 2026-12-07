# The second UI pass: Ink and Action (2026-12-07)

## 1. The ask and the method

An audit first, then a choice, then the build. Every surface was shot on main `5200872` (85
screenshots from `hud_menu`, `hud_layout`, `hud_directions`, `drone_meter`, `icon_sheet`,
`place_and_build`, `train_units`, `make_abilities`, `expedition_flow`, `battle_view` and
`view_states`) and read against the world behind it. The finding that mattered: every surface was one
flat material (a dark navy fill, an ink outline, an offset shadow), dark on dark, so the HUD read as a
wireframe over a lit, halftoned, saturated world. Under it sat layout faults: panels cut around the
Build button, a deploy tray clipping a card mid-name, a result drawn over an undimmed battle with its
last rows behind Return, dead halves of the training page and the sector map, default-looking
scroll bars and sliders, a Mute toggle nobody could read, pictures that came late, blank or at the
wrong level.

The build was four lanes, each a tier B brief with the decisions made, a developer in its own clone,
a targeted review in another, the findings folded by the same developer and the fold read before
landing. Lane 1 was the foundation and landed alone; lanes 2 and 3 ran side by side on disjoint
files; lane 4 followed and rebased onto both.

## 2. What was built

1. **The foundation** (`c8dc140` to `cdf35f4`). `InkBox` (`src/game/ink_box.gd`), a `StyleBox` that
   draws a slanted square box, its ink border, its hard offset shadow, a cel band, halftone dots and
   a card's header block as one triangle array, kept per rect; the theme rebuilt on it in the
   style's palette; each top bar meter on its own slanted trough with the resource's icon in full
   colour on a paper disc; Build, Expedition with its count in a starburst, the toast as a yellow
   caption box with a mark per kind, the place bar, one red close button with a paper cross; the
   build panel across the full width, owning the bottom edge (Build and Expedition hide while it is
   open), its strip fading at a cut edge, its cards paper with a category header block, the name on
   an ink strip, the count in a burst, a shortfall on a red strip, a locked card grey under a yellow
   "CC N" strip; a cost row that always fits its card (`_cost_fit`, `Format.compact`).

## 3. Numbers

| measure | before | after |
|---|---|---|
| a fresh base's build tabs, the HUD's own draws | 79 to 97 | 64 to 79 |
| the info panel open over the template base (Cadet Academy), frame draws | 557 | 563 |
| the training page with three queued, frame draws | 590 | 597 |
| the deploy tray with every type, the HUD's own draws | 74 | 75 |
| the result with every type, the HUD's own draws | 80 | 76 |
| the sector map's grid over the base, draws added | 78 | 50 |
| the sector map's detail over the base, draws added | 31 | 34 |
| HUD scroll bars showing | the build strip's, the deploy tray's, the result's | none (a fade at every cut edge) |

The info panel's and the training page's figures are the reviewer's, on the template base; the
tray's, the result's and the sector map's are their developers'. The style costs no draws: every box
is one triangle array. Text stays at 17 px or more and controls
at 56 px or more (72 for primaries), the first UI pass's floors.

## 4. What review caught

- **Cost rows wider than their cards** on the six three-cost cards and the Heavy Fabricator: the
  fit rule and a check that walks every card on two bases.
- **Pictures of the wrong model.** The attack HUD lane found deploy cards showing part of a building
  or nothing, on the base commit too. The cause was in `ModelPreview`: it read its viewport back
  the frame after staging a model and assumed that frame had drawn it, but a frame can go undrawn,
  a forced draw can come before the frame's transforms reach the renderer, and the model just read
  was still in the viewport until the frame's end. It now waits for the renderer's own post-draw
  signal after staging, pushes the transforms when it stages, and removes the read model at once.
  The `model_preview` scenario fails on the old code in every run and passes on the new.
- **Checks that could not fail**: two of the result's conditions (siblings in one box; a scroll bar
  that no longer exists) and the sector map's toast check (blind to the hint and the detail), each
  replaced by one that fails on the fault it names.
- **A toast spilling out of the sector map's header** in three lines on a narrow screen: the type
  steps down instead, and Scan's width no longer changes under it.
- **A compact cost that read cheaper than it was** (1,050 as "1K"): compact numbers round up.

## 5. Decisions open to revision

- The **queue column** on the right of the army pages, and a queue entry no longer cancelling on a
  tap anywhere on it (only its red cross does, so a drag scrolls the column).
- Result tiles carry **no unit names**, as the mock-up; a full army wraps to two rows.
- Stats with no scale (Drones, Housing, Fires every, Targets, Hidden) show a value without a bar.
- The legend's words shortened to fit one row under the minimap.

## 6. What is left

- **The phone**: every size is still from the first pass's measure, not a phone in hand.
- The dev row (Practice raid, Template base, Reset base) keeps its grey chips: debug builds only.
- On the two-column sector map the "CLEARED" stamp is scaled to fit its smaller plate, its word at
  about 12 px: under the type floor, accepted as a mark (the grey card says the same), and the star on
  it is painted unturned. Scan's one width fits its longest countdown, so a short one sits in a wide
  button.
- The picture cache is bounded by the catalog and never evicted.

## 7. Seeing it again

