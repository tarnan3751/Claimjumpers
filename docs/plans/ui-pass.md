# The UI pass (2026-10-27)

## 1. The ask and the method

Candidates first, then the roll-out. Every surface was shot on main `426dc8f` (the harness's `hud_menu`,
`hud_layout`, `place_and_build`, `train_units`, `make_abilities`, `expedition_flow` and `battle_view`),
a scout mapped the HUD's code, and an art-and-UX critique judged the shots against the world's comic
look with one measure: the HUD is authored at 720 virtual pixels tall under `canvas_items` stretch with
`aspect` `expand`, so on a 6.1-inch phone 1 vpx is about 0.09 mm, a 9 mm touch target is 100 vpx and a
2 mm em is 22 vpx. Against that, every button but the cards and Place/Cancel was under the platform
floors and every 15–18 px line was under 2 mm; the busy drone segments and the unearned battle stars
sat at 1.12:1 against their panel; cyan served as selection, confirmation and the raid button at once.

## 2. What was built

Reviewed and landed on main in this order:

1. **The expedition tint check** (`b18dae6`): found on the way. One defender body counted as plain in
   `expedition_flow`: an EMP-disabled shield generator wearing a held material copy that carries the
   rival tint correctly; the check now recognises held copies. The game was right.
2. **The icons** (`783e842`): a coin backing any `HudIcon` can wear (a disc at the colour's capped value,
   a 3 px ink ring, a light band over its upper 40 %, a drop shadow); the three ability glyphs redrawn as
   emblems with mass on their own coins (three nanite blobs with a white cross on green; three arcs and
   a white bolt on arc blue; a white crosshair broken by a hazard bolt on red); the unit glyphs on the
   army coin; the metal ingot always steel; new marks `lock`, `clock`, `chevron`, `star`, `skull`,
   later `cross`; one triangle array per icon, so one draw each; the `icon_sheet` scenario.
3. **The theme foundation and the skins** (`36a81f8`): a type scale with nothing under 17 px; ink
   outlines only over bright fills or the world; touch sizes (tabs 160×56, close 56, Build 136×72,
   Expedition 184×72, place bar 170×72); colour roles (gold spends, army orange raids, cyan only selects);
   a light inner line and a lighter top band on the panels; pressed = +15 % fill and a 4 px sink; the
   meters as 240×44 pills with the icon on a 48 px coin, deeper fills, 20 px outlined digits, a gold full
   state, the glint kept at half alpha every 8 s, on one shared strip; the build cards 200×200 with a
   112 px picture on a category plinth, a count chip, cost rows with resource-coloured coins, the build
   time with the clock mark, locked cards desaturated (`locked.gdshader`) with a lock chip and never a
   55 % fade; the debug row demoted to grey chips under "DEV"; the Expedition badge 36 px centred on the
   corner; skins B (9-slice `StyleBoxTexture`s generated into `assets/textures/kit/hud_*.png`) and C
   (cream menus, ink text, a torn-edge tray, trading-card cards) behind `Hud.Look` with A the default and
   `set_skin` for the harness; the `hud_directions` scenario (fifteen shots).
6. **The sector map** (`6cb6175`): the cards' thumbnails as 160 px scan plates drawn as one triangle
   array each (the ground with a faint grid and vignette, the walled compound as one polygon, the
   Command Center a violet diamond, defences a red halo of discs, storages gold squares, a band-coloured
   frame, a ribbon with the band word and one to three skulls, a "CC N" chip); loot rows on
   resource-coloured coins; the grid flows to two columns only when a safe-area inset narrows it (under
   `aspect` `expand` the width never drops below 1,280); SCAN 190×56, Back 140×72, Attack 240×72 gold;
   the detail's right column filled (loot rows at 22, a holdings table, the legend on coins); the
   plates, minimap, stamps and summaries kept across opens: the opening frame about 13.4 → 6.7 ms,
   `open()` 2.7 → 0.3 ms.

## 3. Numbers

| measure | before | after |
|---|---|---|
| smallest text on a card or status line | 15 px (0.95 mm cap height on a 6.1-inch phone) | 17 px, the floor |
| smallest control the player taps in play | 44 px (4.0 mm) | 56 px (5.0 mm); primaries 72 (6.5 mm) |
| the maxed base, Army tab open, draw calls | 605 | 599 |
| a fresh base's build tabs, draw calls | 103 | 102–110 (a lock mark per locked card) |
| the attack HUD's own draws, mid-battle / result | 69 / 82 | 54 / 60 |
| the sector map's opening frame | 13.4 ms | about 6.7 ms |
| the training page's draws over the base | +28 | +40 (chips and crosses) |
| a coined icon | n/a | 1 draw (17 coined icons measured at 17) |

## 4. Decisions

## 5. Levers not pulled, and what is left

- **Skin C's seams** in the rolled-out surfaces (the queue head's outlined text, the housing meter's
  dark trough) are known and not fixed.
- **The info panel's picture** is blank for the first frames after selecting a building whose picture
  is not made yet, then fills on its own; and it is the level-1 picture of the type.
- **The result panel**: a fade at the scroll's bottom edge would say "more below" better than the bar.
- **The sector map** still draws the base behind the panel (about 5 ms of its opening frame); two fields
  of the same band look alike because the generator's parameters are the same (data, not drawing); the
  detail's right column has room to spare.
- **The phone**: the touch and text sizes are from the critique's measure, not a phone in hand; the
  phone measurement procedure in `testing-tools.md` still waits, and the fold's video memory with it.
- **Sound** comes next (hybrid: a build-time synth to WAV by a tool script, CC0 assets for music and
  ambience; the research is in the session notes).

## 6. Seeing it again

`tools/harness/run.sh hud_directions --rendered` (the three skins on five screens), `drone_meter
--rendered`, `icon_sheet --rendered`, and the surfaces' own scenarios: `hud_menu`, `hud_layout`,
`place_and_build`, `train_units`, `make_abilities`, `expedition_flow`, `battle_view`. Rendered runs
take the machine-wide lock and want `caffeinate -d -i -u`, with the window visible.
